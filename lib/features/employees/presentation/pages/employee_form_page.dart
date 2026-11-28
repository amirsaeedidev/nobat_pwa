import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../../app/theme/app_palette.dart';
import '../../../../app/theme/app_tokens.dart';
import '../../../../core/utils/fa_num.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/utils/validators.dart';
import '../../../../core/widgets/app_buttons.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_inputs.dart';
import '../../../../core/widgets/app_page.dart';
import '../../../../core/widgets/feedback.dart';
import '../../../../data/models/employee.dart';
import '../../../../data/models/service.dart';
import '../../../../data/models/enums.dart';
import '../providers/employees_provider.dart';

/// فرم افزودن/ویرایش پرسنل با برنامه هفتگی، تعطیلات و مجوزها.
class EmployeeFormPage extends StatefulWidget {
  const EmployeeFormPage({super.key, this.employeeId});

  final String? employeeId;

  @override
  State<EmployeeFormPage> createState() => _EmployeeFormPageState();
}

class _EmployeeFormPageState extends State<EmployeeFormPage> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _title = TextEditingController();
  final _email = TextEditingController();
  final _specialties = TextEditingController();
  final _notes = TextEditingController();
  final _emergencyName = TextEditingController();
  final _emergencyPhone = TextEditingController();
  final _avatarAsset = TextEditingController();

  StaffRole _role = StaffRole.specialist;
  EmployeeStatus _status = EmployeeStatus.active;
  DateTime? _startedAt;
  List<String> _serviceIds = [];
  final Map<int, List<Shift>> _schedule = {};
  bool _saving = false;
  bool _prefilled = false;
  bool _loadingEmployee = false;
  bool _loadingServices = true;
  String? _employeeLoadError;
  String? _servicesError;
  List<Service> _availableServices = const [];
  Employee? _existing;

  @override
  void initState() {
    super.initState();
    for (var day = 0; day < 6; day++) {
      _schedule[day] = [const Shift(start: '09:00', end: '17:00')];
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_prefilled) return;
    _prefilled = true;
    _loadServices();
    if (widget.employeeId != null) _loadEmployee();
  }

  Future<void> _loadServices() async {
    setState(() {
      _loadingServices = true;
      _servicesError = null;
    });
    try {
      final services =
          await context.read<EmployeesProvider>().fetchAvailableServices();
      if (!mounted) return;
      setState(() {
        _availableServices = services;
        _loadingServices = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _servicesError = error.toString();
        _availableServices = const [];
        _loadingServices = false;
      });
    }
  }

  Future<void> _loadEmployee() async {
    setState(() {
      _loadingEmployee = true;
      _employeeLoadError = null;
    });
    try {
      final employee =
          await context.read<EmployeesProvider>().byId(widget.employeeId!);
      if (!mounted) return;
      if (employee == null) {
        setState(() {
          _employeeLoadError = 'پرسنل یافت نشد یا مجوز مشاهده آن وجود ندارد.';
          _loadingEmployee = false;
        });
        return;
      }
      setState(() {
        _existing = employee;
        _name.text = employee.fullName;
        _phone.text = employee.phone;
        _title.text = employee.title;
        _email.text = employee.email;
        _specialties.text = employee.specialties.join('، ');
        _notes.text = employee.notes;
        _emergencyName.text = employee.emergencyContactName;
        _emergencyPhone.text = employee.emergencyContactPhone;
        _avatarAsset.text = employee.avatarAsset;
        _status = employee.employmentStatus;
        _startedAt = employee.startedAt;
        _role = employee.role;
        _serviceIds = [...employee.serviceIds];
        _schedule
          ..clear()
          ..addAll(employee.schedule.map((k, v) => MapEntry(k, [...v])));
        _loadingEmployee = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _employeeLoadError = error.toString();
        _loadingEmployee = false;
      });
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _title.dispose();
    _email.dispose();
    _specialties.dispose();
    _notes.dispose();
    _emergencyName.dispose();
    _emergencyPhone.dispose();
    _avatarAsset.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate() ||
        _loadingEmployee ||
        _loadingServices ||
        _employeeLoadError != null ||
        _servicesError != null) {
      return;
    }
    setState(() => _saving = true);
    final provider = context.read<EmployeesProvider>();
    try {
      final employee = (_existing ??
              Employee(
                id: provider.nextId(),
                fullName: '',
                phone: '',
                colorValue: 0xFF2563EB,
              ))
          .copyWith(
        fullName: _name.text.trim(),
        phone: _phone.text.trim(),
        title: _title.text.trim(),
        email: _email.text.trim(),
        role: _role,
        isActive: _status == EmployeeStatus.active,
        status: _status,
        specialties: _specialties.text
            .split(RegExp(r'[,،]'))
            .map((value) => value.trim())
            .where((value) => value.isNotEmpty)
            .toSet()
            .toList(),
        notes: _notes.text.trim(),
        emergencyContactName: _emergencyName.text.trim(),
        emergencyContactPhone: _emergencyPhone.text.trim(),
        avatarAsset: _avatarAsset.text.trim(),
        serviceIds: _serviceIds,
        schedule: _schedule,
        startedAt: _startedAt ?? _existing?.startedAt ?? DateTime.now(),
      );
      final saved = _existing != null
          ? await provider.update(employee)
          : await provider.create(employee);
      if (!saved) {
        if (mounted) {
          setState(() => _saving = false);
          AppToast.show(
            context,
            'این شماره موبایل قبلاً برای پرسنل دیگری ثبت شده است.',
            success: false,
          );
        }
        return;
      }
      if (!mounted) return;
      setState(() => _saving = false);
      AppToast.show(
        context,
        _existing != null
            ? 'اطلاعات پرسنل در پایگاه داده به‌روزرسانی شد'
            : 'پرسنل جدید در پایگاه داده ثبت شد',
      );
      if (context.canPop()) {
        context.pop();
      } else {
        context.go('/employees');
      }
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      AppToast.show(context, error.toString(), success: false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final services = _availableServices;

    return PageScaffold(
      title: widget.employeeId == null ? 'پرسنل جدید' : 'ویرایش پرسنل',
      subtitle: 'پروفایل، دسترسی و برنامه کاری',
      icon: Icons.badge_rounded,
      showBackButton: true,
      child: _loadingEmployee || _employeeLoadError != null
          ? (_loadingEmployee
              ? const Center(child: CircularProgressIndicator())
              : ErrorStateView(
                  description: _employeeLoadError!,
                  onRetry: _loadEmployee,
                ))
          : Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SectionHeader(title: 'اطلاعات پرسنل'),
                  const SizedBox(height: 14),
                  LayoutBuilder(builder: (context, constraints) {
                    final fieldWidth = constraints.maxWidth < 620 ? constraints.maxWidth : (constraints.maxWidth - 10) / 2;
                    return Wrap(spacing: 10, runSpacing: 12, children: [
                      SizedBox(width: fieldWidth, child: AppTextField(
                        controller: _name, label: 'نام و نام خانوادگی', icon: Icons.person_outline_rounded,
                        validator: (v) => Validators.required(v, label: 'نام'),
                      )),
                      SizedBox(width: fieldWidth, child: AppTextField(
                        controller: _phone, label: 'موبایل', icon: Icons.call_outlined,
                        keyboardType: TextInputType.phone, numericFa: true, validator: Validators.mobile,
                      )),
                    ]);
                  }),
                  const SizedBox(height: 12),
                  LayoutBuilder(builder: (context, constraints) {
                    final fieldWidth = constraints.maxWidth < 620 ? constraints.maxWidth : (constraints.maxWidth - 10) / 2;
                    return Wrap(spacing: 10, runSpacing: 12, children: [
                      SizedBox(width: fieldWidth, child: AppTextField(
                        controller: _title, label: 'عنوان شغلی', hint: 'متخصص ناخن', icon: Icons.work_outline_rounded,
                      )),
                      SizedBox(width: fieldWidth, child: AppDropdown<StaffRole>(
                        label: 'نقش', items: StaffRole.values, value: _role,
                        itemLabel: (r) => r.label, onChanged: (r) => setState(() => _role = r ?? _role),
                      )),
                    ]);
                  }),
                  const SizedBox(height: 12),
                  AppTextField(
                    controller: _email,
                    label: 'ایمیل',
                    hint: 'name@datetime.app',
                    icon: Icons.mail_outline_rounded,
                    keyboardType: TextInputType.emailAddress,
                  ),
                  const SizedBox(height: 12),
                  AppTextField(controller: _avatarAsset, label: 'مسیر تصویر محلی (اختیاری)', hint: 'assets/image/personnel/sample.png', icon: Icons.image_outlined),
                  const SizedBox(height: 12),
                  AppTextField(controller: _specialties, label: 'تخصص‌ها و مهارت‌ها', hint: 'مثلاً رنگ و مش، کراتین، مشاوره', icon: Icons.workspace_premium_outlined),
                  const SizedBox(height: 12),
                  LayoutBuilder(builder: (context, constraints) {
                    final fieldWidth = constraints.maxWidth < 620 ? constraints.maxWidth : (constraints.maxWidth - 10) / 2;
                    return Wrap(spacing: 10, runSpacing: 12, children: [
                      SizedBox(width: fieldWidth, child: AppTextField(
                        controller: _emergencyName, label: 'نام تماس اضطراری', icon: Icons.contact_emergency_outlined,
                      )),
                      SizedBox(width: fieldWidth, child: AppTextField(
                        controller: _emergencyPhone, label: 'شماره تماس اضطراری', icon: Icons.phone_in_talk_outlined,
                        keyboardType: TextInputType.phone, numericFa: true,
                        validator: (value) => value == null || value.trim().isEmpty ? null : Validators.mobile(value),
                      )),
                    ]);
                  }),
                  const SizedBox(height: 12),
                  AppTextField(controller: _notes, label: 'یادداشت مدیریتی', hint: 'توضیحات داخلی درباره همکاری و مهارت‌ها', icon: Icons.notes_rounded, maxLines: 3),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final selected = await showDatePicker(
                        context: context,
                        initialDate: _startedAt ?? DateTime.now(),
                        firstDate: DateTime(2000),
                        lastDate: DateTime.now(),
                        helpText: 'تاریخ شروع همکاری',
                      );
                      if (selected != null && mounted) setState(() => _startedAt = selected);
                    },
                    icon: const Icon(Icons.calendar_month_outlined),
                    label: Text(_startedAt == null ? 'انتخاب تاریخ شروع همکاری' : 'شروع همکاری: ${Fmt.jalaliDate(_startedAt!)}'),
                  ),
                  const SizedBox(height: 14),
                  AppDropdown<EmployeeStatus>(
                    label: 'وضعیت همکاری',
                    items: EmployeeStatus.values,
                    value: _status,
                    itemLabel: (status) => status.label,
                    onChanged: (status) => setState(() => _status = status ?? _status),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SectionHeader(title: 'خدمات قابل ارائه'),
                  const SizedBox(height: 12),
                  if (_loadingServices)
                    const Center(child: CircularProgressIndicator())
                  else if (_servicesError != null)
                    ErrorStateView(
                      description: _servicesError!,
                      onRetry: _loadServices,
                    )
                  else if (services.isEmpty)
                    const EmptyState(
                      compact: true,
                      title: 'خدمت فعالی در پایگاه داده مجموعه وجود ندارد',
                      description: 'برای اختصاص خدمت، ابتدا آن را در ماژول خدمات ثبت کنید.',
                    )
                  else
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final service in services)
                          FilterChip(
                            label: Text(service.title),
                            selected: _serviceIds.contains(service.id),
                            onSelected: (selected) => setState(() {
                              _serviceIds = selected
                                  ? [..._serviceIds, service.id]
                                  : _serviceIds.where((id) => id != service.id).toList();
                            }),
                          ),
                      ],
                    ),
                  const SizedBox(height: 18),
                  const Text(
                    'مجوزهای حساب کاربری از عضویت مجموعه و بخش نقش‌ها و مجوزها کنترل می‌شود؛ این فرم مجوز محلی یا آزمایشی ذخیره نمی‌کند.',
                    style: TextStyle(fontSize: 11, height: 1.7),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SectionHeader(
                    title: 'برنامه کاری هفتگی',
                    subtitle: 'برای هر روز می‌توانید چند شیفت تعریف کنید',
                    actionLabel: 'تنظیمات پیشرفته',
                    onAction: () => context.push('/settings/hours'),
                  ),
                  const SizedBox(height: 12),
                  for (var day = 0; day < 7; day++) _buildDayRow(context, day),
                  const SizedBox(height: 8),
                  Text(
                    'روز جمعه به‌صورت پیش‌فرض تعطیل است و قابل فعال‌سازی است.',
                    style: TextStyle(fontSize: 10, color: pal.textMuted),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            LayoutBuilder(builder: (context, constraints) {
              final saveButton = SolidButton(
                label: 'ذخیره پرسنل', icon: Icons.check_rounded, loading: _saving, onPressed: _saving || _loadingServices || _servicesError != null ? null : _save,
              );
              final cancelButton = SolidButton(
                label: 'انصراف', outlined: true,
                onPressed: () => context.canPop() ? context.pop() : context.go('/employees'),
              );
              if (constraints.maxWidth < 560) {
                return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  saveButton,
                  const SizedBox(height: 8),
                  cancelButton,
                ]);
              }
              return Row(children: [
                Expanded(flex: 2, child: saveButton),
                const SizedBox(width: 10),
                Expanded(child: cancelButton),
              ]);
            }),
          ],
        ),
      ),
    );
  }

  Widget _buildDayRow(BuildContext context, int day) {
    final pal = context.pal;
    final shifts = _schedule[day] ?? const <Shift>[];
    final enabled = shifts.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: pal.surfaceAlt,
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(color: enabled ? pal.primary.withValues(alpha: 0.35) : pal.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                SizedBox(
                  width: 62,
                  child: Text(
                    WeekDay.names[day],
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: enabled ? pal.textPrimary : pal.textMuted,
                    ),
                  ),
                ),
                Expanded(
                  child: Text(
                    enabled ? '${FaNum.ofInt(shifts.length)} شیفت' : 'تعطیل',
                    style: TextStyle(fontSize: 10.5, color: enabled ? pal.textSecondary : pal.danger),
                  ),
                ),
                Switch.adaptive(
                  value: enabled,
                  onChanged: (value) => setState(() {
                    _schedule[day] = value ? [const Shift(start: '09:00', end: '17:00')] : [];
                  }),
                  activeTrackColor: pal.primary,
                  activeThumbColor: Colors.white,
                ),
              ],
            ),
            if (enabled)
              for (var index = 0; index < shifts.length; index++)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      SizedBox(
                        width: MediaQuery.sizeOf(context).width < 600 ? 100 : 140,
                        child: TimeDropdown(
                          value: shifts[index].start,
                          onChanged: (v) => setState(() {
                            final list = [..._schedule[day]!];
                            list[index] = list[index].copyWith(start: v);
                            _schedule[day] = list;
                          }),
                        ),
                      ),
                      Text('تا', style: TextStyle(fontSize: 10.5, color: pal.textMuted)),
                      SizedBox(
                        width: MediaQuery.sizeOf(context).width < 600 ? 100 : 140,
                        child: TimeDropdown(
                          value: shifts[index].end,
                          onChanged: (v) => setState(() {
                            final list = [..._schedule[day]!];
                            list[index] = list[index].copyWith(end: v);
                            _schedule[day] = list;
                          }),
                        ),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                        onPressed: shifts.length == 1
                            ? null
                            : () => setState(() {
                                  final list = [..._schedule[day]!]..removeAt(index);
                                  _schedule[day] = list;
                                }),
                        icon: Icon(Icons.close_rounded, size: 15, color: pal.textMuted),
                      ),
                    ],
                  ),
                ),
            if (enabled)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: () => setState(() {
                    _schedule[day] = [..._schedule[day]!, const Shift(start: '17:00', end: '21:00')];
                  }),
                  icon: const Icon(Icons.add_rounded, size: 14),
                  label: const Text('شیفت جدید', style: TextStyle(fontSize: 10.5)),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
