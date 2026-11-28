import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/employee.dart';
import '../models/employee_service_config.dart';
import '../models/enums.dart';
import '../models/service.dart';
import 'employee_repository.dart';

/// Resolves one active business membership per signed-in account.
/// A missing or ambiguous tenant fails closed.
class SupabaseEmployeeTenantScope {
  SupabaseEmployeeTenantScope(this.client);

  final SupabaseClient client;
  String? _cachedUserId;
  String? _cachedBusinessId;

  Future<String> get businessId async {
    final userId = client.auth.currentUser?.id;
    if (userId == null) {
      throw StateError('برای دریافت اطلاعات واقعی پرسنل ابتدا وارد حساب شوید.');
    }
    if (_cachedUserId != userId) {
      _cachedUserId = userId;
      _cachedBusinessId = null;
    }
    if (_cachedBusinessId != null) return _cachedBusinessId!;

    final rows = await client
        .from('business_memberships')
        .select('business_id')
        .eq('user_id', userId)
        .eq('is_active', true)
        .limit(2);
    if (rows.length != 1) {
      throw StateError(
        rows.isEmpty
            ? 'برای حساب شما عضویت فعال مجموعه ثبت نشده است.'
            : 'چند عضویت فعال وجود دارد؛ انتخاب مجموعه لازم است.',
      );
    }
    _cachedBusinessId = rows.first['business_id'] as String;
    return _cachedBusinessId!;
  }
}

class SupabaseEmployeeRepository implements EmployeeRepository {
  SupabaseEmployeeRepository(this.client, this.scope);

  final SupabaseClient client;
  final SupabaseEmployeeTenantScope scope;

  static Map<String, dynamic>? _relation(dynamic value) {
    if (value is Map) return Map<String, dynamic>.from(value);
    if (value is List && value.isNotEmpty && value.first is Map) {
      return Map<String, dynamic>.from(value.first as Map);
    }
    return null;
  }

  static String _time(dynamic value) => value.toString().substring(0, 5);

  Map<int, List<Shift>> _mapSchedule(List<dynamic> rawHours) {
    final schedule = <int, List<Shift>>{};
    final today = DateTime.now().toIso8601String().substring(0, 10);
    for (final raw in rawHours) {
      final row = Map<String, dynamic>.from(raw as Map);
      if (row['is_active'] != true) continue;
      final from = row['valid_from']?.toString();
      final until = row['valid_until']?.toString();
      if (from != null && from.compareTo(today) > 0) continue;
      if (until != null && until.compareTo(today) < 0) continue;

      // PostgreSQL: Sunday=0; DateTime/DateTime UI week: Saturday=0.
      final day = (((row['weekday'] as num).toInt() + 1) % 7);
      final start = _time(row['starts_at']);
      final end = _time(row['ends_at']);
      final list = schedule.putIfAbsent(day, () => <Shift>[]);
      final breakStart = row['break_starts_at']?.toString();
      final breakEnd = row['break_ends_at']?.toString();
      if (breakStart != null && breakEnd != null) {
        final beforeBreak = Shift(start: start, end: _time(breakStart));
        final afterBreak = Shift(start: _time(breakEnd), end: end);
        if (beforeBreak.startMinutes < beforeBreak.endMinutes) {
          list.add(beforeBreak);
        }
        if (afterBreak.startMinutes < afterBreak.endMinutes) {
          list.add(afterBreak);
        }
      } else {
        list.add(Shift(start: start, end: end));
      }
    }
    return schedule;
  }

