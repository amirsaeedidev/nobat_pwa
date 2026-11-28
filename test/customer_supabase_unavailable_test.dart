import 'package:flutter_test/flutter_test.dart';
import 'package:datetime/data/mock/app_database.dart';
import 'package:datetime/data/repositories/supabase_customer_repository.dart';
import 'package:datetime/features/customers/presentation/providers/customers_provider.dart';

void main() {
  test('customer provider never exposes local records when Supabase is unavailable', () async {
    final database = AppDatabase();
    expect(database.customers, isNotEmpty);

    final provider = CustomersProvider(
      UnavailableCustomerRepository(),
      database,
    );
    await provider.load();

    expect(provider.items, isEmpty);
    expect(provider.total, 0);
    expect(provider.loadNotice, isNotNull);
  });
}
