import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:provider/provider.dart';

import '../../../../app/theme/app_palette.dart';
import '../../../../core/utils/fa_num.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/app_buttons.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_page.dart';
import '../../../../core/widgets/badges.dart';
import '../../../../core/widgets/feedback.dart';
import '../../../../data/models/employee.dart';
import '../../../../data/models/enums.dart';
import '../providers/employees_provider.dart';
import '../widgets/employee_services_panel.dart';

/// پروفایل پرسنل با برنامه کاری و نوبت‌های آینده.
class _ProfileInfo extends StatelessWidget {
  const _ProfileInfo({required this.icon, required this.label, required this.value});
  final IconData icon;
  final String label;
  final String value;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 9),
    child: Row(children: [
      Icon(icon, size: 15, color: context.pal.textMuted),
      const SizedBox(width: 8),
      SizedBox(width: 105, child: Text(label, style: TextStyle(fontSize: 10.5, color: context.pal.textMuted))),
      Expanded(child: Text(value, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: context.pal.textPrimary))),
    ]),
  );
}

class EmployeeProfilePage extends StatefulWidget {
  const EmployeeProfilePage({super.key, required this.employeeId});

  final String employeeId;

  @override
  State<EmployeeProfilePage> createState() => _EmployeeProfilePageState();
}

class _EmployeeProfilePageState extends State<EmployeeProfilePage> {
  late Future<Employee?> _employeeFuture;

  @override
  void initState() {
    super.initState();
    _employeeFuture =
        context.read<EmployeesProvider>().byId(widget.employeeId);
  }

