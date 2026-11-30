import 'runtime_tenant_config.dart';
import 'runtime_tenant_config_loader_stub.dart'
    if (dart.library.js_interop) 'runtime_tenant_config_loader_web.dart'
    as platform;

/// Loads per-host config on web; native platforms return null.
Future<RuntimeTenantConfig?> loadRuntimeTenantConfig() =>
    platform.loadRuntimeTenantConfig();
