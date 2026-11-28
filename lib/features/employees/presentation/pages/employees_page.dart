import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../../app/theme/app_palette.dart';
import '../../../../app/theme/app_tokens.dart';
import '../../../../core/utils/fa_num.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/app_buttons.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_page.dart';
import '../../../../core/widgets/badges.dart';
import '../../../../core/widgets/feedback.dart';
import '../../../../core/widgets/sensitive_operation_dialog.dart';
import '../../../../data/models/employee.dart';
import '../../../../data/models/enums.dart';
import '../providers/employees_provider.dart';

class EmployeesPage extends StatefulWidget {
  const EmployeesPage({super.key});
  @override
  State<EmployeesPage> createState() => _EmployeesPageState();
}

class _EmployeesPageState extends State<EmployeesPage> {
  final _search = TextEditingController();
  EmployeeStatus? _status;
  String? _specialty;
  String _sort = 'name';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<EmployeesProvider>();
    final pal = context.pal;
    final isDesktop = MediaQuery.sizeOf(context).width >= 900;
    final specialties = provider.items.expand((employee) => employee.specialties).toSet().toList()..sort();
    final query = _search.text.trim().toLowerCase();
    final filtered = provider.items.where((employee) {
      final matchesQuery = query.isEmpty || employee.fullName.toLowerCase().contains(query) ||
          employee.phone.replaceAll(' ', '').contains(query.replaceAll(' ', ''));
      final matchesStatus = _status == null || employee.employmentStatus == _status;
      final matchesSpecialty = _specialty == null || employee.specialties.contains(_specialty);
      return matchesQuery && matchesStatus && matchesSpecialty;
    }).toList();
    switch (_sort) {
      case 'start':
        filtered.sort((a, b) => (b.startedAt ?? DateTime(1900)).compareTo(a.startedAt ?? DateTime(1900)));
        break;
      default:
        filtered.sort((a, b) => a.fullName.compareTo(b.fullName));
    }