  Employee _mapEmployee(
    Map<String, dynamic> row, {
    List<dynamic> serviceRows = const [],
    List<dynamic> workingHours = const [],
  }) {
    final active = row['is_active'] as bool? ?? true;
    final serviceIds = serviceRows
        .where((item) => (item as Map)['is_active'] == true)
        .map((item) => (item as Map)['service_id'].toString())
        .toList(growable: false);
    return Employee(
      id: row['id'].toString(),
      businessId: row['business_id']?.toString(),
      authUserId: row['auth_user_id']?.toString(),
      fullName: row['full_name'] as String? ?? '',
      phone: row['phone'] as String? ?? '',
      email: row['email'] as String? ?? '',
      title: row['title'] as String? ?? '',
      role: StaffRole.fromKey(row['staff_role'] as String? ?? 'specialist'),
      isActive: active,
      status: EmployeeStatus.fromKey(
        row['employment_status'] as String?,
        isActive: active,
      ),
      serviceIds: serviceIds,
      schedule: _mapSchedule(workingHours),
      startedAt: DateTime.tryParse(row['hired_on']?.toString() ?? ''),
      specialties: (row['specialties'] as List? ?? const [])
          .map((item) => item.toString())
          .toList(growable: false),
      notes: row['notes'] as String? ?? '',
      emergencyContactName: row['emergency_contact_name'] as String? ?? '',
      emergencyContactPhone: row['emergency_contact_phone'] as String? ?? '',
      scheduleEnabled: row['schedule_enabled'] as bool? ?? true,
      bufferMinutes: (row['buffer_minutes'] as num? ?? 0).toInt(),
    );
  }

  Future<List<Map<String, dynamic>>> _fetchRows({
    String? employeeId,
    bool onlyActive = false,
  }) async {
    final businessId = await scope.businessId;
    var query = client
        .from('employees')
        .select(
          '*,'
          'employee_services(service_id,is_active),'
          'employee_working_hours(weekday,starts_at,ends_at,break_starts_at,break_ends_at,is_active,valid_from,valid_until)',
        )
        .eq('business_id', businessId);
    if (employeeId != null) query = query.eq('id', employeeId);
    if (onlyActive) {
      query = query.eq('is_active', true).eq('employment_status', 'active');
    }
    final rows = await query.order('full_name');
    return rows.map((row) => Map<String, dynamic>.from(row)).toList();
  }

  @override
  Future<List<Employee>> fetchEmployees({
    bool onlyActive = false,
    String? serviceId,
  }) async {
    final rows = await _fetchRows(onlyActive: onlyActive);
    final result = <Employee>[];
    for (final row in rows) {
      final services = row['employee_services'] as List? ?? const [];
      final serviceIds = services
          .where((item) => (item as Map)['is_active'] == true)
          .map((item) => (item as Map)['service_id'].toString())
          .toList();
      if (serviceId != null && !serviceIds.contains(serviceId)) continue;
      result.add(
        _mapEmployee(
          row,
          serviceRows: services,
          workingHours: row['employee_working_hours'] as List? ?? const [],
        ),
      );
    }
    return result;
  }

  @override
  Future<Employee?> findById(String id) async {
    final rows = await _fetchRows(employeeId: id);
    if (rows.isEmpty) return null;
    final row = rows.first;
    return _mapEmployee(
      row,
      serviceRows: row['employee_services'] as List? ?? const [],
      workingHours: row['employee_working_hours'] as List? ?? const [],
    );
  }

