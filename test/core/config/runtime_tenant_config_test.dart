import 'dart:convert';

import 'package:datetime/core/config/runtime_tenant_config.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('RuntimeTenantConfig', () {
    const key = 'sb_publishable_example_public_key_123456';
    const businessId = '00000000-0000-4000-8000-000000000001';

    test('accepts valid tenant config and normalizes URL origin', () {
      final config = RuntimeTenantConfig.tryParse({
        'supabaseUrl': 'https://tenant-ref.supabase.co/',
        'publishableKey': key,
        'businessId': businessId,
        'publicSlug': 'salon-a',
      });
      expect(config, isNotNull);
      expect(config!.supabaseUrl, 'https://tenant-ref.supabase.co');
      expect(config.businessId, businessId);
      expect(config.publicSlug, 'salon-a');
    });

    test('rejects secret keys', () {
      expect(RuntimeTenantConfig.tryParse({
        'supabaseUrl': 'https://tenant-ref.supabase.co',
        'publishableKey': 'sb_secret_never_expose_this',
      }), isNull);
    });

    test('accepts only legacy anon JWT role', () {
      String jwt(String role) {
        final payload = base64Url.encode(
          utf8.encode(jsonEncode({'role': role})),
        ).replaceAll('=', '');
        return 'header.$payload.signature';
      }
      expect(RuntimeTenantConfig.tryParse({
        'supabaseUrl': 'https://tenant-ref.supabase.co',
        'publishableKey': jwt('anon'),
      }), isNotNull);
      expect(RuntimeTenantConfig.tryParse({
        'supabaseUrl': 'https://tenant-ref.supabase.co',
        'publishableKey': jwt('service_role'),
      }), isNull);
    });

    test('rejects HTTP URLs and malformed tenant identifiers', () {
      expect(RuntimeTenantConfig.tryParse({
        'supabaseUrl': 'http://tenant-ref.supabase.co',
        'publishableKey': key,
      }), isNull);
      expect(RuntimeTenantConfig.tryParse({
        'supabaseUrl': 'https://tenant-ref.supabase.co',
        'publishableKey': key,
        'businessId': 'invalid',
      }), isNull);
    });

    test('rejects HTML or unrelated JSON from SPA fallback', () {
      expect(RuntimeTenantConfig.tryParse('<html>'), isNull);
      expect(RuntimeTenantConfig.tryParse({'message': 'not config'}), isNull);
    });
  });
}
