import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/employee_service_config.dart';
import '../models/service.dart';
import 'employee_repository.dart';
import 'service_repository.dart';
import 'supabase_employee_repository.dart';

/// Relational Supabase implementation of the service catalog.
/// All writes use the database's atomic catalog RPC so service links and
/// commission snapshots stay coherent.
class SupabaseServiceCatalogRepository implements ServiceRepository {
  SupabaseServiceCatalogRepository(this.client, this.scope);

  final SupabaseClient client;
  final SupabaseEmployeeTenantScope scope;

  static final RegExp _uuidPattern = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[1-8][0-9a-fA-F]{3}-[89abAB][0-9a-fA-F]{3}-[0-9a-fA-F]{12}$',
  );

  static String _uuid(String value, String field) {
    if (!_uuidPattern.hasMatch(value)) {
      throw ArgumentError.value(value, field, 'شناسه باید UUID معتبر باشد.');
    }
    return value;
  }

  static Map<String, dynamic>? _relation(dynamic value) {
    if (value is Map) return Map<String, dynamic>.from(value);
    if (value is List && value.isNotEmpty && value.first is Map) {
      return Map<String, dynamic>.from(value.first as Map);
    }
    return null;
  }

  Future<String> get _businessId => scope.businessId;

  Service _mapService(Map<String, dynamic> row) {
    final links = row['employee_services'] as List? ?? const [];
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
      employeeIds: links
          .where((raw) => (raw as Map)['is_active'] == true)
          .map((raw) => (raw as Map)['employee_id'].toString())
          .toList(growable: false),
      category: row['category'] as String? ?? 'عمومی',
      maxPerDay: (row['max_per_day'] as num?)?.toInt(),
      advanceDays: (row['advance_days'] as num? ?? 30).toInt(),
      requiresConfirmation: row['requires_confirmation'] as bool? ?? false,
      order: (row['sort_order'] as num? ?? 0).toInt(),
    );
  }

  @override
  Future<List<Service>> fetchServices({bool onlyActive = false, String query = ''}) async {
    final businessId = await _businessId;
    var request = client
        .from('services')
        .select(
          'id,title,category,description,duration_minutes,price_toman,is_active,'
          'sort_order,direct_cost_toman,image_url,discount_price_toman,'
          'discount_starts_on,discount_ends_on,prep_minutes,buffer_minutes,'
          'max_per_day,advance_days,requires_confirmation,archived_at,'
          'employee_services(employee_id,is_active)',
        )
        .eq('business_id', businessId)
        .isFilter('archived_at', null);
    if (onlyActive) request = request.eq('is_active', true);
    final rows = await request.order('sort_order');
    final normalizedQuery = query.trim().toLowerCase();
    return rows
        .map((raw) => _mapService(Map<String, dynamic>.from(raw)))
        .where((service) =>
            normalizedQuery.isEmpty ||
            service.title.toLowerCase().contains(normalizedQuery) ||
            service.category.toLowerCase().contains(normalizedQuery))
        .toList(growable: false);
  }

  @override
  Future<Service?> findById(String id) async {
    final businessId = await _businessId;
    final row = await client
        .from('services')
        .select(
          'id,title,category,description,duration_minutes,price_toman,is_active,'
          'sort_order,direct_cost_toman,image_url,discount_price_toman,'
          'discount_starts_on,discount_ends_on,prep_minutes,buffer_minutes,'
          'max_per_day,advance_days,requires_confirmation,archived_at,'
          'employee_services(employee_id,is_active)',
        )
        .eq('business_id', businessId)
        .eq('id', _uuid(id, 'id'))
        .isFilter('archived_at', null)
        .maybeSingle();
    return row == null ? null : _mapService(Map<String, dynamic>.from(row));
  }

  Map<String, dynamic> _servicePayload(Service service) => {
        'title': service.title.trim(),
        'description': service.description.trim(),
        'duration_minutes': service.durationMinutes,
        'price_toman': service.price.round(),
        'is_active': service.isActive,
        'sort_order': service.order,
        'direct_cost_toman': service.directCost?.round(),
        'image_url': service.imageUrl,
        'discount_price_toman': service.discountPrice?.round(),
        'discount_starts_on': service.discountStartsAt?.toIso8601String().substring(0, 10),
        'discount_ends_on': service.discountEndsAt?.toIso8601String().substring(0, 10),
        'prep_minutes': service.prepMinutes,
        'buffer_minutes': service.bufferMinutes,
        'max_per_day': service.maxPerDay,
        'advance_days': service.advanceDays,
        'requires_confirmation': service.requiresConfirmation,
        'category': service.category.trim(),
      };

  Map<String, dynamic> _configPayload(EmployeeServiceConfig config) => {
        'employee_id': _uuid(config.employeeId, 'employeeId'),
        'is_active': config.active,
        'custom_price_toman': config.customPrice,
        'custom_duration_minutes': config.customDurationMinutes,
        'notes': config.specialtyNote,
        'commission_rate_bps': config.commissionRateBps,
        'fixed_commission_amount_toman': config.fixedCommissionAmount,
      };

  Future<String> _save(
    Service service, {
    required String? serviceId,
    required List<EmployeeServiceConfig> configs,
  }) async {
    final businessId = await _businessId;
    final result = await client.rpc(
      'save_service_catalog_item',
      params: {
        'p_business_id': businessId,
        'p_service_id': serviceId,
        'p_service': _servicePayload(service),
        'p_employee_configs': configs.map(_configPayload).toList(growable: false),
      },
    );
    final id = result?.toString();
    if (id == null || !_uuidPattern.hasMatch(id)) {
      throw StateError('ذخیره خدمت در Supabase شناسه معتبری برنگرداند.');
    }
    return id;
  }

  @override
  Future<void> create(Service service) async {
    final configs = service.employeeIds
        .map((employeeId) => EmployeeServiceConfig(employeeId: employeeId, serviceId: 'pending'))
        .toList(growable: false);
    await _save(service, serviceId: null, configs: configs);
  }

  @override
  Future<void> update(Service service) async {
    final serviceId = _uuid(service.id, 'serviceId');
    final existing = (await fetchEmployeeServiceConfigs())
        .where((config) => config.serviceId == serviceId)
        .toList();
    final assigned = service.employeeIds.toSet();
    final byEmployee = <String, EmployeeServiceConfig>{
      for (final config in existing)
        config.employeeId: config.copyWith(active: assigned.contains(config.employeeId)),
    };
    for (final employeeId in assigned) {
      byEmployee.putIfAbsent(
        employeeId,
        () => EmployeeServiceConfig(employeeId: employeeId, serviceId: serviceId),
      );
    }
    await _save(
      service,
      serviceId: serviceId,
      configs: byEmployee.values.toList(growable: false),
    );
  }

  @override
  Future<void> delete(String id) async {
    final businessId = await _businessId;
    await client.rpc(
      'archive_service',
      params: {'p_business_id': businessId, 'p_service_id': _uuid(id, 'serviceId')},
    );
  }

  @override
  Future<void> toggle(String id, bool isActive) async {
    final service = await findById(id);
    if (service == null) throw StateError('خدمت مورد نظر پیدا نشد.');
    await update(service.copyWith(isActive: isActive));
  }

  @override
  Future<List<String>> fetchCategories() async {
    final businessId = await _businessId;
    final rows = await client
        .from('service_categories')
        .select('name')
        .eq('business_id', businessId)
        .eq('is_active', true)
        .order('sort_order')
        .order('name');
    return rows
        .map((row) => (row['name'] as String? ?? '').trim())
        .where((name) => name.isNotEmpty)
        .toSet()
        .toList(growable: false);
  }

  @override
  Future<void> addCategory(String name) async {
    final normalized = name.trim();
    if (normalized.isEmpty || normalized.length > 100) {
      throw ArgumentError.value(name, 'name', 'نام دسته‌بندی باید بین ۱ تا ۱۰۰ نویسه باشد.');
    }
    final businessId = await _businessId;
    await client.from('service_categories').upsert(
      {'business_id': businessId, 'name': normalized, 'is_active': true},
      onConflict: 'business_id,name',
    );
  }

  Future<Map<String, dynamic>> _categoryByName(String name) async {
    final businessId = await _businessId;
    final row = await client
        .from('service_categories')
        .select('id,name')
        .eq('business_id', businessId)
        .eq('name', name.trim())
        .eq('is_active', true)
        .maybeSingle();
    if (row == null) throw StateError('دسته‌بندی مورد نظر پیدا نشد.');
    return Map<String, dynamic>.from(row);
  }

  @override
  Future<void> renameCategory(String oldName, String newName) async {
    final normalized = newName.trim();
    if (normalized.isEmpty || normalized.length > 100) {
      throw ArgumentError.value(newName, 'newName', 'نام دسته‌بندی معتبر نیست.');
    }
    final businessId = await _businessId;
    final category = await _categoryByName(oldName);
    await client.rpc(
      'rename_service_category',
      params: {
        'p_business_id': businessId,
        'p_category_id': category['id'],
        'p_new_name': normalized,
      },
    );
  }

  @override
  Future<void> deleteCategory(String name, {String? moveServicesTo}) async {
    final businessId = await _businessId;
    final category = await _categoryByName(name);
    String? targetId;
    if (moveServicesTo != null && moveServicesTo.trim().isNotEmpty) {
      final target = await _categoryByName(moveServicesTo);
      targetId = target['id'] as String;
    }
    await client.rpc(
      'delete_service_category',
      params: {
        'p_business_id': businessId,
        'p_category_id': category['id'],
        'p_target_category_id': targetId,
      },
    );
  }

  @override
  Future<List<EmployeeServiceConfig>> fetchEmployeeServiceConfigs() async {
    final businessId = await _businessId;
    final rows = await client
        .from('employee_services')
        .select(
          'employee_id,service_id,is_active,custom_price_toman,'
          'custom_duration_minutes,notes,'
          'employee_service_compensation(commission_rate_bps,fixed_commission_amount_toman)',
        )
        .eq('business_id', businessId)
        .order('service_id');
    return rows.map((raw) {
      final row = Map<String, dynamic>.from(raw);
      final compensation = _relation(row['employee_service_compensation']);
      return EmployeeServiceConfig(
        employeeId: row['employee_id'].toString(),
        serviceId: row['service_id'].toString(),
        active: row['is_active'] as bool? ?? true,
        customPrice: (row['custom_price_toman'] as num?)?.toInt(),
        customDurationMinutes: (row['custom_duration_minutes'] as num?)?.toInt(),
        commissionRateBps: (compensation?['commission_rate_bps'] as num?)?.toInt(),
        fixedCommissionAmount: (compensation?['fixed_commission_amount_toman'] as num?)?.toInt(),
        specialtyNote: row['notes'] as String? ?? '',
      );
    }).toList(growable: false);
  }

  @override
  Future<void> saveEmployeeServiceConfig(EmployeeServiceConfig config) async {
    final serviceId = _uuid(config.serviceId, 'serviceId');
    final service = await findById(serviceId);
    if (service == null) throw StateError('خدمت مرتبط با تنظیم پرسنل پیدا نشد.');
    final existing = (await fetchEmployeeServiceConfigs())
        .where((item) => item.serviceId == serviceId)
        .toList();
    final byEmployee = <String, EmployeeServiceConfig>{
      for (final item in existing) item.employeeId: item,
      config.employeeId: config,
    };
    final assignedIds = byEmployee.values
        .where((item) => item.active)
        .map((item) => item.employeeId)
        .toSet()
        .toList(growable: false);
    await _save(
      service.copyWith(employeeIds: assignedIds),
      serviceId: serviceId,
      configs: byEmployee.values.toList(growable: false),
    );
  }
}
