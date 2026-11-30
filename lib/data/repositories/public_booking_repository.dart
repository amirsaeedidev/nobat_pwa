import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/config/runtime_tenant_config.dart';
import '../models/employee.dart';
import '../models/service.dart';

abstract interface class PublicBookingRepository {
  Future<PublicBookingCatalog> fetchCatalog();
  Future<PublicBookingAvailability> fetchAvailability({
    required String serviceId,
    required String employeeId,
    required DateTime date,
  });
}

class PublicBookingCatalog {
  const PublicBookingCatalog({
    required this.businessName,
    required this.services,
    required this.employees,
  });

  final String businessName;
  final List<Service> services;
  final List<Employee> employees;

  factory PublicBookingCatalog.fromJson(Map<String, dynamic> json) {
    final business = _asMap(json['business']);
    final rawServices = json['services'];
    final rawEmployees = json['employees'];
    if (rawServices is! List || rawEmployees is! List) {
      throw const FormatException('ساختار کاتالوگ رزرو معتبر نیست.');
    }

    final employees = rawEmployees.whereType<Map>()
        .map((row) => Map<String, dynamic>.from(row))
        .map((row) => Employee(
              id: _requiredText(row['id'], 'شناسه متخصص'),
              fullName: _requiredText(row['full_name'], 'نام متخصص'),
              phone: '',
              title: row['title'] as String? ?? '',
              specialties: _stringList(row['specialties']),
              serviceIds: _stringList(row['service_ids']),
            )).toList(growable: false);

    final services = rawServices.whereType<Map>()
        .map((row) => Map<String, dynamic>.from(row))
        .map((row) {
          final assigned = row['employees'];
          if (assigned is! List) throw const FormatException('فهرست متخصصان خدمت معتبر نیست.');
          final employeeIds = assigned.whereType<Map>()
              .map((employee) => employee['id']).whereType<String>().toList(growable: false);
          return Service(
            id: _requiredText(row['id'], 'شناسه خدمت'),
            title: _requiredText(row['title'], 'عنوان خدمت'),
            description: row['description'] as String? ?? '',
            price: _number(row['price_toman']),
            durationMinutes: _integer(row['duration_minutes'], 30),
            prepMinutes: _integer(row['prep_minutes'], 0),
            bufferMinutes: _integer(row['buffer_minutes'], 0),
            imageUrl: row['image_url'] as String?,
            isActive: true,
            employeeIds: employeeIds,
            category: row['category'] as String? ?? 'عمومی',
            advanceDays: _integer(row['advance_days'], 30),
            requiresConfirmation: row['requires_confirmation'] as bool? ?? false,
            maxPerDay: row['max_per_day'] == null ? null : _integer(row['max_per_day'], 0),
          );
        }).toList(growable: false);

    return PublicBookingCatalog(
      businessName: business['name'] as String? ?? '',
      services: services,
      employees: employees,
    );
  }
}

class PublicBookingAvailability {
  const PublicBookingAvailability({
    required this.slots,
    required this.durationMinutes,
    required this.price,
    required this.slotIntervalMinutes,
  });

  final List<PublicBookingSlot> slots;
  final int durationMinutes;
  final num price;
  final int slotIntervalMinutes;

  factory PublicBookingAvailability.fromJson(Map<String, dynamic> json) {
    final rawSlots = json['slots'];
    if (rawSlots is! List) throw const FormatException('ساختار ظرفیت نوبت معتبر نیست.');
    return PublicBookingAvailability(
      slots: rawSlots.whereType<Map>().map((item) {
        final row = Map<String, dynamic>.from(item);
        final date = DateTime.tryParse(_requiredText(row['starts_at'], 'زمان نوبت'));
        if (date == null) throw const FormatException('زمان نوبت معتبر نیست.');
        return PublicBookingSlot(
          startsAt: date.toLocal(),
          localTime: row['local_time'] as String?,
          isAvailable: row['is_available'] == true,
          reason: row['reason'] as String?,
        );
      }).toList(growable: false),
      durationMinutes: _integer(json['duration_minutes'], 0),
      price: _number(json['price_toman']),
      slotIntervalMinutes: _integer(json['slot_interval_minutes'], 30),
    );
  }
}

