import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

/// Finds the COGNITRIX backend on the local network.
///
/// The phone only has to be on the SAME WiFi (or hotspot) as the laptop -
/// the app probes every host on its own subnet and keeps the first one that
/// answers `/health`. That way the IP never has to be hard-coded again.
///
/// TWO ports are probed for every host, because the backend can be started
/// two different ways:
/// - 80   - `start-backend.bat` runs uvicorn here, so the address is just
///           "http://192.168.1.25" with nothing extra to type.
/// - 8000 - a plain `uvicorn app.main:app --reload` (the FastAPI default)
///           listens on 8000, so the app still connects without the bat.
class ServerLocator {
  ServerLocator._();

  /// Every port the backend is allowed to live on, tried in this order.
  static const List<int> ports = [80, 8000];

  /// How long each individual probe may take.
  ///
  /// 1.2s instead of the old 700ms: Windows laptops sometimes answer slowly
  /// (firewall prompt, Wi-Fi power save) and the tighter timeout made a
  /// perfectly running server look dead.
  static const Duration probeTimeout = Duration(milliseconds: 1200);

  /// How many probes run at the same time.
  static const int concurrency = 64;

  /// ":80" is legal but noisy - leave it off for the default port.
  static String _suffix(int port) => port == 80 ? '' : ':$port';

  /// `true` when `baseUrl/health` answers with our success payload.
  static Future<bool> isReachable(String baseUrl) async {
    final url = normalise(baseUrl);
    if (url.isEmpty) return false;

    try {
      final response = await http
          .get(
            Uri.parse('$url/health'),
            headers: const {'Accept': 'application/json'},
          )
          .timeout(probeTimeout);

      if (response.statusCode != 200) return false;

      final decoded = jsonDecode(response.body);
      return decoded is Map && decoded['status'] == 'success';
    } catch (_) {
      return false;
    }
  }

  /// Adds `http://` and strips a trailing `/`.
  static String normalise(String raw) {
    var url = raw.trim();
    if (url.isEmpty) return '';

    while (url.endsWith('/')) {
      url = url.substring(0, url.length - 1);
    }

    if (!url.startsWith('http://') && !url.startsWith('https://')) {
      url = 'http://$url';
    }

    return url;
  }

  /// `true` when the address already carries an explicit port,
  /// e.g. "http://192.168.1.25:8000" or "http://localhost:9000".
  static bool _hasExplicitPort(String url) {
    final withoutScheme = url.replaceFirst(RegExp(r'^https?://'), '');
    return withoutScheme.contains(':');
  }

  /// Every URL worth trying for an address the user typed (or a default).
  ///
  /// - "192.168.1.25"      -> http://192.168.1.25, http://192.168.1.25:8000
  /// - "192.168.1.25:8000" -> http://192.168.1.25:8000 (as typed, only)
  static List<String> candidates(String raw) {
    final base = normalise(raw);
    if (base.isEmpty) return const [];

    if (_hasExplicitPort(base)) return [base];

    return [for (final port in ports) '$base${_suffix(port)}'];
  }

  /// First reachable URL among [candidates] of [raw], or null.
  ///
  /// Use this for saved or typed addresses so "192.168.1.25" also finds a
  /// backend running on "192.168.1.25:8000".
  static Future<String?> resolve(String raw) async {
    for (final url in candidates(raw)) {
      if (await isReachable(url)) return url;
    }
    return null;
  }

  /// Every host on the same subnet(s) as this device, on every port.
  static Future<List<String>> _subnetHosts() async {
    final hosts = <String>{};

    try {
      final interfaces = await NetworkInterface.list(
        includeLoopback: false,
        type: InternetAddressType.IPv4,
      );

      for (final interface in interfaces) {
        for (final address in interface.addresses) {
          final parts = address.address.split('.');
          if (parts.length != 4) continue;

          // Skip loopback and link-local (169.254.x.x) - nothing lives there.
          if (parts[0] == '127' || parts[0] == '169') continue;

          final prefix = '${parts[0]}.${parts[1]}.${parts[2]}';
          for (var host = 1; host <= 254; host++) {
            for (final port in ports) {
              hosts.add('http://$prefix.$host${_suffix(port)}');
            }
          }
        }
      }
    } catch (_) {
      // NetworkInterface.list can throw where listing is not permitted.
    }

    return hosts.toList();
  }

  /// Probes every candidate and returns the first reachable base URL.
  ///
  /// [priority] addresses are expanded (both ports) and tried first so a
  /// known-good address answers fast.
  static Future<String?> discover({
    List<String> priority = const [],
    void Function(int checked, int total)? onProgress,
  }) async {
    final seen = <String>{};
    final queue = <String>[];

    void enqueue(String url) {
      final clean = normalise(url);
      if (clean.isNotEmpty && seen.add(clean)) queue.add(clean);
    }

    for (final url in priority) {
      for (final urlWithPort in candidates(url)) {
        enqueue(urlWithPort);
      }
    }
    for (final url in await _subnetHosts()) {
      enqueue(url);
    }

    if (queue.isEmpty) return null;

    final total = queue.length;
    var checked = 0;

    for (var start = 0; start < queue.length; start += concurrency) {
      final end = start + concurrency < queue.length
          ? start + concurrency
          : queue.length;

      final hits = await Future.wait(
        queue.sublist(start, end).map((url) async {
          return await isReachable(url) ? url : null;
        }),
      );

      checked += end - start;
      onProgress?.call(checked, total);

      for (final hit in hits) {
        if (hit != null) return hit;
      }
    }

    return null;
  }
}
