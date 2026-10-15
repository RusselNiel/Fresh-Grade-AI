import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

/// Base URL of the Cognitrix backend server.
///
/// The web/desktop app talks to the exact same backend and endpoints as the
/// mobile app (`/register`, `/login`), so both share one database.
const String kApiBaseUrl = 'http://127.0.0.1:8000';

class ApiService {
  ApiService._();

  static const Duration _timeout = Duration(seconds: 15);

  static Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      };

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

  /// Sends a JSON POST request and always returns a Map so the UI
  /// never crashes on expected failures.
  static Future<Map<String, dynamic>> _post(
    String path,
    Map<String, dynamic> body,
  ) async {
    try {
      final response = await http
          .post(
            Uri.parse('$kApiBaseUrl$path'),
            headers: _headers,
            body: jsonEncode(body),
          )
          .timeout(_timeout);

      final decoded = jsonDecode(response.body);

      if (decoded is Map<String, dynamic>) return decoded;

      return _error('Server returned an unexpected response.');
    } on TimeoutException {
      return _error(
        'Request timed out. Make sure the backend server is running.',
      );
    } on http.ClientException {
      return _error(
        'Cannot reach the server. Make sure the backend server is running.',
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