class PublicBookingSlot {
  const PublicBookingSlot({required this.startsAt, required this.isAvailable, this.localTime, this.reason});
  final DateTime startsAt;
  final String? localTime;
  final bool isAvailable;
  final String? reason;
}

class SupabasePublicBookingRepository implements PublicBookingRepository {
  SupabasePublicBookingRepository(this._client, this._config) {
    if (_config.businessId == null || _config.publicSlug == null) {
      throw ArgumentError('شناسه سالن و نشانی عمومی برای رزرو الزامی است.');
    }
  }

  final SupabaseClient _client;
  final RuntimeTenantConfig _config;

  Map<String, dynamic> _baseQuery(String action) => {
        'action': action,
        'business_id': _config.businessId!,
        'public_slug': _config.publicSlug!,
      };

  Future<Map<String, dynamic>> _invoke(Map<String, dynamic> query) async {
    final response = await _client.functions.invoke(
      'public-booking',
      method: HttpMethod.get,
      queryParameters: query.map((key, value) => MapEntry(key, value.toString())),
      abortSignal: Future<void>.delayed(const Duration(seconds: 12)),
    );
    if (response.status < 200 || response.status >= 300 || response.data is! Map) {
      throw const FormatException('دریافت اطلاعات رزرو از سرور ممکن نشد.');
    }
    final result = Map<String, dynamic>.from(response.data as Map);
    final error = result['error'];
    if (error is String) throw FormatException(_publicError(error));
    return result;
  }

  @override
  Future<PublicBookingCatalog> fetchCatalog() async =>
      PublicBookingCatalog.fromJson(await _invoke(_baseQuery('catalog')));

  @override
  Future<PublicBookingAvailability> fetchAvailability({
    required String serviceId,
    required String employeeId,
    required DateTime date,
  }) async {
    final result = await _invoke({
      ..._baseQuery('slots'),
      'service_id': serviceId,
      'employee_id': employeeId,
      'date': _dateOnly(date),
    });
    return PublicBookingAvailability.fromJson(result);
  }

  String _dateOnly(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-'
      '${value.month.toString().padLeft(2, '0')}-'
      '${value.day.toString().padLeft(2, '0')}';

  String _publicError(String code) => switch (code) {
        'rate_limit_exceeded' => 'تعداد درخواست‌ها زیاد است. کمی بعد دوباره تلاش کنید.',
        'public_booking_not_found' => 'صفحه رزرو این مجموعه در دسترس نیست.',
        'service_not_found' || 'employee_service_not_found' || 'employee_not_available' =>
          'خدمت یا متخصص انتخاب‌شده دیگر قابل رزرو نیست.',
        'date_out_of_booking_range' => 'این تاریخ خارج از بازه مجاز رزرو است.',
        _ => 'دریافت اطلاعات رزرو از سرور ممکن نشد.',
      };
}

Map<String, dynamic> _asMap(Object? value) =>
    value is Map ? Map<String, dynamic>.from(value) : <String, dynamic>{};
String _requiredText(Object? value, String field) {
  if (value is String && value.trim().isNotEmpty) return value;
  throw FormatException('$field در پاسخ سرور خالی است.');
}
List<String> _stringList(Object? value) =>
    value is List ? value.whereType<String>().toList(growable: false) : const [];
num _number(Object? value) {
  if (value is num && value.isFinite) return value;
  if (value is String) return num.tryParse(value) ?? 0;
  return 0;
}
int _integer(Object? value, int fallback) =>
    value is num ? value.toInt() : int.tryParse(value?.toString() ?? '') ?? fallback;
