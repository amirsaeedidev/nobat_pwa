import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/runtime_tenant_config.dart';
import '../config/supabase_config.dart';

/// Optional Supabase lifecycle. Web resolves tenant config at runtime;
/// native builds may continue using local compile-time configuration.
class SupabaseService {
  SupabaseService._();

  static bool _initialized = false;
  static RuntimeTenantConfig? _runtimeTenantConfig;

  static bool get isInitialized => _initialized;
  static RuntimeTenantConfig? get runtimeTenantConfig => _runtimeTenantConfig;
  static SupabaseClient? get client =>
      _initialized ? Supabase.instance.client : null;

  static Future<bool> initialize({
    RuntimeTenantConfig? runtimeConfig,
    bool allowCompileTime = true,
  }) async {
    final url = runtimeConfig?.supabaseUrl ??
        (allowCompileTime ? SupabaseConfig.url : '');
    final key = runtimeConfig?.publishableKey ??
        (allowCompileTime ? SupabaseConfig.publishableKey : '');

    if (url.isEmpty ||
        key.isEmpty ||
        (runtimeConfig == null && !allowCompileTime) ||
        (runtimeConfig == null && !SupabaseConfig.isConfigured)) {
      _runtimeTenantConfig = null;
      debugPrint('[DateTime] No tenant Supabase config; using local Datamonck data.');
      return false;
    }

    try {
      await Supabase.initialize(url: url, publishableKey: key);
      _initialized = true;
      _runtimeTenantConfig = runtimeConfig;
      debugPrint('[DateTime] Supabase initialized for configured tenant (network is lazy).');
      return true;
    } catch (error, stackTrace) {
      _initialized = false;
      _runtimeTenantConfig = null;
      debugPrint('[DateTime] Supabase initialization failed; offline mode stays active: $error');
      debugPrintStack(stackTrace: stackTrace);
      return false;
    }
  }
}
