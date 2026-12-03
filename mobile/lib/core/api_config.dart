
import 'dart:async';

import 'package:bonsoir/bonsoir.dart';
import 'package:flutter/foundation.dart';

class ApiConfig {
  ApiConfig._();

  static const String _override = String.fromEnvironment('API_BASE_URL');
  static const int port = 8000;
  static const String _serviceType = '_freshgrade._tcp';

  static String? _discoveredBaseUrl;
  static bool _discoveryAttempted = false;

  /// Base URL used by the API service.
  static String get baseUrl {
    if (_override.isNotEmpty) {
      return _normalize(_override);
    }

    if (_discoveredBaseUrl != null) {
      return _discoveredBaseUrl!;
    }

    if (kIsWeb) {
      return 'http://127.0.0.1:$port';
    }

    if (defaultTargetPlatform == TargetPlatform.android) {
      // Fallback for Android emulator.
      // A physical phone needs a discovered laptop IP.
      return 'http://192.168.1.50:$port';
    }

    return 'http://127.0.0.1:$port';
  }

  /// Discovers the Fresh Grade AI backend using mDNS.
  static Future<bool> discoverBackend({
    Duration timeout = const Duration(seconds: 10),
  }) async {
    if (_override.isNotEmpty || kIsWeb) {
      return true;
    }

    if (defaultTargetPlatform != TargetPlatform.android) {
      return true;
    }

    BonsoirDiscovery? discovery;
    StreamSubscription<BonsoirDiscoveryEvent>? subscription;
    final completer = Completer<String>();

    try {
      discovery = BonsoirDiscovery(type: _serviceType);
      await discovery.initialize();

      final activeDiscovery = discovery;

      subscription = activeDiscovery.eventStream!.listen(
        (event) {
          if (event is BonsoirDiscoveryServiceFoundEvent) {
            event.service.resolve(activeDiscovery.serviceResolver);
          } else if (event is BonsoirDiscoveryServiceResolvedEvent) {
            final addresses = event.service.hostAddresses;

            for (final address in addresses) {
              // Accept IPv4 addresses only.
              if (RegExp(r'^\d{1,3}(\.\d{1,3}){3}$')
                  .hasMatch(address)) {
                if (!completer.isCompleted) {
                  completer.complete(address);
                }
                break;
              }
            }
          }
        },
        onError: (Object error) {
          debugPrint('mDNS discovery stream error: $error');
        },
      );

      await activeDiscovery.start();

      final address = await completer.future.timeout(timeout);

      _discoveredBaseUrl = Uri(
        scheme: 'http',
        host: address,
        port: port,
      ).toString();

      _discoveryAttempted = true;

      debugPrint('Fresh Grade AI backend found: $_discoveredBaseUrl');

      return true;
    } catch (error) {
      _discoveryAttempted = true;
      debugPrint('Backend discovery failed: $error');
      return false;
    } finally {
      await subscription?.cancel();

      if (discovery != null) {
        try {
          await discovery.stop();
        } catch (error) {
          debugPrint('Discovery cleanup warning: $error');
        }
      }
    }
  }

  /// Whether discovery has been attempted.
  static bool get discoveryAttempted => _discoveryAttempted;

  /// Whether a backend address is configured or discovered.
  static bool get hasDiscoveredBackend =>
      _discoveredBaseUrl != null || _override.isNotEmpty;

  /// Removes trailing slashes from a configured URL.
  static String _normalize(String url) {
    var value = url.trim();

    while (value.endsWith('/')) {
      value = value.substring(0, value.length - 1);
    }

    return value;
  }
}
