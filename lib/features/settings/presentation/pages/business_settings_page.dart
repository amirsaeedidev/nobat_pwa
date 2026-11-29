import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../app/theme/app_palette.dart';
import '../../../../core/utils/validators.dart';
import '../../../../core/widgets/app_buttons.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_inputs.dart';
import '../../../../core/widgets/app_page.dart';
import '../../../../core/widgets/feedback.dart';
import '../providers/business_settings_provider.dart';

/// اطلاعات مجموعه: نام، تماس، آدرس و شبکه‌های اجتماعی.
class BusinessSettingsPage extends StatefulWidget {
  const BusinessSettingsPage({super.key});

  @override
  State<BusinessSettingsPage> createState() => _BusinessSettingsPageState();
}

class _BusinessSettingsPageState extends State<BusinessSettingsPage> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _slogan = TextEditingController();
  final _description = TextEditingController();
  final _phone = TextEditingController();
  final _mobile = TextEditingController();
  final _email = TextEditingController();
  final _address = TextEditingController();
  final _postal = TextEditingController();
  final _instagram = TextEditingController();
  final _telegram = TextEditingController();
  final _whatsapp = TextEditingController();
  final _website = TextEditingController();
  final _slug = TextEditingController();

  String _province = 'انتخاب نشده';
  String _city = 'انتخاب نشده';
  bool _saving = false;
  Object? _lastPrefilledSettings;

  static const _provinces = ['انتخاب نشده', 'تهران', 'البرز', 'اصفهان', 'فارس', 'خراسان رضوی', 'آذربایجان شرقی', 'گیلان', 'یزد'];
  static const _cities = ['انتخاب نشده', 'تهران', 'کرج', 'اصفهان', 'شیراز', 'مشهد', 'تبریز', 'رشت', 'یزد'];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final provider = context.watch<BusinessSettingsProvider>();
    if (provider.loading || provider.settings == null ||
        identical(_lastPrefilledSettings, provider.settings)) return;
    _lastPrefilledSettings = provider.settings;
    final settings = provider.settings!;
    _name.text = settings.name;
    _slogan.text = settings.slogan;
    _description.text = settings.description;
    _phone.text = settings.phone;
    _mobile.text = settings.mobile;
    _email.text = settings.email;
    _address.text = settings.address;
    _postal.text = settings.postalCode;
    _instagram.text = settings.instagram;
    _telegram.text = settings.telegram;
    _whatsapp.text = settings.whatsapp;
    _website.text = settings.website;
    _slug.text = settings.publicSlug;
    _province = settings.province.isEmpty ? 'انتخاب نشده' : settings.province;
    _city = settings.city.isEmpty ? 'انتخاب نشده' : settings.city;
  }

  @override
  void dispose() {
    for (final controller in [
      _name, _slogan, _description, _phone, _mobile, _email,
      _address, _postal, _instagram, _telegram, _whatsapp, _website, _slug,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final provider = context.read<BusinessSettingsProvider>();
    final current = provider.settings;
    if (current == null) {
      AppToast.show(context, provider.loadError ?? 'تنظیمات واقعی مجموعه بارگذاری نشده است.');
      return;
    }
    setState(() => _saving = true);
    try {
      await provider.saveBusiness(
        current.copyWith(
          name: _name.text.trim(),
          slogan: _slogan.text.trim(),
          description: _description.text.trim(),
          phone: _phone.text.trim(),
          mobile: _mobile.text.trim(),
          email: _email.text.trim(),
          address: _address.text.trim(),
          postalCode: _postal.text.trim(),
          province: _province == 'انتخاب نشده' ? '' : _province,
          city: _city == 'انتخاب نشده' ? '' : _city,
          instagram: _instagram.text.trim(),
          telegram: _telegram.text.trim(),
          whatsapp: _whatsapp.text.trim(),
          website: _website.text.trim(),
          publicSlug: _slug.text.trim(),
          logoText: _name.text.trim().isEmpty ? '' : _name.text.trim().substring(0, 2),
        ),
      );
      if (mounted) AppToast.show(context, 'اطلاعات مجموعه در Supabase ذخیره شد');
    } catch (error) {
      if (mounted) AppToast.show(context, 'ذخیره اطلاعات مجموعه ناموفق بود: $error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final provider = context.watch<BusinessSettingsProvider>();
    return PageScaffold(
      title: 'اطلاعات مجموعه',
      subtitle: 'پروفایل عمومی و اطلاعات تماس',
      icon: Icons.storefront_rounded,
      showBackButton: true,
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (provider.loading && provider.settings == null)
              const LinearProgressIndicator(),
            if (provider.loadError != null)
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'تنظیمات واقعی مجموعه از Supabase دریافت نشد. داده آزمایشی جایگزین نمی‌شود. ${provider.loadError}',
                      style: TextStyle(color: pal.danger, height: 1.6),
                    ),
                    const SizedBox(height: 10),
                    SoftButton(
                      label: 'تلاش دوباره',
                      icon: Icons.refresh_rounded,
                      onTap: provider.load,
                    ),
                  ],
                ),
              ),
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final logo = Container(
                        width: 58,
                        height: 58,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          gradient: pal.primaryGradient,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Text(
                          _name.text.isEmpty ? 'DT' : _name.text.substring(0, _name.text.length > 1 ? 2 : 1),
                          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Colors.white),
                        ),
                      );
                      final description = Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'لوگوی مجموعه',
                            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: pal.textPrimary),
                          ),
                          Text(
                            'در این فاز حروف اول نام به‌عنوان لوگو نمایش داده می‌شود (آماده Supabase Storage).',
                            style: TextStyle(fontSize: 10, color: pal.textMuted, height: 1.6),
                          ),
                        ],
                      );
                      final changeButton = SoftButton(
                        label: 'تغییر',
                        icon: Icons.upload_rounded,
                        dense: true,
                        onTap: () => AppToast.show(context, 'بارگذاری تصویر در فاز بعدی'),
                      );
                      if (constraints.maxWidth < 420) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                logo,
                                const SizedBox(width: 12),
                                Expanded(child: description),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Align(alignment: AlignmentDirectional.centerEnd, child: changeButton),
                          ],
                        );
                      }
                      return Row(
                        children: [
                          logo,
                          const SizedBox(width: 12),
                          Expanded(child: description),
                          changeButton,
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 16),
                  AppTextField(
                    controller: _name,
                    label: 'نام مجموعه',
                    icon: Icons.storefront_outlined,
                    validator: (v) => Validators.required(v, label: 'نام مجموعه'),
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: 12),
                  AppTextField(controller: _slogan, label: 'شعار', icon: Icons.campaign_outlined),
                  const SizedBox(height: 12),
                  AppTextField(controller: _description, label: 'توضیحات', maxLines: 3),
                ],
              ),
            ),
            const SizedBox(height: 12),
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SectionHeader(title: 'اطلاعات تماس و نشانی'),
                  const SizedBox(height: 14),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final fields = [
                        AppTextField(
                          controller: _phone,
                          label: 'تلفن ثابت',
                          icon: Icons.call_outlined,
                          numericFa: true,
                          validator: (v) => Validators.required(v, label: 'تلفن'),
                        ),
                        AppTextField(
                          controller: _mobile,
                          label: 'موبایل',
                          icon: Icons.phone_iphone_rounded,
                          numericFa: true,
                          validator: Validators.mobile,
                        ),
                      ];
                      if (constraints.maxWidth < 480) {
                        return Column(
                          children: [
                            fields[0],
                            const SizedBox(height: 12),
                            fields[1],
                          ],
                        );
                      }
                      return Row(
                        children: [
                          Expanded(child: fields[0]),
                          const SizedBox(width: 10),
                          Expanded(child: fields[1]),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 12),
                  AppTextField(controller: _email, label: 'ایمیل', icon: Icons.mail_outline_rounded),
                  const SizedBox(height: 12),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final fields = [
                        AppDropdown<String>(
                          label: 'استان',
                          items: _provinces.contains(_province) ? _provinces : [..._provinces, _province],
                          value: _province,
                          onChanged: (v) => setState(() => _province = v ?? _province),
                        ),
                        AppDropdown<String>(
                          label: 'شهر',
                          items: _cities.contains(_city) ? _cities : [..._cities, _city],
                          value: _city,
                          onChanged: (v) => setState(() => _city = v ?? _city),
                        ),
                      ];
                      if (constraints.maxWidth < 480) {
                        return Column(
                          children: [
                            fields[0],
                            const SizedBox(height: 12),
                            fields[1],
                          ],
                        );
                      }
                      return Row(
                        children: [
                          Expanded(child: fields[0]),
                          const SizedBox(width: 10),
                          Expanded(child: fields[1]),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 12),
                  AppTextField(controller: _address, label: 'نشانی', icon: Icons.location_on_outlined, maxLines: 2),
                  const SizedBox(height: 12),
                  AppTextField(
                    controller: _postal,
                    label: 'کد پستی',
                    icon: Icons.markunread_mailbox_outlined,
                    numericFa: true,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SectionHeader(title: 'شبکه‌های اجتماعی و لینک عمومی'),
                  const SizedBox(height: 14),
                  AppTextField(controller: _instagram, label: 'اینستاگرام', icon: Icons.camera_alt_outlined),
                  const SizedBox(height: 12),
                  AppTextField(controller: _telegram, label: 'تلگرام', icon: Icons.send_outlined),
                  const SizedBox(height: 12),
                  AppTextField(controller: _whatsapp, label: 'واتس‌اپ', icon: Icons.chat_outlined),
                  const SizedBox(height: 12),
                  AppTextField(controller: _website, label: 'وب‌سایت', icon: Icons.language_rounded),
                  const SizedBox(height: 12),
                  AppTextField(
                    controller: _slug,
                    label: 'شناسه صفحه رزرو (slug)',
                    icon: Icons.link_rounded,
                    helper: 'مثال: datetime.app/book/datetime-salon',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            SolidButton(label: 'ذخیره تغییرات', icon: Icons.save_rounded, loading: _saving, onPressed: _saving || provider.settings == null ? null : _save),
          ],
        ),
      ),
    );
  }
}
