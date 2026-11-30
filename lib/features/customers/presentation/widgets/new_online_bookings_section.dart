import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../../app/theme/app_palette.dart';
import '../../../../core/utils/fa_num.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/feedback.dart';
import '../../../../data/models/appointment.dart';
import '../../../../data/models/enums.dart';
import '../../../appointments/presentation/providers/appointments_provider.dart';

/// درخواست‌های رزرو عمومی که هنوز توسط مدیر بررسی نشده‌اند.
class NewOnlineBookingsSection extends StatefulWidget {
  const NewOnlineBookingsSection({super.key});

  @override
  State<NewOnlineBookingsSection> createState() => _NewOnlineBookingsSectionState();
}

class _NewOnlineBookingsSectionState extends State<NewOnlineBookingsSection> {
  Future<List<Appointment>>? _requests;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _requests ??= context.read<AppointmentsProvider>().fetchNewOnlineRequests();
  }

  void _reload() {
    setState(() {
      _requests = context.read<AppointmentsProvider>().fetchNewOnlineRequests();
    });
  }

  Future<void> _changeStatus(
    Appointment appointment,
    AppointmentStatus status, {
    String? reason,
  }) async {
    try {
      await context.read<AppointmentsProvider>().changeStatus(
            appointment,
            status,
            reason: reason,
          );
      if (!mounted) return;
      _reload();
      AppToast.show(
        context,
        status == AppointmentStatus.confirmed
            ? 'درخواست نوبت تأیید شد.'
            : 'درخواست نوبت لغو شد.',
      );
    } catch (error) {
      if (mounted) AppToast.show(context, 'تغییر وضعیت نوبت انجام نشد: $error');
    }
  }

  Future<void> _cancel(Appointment appointment) async {
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('لغو درخواست نوبت'),
        content: Text(
          'درخواست \${appointment.customerName} با کد \${appointment.reference} لغو شود؟',
          textAlign: TextAlign.right,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('بازگشت'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: context.pal.danger),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('لغو نوبت'),
          ),
        ],
      ),
    );
    if (accepted == true) {
      await _changeStatus(
        appointment,
        AppointmentStatus.cancelled,
        reason: 'لغو درخواست رزرو آنلاین توسط مدیر',
      );
    }
  }

  Future<void> _showReceipt(Appointment appointment) async {
    try {
      final receipt = await context
          .read<AppointmentsProvider>()
          .fetchReceiptForAppointment(appointment.id);
      if (!mounted) return;
      if (receipt == null) {
        AppToast.show(context, 'برای این نوبت رسیدی ثبت نشده است.');
        return;
      }
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('رسید پرداخت', textAlign: TextAlign.right),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520, maxHeight: 560),
            child: receipt.mimeType.startsWith('image/')
                ? InteractiveViewer(
                    child: Image.network(
                      receipt.signedUrl,
                      fit: BoxFit.contain,
                      errorBuilder: (_, __, ___) => const Text('نمایش تصویر رسید ممکن نشد.'),
                    ),
                  )
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('نام فایل: \${receipt.fileName}'),
                      const SizedBox(height: 8),
                      const Text('لینک خصوصی و موقت رسید:'),
                      const SizedBox(height: 8),
                      SelectableText(receipt.signedUrl),
                      TextButton.icon(
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: receipt.signedUrl));
                          Navigator.pop(dialogContext);
                        },
                        icon: const Icon(Icons.copy_rounded),
                        label: const Text('کپی لینک رسید'),
                      ),
                    ],
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('بستن'),
            ),
          ],
        ),
      );
    } catch (error) {
      if (mounted) AppToast.show(context, 'دریافت رسید ناموفق بود: $error');
    }
  }

  Widget _requestCard(Appointment appointment) {
    final pal = context.pal;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: pal.surfaceAlt.withValues(alpha: 0.52),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: pal.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  appointment.customerName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: pal.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Text(
                'در انتظار تأیید',
                style: TextStyle(
                  color: AppointmentStatus.pending.color,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 7),
          Text(
            '\${appointment.customerPhone}  •  \${appointment.serviceName}',
            style: TextStyle(color: pal.textSecondary, fontSize: 11),
          ),
          const SizedBox(height: 4),
          Text(
            'پرسنل: \${appointment.employeeName}  •  \${Fmt.jalaliDate(appointment.startAt)}، \${Fmt.time(appointment.startAt.hour, appointment.startAt.minute)}',
            style: TextStyle(color: pal.textSecondary, fontSize: 10.5),
          ),
          const SizedBox(height: 4),
          Text(
            'مبلغ: \${Fmt.money(appointment.price)}  •  کد پیگیری: \${FaNum.convert(appointment.reference)}',
            style: TextStyle(color: pal.textSecondary, fontSize: 10.5),
          ),
          if (appointment.note.trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(appointment.note, style: TextStyle(color: pal.textMuted, fontSize: 10.5)),
          ],
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: () => _showReceipt(appointment),
                icon: const Icon(Icons.receipt_long_rounded, size: 17),
                label: const Text('مشاهده رسید'),
              ),
              FilledButton.icon(
                onPressed: () => _changeStatus(appointment, AppointmentStatus.confirmed),
                icon: const Icon(Icons.check_circle_outline_rounded, size: 17),
                label: const Text('تأیید نوبت'),
              ),
              TextButton.icon(
                onPressed: () => _cancel(appointment),
                icon: const Icon(Icons.cancel_outlined, size: 17),
                label: const Text('لغو'),
                style: TextButton.styleFrom(foregroundColor: pal.danger),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'مشتریان و رزروهای جدید آنلاین',
                  style: TextStyle(
                    color: pal.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'بازآوری درخواست‌ها',
                onPressed: _reload,
                icon: Icon(Icons.refresh_rounded, color: pal.primaryBright),
              ),
            ],
          ),
          Text(
            'درخواست‌های ثبت‌شده از فرم عمومی تا زمان تأیید یا لغو در این بخش می‌مانند.',
            style: TextStyle(color: pal.textMuted, fontSize: 10.5, height: 1.6),
          ),
          const SizedBox(height: 10),
          FutureBuilder<List<Appointment>>(
            future: _requests,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Padding(
                  padding: EdgeInsets.symmetric(vertical: 14),
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              if (snapshot.hasError) {
                return Text(
                  'دریافت درخواست‌های آنلاین ممکن نشد: \${snapshot.error}',
                  style: TextStyle(color: pal.danger, fontSize: 11, height: 1.6),
                );
              }
              final items = snapshot.data ?? const <Appointment>[];
              if (items.isEmpty) {
                return Text(
                  'درخواست رزرو آنلاینِ در انتظار بررسی وجود ندارد.',
                  style: TextStyle(color: pal.textMuted, fontSize: 11),
                );
              }
              return Column(
                children: [
                  for (var index = 0; index < items.length; index++) ...[
                    if (index > 0) const SizedBox(height: 9),
                    _requestCard(items[index]),
                  ],
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}