  @override
  Future<List<Service>> fetchAvailableServices() async {
    final businessId = await scope.businessId;
    final rows = await client
        .from('services')
        .select(
          'id,title,description,price_toman,direct_cost_toman,duration_minutes,'
          'buffer_minutes,prep_minutes,image_url,discount_price_toman,'
          'discount_starts_on,discount_ends_on,is_active,category,max_per_day,'
          'advance_days,requires_confirmation,sort_order',
        )
        .eq('business_id', businessId)
        .eq('is_active', true)
        .isFilter('archived_at', null)
        .order('sort_order');
    return rows.map((raw) {
      final row = Map<String, dynamic>.from(raw);
      return Service(
        id: row['id'].toString(),
        title: row['title'] as String? ?? '',
        description: row['description'] as String? ?? '',
        price: row['price_toman'] as num? ?? 0,
        directCost: row['direct_cost_toman'] as num?,
        durationMinutes: (row['duration_minutes'] as num? ?? 30).toInt(),
        bufferMinutes: (row['buffer_minutes'] as num? ?? 0).toInt(),
        prepMinutes: (row['prep_minutes'] as num? ?? 0).toInt(),
        imageUrl: row['image_url'] as String?,
        discountPrice: row['discount_price_toman'] as num?,
        discountStartsAt: DateTime.tryParse(row['discount_starts_on']?.toString() ?? ''),
        discountEndsAt: DateTime.tryParse(row['discount_ends_on']?.toString() ?? ''),
        isActive: row['is_active'] as bool? ?? true,
        category: row['category'] as String? ?? 'عمومی',
        maxPerDay: (row['max_per_day'] as num?)?.toInt(),
        advanceDays: (row['advance_days'] as num? ?? 30).toInt(),
        requiresConfirmation: row['requires_confirmation'] as bool? ?? false,
        order: (row['sort_order'] as num? ?? 0).toInt(),
      );
    }).toList(growable: false);
  }

  @override
  Future<List<EmployeeServiceConfig>> fetchEmployeeServiceConfigs(
    String employeeId,
  ) async {
    final businessId = await scope.businessId;
    final rows = await client
        .from('employee_services')
        .select(
          'employee_id,service_id,is_active,custom_price_toman,'
          'custom_duration_minutes,notes,'
          'employee_service_compensation(commission_rate_bps,fixed_commission_amount_toman)',
        )
        .eq('business_id', businessId)
        .eq('employee_id', employeeId)
        .order('service_id');
    return rows.map((raw) {
      final row = Map<String, dynamic>.from(raw);
      final compensation = _relation(row['employee_service_compensation']);
      return EmployeeServiceConfig(
        employeeId: row['employee_id'].toString(),
        serviceId: row['service_id'].toString(),
        active: row['is_active'] as bool? ?? true,
        customPrice: (row['custom_price_toman'] as num?)?.toInt(),
        customDurationMinutes:
            (row['custom_duration_minutes'] as num?)?.toInt(),
        commissionRateBps:
            (compensation?['commission_rate_bps'] as num?)?.toInt(),
        fixedCommissionAmount:
            (compensation?['fixed_commission_amount_toman'] as num?)?.toInt(),
        specialtyNote: row['notes'] as String? ?? '',
      );
    }).toList(growable: false);
  }

  @override
  Future<void> saveEmployeeServiceConfig(EmployeeServiceConfig config) async {
    final businessId = await scope.businessId;
    await client.from('employee_services').upsert(
      {
        'business_id': businessId,
        'employee_id': config.employeeId,
        'service_id': config.serviceId,
        'is_active': config.active,
        'custom_price_toman': config.customPrice,
        'custom_duration_minutes': config.customDurationMinutes,
        'notes': config.specialtyNote,
      },
      onConflict: 'business_id,employee_id,service_id',
    );

    if (config.commissionRateBps == null &&
        config.fixedCommissionAmount == null) {
      await client
          .from('employee_service_compensation')
          .delete()
          .eq('business_id', businessId)
          .eq('employee_id', config.employeeId)
          .eq('service_id', config.serviceId);
    } else {
      await client.from('employee_service_compensation').upsert(
        {
          'business_id': businessId,
          'employee_id': config.employeeId,
          'service_id': config.serviceId,
          'commission_rate_bps': config.commissionRateBps,
          'fixed_commission_amount_toman': config.fixedCommissionAmount,
        },
        onConflict: 'business_id,employee_id,service_id',
      );
    }
  }

  Map<String, dynamic> _profile(Employee employee) => {
        'full_name': employee.fullName.trim(),
        'phone': employee.phone.trim(),
        'email': employee.email.trim().isEmpty ? null : employee.email.trim(),
        'title': employee.title.trim(),
        'staff_role': employee.role.key,
        'is_active': employee.isActive,
        'employment_status': employee.employmentStatus.name,
        'hired_on': employee.startedAt?.toIso8601String().substring(0, 10),
        'notes': employee.notes,
        'specialties': employee.specialties,
        'emergency_contact_name': employee.emergencyContactName,
        'emergency_contact_phone': employee.emergencyContactPhone,
        'schedule_enabled': employee.scheduleEnabled,
        'buffer_minutes': employee.bufferMinutes,
      };

