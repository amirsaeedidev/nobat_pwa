import 'package:flutter_test/flutter_test.dart';

import 'package:datetime/data/mock/app_database.dart';
import 'package:datetime/data/models/appointment.dart';
import 'package:datetime/data/models/enums.dart';
import 'package:datetime/data/repositories/appointment_repository.dart';

void main() {
  late AppDatabase db;
  late MockAppointmentRepository repository;

  setUp(() {
    db = AppDatabase();
    repository = MockAppointmentRepository(db);
  });

  Appointment buildAppointment({
    required String id,
    String source = 'admin',
    AppointmentStatus status = AppointmentStatus.pending,
  }) {
    final customer = db.customers.first;
    final employee = db.employees.first;
    return Appointment(
      id: id,
      reference: 'WEB-$id',
      customerId: customer.id,
      customerName: customer.fullName,
      customerPhone: customer.phone,
      serviceIds: const [],
      serviceName: 'خدمت رزرو آنلاین',
      employeeId: employee.id,
      employeeName: employee.fullName,
      startAt: DateTime.now().add(const Duration(days: 1)),
      durationMinutes: 45,
      status: status,
      price: 250000,
      createdAt: DateTime.now(),
      createdBy: 'صفحه رزرو آنلاین',
      source: source,
    );
  }

  test('only pending public-web appointments appear in manager review queue', () async {
    db.addAppointment(buildAppointment(id: 'public-pending', source: 'public_web'));
    db.addAppointment(buildAppointment(id: 'admin-pending'));
    db.addAppointment(buildAppointment(
      id: 'public-confirmed',
      source: 'public_web',
      status: AppointmentStatus.confirmed,
    ));

    final requests = await repository.fetchNewOnlineRequests();

    expect(requests.map((item) => item.id), ['public-pending']);
    expect(await repository.fetchReceiptForAppointment('public-pending'), isNull);
  });

  test('confirming an online request removes it from pending review queue', () async {
    final appointment = buildAppointment(id: 'public-confirm', source: 'public_web');
    db.addAppointment(appointment);

    expect(await repository.fetchNewOnlineRequests(), hasLength(1));

    await repository.changeStatus(appointment, AppointmentStatus.confirmed);

    expect(db.appointmentById(appointment.id)?.status, AppointmentStatus.confirmed);
    expect(await repository.fetchNewOnlineRequests(), isEmpty);
  });

  test('appointment source survives JSON round trip', () {
    final appointment = buildAppointment(id: 'public-json', source: 'public_web');

    final restored = Appointment.fromJson(appointment.toJson());

    expect(restored.source, 'public_web');
    expect(restored.reference, appointment.reference);
    expect(restored.customerId, appointment.customerId);
  });
}
