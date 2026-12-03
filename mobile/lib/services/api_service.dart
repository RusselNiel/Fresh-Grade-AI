
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../core/api_config.dart';

class ApiService {
  ApiService._();

  static String get baseUrl => ApiConfig.baseUrl;

  static const String authPrefix = '/auth';
  static const String profilePrefix = '/profile';
  static const Duration timeout = Duration(seconds: 30);

  static const String _tokenKey = 'fresh_grade_access_token';

  static const List<String> profileRoles = [
    'Farmer',
    'Vendor',
    'Consumer',
  ];

  static String _url(String endpoint) => '$baseUrl$endpoint';

  static String _authUrl(String endpoint) =>
      '$baseUrl$authPrefix$endpoint';

  static String _profileUrl(String endpoint) =>
      '$baseUrl$profilePrefix$endpoint';

  // Discover the laptop before every network request. Discovery is cached
  // briefly to avoid running mDNS for every API call.
  static DateTime? _lastDiscovery;
  static Future<void>? _discoveryInProgress;

  static Future<void> _ensureBackend({bool force = false}) async {
    final now = DateTime.now();
    if (!force &&
        _lastDiscovery != null &&
        now.difference(_lastDiscovery!) < const Duration(seconds: 15)) {
      return;
    }
    if (_discoveryInProgress != null) {
      await _discoveryInProgress;
      return;
    }
    final future = ApiConfig.discoverBackend(
      timeout: const Duration(seconds: 5),
    );
    _discoveryInProgress = future.then((_) {});
    try {
      final found = await future;
      if (found) _lastDiscovery = DateTime.now();
    } finally {
      _discoveryInProgress = null;
    }
  }

  // A URL may have been constructed before discovery finished.
  // Replace only the server part, keeping the endpoint and query intact.
  static Uri _resolvedUri(String url) {
    final original = Uri.parse(url);
    final server = Uri.parse(ApiConfig.baseUrl);
    return original.replace(
      scheme: server.scheme,
      host: server.host,
      port: server.port,
    );
  }


  // ============================================================
  // ACCESS TOKEN MANAGEMENT
  // ============================================================