  Future<List<Map<String, dynamic>>> _existingServiceRows(
    String businessId,
    String employeeId,
  ) async {
    final rows = await client
        .from('employee_services')
        .select(
          'service_id,is_active,custom_price_toman,custom_duration_minutes,'
          'notes,employee_service_compensation(commission_rate_bps,fixed_commission_amount_toman)',
        )
        .eq('business_id', businessId)
        .eq('employee_id', employeeId);
    return rows.map((row) => Map<String, dynamic>.from(row)).toList();
  }

  Future<List<Map<String, dynamic>>> _existingHours(
    String businessId,
    String employeeId,
  ) async {
    final rows = await client
        .from('employee_working_hours')
        .select(
          'weekday,starts_at,ends_at,break_starts_at,break_ends_at,'
          'is_active,valid_from,valid_until',
        )
        .eq('business_id', businessId)
        .eq('employee_id', employeeId);
    return rows.map((row) => Map<String, dynamic>.from(row)).toList();
  }

  List<Map<String, dynamic>> _servicePayload(
    Employee employee,
    List<Map<String, dynamic>> existing,
  ) {
    final oldById = {
      for (final row in existing) row['service_id'].toString(): row,
    };
    return employee.serviceIds.map((serviceId) {
      final old = oldById[serviceId];
      return <String, dynamic>{
        'service_id': serviceId,
        'is_active': old?['is_active'] as bool? ?? true,
        'custom_price_toman': old?['custom_price_toman'],
        'custom_duration_minutes': old?['custom_duration_minutes'],
        'notes': old?['notes'] as String? ?? '',
      };
    }).toList(growable: false);
  }

  bool _sameSchedule(
    Map<int, List<Shift>> left,
    Map<int, List<Shift>> right,
  ) {
    if (left.length != right.length) return false;
    for (final entry in left.entries) {
      final other = right[entry.key];
      if (other == null || other.length != entry.value.length) return false;
      for (var i = 0; i < entry.value.length; i++) {
        if (entry.value[i].start != other[i].start ||
            entry.value[i].end != other[i].end) {
          return false;
        }
      }
    }
    return true;
  }

  List<Map<String, dynamic>> _hoursPayload(
    Employee employee,
    List<Map<String, dynamic>> existing,
  ) {
    final current = _mapSchedule(existing);
    final hasAdvancedRules = existing.any((row) =>
        row['break_starts_at'] != null ||
        row['break_ends_at'] != null ||
        row['valid_from'] != null ||
        row['valid_until'] != null);
    if (existing.isNotEmpty &&
        (hasAdvancedRules || _sameSchedule(employee.schedule, current))) {
      // Keep break windows and effective date ranges unchanged on a profile edit.
      return existing;
    }
    final hours = <Map<String, dynamic>>[];
    employee.schedule.forEach((day, shifts) {
      for (final shift in shifts) {
        hours.add({
          'weekday': (day + 6) % 7,
          'starts_at': shift.start,
          'ends_at': shift.end,
          'is_active': true,
        });
      }
    });
    return hours;
  }

