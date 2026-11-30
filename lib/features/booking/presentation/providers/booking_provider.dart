import '../../../../core/providers/db_bound_provider.dart';
import '../../../../core/utils/jalali.dart';
import '../../../../data/mock/app_database.dart';
import '../../../../data/models/appointment.dart';
import '../../../../data/models/customer.dart';
import '../../../../data/models/employee.dart';
import '../../../../data/models/enums.dart';
import '../../../../data/models/service.dart';
import '../../../../data/repositories/appointment_repository.dart';
import '../../../../data/repositories/customer_repository.dart';
import '../../../../data/repositories/employee_repository.dart';
import '../../../../data/repositories/service_repository.dart';
import '../../../../data/repositories/public_booking_repository.dart';

/// خانه زمانی قابل انتخاب در صفحه رزرو عمومی.
class BookingSlot {
  const BookingSlot({required this.start, required this.isAvailable, this.reason, this.price, this.displayTime});

  final DateTime start;
  final bool isAvailable;
  final String? reason;
  final num? price;
  final String? displayTime;

  String get label => displayTime ??
      '${start.hour.toString().padLeft(2, '0')}:${start.minute.toString().padLeft(2, '0')}';
}

/// فرایند رزرو عمومی مشتری (بدون نیاز به نصب اپلیکیشن).
class BookingProvider extends DbBoundProvider {
  BookingProvider(
    this._appointments,
    this._services,
    this._employees,
    this._customers,
    AppDatabase db, {
    PublicBookingRepository? publicBookingRepository,
  })  : _publicBooking = publicBookingRepository,
        super(db) {
    _date = JalaliDate.today();
    loadServices();
  }

  final AppointmentRepository _appointments;
  final ServiceRepository _services;
  final EmployeeRepository _employees;
  final CustomerRepository _customers;
  final PublicBookingRepository? _publicBooking;

  String? _publicBusinessName;
  String? get publicBusinessName => _publicBusinessName;
  bool get usesPublicBookingApi => _publicBooking != null;

  int _step = 0;
  Service? _service;
  Employee? _employee;
  late JalaliDate _date;
  BookingSlot? _slot;
  String _name = '';
  String _phone = '';
  String _note = '';
  bool _submitting = false;
  Appointment? _created;
  String? _error;

  List<Service> _availableServices = const [];
  List<Employee> _availableEmployees = const [];
  List<Employee> _publicCatalogEmployees = const [];
  List<BookingSlot> _slots = const [];
  bool _loading = true;
  int _catalogGeneration = 0;
  int _slotGeneration = 0;

  int get step => _step;
  Service? get service => _service;
  Employee? get employee => _employee;
  JalaliDate get date => _date;
  BookingSlot? get slot => _slot;
  num? get selectedPrice => _slot?.price ?? (_service == null ? null : _service!.priceAt(_date.toDateTime()));
  String get name => _name;
  String get phone => _phone;
  String get note => _note;
  bool get submitting => _submitting;
  Appointment? get created => _created;
  String? get error => _error;
  List<Service> get availableServices => _availableServices;
  List<Employee> get availableEmployees => _availableEmployees;
  List<BookingSlot> get slots => _slots;
  bool get loading => _loading;
  int get totalSteps => 4;

  bool get canProceed {
    switch (_step) {
      case 0:
        return _service != null;
      case 1:
        return _employee != null;
      case 2:
        return _slot != null;
      case 3:
        return _name.trim().length >= 3 && _phone.trim().length >= 10;
      default:
        return false;
    }
  }

  @override
  void onDatabaseChanged() {
    if (_publicBooking == null && _services is MockServiceRepository) _refreshAfterDatabaseChange();
  }

  Future<void> _refreshAfterDatabaseChange() async {
    final generation = ++_catalogGeneration;
    try {
      final services = await _services.fetchServices(onlyActive: true);
      if (generation != _catalogGeneration) return;
      _availableServices = services;
      if (_service != null && !services.any((item) => item.id == _service!.id)) {
        _service = null;
        _employee = null;
        _slot = null;
        _availableEmployees = const [];
        _slots = const [];
        _step = 0;
      } else if (_service != null) {
        final employees = await _employees.fetchEmployees(serviceId: _service!.id);
        if (generation != _catalogGeneration) return;
        _availableEmployees = employees.where((item) => item.isActive).toList();
        if (_employee != null && !_availableEmployees.any((item) => item.id == _employee!.id)) {
          _employee = null;
          _slot = null;
          _slots = const [];
          _step = 1;
        } else if (_employee != null) {
          await _loadSlots();
        }
      }
    } catch (_) {
      if (_services is MockServiceRepository) {
        _availableServices = db.services.where((item) => item.isActive).toList();
        _availableEmployees = db.employees.where((item) => item.isActive).toList();
      } else {
        _availableServices = const [];
        _availableEmployees = const [];
      }
    }
    if (generation == _catalogGeneration) notifyListeners();
  }

