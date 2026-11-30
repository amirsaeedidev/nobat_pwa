import 'package:flutter_test/flutter_test.dart';
import 'package:datetime/data/repositories/public_booking_repository.dart';

void main() {
  group('PublicBookingCatalog', () {
    test('maps only public service and employee fields into existing models', () {
      final catalog = PublicBookingCatalog.fromJson({
        'business': {'id': 'business-id', 'name': 'سالن نمونه'},
        'services': [
          {
            'id': 'service-id',
            'title': 'کوتاهی مو',
            'category': 'مو',
            'description': 'توضیحات عمومی',
            'duration_minutes': 30,
            'prep_minutes': 5,
            'buffer_minutes': 10,
            'price_toman': 450000,
            'requires_confirmation': true,
            'employees': [
              {
                'id': 'employee-id',
                'full_name': 'متخصص نمونه',
                'title': 'متخصص',
                'specialties': ['مو'],
                'duration_minutes': 45,
                'price_toman': 450000,
              },
            ],
          },
        ],
        'employees': [
          {
            'id': 'employee-id',
            'full_name': 'متخصص نمونه',
            'title': 'متخصص',
            'specialties': ['مو'],
            'service_ids': ['service-id'],
          },
        ],
      });

      expect(catalog.businessName, 'سالن نمونه');
      expect(catalog.services, hasLength(1));
      expect(catalog.services.single.price, 450000);
      expect(catalog.services.single.totalMinutes, 45);
      expect(catalog.services.single.employeeIds, ['employee-id']);
      expect(catalog.employees.single.phone, isEmpty);
      expect(catalog.employees.single.serviceIds, ['service-id']);
    });

    test('rejects malformed catalog payloads', () {
      expect(
        () => PublicBookingCatalog.fromJson({'business': {}, 'services': 'bad', 'employees': []}),
        throwsFormatException,
      );
    });
  });

  group('PublicBookingAvailability', () {
    test('parses slot timestamps and effective service price', () {
      final availability = PublicBookingAvailability.fromJson({
        'date': '2026-12-01',
        'duration_minutes': 45,
        'slot_interval_minutes': 30,
        'price_toman': 520000,
        'slots': [
          {
            'starts_at': '2026-12-01T08:30:00.000Z',
            'local_time': '12:00',
            'is_available': true,
          },
          {
            'starts_at': '2026-12-01T09:00:00.000Z',
            'local_time': '12:30',
            'is_available': false,
            'reason': 'booked',
          },
        ],
      });

      expect(availability.durationMinutes, 45);
      expect(availability.price, 520000);
      expect(availability.slotIntervalMinutes, 30);
      expect(availability.slots, hasLength(2));
      expect(availability.slots.first.isAvailable, isTrue);
      expect(availability.slots.first.localTime, '12:00');
      expect(availability.slots.last.reason, 'booked');
    });

    test('rejects a slot without a valid timestamp', () {
      expect(
        () => PublicBookingAvailability.fromJson({
          'slots': [{'starts_at': 'not-a-date', 'is_available': true}],
        }),
        throwsFormatException,
      );
    });
  });
}