  Future<void> _save(Employee employee) async {
    final businessId = await scope.businessId;
    final isNew = employee.id.startsWith('emp-');
    final existingServices = isNew
        ? <Map<String, dynamic>>[]
        : await _existingServiceRows(businessId, employee.id);
    final existingHours = isNew
        ? <Map<String, dynamic>>[]
        : await _existingHours(businessId, employee.id);

    final result = await client.rpc(
      'save_employee_profile',
      params: {
        'p_business_id': businessId,
        'p_employee_id': isNew ? null : employee.id,
        'p_profile': _profile(employee),
        'p_services': _servicePayload(employee, existingServices),
        'p_working_hours': _hoursPayload(employee, existingHours),
      },
    );

    final savedId = result?.toString();
    if (!isNew && savedId != null && savedId != employee.id) {
      throw StateError('شناسه پرسنل پس از ذخیره تغییر غیرمنتظره داشت.');
    }

    // The profile RPC replaces service rows. Restore their dependent commission
    // records so editing a profile cannot silently erase existing compensation.
    if (!isNew) {
      for (final raw in existingServices) {
        final row = raw;
        final serviceId = row['service_id'].toString();
        if (!employee.serviceIds.contains(serviceId)) continue;
        final compensation = _relation(row['employee_service_compensation']);
        if (compensation == null) continue;
        await client.from('employee_service_compensation').upsert(
          {
            'business_id': businessId,
            'employee_id': employee.id,
            'service_id': serviceId,
            'commission_rate_bps': compensation['commission_rate_bps'],
            'fixed_commission_amount_toman':
                compensation['fixed_commission_amount_toman'],
          },
          onConflict: 'business_id,employee_id,service_id',
        );
      }
    }
  }

  @override
  Future<void> create(Employee employee) => _save(employee);

  @override
  Future<void> update(Employee employee) async {
    await _save(employee);
    final businessId = await scope.businessId;
    final terminatedOn =
        employee.employmentStatus == EmployeeStatus.inactive
            ? DateTime.now().toIso8601String().substring(0, 10)
            : null;
    await client
        .from('employees')
        .update({'terminated_on': terminatedOn})
        .eq('business_id', businessId)
        .eq('id', employee.id);
  }

  @override
  Future<void> setBusinessMembership(String employeeId, String? userId) async {
    final businessId = await scope.businessId;
    final row = await client
        .from('employees')
        .update({'auth_user_id': userId})
        .eq('business_id', businessId)
        .eq('id', employeeId)
        .select('id')
        .maybeSingle();
    if (row == null) {
      throw StateError('پرسنل یافت نشد یا مجوز اتصال عضویت وجود ندارد.');
    }
    // The composite FK (business_id, auth_user_id) guarantees that the linked
    // account is a membership of this same business; cross-tenant links fail.
  }

  @override
  Future<void> delete(String id) async {
    final businessId = await scope.businessId;
    final row = await client
        .from('employees')
        .update({
          'is_active': false,
          'employment_status': EmployeeStatus.inactive.name,
          'terminated_on': DateTime.now().toIso8601String().substring(0, 10),
        })
        .eq('business_id', businessId)
        .eq('id', id)
        .select('id')
        .maybeSingle();
    if (row == null) {
      throw StateError('پرسنل یافت نشد یا مجوز غیرفعال‌سازی وجود ندارد.');
    }
  }
}

/// Missing configuration must never fall back to AppDatabase or Mock data.
class UnavailableEmployeeRepository implements EmployeeRepository {
  Never _fail() => throw StateError(
        'اتصال Supabase فعال نیست؛ اطلاعات آزمایشی پرسنل نمایش داده نمی‌شود.',
      );

  @override
  Future<List<Employee>> fetchEmployees({
    bool onlyActive = false,
    String? serviceId,
  }) async =>
      _fail();

  @override
  Future<Employee?> findById(String id) async => _fail();

  @override
  Future<void> create(Employee employee) async => _fail();

  @override
  Future<void> update(Employee employee) async => _fail();

  @override
  Future<void> setBusinessMembership(String employeeId, String? userId) async => _fail();

  @override
  Future<void> delete(String id) async => _fail();

  @override
  Future<List<Service>> fetchAvailableServices() async => _fail();

  @override
  Future<List<EmployeeServiceConfig>> fetchEmployeeServiceConfigs(
    String employeeId,
  ) async =>
      _fail();

  @override
  Future<void> saveEmployeeServiceConfig(EmployeeServiceConfig config) async =>
      _fail();
}