  Future<void> loadServices() async {
    final generation = ++_catalogGeneration;
    _loading = true;
    notifyListeners();
    try {
      if (_publicBooking != null) {
        final catalog = await _publicBooking.fetchCatalog();
        if (generation != _catalogGeneration) return;
        _publicBusinessName = catalog.businessName;
        _availableServices = catalog.services;
        _publicCatalogEmployees = catalog.employees;
        _availableEmployees = _publicCatalogEmployees;
      } else {
        final services = await _services.fetchServices(onlyActive: true);
        if (generation != _catalogGeneration) return;
        _availableServices = services;
      }
    } catch (_) {
      if (generation != _catalogGeneration) return;
      _availableServices = _publicBooking == null && _services is MockServiceRepository
          ? db.services.where((service) => service.isActive).toList()
          : const [];
      if (_publicBooking != null) _error = 'دریافت اطلاعات عمومی سالن ممکن نشد. اتصال یا تنظیمات رزرو را بررسی کنید.';
    } finally {
      if (generation == _catalogGeneration) {
        _loading = false;
        notifyListeners();
      }
    }
  }

  void nextStep() {
    if (_step < 3) {
      _step++;
      notifyListeners();
    }
  }

  void previousStep() {
    if (_step > 0) {
      _step--;
      notifyListeners();
    }
  }

  void goToStep(int step) {
    _step = step.clamp(0, 3);
    notifyListeners();
  }

  Future<void> selectService(Service service) async {
    _service = service;
    _employee = null;
    _slot = null;
    try {
      if (_publicBooking != null) {
        _availableEmployees = _publicCatalogEmployees
            .where((employee) => employee.isAvailableForBooking && employee.serviceIds.contains(service.id))
            .toList(growable: false);
      } else {
        _availableEmployees = await _employees.fetchEmployees(serviceId: service.id);
        _availableEmployees = _availableEmployees.where((e) => e.isActive).toList();
      }
      _step = 1;
      _error = null;
    } catch (_) {
      _availableEmployees = const [];
      _error = 'دریافت پرسنل از سامانه ممکن نشد؛ اتصال و دسترسی حساب را بررسی کنید.';
    }
    notifyListeners();
  }

  Future<void> selectEmployee(Employee employee) async {
    _employee = employee;
    _slot = null;
    await _loadSlots();
    _step = 2;
    notifyListeners();
  }

  void selectDate(JalaliDate date) {
    _date = date;
    _slot = null;
    _loadSlots();
    notifyListeners();
  }

  void selectSlot(BookingSlot slot) {
    if (!slot.isAvailable) return;
    _slot = slot;
    notifyListeners();
  }

  /// تاریخ‌های قابل انتخاب تا سقف مجاز رزرو.
  List<JalaliDate> get selectableDates {
    final maxDays = _publicBooking != null
        ? (_service?.advanceDays ?? 30).clamp(1, 90)
        : (_services is MockServiceRepository ? db.settings.bookingRules.maxAdvanceDays.clamp(7, 60) : 30);
    final today = JalaliDate.today();
    return [for (var i = 0; i < maxDays; i++) today.addDays(i)];
  }

  bool isDateEnabled(JalaliDate date) {
    if (_publicBooking != null) return true;
    if (_employee != null) {
      if (_employees is MockEmployeeRepository) {
        return db.employeeShiftsForDate(_employee!.id, date.toDateTime()).isNotEmpty;
      }
      return (_employee!.schedule[date.weekday] ?? const <Shift>[]).isNotEmpty;
    }
    return _services is MockServiceRepository ? !db.settings.holidays.contains(date.weekday) : true;
  }