    return PageScaffold(
      title: 'مدیریت پرسنل',
      subtitle: '${FaNum.ofInt(provider.activeCount)} پرسنل فعال از ${FaNum.ofInt(provider.totalCount)} نفر',
      icon: Icons.badge_rounded,
      actions: [
        SoftButton(label: 'ساعات کاری', icon: Icons.schedule_rounded, onTap: () => context.push('/settings/hours')),
        SolidButton(label: 'پرسنل جدید', icon: Icons.person_add_alt_1_rounded, height: 42,
            onPressed: () => context.push('/employees/new')),
      ],
      mobileActions: [
        CircleIconButton(icon: Icons.person_add_alt_1_rounded, size: 38, onTap: () => context.push('/employees/new')),
      ],
      child: provider.loading
          ? const LoadingState(kind: SkeletonKind.personnel)
          : provider.error != null
              ? ErrorStateView(
                  description: provider.error!,
                  onRetry: provider.load,
                )
              : Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GridView.count(
            crossAxisCount: isDesktop ? 4 : 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
            childAspectRatio: isDesktop ? 2.5 : 1.28,
            children: [
              _CountCard(title: 'کل پرسنل', value: provider.totalCount, icon: Icons.groups_rounded, color: pal.primaryBright),
              _CountCard(title: 'فعال', value: provider.activeCount, icon: Icons.check_circle_outline, color: pal.success),
              _CountCard(title: 'در مرخصی', value: provider.onLeaveCount, icon: Icons.event_busy_outlined, color: pal.warning),
              _CountCard(title: 'غیرفعال / تعلیق', value: provider.inactiveCount + provider.suspendedCount, icon: Icons.pause_circle_outline, color: pal.textMuted),
            ],
          ),
          const SizedBox(height: 14),
          AppCard(
            child: Column(
              children: [
                TextField(
                  controller: _search,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: 'جستجوی نام یا شماره موبایل...',
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: _search.text.isEmpty ? null : IconButton(
                      onPressed: () { _search.clear(); setState(() {}); },
                      icon: const Icon(Icons.close_rounded),
                    ),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppRadius.md)),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _FilterChip(label: 'همه وضعیت‌ها', selected: _status == null, onTap: () => setState(() => _status = null)),
                    for (final status in EmployeeStatus.values)
                      _FilterChip(label: status.label, selected: _status == status, onTap: () => setState(() => _status = status)),
                  ],
                ),
                const SizedBox(height: 10),
                LayoutBuilder(builder: (context, constraints) {
                  final fieldWidth = constraints.maxWidth < 430
                    ? constraints.maxWidth
                    : (constraints.maxWidth - 10) / 2;
                  return Wrap(spacing: 10, runSpacing: 8, children: [
                    SizedBox(width: fieldWidth, child: DropdownButtonFormField<String>(
                      value: _specialty,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'فیلتر تخصص', isDense: true),
                      items: [
                        const DropdownMenuItem(value: null, child: Text('همه تخصص‌ها')),
                        for (final item in specialties) DropdownMenuItem(value: item, child: Text(item, overflow: TextOverflow.ellipsis)),
                      ],
                      onChanged: (value) => setState(() => _specialty = value),
                    )),
                    SizedBox(width: fieldWidth, child: DropdownButtonFormField<String>(
                      value: _sort,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'مرتب‌سازی', isDense: true),
                      items: const [
                        DropdownMenuItem(value: 'name', child: Text('نام')),
                        DropdownMenuItem(value: 'start', child: Text('تاریخ همکاری')),
                      ],
                      onChanged: (value) => setState(() => _sort = value ?? 'name'),
                    )),
                  ]);
                }),
              ],
            ),
          ),
          const SizedBox(height: 14),
          if (provider.loadNotice != null)
            OfflineDataNotice(message: provider.loadNotice!),
          if (provider.items.isEmpty && provider.loadNotice != null)
            ErrorStateView(description: provider.loadNotice, onRetry: provider.load)
          else if (provider.items.isEmpty)
            const EmptyState(title: 'پرسنلی ثبت نشده', description: 'اولین عضو تیم را اضافه کنید.')
          else if (filtered.isEmpty)
            const EmptyState(title: 'نتیجه‌ای پیدا نشد', description: 'فیلترها یا عبارت جستجو را تغییر دهید.')
          else
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final employee in filtered)
                  SizedBox(
                    width: isDesktop ? 420 : double.infinity,
                    child: EmployeeCard(
                      employee: employee,
                      onTap: () => context.push('/employees/${employee.id}'),
                      onEdit: () => context.push('/employees/${employee.id}/edit'),
                      onReactivate: employee.employmentStatus == EmployeeStatus.active
                          ? null
                          : () async {
                              try {
                                await provider.reactivate(employee.id);
                                if (context.mounted) {
                                  AppToast.show(context, 'وضعیت پرسنل در Supabase فعال شد.');
                                }
                              } catch (error) {
                                if (context.mounted) {
                                  AppToast.show(context, error.toString(), success: false);
                                }
                              }
                            },
                      onDelete: () async {
                        final confirmed = await showSensitiveOperationDialog(
                          context,
                          title: 'غیرفعال‌سازی پرسنل',
                          description: 'پرسنل غیرفعال می‌شود؛ اطلاعات، عضویت مجموعه، خدمات اختصاص‌یافته و سوابق مرتبط حذف نخواهند شد.',
                          recordDetails: {
                            'نام پرسنل': employee.fullName,
                            'شماره تماس': employee.phone,
                            'خدمات': employee.serviceIds.length.toString(),
                            'وضعیت': employee.employmentStatus.label,
                          },
                          isReversible: false,
                          confirmLabel: 'ادامه عملیات',
                        );
                        if (confirmed && context.mounted) {
                          try {
                            await provider.remove(employee.id);
                            if (context.mounted) {
                              AppToast.show(
                                context,
                                'پرسنل در Supabase غیرفعال شد؛ سوابق و ارتباط‌های او حفظ شدند.',
                              );
                            }
                          } catch (error) {
                            if (context.mounted) AppToast.show(context, '$error', success: false);
                          }
                        }
                      },
                    ),
                  ),
              ],
            ),
          const SizedBox(height: 12),
          AppCard(
            color: pal.surfaceAlt.withValues(alpha: 0.4),
            child: Row(
              children: [
                Icon(Icons.security_rounded, size: 15, color: pal.primaryBright),
                const SizedBox(width: 8),
                Expanded(child: Text(
                  'اطلاعات و ارتباط‌های پرسنل در مجموعه حفظ می‌شوند؛ غیرفعال‌سازی به معنی حذف سوابق نیست.',
                  style: TextStyle(fontSize: 10.5, color: pal.textMuted, height: 1.7),
                )),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CountCard extends StatelessWidget {
  const _CountCard({required this.title, required this.value, required this.icon, required this.color});
  final String title;
  final int value;
  final IconData icon;
  final Color color;
  @override
  Widget build(BuildContext context) => AppCard(
    child: Row(children: [
      Icon(icon, color: color, size: 22),
      const SizedBox(width: 8),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
        Text(title, maxLines: 1, overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 10, color: context.pal.textMuted)),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: Text(FaNum.ofInt(value), style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: context.pal.textPrimary)),
        ),
      ])),
    ]),
  );
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => ChoiceChip(label: Text(label), selected: selected, onSelected: (_) => onTap());
}