  static Future<void> saveAccessToken(String token) async {
    if (token.trim().isEmpty) {
      throw ApiException('Invalid access token.');
    }

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_tokenKey, token.trim());
  }

  static Future<String?> getAccessToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_tokenKey);
  }

  static Future<void> clearAccessToken() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_tokenKey);
  }

  static Future<void> logout() async {
    await clearAccessToken();
  }

  static Future<Map<String, String>> get _headers async {
    final token = await getAccessToken();

    return {
      'Accept': 'application/json',
      'Content-Type': 'application/json',
      if (token != null && token.trim().isNotEmpty)
        'Authorization': 'Bearer $token',
    };
  }

  // ============================================================
  // RESPONSE HANDLING
  // ============================================================

  static String? _messageFrom(Map<String, dynamic> result) {
    final detail = result['detail'];
    final message = result['message'];
    final error = result['error'];

    if (detail is String && detail.isNotEmpty) {
      return detail;
    }

    if (detail is List && detail.isNotEmpty) {
      final first = detail.first;

      if (first is Map && first['msg'] != null) {
        return first['msg'].toString();
      }
    }

    if (message is String && message.isNotEmpty) {
      return message;
    }

    if (error is String && error.isNotEmpty) {
      return error;
    }

    return null;
  }

  static Map<String, dynamic> _decodeResponse(
    http.Response response, {
    String operation = 'Request',
  }) {
    dynamic decoded;

    try {
      decoded = jsonDecode(response.body);
    } on FormatException {
      throw ApiException(
        response.statusCode == 404
            ? '$operation: Endpoint Not Found (404). Check backend routing.'
            : '$operation: invalid server response (${response.statusCode}).',
        statusCode: response.statusCode,
      );
    }

    if (decoded is! Map) {
      throw ApiException(
        '$operation: unexpected server response format.',
        statusCode: response.statusCode,
      );
    }

    final result = Map<String, dynamic>.from(decoded);

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiException(
        _messageFrom(result) ??
            '$operation failed (${response.statusCode}).',
        statusCode: response.statusCode,
      );
    }

    return result;
  }

  static void _requireSuccess(
    Map<String, dynamic> result,
    String fallback,
  ) {
    if (result['status'] != null &&
        result['status'] != 'success') {
      throw ApiException(
        _messageFrom(result) ?? fallback,
      );
    }
  }

  // ============================================================
  // UNIVERSAL HTTP REQUEST
  // ============================================================

  static Future<Map<String, dynamic>> _request(
    String method,
    String url, {
    Map<String, dynamic>? body,
  }) async {
    try {
      await _ensureBackend();
      final requestUri = _resolvedUri(url);
      final headers = await _headers;
      late http.Response response;

      switch (method.toUpperCase()) {
        case 'GET':
          response = await http
              .get(
                requestUri,
                headers: headers,
              )
              .timeout(timeout);
          break;

        case 'POST':
          response = await http
              .post(
                requestUri,
                headers: headers,
                body: jsonEncode(body ?? <String, dynamic>{}),
              )
              .timeout(timeout);
          break;

        case 'DELETE':
          response = await http
              .delete(
                requestUri,
                headers: headers,
                body: body != null ? jsonEncode(body) : null,
              )
              .timeout(timeout);
          break;

        case 'PATCH':
          response = await http
              .patch(
                requestUri,
                headers: headers,
                body: jsonEncode(body ?? <String, dynamic>{}),
              )
              .timeout(timeout);
          break;

        case 'PUT':
          response = await http
              .put(
                requestUri,
                headers: headers,
                body: jsonEncode(body ?? <String, dynamic>{}),
              )
              .timeout(timeout);
          break;

        default:
          throw ApiException('Unsupported HTTP method: $method');
      }

      return _decodeResponse(
        response,
        operation: '$method request',
      );
    } on ApiException {
      rethrow;
    } on TimeoutException {
      throw ApiException(
        'Request timed out. Please check if your FastAPI backend is running.',
      );
    } on http.ClientException {
      throw ApiException(
        'Cannot find the server. Make sure your laptop and phone are on the same Wi-Fi and the backend is running.',
      );
    } on FormatException {
      throw ApiException('Invalid JSON response from server.');
    }
  }

  // ============================================================
  // REGISTER
  // POST /auth/register
  // ============================================================

  static Future<Map<String, dynamic>> register({
    required String username,
    required String email,
    required String password,
    required List<Map<String, String>> securityQuestions,
    String firstName = '',
    String lastName = '',
  }) async {
    final normalizedUsername = username.trim();
    final normalizedEmail = email.trim().toLowerCase();

    if (!RegExp(r'^[a-zA-Z0-9_.-]{3,50}$')
        .hasMatch(normalizedUsername)) {
      throw ApiException('Username must be 3 to 50 characters.');
    }

    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$')
        .hasMatch(normalizedEmail)) {
      throw ApiException('Invalid email address.');
    }

    if (password.length < 8 || password.length > 128) {
      throw ApiException(
        'Password must be between 8 and 128 characters.',
      );
    }

    if (securityQuestions.length != 3) {
      throw ApiException(
        'Please select and answer exactly 3 security questions.',
      );
    }

    final questionIds = securityQuestions
        .map((item) => item['question_id']?.trim() ?? '')
        .toList();

    if (questionIds.toSet().length != 3 ||
        questionIds.any((id) => id.isEmpty)) {
      throw ApiException(
        'Please select 3 different security questions.',
      );
    }

    for (final item in securityQuestions) {
      if ((item['answer'] ?? '').trim().isEmpty) {
        throw ApiException(
          'Please answer all security questions.',
        );
      }
    }

    final result = await _request(
      'POST',
      _authUrl('/register'),
      body: {
        'username': normalizedUsername,
        'email': normalizedEmail,
        'password': password,
        'first_name': firstName.trim(),
        'last_name': lastName.trim(),
        'security_questions': securityQuestions
            .map(
              (item) => {
                'question_id': item['question_id']!.trim(),
                'answer': item['answer']!.trim(),
              },
            )
            .toList(),
      },
    );

    _requireSuccess(result, 'Registration failed.');
    return result;
  }

  // ============================================================
  // VERIFY REGISTRATION EMAIL OTP
  // POST /auth/register/verify
  // ============================================================

  static Future<Map<String, dynamic>> verifyEmail({
    required String email,
    required String code,
  }) async {
    final normalizedEmail = email.trim().toLowerCase();
    final normalizedCode = code.trim();

    if (!RegExp(r'^[0-9]{6}$').hasMatch(normalizedCode)) {
      throw ApiException(
        'Please enter a valid 6-digit verification code.',
      );
    }

    final result = await _request(
      'POST',
      _authUrl('/register/verify'),
      body: {
        'email': normalizedEmail,
        'code': normalizedCode,
      },
    );

    _requireSuccess(result, 'Email verification failed.');
    return result;
  }

  // ============================================================
  // RESEND REGISTRATION OTP
  // POST /auth/register/resend-otp
  // ============================================================

  static Future<Map<String, dynamic>> resendOTP({
    required String email,
  }) async {
    final result = await _request(
      'POST',
      _authUrl('/register/resend-otp'),
      body: {
        'email': email.trim().toLowerCase(),
      },
    );

    _requireSuccess(
      result,
      'Failed to resend verification code.',
    );

    return result;
  }

  // ============================================================
  // FORGOT PASSWORD - GET SECURITY QUESTIONS
  // POST /auth/forgot-password/questions
  // ============================================================

  static Future<Map<String, dynamic>> getForgotPasswordQuestions({
    required String email,
  }) async {
    final normalizedEmail = email.trim().toLowerCase();

    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$')
        .hasMatch(normalizedEmail)) {
      throw ApiException('Please enter a valid email address.');
    }

    final result = await _request(
      'POST',
      _authUrl('/forgot-password/questions'),
      body: {'email': normalizedEmail},
    );

    _requireSuccess(
      result,
      'Unable to retrieve security questions.',
    );

    return result;
  }

  // ============================================================
  // FORGOT PASSWORD - VERIFY SECURITY ANSWERS
  // POST /auth/forgot-password/verify-answers
  // ============================================================

  static Future<Map<String, dynamic>> verifyForgotPasswordAnswers({
    required String email,
    required List<Map<String, String>> answers,
  }) async {
    final normalizedEmail = email.trim().toLowerCase();

    if (answers.length != 3) {
      throw ApiException(
        'Please answer all 3 security questions.',
      );
    }

    for (final item in answers) {
      if ((item['question_id'] ?? '').trim().isEmpty ||
          (item['answer'] ?? '').trim().isEmpty) {
        throw ApiException(
          'Please complete all security answers.',
        );
      }
    }

    final result = await _request(
      'POST',
      _authUrl('/forgot-password/verify-answers'),
      body: {
        'email': normalizedEmail,
        'answers': answers
            .map(
              (item) => {
                'question_id': item['question_id']!.trim(),
                'answer': item['answer']!.trim(),
              },
            )
            .toList(),
      },
    );

    _requireSuccess(
      result,
      'Security answer verification failed.',
    );

    return result;
  }

  // ============================================================
  // FORGOT PASSWORD - RESEND OTP
  // POST /auth/forgot-password/resend-otp
  // ============================================================

  static Future<Map<String, dynamic>> resendPasswordResetOTP({
    required String email,
  }) async {
    final result = await _request(
      'POST',
      _authUrl('/forgot-password/resend-otp'),
      body: {
        'email': email.trim().toLowerCase(),
      },
    );

    _requireSuccess(
      result,
      'Failed to resend password reset code.',
    );

    return result;
  }

  // ============================================================
  // FORGOT PASSWORD - RESET PASSWORD
  // POST /auth/forgot-password/reset
  // ============================================================

  static Future<Map<String, dynamic>> resetForgottenPassword({
    required String email,
    required String code,
    required String newPassword,
  }) async {
    final normalizedEmail = email.trim().toLowerCase();
    final normalizedCode = code.trim();

    if (!RegExp(r'^[0-9]{6}$').hasMatch(normalizedCode)) {
      throw ApiException('Please enter a valid 6-digit OTP.');
    }

    if (newPassword.length < 8 || newPassword.length > 128) {
      throw ApiException(
        'Password must be between 8 and 128 characters.',
      );
    }

    final result = await _request(
      'POST',
      _authUrl('/forgot-password/reset'),
      body: {
        'email': normalizedEmail,
        'code': normalizedCode,
        'new_password': newPassword,
      },
    );

    _requireSuccess(result, 'Password reset failed.');
    return result;
  }

  // ============================================================
  // LOGIN - PASSWORD + CLOUDFLARE TURNSTILE CAPTCHA
  // POST /auth/login
  // Both admin and regular users must submit a valid CAPTCHA token.
  // The backend validates the token and returns a session directly.
  // ============================================================

  static Future<Map<String, dynamic>> checkCredentials({
    required String username, required String password,
  }) async {
    await clearAccessToken();
    return _request('POST', _authUrl('/login/check-credentials'), body: {
      'username': username.trim(), 'password': password,
    });
  }

  static Future<Map<String, dynamic>> completeLogin({
    required String challenge, required String captchaToken,
  }) async {
    final result = await _request('POST', _authUrl('/login'), body: {
      'challenge': challenge, 'captcha_token': captchaToken,
    });
    if (result['status'] != 'success') return result;
    final token = result['access_token'];
    if (result['user'] is! Map || token is! String || token.isEmpty) {
      throw ApiException('Invalid login response.');
    }
    await saveAccessToken(token);
    return result;
  }

  static Future<Map<String, dynamic>> login({
    required String username, required String password, required String captchaToken,
  }) async {
    final check = await checkCredentials(username: username, password: password);
    _requireSuccess(check, 'Login failed.');
    final result = await completeLogin(challenge: check['challenge'] as String, captchaToken: captchaToken);
    _requireSuccess(result, 'Login failed.');
    return result;
  }

  // ============================================================
  // VERIFY LOGIN OTP
  // POST /auth/login/verify-otp
  //
  // This endpoint returns the authenticated user and access token.
  // ============================================================

  static Future<Map<String, dynamic>> verifyLoginOTP({
    required String email,
    required String code,
  }) async {
    final normalizedEmail = email.trim().toLowerCase();
    final normalizedCode = code.trim();

    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$')
        .hasMatch(normalizedEmail)) {
      throw ApiException(
        'A valid email address is required for login verification.',
      );
    }

    if (!RegExp(r'^[0-9]{6}$').hasMatch(normalizedCode)) {
      throw ApiException(
        'Please enter a valid 6-digit login code.',
      );
    }

    final result = await _request(
      'POST',
      _authUrl('/login/verify-otp'),
      body: {
        'email': normalizedEmail,
        'code': normalizedCode,
      },
    );

    _requireSuccess(
      result,
      'Login OTP verification failed.',
    );

    final user = result['user'];
    final token = result['access_token'];

    if (user is! Map) {
      throw ApiException(
        'Missing user information after OTP verification.',
      );
    }

    if (token is! String || token.trim().isEmpty) {
      throw ApiException(
        'The server did not return an access token.',
      );
    }

    // Save the access token only after OTP verification succeeds.
    await saveAccessToken(token);

    return result;
  }

  // ============================================================
  // RESEND LOGIN OTP
  // POST /auth/login/resend-otp
  // ============================================================

  static Future<Map<String, dynamic>> resendLoginOTP({
    required String email,
  }) async {
    final normalizedEmail = email.trim().toLowerCase();

    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$')
        .hasMatch(normalizedEmail)) {
      throw ApiException(
        'A valid email address is required to resend the login code.',
      );
    }

    final result = await _request(
      'POST',
      _authUrl('/login/resend-otp'),
      body: {
        'email': normalizedEmail,
      },
    );

    _requireSuccess(
      result,
      'Failed to resend login verification code.',
    );

    return result;
  }

  // ============================================================
  // GET LOGGED-IN USER (CAPTCHA LOGIN)
  // ============================================================

  static Future<Map<String, dynamic>> getLoggedInUser({
    required String username,
    required String password,
    required String captchaToken,
  }) async {
    final result = await login(
      username: username,
      password: password,
      captchaToken: captchaToken,
    );
    return Map<String, dynamic>.from(result['user'] as Map);
  }

  // ============================================================
  // CHANGE PASSWORD
  // ============================================================

  static Future<void> changePassword({
    required String username,
    required String currentPassword,
    required String newPassword,
  }) async {
    final cleanUsername = username.trim();

    if (cleanUsername.isEmpty) {
      throw ApiException(
        'Wala masulod ang username. Please sign in again.',
      );
    }

    if (currentPassword.isEmpty) {
      throw ApiException(
        'Palihug isulat ang imong kasamtangang password.',
      );
    }

    if (newPassword.length < 8 || newPassword.length > 128) {
      throw ApiException(
        'Ang bag-ong password kinahanglan labing menos 8 ka karakter.',
      );
    }

    if (newPassword == currentPassword) {
      throw ApiException(
        'Ang bag-ong password kinahanglan lahi sa kasamtangang password.',
      );
    }

    final payload = {
      'username': cleanUsername,
      'current_password': currentPassword,
      'old_password': currentPassword,
      'new_password': newPassword,
      'password': newPassword,
    };

    final candidates = [
      {'method': 'POST', 'url': _url('/change-password')},
      {'method': 'POST', 'url': _profileUrl('/change-password')},
      {'method': 'POST', 'url': _authUrl('/change-password')},
      {'method': 'PUT', 'url': _url('/change-password')},
      {'method': 'PUT', 'url': _authUrl('/change-password')},
      {'method': 'POST', 'url': _authUrl('/password/change')},
    ];

    ApiException? lastError;

    for (final endpoint in candidates) {
      try {
        final result = await _request(
          endpoint['method']!,
          endpoint['url']!,
          body: payload,
        );

        _requireSuccess(result, 'Failed to update password.');
        return;
      } on ApiException catch (e) {
        lastError = e;

        if (e.statusCode == 404 ||
            e.message.toLowerCase().contains('not found')) {
          continue;
        }

        rethrow;
      }
    }

    throw lastError ??
        ApiException('No change-password endpoint was found.');
  }

  // ============================================================
  // GET USERS - ADMIN ONLY
  // GET /auth/users
  // ============================================================

  static Future<List<Map<String, dynamic>>> getUsers() async {
    final result = await _request(
      'GET',
      _authUrl('/users'),
    );

    _requireSuccess(result, 'Cannot load users.');

    final users = result['users'];

    if (users is! List) {
      throw ApiException('Invalid users response.');
    }

    return users
        .whereType<Map>()
        .map((user) => Map<String, dynamic>.from(user))
        .toList();
  }

  // ============================================================
  // ADMIN - ACTIVATE / DEACTIVATE USER
  // PATCH /auth/users/{user_id}/status
  // Requires admin Bearer token.
  // ============================================================

  static Future<Map<String, dynamic>> setUserActiveStatus({
    required int userId,
    required bool isActive,
  }) async {
    if (userId <= 0) {
      throw ApiException('Invalid user ID.');
    }

    final result = await _request(
      'PATCH',
      _authUrl('/users/$userId/status'),
      body: {'is_active': isActive},
    );

    _requireSuccess(result, 'Could not update account status.');
    return result;
  }

  static Future<Map<String, dynamic>> activateUser(int userId) =>
      setUserActiveStatus(userId: userId, isActive: true);

  static Future<Map<String, dynamic>> deactivateUser(int userId) =>
      setUserActiveStatus(userId: userId, isActive: false);

  // ============================================================
  // ADMIN LIVE ANALYTICS - REAL POSTGRESQL RECORDS
  // GET /auth/admin/analytics (admin Bearer token required)
  // ============================================================

  static Future<Map<String, dynamic>> getAdminAnalytics() async {
    final token = await getAccessToken();
    if (token == null || token.trim().isEmpty) {
      throw ApiException('Admin session expired. Please log in again.');
    }

    final result = await _request(
      'GET',
      _authUrl('/admin/analytics'),
    );
    _requireSuccess(result, 'Unable to load live admin analytics.');

    if (result['grades'] is! Map ||
        result['recent'] is! List ||
        result['daily'] is! List ||
        result['top_users'] is! List) {
      throw ApiException('Unexpected analytics response from backend.');
    }
    return result;
  }

  // ============================================================
  // FRUIT QUALITY PREDICTION
  // POST /predict
  // ============================================================

  static Future<Map<String, dynamic>> predictFruit({
    required Uint8List imageBytes,
    required String filename,
    String? username,
  }) async {
    try {
      await _ensureBackend();
      final request = http.MultipartRequest(
        'POST',
        _resolvedUri(_url('/predict')),
      );

      // MultipartRequest generates its own Content-Type and boundary.
      // Preserve the Bearer token without forcing application/json.
      final headers = await _headers;
      headers.remove('Content-Type');
      request.headers.addAll(headers);

      if (username != null && username.trim().isNotEmpty) {
        request.fields['username'] = username.trim();
      }

      request.files.add(
        http.MultipartFile.fromBytes(
          'file',
          imageBytes,
          filename: filename,
        ),
      );

      final streamedResponse = await request
          .send()
          .timeout(timeout);

      final response = await http.Response.fromStream(
        streamedResponse,
      );

      final result = _decodeResponse(
        response,
        operation: 'Fruit prediction',
      );

      _requireSuccess(result, 'Fruit prediction failed.');
      return result;
    } on ApiException {
      rethrow;
    } on TimeoutException {
      throw ApiException(
        'Prediction timed out. Please try again.',
      );
    } on http.ClientException {
      throw ApiException('Cannot connect to the server. Check Wi-Fi and restart the backend if needed.');
    } on FormatException {
      throw ApiException('Invalid prediction response.');
    }
  }


  // ============================================================
