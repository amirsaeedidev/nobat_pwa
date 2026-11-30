import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';

import 'package:flutter/foundation.dart';
import 'package:web/web.dart' as web;

import 'runtime_tenant_config.dart';

/// Cloudflare Worker first, static-host JSON fallback second.
Future<RuntimeTenantConfig?> loadRuntimeTenantConfig() async {
  final candidates = <Uri>[
    Uri.base.resolve('/__datetime/config'),
    Uri.base.resolve('/datetime-config.json'),
  ];

  for (final candidate in candidates) {
    try {
      final requestUri = candidate.replace(queryParameters: {
        ...candidate.queryParameters,
        '_dt': DateTime.now().microsecondsSinceEpoch.toString(),
      });
      final response = await web.window
          .fetch(requestUri.toString().toJS)
          .toDart
          .timeout(const Duration(seconds: 4));
      if (!response.ok) continue;
      final body = await response.text().toDart.timeout(
        const Duration(seconds: 4),
      );
      final config = RuntimeTenantConfig.tryParse(jsonDecode(body.toDart));
      if (config != null) return config;
    } on TimeoutException {
      debugPrint('[DateTime] Runtime tenant config request timed out.');
    } catch (error) {
      debugPrint('[DateTime] Runtime tenant config candidate unavailable: $error');
    }
  }
  debugPrint('[DateTime] No valid runtime tenant config; web stays offline.');
  return null;
}
