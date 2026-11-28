import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../app/theme/app_palette.dart';
import '../../../../core/utils/fa_num.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/badges.dart';
import '../../../../core/widgets/feedback.dart';
import '../../../../data/models/employee.dart';
import '../../../../data/models/employee_service_config.dart';
import '../../../../data/models/service.dart';
import '../providers/employees_provider.dart';

class EmployeeServicesPanel extends StatefulWidget {
  const EmployeeServicesPanel({super.key, required this.employee});

  final Employee employee;

  @override
  State<EmployeeServicesPanel> createState() => _EmployeeServicesPanelState();
}

class _EmployeeServicesPanelState extends State<EmployeeServicesPanel> {
  late Future<List<EmployeeServiceConfig>> _configsFuture;
  late Future<List<Service>> _servicesFuture;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    final provider = context.read<EmployeesProvider>();
    _configsFuture = provider.fetchServiceConfigs(widget.employee.id);
    _servicesFuture = provider.fetchAvailableServices();
  }

  Future<void> _refresh() async {
    setState(_reload);
    await Future.wait([_configsFuture, _servicesFuture]);
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return FutureBuilder<List<EmployeeServiceConfig>>(
      future: _configsFuture,
      builder: (context, configSnapshot) {
        if (configSnapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (configSnapshot.hasError) {
          return ErrorStateView(
            description: configSnapshot.error.toString(),
            onRetry: _refresh,
          );
        }
        final configs = configSnapshot.data ?? const <EmployeeServiceConfig>[];
        return FutureBuilder<List<Service>>(
          future: _servicesFuture,
          builder: (context, serviceSnapshot) {
            if (serviceSnapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            if (serviceSnapshot.hasError) {
              return ErrorStateView(
                description: serviceSnapshot.error.toString(),
                onRetry: _refresh,
              );
            }
            final services = serviceSnapshot.data ?? const <Service>[];
            final byId = {for (final service in services) service.id: service};
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Expanded(
                            child: Text(
                              'خدمات قابل ارائه',
                              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
                            ),
                          ),
                          TextButton.icon(
                            onPressed: () => _editService(
                              context,
                              services,
                              configs,
                              null,
                            ),
                            icon: const Icon(Icons.add, size: 17),
                            label: const Text('افزودن خدمت'),
                          ),
                        ],
                      ),
                      Text(
                        '${FaNum.ofInt(configs.where((item) => item.active).length)} خدمت فعال از ${FaNum.ofInt(configs.length)} خدمت اختصاص‌یافته',
                        style: TextStyle(fontSize: 10.5, color: pal.textMuted),
                      ),
                      const SizedBox(height: 10),
                      if (configs.isEmpty)
                        Text(
                          'هنوز خدمتی به این پرسنل اختصاص داده نشده است.',
                          style: TextStyle(fontSize: 11, color: pal.textMuted),
                        )
                      else
                        for (final config in configs) ...[
                          _ServiceConfigTile(
                            service: byId[config.serviceId],
                            config: config,
                            onEdit: () => _editService(
                              context,
                              services,
                              configs,
                              config,
                            ),
                          ),
                          const Divider(height: 14),
                        ],
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'تخصص‌ها و مهارت‌ها',
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 10),
                      if (widget.employee.specialties.isEmpty)
                        Text(
                          'تخصصی ثبت نشده است.',
                          style: TextStyle(fontSize: 11, color: pal.textMuted),
                        )
                      else
                        Wrap(
                          spacing: 7,
                          runSpacing: 7,
                          children: [
                            for (final skill in widget.employee.specialties)
                              StatusBadge(label: skill, color: pal.primaryBright),
                          ],
                        ),
                    ],
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _editService(
    BuildContext context,
    List<Service> services,
    List<EmployeeServiceConfig> configs,
    EmployeeServiceConfig? current,
  ) async {
    final assignedIds = configs.map((item) => item.serviceId).toSet();
    final available = services.where((service) {
      return service.isActive &&
          (current != null
              ? service.id == current.serviceId
              : !assignedIds.contains(service.id));
    }).toList();
    Service? selected;
    if (current == null) {
      selected = available.isEmpty ? null : available.first;
    } else {
      for (final service in available) {
        if (service.id == current.serviceId) selected = service;
      }
    }

    if (selected == null) {
      AppToast.show(
        context,
        'خدمت فعالی برای اختصاص از پایگاه داده مجموعه پیدا نشد.',
        success: false,
      );
      return;
    }

    final price = TextEditingController(
      text: current?.customPrice?.toString() ?? '',
    );
    final duration = TextEditingController(
      text: current?.customDurationMinutes?.toString() ?? '',
    );
    final rate = TextEditingController(
      text: current?.commissionRateBps == null
          ? ''
          : (current!.commissionRateBps! / 100).toStringAsFixed(2),
    );
    final fixed = TextEditingController(
      text: current?.fixedCommissionAmount?.toString() ?? '',
    );
    final note = TextEditingController(text: current?.specialtyNote ?? '');
    var active = current?.active ?? true;
    final formKey = GlobalKey<FormState>();

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text(current == null ? 'اختصاص خدمت' : 'تنظیم خدمت اختصاصی'),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (current == null)
                      DropdownButtonFormField<Service>(
                        value: selected,
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'انتخاب خدمت'),
                        items: [
                          for (final service in available)
                            DropdownMenuItem(
                              value: service,
                              child: Text(service.title),
                            ),
                        ],
                        onChanged: (value) =>
                            setDialogState(() => selected = value),
                      )
                    else
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(selected!.title),
                        subtitle: Text(selected!.category),
                      ),
                    TextFormField(
                      controller: price,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'قیمت اختصاصی (تومان)',
                        hintText: 'خالی = قیمت عمومی',
                      ),
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) return null;
                        final parsed = int.tryParse(FaNum.toLatin(value));
                        return parsed == null || parsed < 0
                            ? 'قیمت معتبر وارد کنید'
                            : null;
                      },
                    ),
                    TextFormField(
                      controller: duration,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'مدت اختصاصی (دقیقه)',
                        hintText: 'خالی = مدت عمومی',
                      ),
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) return null;
                        final parsed = int.tryParse(FaNum.toLatin(value));
                        return parsed == null || parsed <= 0
                            ? 'مدت معتبر وارد کنید'
                            : null;
                      },
                    ),
                    TextFormField(
                      controller: rate,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: 'پورسانت اختصاصی (%)',
                        hintText: 'خالی = قانون عمومی پرسنل',
                      ),
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) return null;
                        final parsed = double.tryParse(
                          FaNum.toLatin(value).replaceAll(',', '.'),
                        );
                        return parsed == null || parsed < 0 || parsed > 100
                            ? 'درصد باید بین صفر تا صد باشد'
                            : null;
                      },
                    ),
                    TextFormField(
                      controller: fixed,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'مبلغ ثابت پورسانت (تومان)',
                      ),
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) return null;
                        final parsed = int.tryParse(FaNum.toLatin(value));
                        return parsed == null || parsed < 0
                            ? 'مبلغ معتبر وارد کنید'
                            : null;
                      },
                    ),
                    TextFormField(
                      controller: note,
                      maxLines: 2,
                      decoration: const InputDecoration(labelText: 'توضیحات تخصصی'),
                    ),
                    SwitchListTile(
                      value: active,
                      contentPadding: EdgeInsets.zero,
                      title: const Text('ارائه این خدمت فعال باشد'),
                      onChanged: (value) =>
                          setDialogState(() => active = value),
                    ),
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('انصراف'),
            ),
            FilledButton(
              onPressed: () async {
                if (!formKey.currentState!.validate() || selected == null) {
                  return;
                }
                final rateValue = rate.text.trim().isEmpty
                    ? null
                    : (double.parse(
                          FaNum.toLatin(rate.text).replaceAll(',', '.'),
                        ) *
                        100).round();
                try {
                  await dialogContext.read<EmployeesProvider>().saveServiceConfig(
                        EmployeeServiceConfig(
                          employeeId: widget.employee.id,
                          serviceId: selected!.id,
                          active: active,
                          customPrice: price.text.trim().isEmpty
                              ? null
                              : int.parse(FaNum.toLatin(price.text)),
                          customDurationMinutes: duration.text.trim().isEmpty
                              ? null
                              : int.parse(FaNum.toLatin(duration.text)),
                          commissionRateBps: rateValue,
                          fixedCommissionAmount: fixed.text.trim().isEmpty
                              ? null
                              : int.parse(FaNum.toLatin(fixed.text)),
                          specialtyNote: note.text.trim(),
                        ),
                      );
                  if (dialogContext.mounted) Navigator.pop(dialogContext);
                  if (mounted) await _refresh();
                } catch (error) {
                  if (dialogContext.mounted) {
                    AppToast.show(dialogContext, error.toString(), success: false);
                  }
                }
              },
              child: const Text('ذخیره'),
            ),
          ],
        ),
      ),
    );

    price.dispose();
    duration.dispose();
    rate.dispose();
    fixed.dispose();
    note.dispose();
  }
}

class _ServiceConfigTile extends StatelessWidget {
  const _ServiceConfigTile({
    required this.service,
    required this.config,
    required this.onEdit,
  });

  final Service? service;
  final EmployeeServiceConfig config;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final details = [
      config.active ? 'فعال' : 'غیرفعال',
      config.customPrice == null
          ? 'قیمت عمومی'
          : Fmt.money(config.customPrice!),
      config.customDurationMinutes == null
          ? 'مدت عمومی'
          : '${FaNum.ofInt(config.customDurationMinutes!)} دقیقه',
      config.commissionRateBps == null
          ? 'پورسانت عمومی'
          : '${(config.commissionRateBps! / 100).toStringAsFixed(2)}٪',
    ].join(' • ');
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: CircleAvatar(
        backgroundColor: pal.surfaceAlt,
        child: Icon(Icons.design_services_outlined, color: pal.primary),
      ),
      title: Text(
        service?.title ?? 'خدمت غیرفعال یا حذف‌شده',
        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
      ),
      subtitle: Text(
        details,
        style: TextStyle(fontSize: 10, color: pal.textMuted),
      ),
      trailing: IconButton(
        onPressed: onEdit,
        icon: const Icon(Icons.tune_rounded),
      ),
    );
  }
}
