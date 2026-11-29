import 'package:flutter_test/flutter_test.dart';
import 'package:nobat_pwa/data/models/enums.dart';

void main() {
  group('AppointmentStatus Supabase mapping', () {
    test('maps rejected appointments to the distinct rejected state', () {
      expect(AppointmentStatus.fromKey('rejected'), AppointmentStatus.rejected);
    });

    test('maps the database no_show key to the noShow state', () {
      expect(AppointmentStatus.fromKey('no_show'), AppointmentStatus.noShow);
    });
  });
}