// LIVE YOLO26n APPLE DETECTION
// POST /predict/detect
// ============================================================

static Future<Map<String, dynamic>> detectApples({
  required Uint8List imageBytes,
  String filename = 'camera_frame.jpg',
}) async {
  try {
    await _ensureBackend();
    final request = http.MultipartRequest(
      'POST',
      _resolvedUri(_url('/predict/detect')),
    );

    final token = await getAccessToken();

    request.headers['Accept'] = 'application/json';

    if (token != null && token.isNotEmpty) {
      request.headers['Authorization'] = 'Bearer $token';
    }

    request.files.add(
      http.MultipartFile.fromBytes(
        'file',
        imageBytes,
        filename: filename,
      ),
    );

    final streamedResponse = await request
        .send()
        .timeout(timeout);

    final response = await http.Response.fromStream(
      streamedResponse,
    );

    return _decodeResponse(
      response,
      operation: 'Live apple detection',
    );
  } on ApiException {
    rethrow;
  } on TimeoutException {
    throw ApiException(
      'Live detection timed out.',
    );
  } on http.ClientException {
    throw ApiException(
      'Cannot connect to the server. Check Wi-Fi and restart the backend if needed.',
    );
  }
}

  // ============================================================
  // PREDICTION HISTORY
  // GET /predict/history?username=...
  // ============================================================

  static Future<List<dynamic>> getPredictionHistory({
    required String username,
  }) async {
    if (username.trim().isEmpty) {
      throw ApiException('Username is required.');
    }

    final result = await _request(
      'GET',
      _url(
        '/predict/history?username=${Uri.encodeQueryComponent(username.trim())}',
      ),
    );

    _requireSuccess(result, 'Cannot load prediction history.');

    final history = result['history'];

    if (history is! List) {
      throw ApiException('Invalid history response.');
    }

    return history;
  }

  // ============================================================
  // DELETE SINGLE PREDICTION
  // ============================================================

  static Future<Map<String, dynamic>> deletePrediction({
    required String recordId,
    required String username,
  }) async {
    if (recordId.trim().isEmpty) {
      throw ApiException('Record ID is required.');
    }

    if (username.trim().isEmpty) {
      throw ApiException('Username is required.');
    }

    final encodedId = Uri.encodeComponent(recordId.trim());
    final encodedUser = Uri.encodeQueryComponent(username.trim());

    try {
      final result = await _request(
        'DELETE',
        _url('/predict/history/$encodedId?username=$encodedUser'),
      );

      _requireSuccess(result, 'Could not delete prediction.');
      return result;
    } on ApiException catch (e) {
      if (e.statusCode != 404) rethrow;
    }

    final fallback = await _request(
      'POST',
      _url('/predict/delete'),
      body: {
        'record_id': recordId.trim(),
        'id': recordId.trim(),
        'username': username.trim(),
      },
    );

    _requireSuccess(fallback, 'Could not delete prediction.');
    return fallback;
  }

  static Future<Map<String, dynamic>> deletePredictionHistoryItem({
    required String id,
    required String username,
  }) {
    return deletePrediction(
      recordId: id,
      username: username,
    );
  }

  // ============================================================
  // CLEAR ALL USER PREDICTION HISTORY
  // ============================================================

  static Future<Map<String, dynamic>> clearPredictionHistory({
    required String username,
  }) async {
    if (username.trim().isEmpty) {
      throw ApiException('Username is required.');
    }

    final encodedUser = Uri.encodeQueryComponent(username.trim());

    try {
      final result = await _request(
        'DELETE',
        _url('/predict/history/clear?username=$encodedUser'),
      );

      _requireSuccess(result, 'Could not clear prediction history.');
      return result;
    } on ApiException catch (e) {
      if (e.statusCode != 404) rethrow;
    }

    final fallback = await _request(
      'POST',
      _url('/predict/history/clear'),
      body: {'username': username.trim()},
    );

    _requireSuccess(fallback, 'Could not clear prediction history.');
    return fallback;
  }

  // ============================================================
  // GET USER PROFILE
  // ============================================================

  static Future<Map<String, dynamic>> getProfile({
    required String username,
  }) async {
    final cleanUser = username.trim();

    if (cleanUser.isEmpty) {
      throw ApiException('Username is required.');
    }

    try {
      final result = await _request(
        'GET',
        _profileUrl('/${Uri.encodeComponent(cleanUser)}'),
      );

      _requireSuccess(result, 'Cannot load profile.');

      final profile = result['profile'];

      if (profile is Map) {
        return Map<String, dynamic>.from(profile);
      }

      return <String, dynamic>{};
    } on ApiException catch (e) {
      if (e.statusCode != 404) rethrow;
    }

    final fallbackResult = await _request(
      'GET',
      _url('/${Uri.encodeComponent(cleanUser)}'),
    );

    _requireSuccess(fallbackResult, 'Cannot load profile.');

    final profile = fallbackResult['profile'];

    if (profile is Map) {
      return Map<String, dynamic>.from(profile);
    }

    return <String, dynamic>{};
  }

  // ============================================================
  // SAVE USER PROFILE
  // ============================================================

  static Future<void> saveProfile({
    required String username,
    required Map<String, dynamic> data,
  }) async {
    final cleanUser = username.trim();

    if (cleanUser.isEmpty) {
      throw ApiException('Username is required.');
    }

    final role = data['role']?.toString();

    if (role == null || !profileRoles.contains(role)) {
      throw ApiException(
        'Please select a valid role (Farmer, Vendor, Consumer).',
      );
    }

    for (final key in [
      'province',
      'municipality',
      'barangay',
      'purok',
    ]) {
      if ((data[key]?.toString().trim() ?? '').isEmpty) {
        throw ApiException('$key is required.');
      }
    }

    try {
      final result = await _request(
        'POST',
        _profileUrl('/${Uri.encodeComponent(cleanUser)}'),
        body: data,
      );

      _requireSuccess(result, 'Cannot save profile.');
    } on ApiException catch (e) {
      if (e.statusCode != 404) rethrow;

      final fallbackResult = await _request(
        'POST',
        _url('/${Uri.encodeComponent(cleanUser)}'),
        body: data,
      );

      _requireSuccess(fallbackResult, 'Cannot save profile.');
    }
  }

  // ============================================================
  // BACKEND CONNECTION CHECK
  // ============================================================

  static Future<bool> checkConnection() async {
    try {
      await _ensureBackend(force: true);
      final response = await http
          .get(_resolvedUri(_url('/')))
          .timeout(const Duration(seconds: 5));

      return response.statusCode >= 200 &&
          response.statusCode < 300;
    } catch (_) {
      return false;
    }
  }

  // ============================================================
  // BACKEND HEALTH CHECK
  // ============================================================

  static Future<bool> checkHealth() async {
    try {
      await _ensureBackend(force: true);
      final response = await http
          .get(_resolvedUri(_url('/health')))
          .timeout(const Duration(seconds: 5));

      if (response.statusCode < 200 ||
          response.statusCode >= 300) {
        return false;
      }

      final decoded = jsonDecode(response.body);

      return decoded is Map &&
          decoded['status'] == 'success';
    } catch (_) {
      return false;
    }
  }
}

// ============================================================
// API EXCEPTION
// ============================================================

class ApiException implements Exception {
  final String message;
  final int? statusCode;

  ApiException(
    this.message, {
    this.statusCode,
  });

  @override
  String toString() => message;
}