  Future<void> _loadSlots() async {
    final generation = ++_slotGeneration;
    final service = _service;
    final employee = _employee;
    if (service == null || employee == null) {
      _slots = const [];
      return;
    }
    _loading = true;
    _error = null;
    notifyListeners();

    if (_publicBooking != null) {
      try {
        final availability = await _publicBooking.fetchAvailability(
          serviceId: service.id,
          employeeId: employee.id,
          date: _date.toDateTime(),
        );
        if (generation != _slotGeneration) return;
        _slots = availability.slots
            .map<BookingSlot>((item) => BookingSlot(
                  start: item.startsAt,
                  isAvailable: item.isAvailable,
                  reason: item.reason,
                  price: availability.price,
                  displayTime: item.localTime,
                ))
            .toList(growable: false);
      } catch (_) {
        if (generation != _slotGeneration) return;
        _slots = const [];
        _error = 'دریافت ظرفیت نوبت‌ها ممکن نشد. دوباره تلاش کنید.';
      } finally {
        if (generation == _slotGeneration) {
          _loading = false;
          notifyListeners();
        }
      }
      return;
    }

    List<Appointment> existing;
    try {
      existing = await _appointments.fetchForDay(_date.toDateTime(), employeeId: employee.id);
    } catch (_) {
      if (generation != _slotGeneration) return;
      _slots = const [];
      _loading = false;
      _error = 'دریافت نوبت‌های ثبت‌شده ممکن نشد؛ اتصال و دسترسی حساب را بررسی کنید.';
      notifyListeners();
      return;
    }
    if (generation != _slotGeneration) return;
    final shifts = _employees is MockEmployeeRepository
        ? db.employeeShiftsForDate(employee.id, _date.toDateTime())
        : (employee.schedule[_date.weekday] ?? const <Shift>[]);
    final interval = _services is MockServiceRepository
        ? db.settings.bookingRules.slotIntervalMinutes.clamp(15, 60)
        : 30;
    final slots = <BookingSlot>[];
    for (final shift in shifts) {
      for (var minutes = shift.startMinutes; minutes + service.durationMinutes <= shift.endMinutes; minutes += interval) {
        final start = _date.toDateTime().add(Duration(minutes: minutes));
        if (start.isBefore(DateTime.now())) {
          slots.add(BookingSlot(start: start, isAvailable: false, reason: 'گذشته'));
          continue;
        }
        final conflict = existing.any((a) {
          if (a.status == AppointmentStatus.cancelled || a.status == AppointmentStatus.rejected) return false;
          final end = start.add(Duration(minutes: service.durationMinutes + service.bufferMinutes));
          return a.startAt.isBefore(end) && start.isBefore(a.endAt);
        });
        final scheduleAvailable = _employees is MockEmployeeRepository
            ? db.isEmployeeAvailableAt(
                employeeId: employee.id,
                startAt: start,
                durationMinutes: service.totalMinutes,
              )
            : minutes + service.totalMinutes <= shift.endMinutes;
        final available = !conflict && scheduleAvailable;
        slots.add(
          BookingSlot(
            start: start,
            isAvailable: available,
            reason: conflict ? 'رزرو شده' : (scheduleAvailable ? null : 'مرخصی یا فاصله بین نوبت‌ها'),
          ),
        );
      }
    }
    if (generation != _slotGeneration) return;
    _slots = slots;
    _loading = false;
    notifyListeners();
  }

  void setName(String value) {
    _name = value;
    notifyListeners();
  }

  void setPhone(String value) {
    _phone = value;
    notifyListeners();
  }

  void setNote(String value) {
    _note = value;
    notifyListeners();
  }

  /// ثبت نهایی رزرو (ساخت مشتری در صورت جدید بودن).
  Future<bool> submit() async {
    final service = _service;
    final employee = _employee;
    final slot = _slot;
    if (_publicBooking != null) {
      _error = 'ثبت نهایی رزرو عمومی در مرحله بعد به API امن متصل می‌شود. در این نسخه فقط اطلاعات و ظرفیت واقعی نمایش داده می‌شود.';
      notifyListeners();
      return false;
    }
    if (service == null || employee == null || slot == null) {
      _error = 'لطفاً همه مراحل را تکمیل کنید';
      notifyListeners();
      return false;
    }
    _submitting = true;
    _error = null;
    notifyListeners();
    try {
      final conflict = await _appointments.findConflict(
        employeeId: employee.id,
        startAt: slot.start,
        durationMinutes: service.totalMinutes,
      );
      if (conflict != null) {
        _error = 'این زمان هم‌اکنون رزرو شده است. لطفاً زمان دیگری انتخاب کنید.';
        _submitting = false;
        notifyListeners();
        return false;
      }
      if (!db.isEmployeeAvailableAt(employeeId: employee.id, startAt: slot.start, durationMinutes: service.totalMinutes)) {
        _error = 'این زمان خارج از برنامه کاری پرسنل است یا با مرخصی و فاصله بین نوبت‌ها تداخل دارد.';
        _submitting = false;
        notifyListeners();
        return false;
      }

      Customer? customer;
      if (_customers is MockCustomerRepository) {
        customer = db.customers.where((item) => item.phone == _phone).firstOrNull;
        if (customer == null) {
          customer = Customer(
            id: 'cus-${DateTime.now().millisecondsSinceEpoch}',
            fullName: _name.trim(),
            phone: _phone.trim(),
            createdAt: DateTime.now(),
            tags: const ['رزرو آنلاین'],
          );
          await _customers.create(customer);
        }
      } else {
        final matches = await _customers.fetchAll(query: _phone);
        customer = matches.where((item) => item.phone == _phone).firstOrNull;
        customer ??= await _customers.createAndReturn(
          Customer(
            id: 'pending',
            fullName: _name.trim(),
            phone: _phone.trim(),
            createdAt: DateTime.now(),
            tags: const ['رزرو آنلاین'],
          ),
        );
      }

      final reference = 'DT-${DateTime.now().microsecondsSinceEpoch}';
      final configs = await _services.fetchEmployeeServiceConfigs();
      final serviceConfig = configs.where((item) =>
          item.employeeId == employee.id && item.serviceId == service.id).firstOrNull;
      final bookedPrice = serviceConfig?.customPrice ?? service.priceAt(slot.start);
      final bookedDuration = serviceConfig?.customDurationMinutes ?? service.totalMinutes;
      final appointment = Appointment(
        id: 'apt-${DateTime.now().millisecondsSinceEpoch}',
        reference: reference,
        customerId: customer.id,
        customerName: customer.fullName,
        customerPhone: customer.phone,
        serviceIds: [service.id],
        serviceName: service.title,
        employeeId: employee.id,
        employeeName: employee.fullName,
        startAt: slot.start,
        durationMinutes: bookedDuration,
        status: db.settings.bookingRules.requireConfirmation ? AppointmentStatus.pending : AppointmentStatus.confirmed,
        price: bookedPrice,
        serviceSnapshots: [{
          'service_id': service.id,
          'title': service.title,
          'category': service.category,
          'price': bookedPrice,
          'direct_cost': service.directCost,
          'duration_minutes': bookedDuration,
        }],
        note: _note,
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
        createdBy: 'صفحه رزرو آنلاین',
        source: 'public_web',
      );
      await _appointments.create(appointment);
      _created = appointment;
      _submitting = false;
      notifyListeners();
      return true;
    } catch (e) {
      _error = 'خطا در ثبت نوبت. لطفاً دوباره تلاش کنید.';
      _submitting = false;
      notifyListeners();
      return false;
    }
  }

