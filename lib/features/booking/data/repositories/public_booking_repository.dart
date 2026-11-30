import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/config/runtime_tenant_config.dart';
import '../../../../data/models/employee.dart';
import '../../../../data/models/service.dart';

/// Public, read-only data source for the customer booking page.
/// This repository never reads tenant tables directly from the browser.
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
    final rawBusiness = _asMap(json['business']);
    final rawServices = json['services'];
    final rawEmployees = json['employees'];
    if (rawServices is! List || rawEmployees is! List) {
      throw const FormatException('ساختار کاتالوگ رزرو معتبر نیست.');
    }

    final employees = rawEmployees
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .map((item) => Employee(
              id: _requiredText(item['id'], 'شناسه متخصص'),
              fullName: _requiredText(item['full_name'], 'نام متخصص'),
              phone: '',
              title: item['title'] as String? ?? '',
              specialties: _stringList(item['specialties']),
              serviceIds: _stringList(item['service_ids']),
            ))
        .toList(growable: false);

    final services = rawServices
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .map((item) {
          final assignedEmployees = item['employees'];
          if (assignedEmployees is! List) {
            throw const FormatException('فهرست متخصصان خدمت معتبر نیست.');
          }
          final employeeIds = assignedEmployees
              .whereType<Map>()
              .map((employee) => employee['id'])
              .whereType<String>()
              .toList(growable: false);
          return Service(
            id: _requiredText(item['id'], 'شناسه خدمت'),
            title: _requiredText(item['title'], 'عنوان خدمت'),
            description: item['description'] as String? ?? '',
            price: _number(item['price_toman']),
            durationMinutes: _integer(item['duration_minutes'], 30),
            prepMinutes: _integer(item['prep_minutes'], 0),
            bufferMinutes: _integer(item['buffer_minutes'], 0),
            imageUrl: item['image_url'] as String?,
            isActive: true,
            employeeIds: employeeIds,
            category: item['category'] as String? ?? 'عمومی',
            advanceDays: _integer(item['advance_days'], 30),
            requiresConfirmation: item['requires_confirmation'] as bool? ?? false,
            maxPerDay: item['max_per_day'] == null ? null : _integer(item['max_per_day'], 0),
          );
        })
        .toList(growable: false);

    return PublicBookingCatalog(
      businessName: rawBusiness['name'] as String? ?? '',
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
    if (rawSlots is! List) {
      throw const FormatException('ساختار ظرفیت نوبت معتبر نیست.');
    }
    return PublicBookingAvailability(
      slots: rawSlots.whereType<Map>().map((item) {
        final row = Map<String, dynamic>.from(item);
        final startsAt = DateTime.tryParse(_requiredText(row['starts_at'], 'زمان نوبت'));
        if (startsAt == null) throw const FormatException('زمان نوبت معتبر نیست.');
        return PublicBookingSlot(
          startsAt: startsAt.toLocal(),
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
  const PublicBookingSlot({
    required this.startsAt,
    required this.isAvailable,
    this.reason,
  });

  final DateTime startsAt;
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

  Map<String, dynamic> _queryBase(String action) => {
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
    final data = response.data;
    if (response.status < 200 || response.status >= 300 || data is! Map) {
      throw const FormatException('دریافت اطلاعات رزرو از سرور ممکن نشد.');
    }
    final result = Map<String, dynamic>.from(data);
    if (result['error'] is String) {
      throw FormatException(_publicError(result['error'] as String));
    }
    return result;
  }

  @override
  Future<PublicBookingCatalog> fetchCatalog() async {
    final result = await _invoke(_queryBase('catalog'));
    return PublicBookingCatalog.fromJson(result);
  }

  @override
  Future<PublicBookingAvailability> fetchAvailability({
    required String serviceId,
    required String employeeId,
    required DateTime date,
  }) async {
    final result = await _invoke({
      ..._queryBase('slots'),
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
