import 'package:flutter/foundation.dart';

import '../../../../core/models/app_failure.dart';
import '../../../../core/utils/fa_num.dart';
import '../../../../data/models/employee.dart';
import '../../../../data/models/employee_service_config.dart';
import '../../../../data/models/service.dart';
import '../../../../data/repositories/employee_repository.dart';

/// State for the real employee repository. It never reads or subscribes to
/// AppDatabase; failures clear the view instead of exposing stale/mock rows.
class EmployeesProvider extends ChangeNotifier {
  EmployeesProvider(this._repository, [Object? _legacyDatabase]) {
    load();
  }

  final EmployeeRepository _repository;
  List<Employee> _items = const [];
  bool _loading = true;
  bool _busy = false;
  String? _loadNotice;
  String? _error;
  int _generation = 0;

  List<Employee> get items => _items;
  List<Employee> get activeItems =>
      _items.where((e) => e.isAvailableForBooking).toList(growable: false);
  bool get loading => _loading;
  bool get busy => _busy;
  String? get error => _error;
  String? get loadNotice => _loadNotice;
  int get totalCount => _items.length;
  int get activeCount =>
      _items.where((e) => e.employmentStatus == EmployeeStatus.active && e.isActive).length;
  int get inactiveCount =>
      _items.where((e) => e.employmentStatus == EmployeeStatus.inactive).length;
  int get onLeaveCount =>
      _items.where((e) => e.employmentStatus == EmployeeStatus.onLeave).length;
  int get suspendedCount =>
      _items.where((e) => e.employmentStatus == EmployeeStatus.suspended).length;

  Future<void> load() async {
    final generation = ++_generation;
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      final rows = await _repository.fetchEmployees();
      if (generation != _generation) return;
      _items = rows;
      _loadNotice = null;
    } catch (error) {
      if (generation != _generation) return;
      _items = const [];
      _error =
          AppFailure.from(error, fallback: AppErrorKind.fetch).persianMessage;
      _loadNotice = _error;
    } finally {
      if (generation == _generation) {
        _loading = false;
        notifyListeners();
      }
    }
  }

  Future<List<Employee>> forService(String serviceId) =>
      _repository.fetchEmployees(onlyActive: true, serviceId: serviceId);

  Future<Employee?> byId(String id) => _repository.findById(id);

  Employee? byIdSync(String id) {
    for (final employee in _items) {
      if (employee.id == id) return employee;
    }
    return null;
  }

  Future<List<Service>> fetchAvailableServices() =>
      _repository.fetchAvailableServices();

  Future<List<EmployeeServiceConfig>> fetchServiceConfigs(String employeeId) =>
      _repository.fetchEmployeeServiceConfigs(employeeId);

  Future<void> saveServiceConfig(EmployeeServiceConfig config) async {
    _busy = true;
    notifyListeners();
    try {
      await _repository.saveEmployeeServiceConfig(config);
      await load();
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  bool phoneExists(String phone, {String? excludingId}) {
    final normalized =
        FaNum.toLatin(phone).replaceAll(RegExp(r'[^0-9]'), '');
    return _items.any((employee) =>
        employee.id != excludingId &&
        FaNum.toLatin(employee.phone).replaceAll(RegExp(r'[^0-9]'), '') ==
            normalized);
  }

  Future<bool> _phoneExistsRemote(String phone, {String? excludingId}) async {
    final normalized =
        FaNum.toLatin(phone).replaceAll(RegExp(r'[^0-9]'), '');
    if (normalized.isEmpty) return false;
    final rows = await _repository.fetchEmployees();
    return rows.any((employee) =>
        employee.id != excludingId &&
        FaNum.toLatin(employee.phone).replaceAll(RegExp(r'[^0-9]'), '') ==
            normalized);
  }

  Future<bool> create(Employee employee) async {
    if (await _phoneExistsRemote(employee.phone)) return false;
    _busy = true;
    notifyListeners();
    try {
      await _repository.create(employee);
      await load();
      return true;
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  Future<bool> update(Employee employee) async {
    if (await _phoneExistsRemote(
      employee.phone,
      excludingId: employee.id,
    )) {
      return false;
    }
    _busy = true;
    notifyListeners();
    try {
      await _repository.update(employee);
      await load();
      return true;
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  Future<bool> remove(String id) async {
    _busy = true;
    notifyListeners();
    try {
      await _repository.delete(id);
      await load();
      return true;
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  Future<void> setBusinessMembership(String employeeId, String? userId) async {
    _busy = true;
    notifyListeners();
    try {
      await _repository.setBusinessMembership(employeeId, userId);
      await load();
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  Future<bool> reactivate(String id) async {
    final employee = await _repository.findById(id);
    if (employee == null) {
      throw StateError('پرسنل برای بازیابی پیدا نشد.');
    }
    return update(
      employee.copyWith(
        isActive: true,
        status: EmployeeStatus.active,
      ),
    );
  }

  String nextId() => 'emp-${DateTime.now().microsecondsSinceEpoch}';
}