  Future<void> _reload() async {
    setState(() {
      _employeeFuture =
          context.read<EmployeesProvider>().byId(widget.employeeId);
    });
    await _employeeFuture;
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Employee?>(
      future: _employeeFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return PageScaffold(
            title: 'پروفایل پرسنل',
            showBackButton: true,
            child: const Center(child: CircularProgressIndicator()),
          );
        }
        if (snapshot.hasError) {
          return PageScaffold(
            title: 'پروفایل پرسنل',
            showBackButton: true,
            child: ErrorStateView(
              description: snapshot.error.toString(),
              onRetry: _reload,
            ),
          );
        }
        final employee = snapshot.data;
        if (employee == null) {
          return PageScaffold(
            title: 'پروفایل پرسنل',
            showBackButton: true,
            child: const EmptyState(
              title: 'پرسنل یافت نشد',
              description: 'اطلاعاتی از پایگاه داده برای این شناسه دریافت نشد.',
            ),
          );
        }
        return _buildProfile(context, employee);
      },
    );
  }

  Widget _buildProfile(BuildContext context, Employee employee) {
    final pal = context.pal;
    final statusColor = switch (employee.employmentStatus) {
      EmployeeStatus.active => pal.success,
      EmployeeStatus.onLeave => pal.warning,
      EmployeeStatus.suspended => pal.danger,
      EmployeeStatus.inactive => pal.textMuted,
    };

    return PageScaffold(
      title: 'پروفایل پرسنل',
      subtitle: employee.title,
      icon: Icons.badge_rounded,
      showBackButton: true,
      mobileHeader: Wrap(spacing: 8, runSpacing: 8, children: [
        SoftButton(label: 'ویرایش', icon: Icons.edit_rounded, onTap: () => context.push('/employees/${employee.id}/edit')),
        SoftButton(label: 'حقوق', icon: Icons.account_balance_wallet_outlined, onTap: () => context.push('/employees/${employee.id}/finance')),
        SoftButton(label: 'حضور', icon: Icons.access_time_rounded, onTap: () => context.push('/employees/${employee.id}/attendance')),
        SoftButton(label: 'مرخصی', icon: Icons.event_busy_rounded, onTap: () => context.push('/employees/${employee.id}/leaves')),
        SoftButton(label: 'اعلان‌ها', icon: Icons.notifications_none_rounded, onTap: () => context.push('/employees/${employee.id}/notices')),
      ]),
      actions: [
        SoftButton(label: 'ویرایش', icon: Icons.edit_rounded, onTap: () => context.push('/employees/${employee.id}/edit')),
        SoftButton(label: 'حقوق و پورسانت', icon: Icons.account_balance_wallet_outlined, onTap: () => context.push('/employees/${employee.id}/finance')),
        SoftButton(label: 'حضور و غیاب', icon: Icons.access_time_rounded, onTap: () => context.push('/employees/${employee.id}/attendance')),
        SoftButton(label: 'مرخصی‌ها', icon: Icons.event_busy_rounded, onTap: () => context.push('/employees/${employee.id}/leaves')),
        SoftButton(label: 'اعلان‌ها', icon: Icons.notifications_none_rounded, onTap: () => context.push('/employees/${employee.id}/notices')),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppCard(
            gradient: LinearGradient(
              colors: [color.withValues(alpha: 0.28), pal.surface],
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
            ),
            child: Row(
              children: [
                Container(
                  width: 60,
                  height: 60,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: pal.primary),
                  child: employee.avatarAsset.isEmpty
                      ? Text(employee.initials, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: Colors.white))
                      : ClipOval(
                          child: Image.asset(
                            employee.avatarAsset,
                            width: 60,
                            height: 60,
                            fit: BoxFit.cover,
                            errorBuilder: (context, error, stack) => Center(
                              child: Text(employee.initials, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: Colors.white)),
                            ),
                          ),
                        ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        employee.fullName,
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: pal.textPrimary),
                      ),
                      Text(
                        '${employee.title} • ${employee.role.label}',
                        style: TextStyle(fontSize: 11, color: pal.textMuted),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 10,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(Icons.star_rounded, size: 13, color: pal.warning),
                            Text(FaNum.convert(employee.rating.toStringAsFixed(1)), style: TextStyle(fontSize: 10.5, color: pal.textSecondary)),
                          ]),
                          Text(Fmt.phone(employee.phone), style: TextStyle(fontSize: 10.5, color: pal.textSecondary)),
                        ],
                      ),
                    ],
                  ),
                ),
                StatusBadge(
                  label: employee.employmentStatus.label,
                  color: statusColor,
                  dense: true,
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          AppCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const SectionHeader(title: 'اطلاعات تماس و همکاری'),
              const SizedBox(height: 10),
              _ProfileInfo(icon: Icons.badge_outlined, label: 'شناسه پرسنلی', value: employee.id),
              _ProfileInfo(icon: Icons.phone_outlined, label: 'موبایل', value: Fmt.phone(employee.phone)),
              if (employee.email.isNotEmpty) _ProfileInfo(icon: Icons.mail_outline, label: 'ایمیل', value: employee.email),
              _ProfileInfo(icon: Icons.calendar_month_outlined, label: 'شروع همکاری', value: employee.startedAt == null ? 'ثبت نشده' : Fmt.jalaliDate(employee.startedAt!)),
              _ProfileInfo(icon: Icons.work_outline, label: 'عنوان شغلی', value: employee.title.isEmpty ? 'ثبت نشده' : employee.title),
              if (employee.emergencyContactName.isNotEmpty)
                _ProfileInfo(icon: Icons.contact_emergency_outlined, label: 'تماس اضطراری', value: '${employee.emergencyContactName} • ${Fmt.phone(employee.emergencyContactPhone)}'),
              const Divider(height: 22),
              Text('تخصص‌ها و مهارت‌ها', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: pal.textPrimary)),
              const SizedBox(height: 8),
              if (employee.specialties.isEmpty)
                Text('تخصصی ثبت نشده است.', style: TextStyle(fontSize: 10.5, color: pal.textMuted))
              else
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final skill in employee.specialties) StatusBadge(label: skill, color: pal.primaryBright),
                ]),
              if (employee.notes.isNotEmpty) ...[
                const SizedBox(height: 14),
                Text('یادداشت مدیریتی', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: pal.textPrimary)),
                const SizedBox(height: 5),
                Text(employee.notes, style: TextStyle(fontSize: 11, height: 1.8, color: pal.textSecondary)),
              ],
            ]),
          ),
          const SizedBox(height: 12),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SectionHeader(title: 'برنامه هفتگی'),
                const SizedBox(height: 12),
                for (var day = 0; day < 7; day++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 7),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 66,
                          child: Text(
                            WeekDay.names[day],
                            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: pal.textSecondary),
                          ),
                        ),
                        Expanded(
                          child: employee.worksOn(day)
                              ? Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  children: [
                                    for (final shift in employee.shiftsFor(day))
                                      StatusBadge(label: shift.label, color: pal.primaryBright, dense: true),
                                  ],
                                )
                              : Text('تعطیل', style: TextStyle(fontSize: 10.5, color: pal.danger)),
                        ),
                      ],
                    ),
                  ),
                const Divider(height: 20),
                const SectionHeader(title: 'خدمات و تخصص‌ها'),
                const SizedBox(height: 8),
                EmployeeServicesPanel(employee: employee),
              ],
            ),
          ),
          const SizedBox(height: 12),
          AppCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const SectionHeader(title: 'میانبرهای مدیریت'),
              const SizedBox(height: 10),
              Wrap(spacing: 8, runSpacing: 8, children: [
                OutlinedButton.icon(
                  onPressed: () => context.push('/employees/${employee.id}/schedule'),
                  icon: const Icon(Icons.schedule_rounded, size: 16),
                  label: const Text('ساعت کاری'),
                ),
                OutlinedButton.icon(
                  onPressed: () => context.push('/services'),
                  icon: const Icon(Icons.design_services_rounded, size: 16),
                  label: const Text('خدمات'),
                ),
                OutlinedButton.icon(
                  onPressed: () => context.push('/employees/${employee.id}/analytics'),
                  icon: const Icon(Icons.analytics_outlined, size: 16),
                  label: const Text('داشبورد عملکرد'),
                ),
                OutlinedButton.icon(
                  onPressed: () => context.push('/reports'),
                  icon: const Icon(Icons.query_stats_rounded, size: 16),
                  label: const Text('گزارش‌های مجموعه'),
                ),
                OutlinedButton.icon(
                  onPressed: () => context.push('/employees/${employee.id}/finance'),
                  icon: const HugeIcon(icon: HugeIcons.strokeRoundedPercent, size: 16),
                  label: const Text('قرارداد و پورسانت', maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
              ]),
            ]),
          ),
        ],
      ),
    );
  }
}