  /// بازنشانی فرایند برای رزرو جدید.
  void reset() {
    _step = 0;
    _service = null;
    _employee = null;
    _slot = null;
    _name = '';
    _phone = '';
    _note = '';
    _created = null;
    _error = null;
    _date = JalaliDate.today();
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // مدیریت نوبت توسط مشتری (لغو / جابه‌جایی)
  // ---------------------------------------------------------------------------

  /// آیا مشتری می‌تواند این نوبت را لغو کند؟
  String? cancelBlockReason(Appointment appointment) {
    final rules = db.settings.bookingRules;
    if (!rules.allowCustomerCancel) return 'لغو نوبت توسط مشتری غیرفعال است.';
    final hours = appointment.startAt.difference(DateTime.now()).inHours;
    if (hours < rules.minHoursBeforeChange) {
      return 'تا شروع نوبت کمتر از ${rules.minHoursBeforeChange} ساعت باقی مانده است.';
    }
    return null;
  }

  /// آیا مشتری می‌تواند این نوبت را جابه‌جا کند؟
  String? rescheduleBlockReason(Appointment appointment) {
    final rules = db.settings.bookingRules;
    if (!rules.allowReschedule) return 'جابه‌جایی نوبت غیرفعال است.';
    if (appointment.rescheduleCount >= rules.maxReschedules) {
      return 'سقف جابه‌جایی (${rules.maxReschedules} بار) تکمیل شده است.';
    }
    final hours = appointment.startAt.difference(DateTime.now()).inHours;
    if (hours < rules.minHoursBeforeChange) {
      return 'تا شروع نوبت کمتر از ${rules.minHoursBeforeChange} ساعت باقی مانده است.';
    }
    return null;
  }

  Future<void> customerCancel(Appointment appointment, {String reason = 'لغو توسط مشتری'}) async {
    await _appointments.changeStatus(appointment, AppointmentStatus.cancelled, reason: reason);
    notifyListeners();
  }

  Future<bool> customerReschedule(Appointment appointment, DateTime newStart) async {
    final conflict = await _appointments.findConflict(
      employeeId: appointment.employeeId,
      startAt: newStart,
      durationMinutes: appointment.durationMinutes,
      ignoreId: appointment.id,
    );
    if (conflict != null) {
      _error = 'این زمان قبلاً رزرو شده است.';
      notifyListeners();
      return false;
    }
    await _appointments.reschedule(appointment, newStart, byCustomer: true);
    notifyListeners();
    return true;
  }

  /// یافتن نوبت‌های مشتری با شماره موبایل.
  Future<List<Appointment>> lookup(String phone) async {
    final normalized = phone.trim();
    final customer = db.customers.where((c) => c.phone == normalized).firstOrNull;
    if (customer == null) return const [];
    return _appointments.fetchForCustomer(customer.id);
  }

  Future<List<Appointment>> lookupByReference(String reference) async {
    final appointment = db.appointments.where((a) => a.reference == reference.trim()).firstOrNull;
    return appointment == null ? const [] : [appointment];
  }
}
