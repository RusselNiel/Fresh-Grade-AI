import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'server_locator.dart';

/// Default server address, used only when nothing has been detected or saved
/// yet. kung mag-change ang imong IP, DILI na nimo kini i-edit - i-auto-detect
/// na sa app, o i-type ang IP lang sa Settings.
///
/// Ang app ra mismo mag-probe og DUHA ka port para nimo:
/// - 80   - kung `start-backend.bat` ang gigamit (IP ra ang ig-on)
/// - 8000 - kung plain `uvicorn app.main:app --reload` (FastAPI default)
///
/// - This PC (Wi-Fi/Ethernet) -> auto-detected sa scan
/// - Android emulator         -> http://10.0.2.2 (naa sa fallback list)
/// - Windows/Web on PC        -> http://127.0.0.1 (naa sa fallback list)
const String kApiBaseUrl = 'http://192.168.1.25';

/// Addresses probed BEFORE the full network scan. They cover the usual ways
/// of running the backend on the same machine (Android emulator loopback,
/// desktop/web builds). Sa real phone dili sila mu-error - failed probe ra
/// na, mu-padayon ang app sa uban nga paagi.
const List<String> kFallbackServerCandidates = [
  'http://10.0.2.2', // Android emulator -> host PC
  'http://127.0.0.1', // the machine itself (desktop/web builds)
];

/// Where the address the user picked is remembered.
const String _kServerPrefsKey = 'server_base_url';

class ApiService {
  ApiService._();

  static const Duration _timeout = Duration(seconds: 15);

  static String _baseUrl = kApiBaseUrl;
  static Future<void>? _init;

  /// The address every request currently goes to.
  static String get baseUrl => _baseUrl;

  static Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      };

  /// Runs once at startup: saved address -> default -> scan the network.
  static Future<void> init() {
    return _init ??= _resolve();
  }

  /// Every default address, in probe order.
  static List<String> get _defaults => [kApiBaseUrl, ...kFallbackServerCandidates];

  static Future<void> _resolve() async {
    // 1. An address that was detected or typed before. [resolve] also tries
    //    port 8000 when the saved address has no port typed, so a backend
    //    started with plain `uvicorn --reload` is still found.
    final saved = await _load();
    if (saved != null) {
      _baseUrl = saved;
      final hit = await ServerLocator.resolve(saved);
      if (hit != null) {
        _baseUrl = hit;
        return;
      }
    }

    // 2. The compile-time default plus the emulator/loopback shortcuts.
    for (final candidate in _defaults) {
      final hit = await ServerLocator.resolve(candidate);
      if (hit != null) {
        await setBaseUrl(hit);
        return;
      }
    }

    // 3. Scan this phone's subnet for the backend (ports 80 and 8000).
    final found = await ServerLocator.discover(priority: _defaults);
    if (found != null) {
      await setBaseUrl(found);
    }
  }

  /// Points the app at another server and remembers the choice.
  static Future<void> setBaseUrl(String url) async {
    final clean = ServerLocator.normalise(url);
    if (clean.isEmpty) return;

    _baseUrl = clean;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kServerPrefsKey, clean);
    } catch (_) {
      // Persisting is best-effort; the in-memory value still works.
    }
  }

  static Future<String?> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_kServerPrefsKey);
      return saved == null || saved.isEmpty
          ? null
          : ServerLocator.normalise(saved);
    } catch (_) {
      return null;
    }
  }

  /// POST /register
  static Future<Map<String, dynamic>> register({
    required String username,
    required String email,
    required String password,
  }) {
    return _post('/register', {
      'username': username,
      'email': email,
      'password': password,
    });
  }

  /// POST /login
  static Future<Map<String, dynamic>> login({
    required String username,
    required String password,
  }) {
    return _post('/login', {
      'username': username,
      'password': password,
    });
  }

  /// POST /profile - create or update the signed-in user's profile.
  static Future<Map<String, dynamic>> saveProfile({
    required int userId,
    required String fullName,
    required String purok,
    required String barangay,
    required String city,
    required String province,
    required String organization,
  }) {
    return _post('/profile', {
      'user_id': userId,
      'full_name': fullName,
      'purok': purok,
      'barangay': barangay,
      'city': city,
      'province': province,
      'organization': organization,
    });
  }

  /// GET /profile/{userId}
  static Future<Map<String, dynamic>> getProfile(int userId) {
    return _get('/profile/$userId');
  }

  /// GET /profiles - every saved profile (used to check the table).
  static Future<Map<String, dynamic>> listProfiles() {
    return _get('/profiles');
  }

  // -------------------------------------------------------------------------
  // Transport
  // -------------------------------------------------------------------------

  /// Sends a JSON POST request and always returns a Map so the UI
  /// never crashes on expected failures.
  static Future<Map<String, dynamic>> _post(
    String path,
    Map<String, dynamic> body,
  ) {
    return _send(() => http.post(
          Uri.parse('$_baseUrl$path'),
          headers: _headers,
          body: jsonEncode(body),
        ));
  }

  static Future<Map<String, dynamic>> _get(String path) {
    return _send(() => http.get(
          Uri.parse('$_baseUrl$path'),
          headers: _headers,
        ));
  }

  static Future<Map<String, dynamic>> _send(
    Future<http.Response> Function() request,
  ) async {
    try {
      final response = await request().timeout(_timeout);

      final decoded = jsonDecode(response.body);

      if (decoded is Map<String, dynamic>) return decoded;

      return _error('Server returned an unexpected response.');
    } on TimeoutException {
      return _error(
        'Request timed out. Make sure the backend server is running.',
      );
    } on http.ClientException {
      return _error(
        'Cannot reach the server. Tap the server icon to re-scan or set '
        'the address.',
      );
    } on FormatException {
      return _error('Server returned an invalid response.');
    } catch (e) {
      return _error('Connection error: $e');
    }
  }

  static Map<String, dynamic> _error(String message) => {
        'status': 'error',
        'message': message,
      };
}
