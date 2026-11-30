import 'dart:convert';

/// Public tenant-specific Supabase settings. Never store privileged credentials here.
class RuntimeTenantConfig {
  const RuntimeTenantConfig({
    required this.supabaseUrl,
    required this.publishableKey,
    this.businessId,
    this.publicSlug,
  });

  final String supabaseUrl;
  final String publishableKey;
  final String? businessId;
  final String? publicSlug;

  static final RegExp _uuid = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[1-8][0-9a-fA-F]{3}-[89abAB][0-9a-fA-F]{3}-[0-9a-fA-F]{12}$',
  );
  static final RegExp _slug = RegExp(r'^[a-z0-9-]{1,80}$');

  static RuntimeTenantConfig? tryParse(Object? value) {
    if (value is! Map) return null;
    final data = Map<String, dynamic>.from(value);
    final rawUrl = data['supabaseUrl'];
    final rawKey = data['publishableKey'];
    if (rawUrl is! String || rawKey is! String) return null;

    final uri = Uri.tryParse(rawUrl);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        !_isPublicKey(rawKey)) return null;

    final rawBusinessId = data['businessId'];
    if (rawBusinessId != null &&
        (rawBusinessId is! String || !_uuid.hasMatch(rawBusinessId))) return null;
    final rawSlug = data['publicSlug'];
    if (rawSlug != null &&
        (rawSlug is! String || !_slug.hasMatch(rawSlug))) return null;

    return RuntimeTenantConfig(
      supabaseUrl: uri.origin,
      publishableKey: rawKey,
      businessId: rawBusinessId as String?,
      publicSlug: rawSlug as String?,
    );
  }

  static bool _isPublicKey(String value) {
    if (value.startsWith('sb_publishable_')) return true;
    if (value.startsWith('sb_secret_') || value.contains('service_role')) return false;
    final parts = value.split('.');
    if (parts.length != 3) return false;
    try {
      final payload = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
      );
      return payload is Map && payload['role'] == 'anon';
    } catch (_) {
      return false;
    }
  }
}
