import 'package:flutter_test/flutter_test.dart';
import 'package:datetime/data/mock/app_database.dart';
import 'package:datetime/data/repositories/supabase_employee_repository.dart';
import 'package:datetime/features/employees/presentation/providers/employees_provider.dart';

void main() {
  test('employee provider never falls back to AppDatabase when Supabase is unavailable', () async {
    final database = AppDatabase();
    expect(database.employees, isNotEmpty);

    final provider = EmployeesProvider(
      UnavailableEmployeeRepository(),
      database,
    );
    await provider.load();

    expect(provider.items, isEmpty);
    expect(provider.totalCount, 0);
    expect(provider.loadNotice, isNotNull);
    expect(provider.error, isNotNull);
  });
}