class EmployeeCard extends StatelessWidget {
  const EmployeeCard({super.key, required this.employee, this.onTap, this.onEdit, this.onDelete, this.onReactivate});
  final Employee employee;
  final VoidCallback? onTap;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;
  final VoidCallback? onReactivate;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final color = Color(employee.colorValue);
    final workDays = [for (var i = 0; i < 7; i++) if (employee.worksOn(i)) i];
    final statusColor = switch (employee.employmentStatus) {
      EmployeeStatus.active => pal.success,
      EmployeeStatus.onLeave => pal.warning,
      EmployeeStatus.suspended => pal.danger,
      EmployeeStatus.inactive => pal.textMuted,
    };
    return AppCard(
      onTap: onTap,
      radius: AppRadius.xl,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final avatar = Container(
              width: 48,
              height: 48,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(colors: [color, color.withValues(alpha: 0.6)]),
              ),
              child: employee.avatarAsset.isEmpty
                  ? Text(employee.initials, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Colors.white))
                  : ClipOval(
                      child: Image.asset(
                        employee.avatarAsset,
                        width: 48,
                        height: 48,
                        fit: BoxFit.cover,
                        errorBuilder: (context, error, stack) => Center(
                          child: Text(employee.initials, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Colors.white)),
                        ),
                      ),
                    ),
            );
            final identity = Row(
              children: [
                avatar,
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(employee.fullName, maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: pal.textPrimary)),
                      Text('${employee.title} • ${employee.role.label}', maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 10.5, color: pal.textMuted)),
                    ],
                  ),
                ),
              ],
            );
            final status = StatusBadge(label: employee.employmentStatus.label, color: statusColor, dense: true);
            if (constraints.maxWidth < 360) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  identity,
                  const SizedBox(height: 8),
                  Align(alignment: AlignmentDirectional.centerEnd, child: status),
                ],
              );
            }
            return Row(children: [
              avatar,
              const SizedBox(width: 10),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(employee.fullName, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: pal.textPrimary)),
                Text('${employee.title} • ${employee.role.label}', maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 10.5, color: pal.textMuted)),
              ])),
              status,
            ]);
          },
        ),
        const SizedBox(height: 10),
        Wrap(spacing: 10, runSpacing: 6, children: [
          _Meta(icon: Icons.call_outlined, text: Fmt.phone(employee.phone)),
          _Meta(icon: Icons.design_services_outlined, text: '${FaNum.ofInt(employee.serviceIds.length)} خدمت اختصاص‌یافته'),
        ]),
        if (employee.specialties.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(spacing: 6, runSpacing: 4, children: [for (final skill in employee.specialties.take(3)) StatusBadge(label: skill, color: pal.primaryBright, dense: true)]),
        ],
        const SizedBox(height: 10),
        Wrap(spacing: 6, children: [for (final day in workDays) Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
          decoration: BoxDecoration(color: pal.surfaceAlt, borderRadius: BorderRadius.circular(6), border: Border.all(color: pal.border)),
          child: Text(WeekDay.shortNames[day], style: TextStyle(fontSize: 9.5, color: pal.textSecondary, fontWeight: FontWeight.w600)),
        )]),
        const SizedBox(height: 12),
        Divider(color: pal.border.withValues(alpha: 0.8), height: 1),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SoftButton(label: 'ویرایش', icon: Icons.edit_rounded, dense: true, onTap: onEdit),
            if (onReactivate != null)
              SoftButton(label: 'فعال‌سازی مجدد', icon: Icons.check_circle_outline, dense: true, onTap: onReactivate),
            SoftButton(label: 'غیرفعال‌سازی', icon: Icons.pause_circle_outline, dense: true, color: pal.danger, onTap: onDelete),
            Row(mainAxisSize: MainAxisSize.min, children: [
              Text('مشاهده پروفایل', style: TextStyle(fontSize: 10, color: pal.primaryBright, fontWeight: FontWeight.w600)),
              Icon(Icons.chevron_left_rounded, size: 14, color: pal.primaryBright),
            ]),
          ],
        ),
      ]),
    );
  }
}

class _Meta extends StatelessWidget {
  const _Meta({required this.icon, required this.text});
  final IconData icon;
  final String text;
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
    Icon(icon, size: 13, color: context.pal.textMuted),
    const SizedBox(width: 3),
    Text(text, style: TextStyle(fontSize: 10.5, color: context.pal.textMuted)),
  ]);
}
