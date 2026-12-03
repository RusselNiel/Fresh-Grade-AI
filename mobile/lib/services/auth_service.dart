import '../models/user_model.dart';

/// MOCK lang ni (in-memory). Palita sa imong tinuod nga backend/API
/// (Firebase, Supabase, o imong own server) kung andam na.
class AuthService {
  AuthService._();
  static final instance = AuthService._();

  final Map<String, Map<String, String>> _users = {};

  Future<UserModel> register({
    required String name,
    required String email,
    required String password,
  }) async {
    await Future.delayed(const Duration(milliseconds: 800));
    final key = email.trim().toLowerCase();
    if (_users.containsKey(key)) {
      throw Exception('This email is already registered.');
    }
    _users[key] = {'name': name.trim(), 'password': password};
    return UserModel(name: name.trim(), email: key);
  }

  Future<UserModel> login({
    required String email,
    required String password,
  }) async {
    await Future.delayed(const Duration(milliseconds: 800));
    final key = email.trim().toLowerCase();
    final user = _users[key];
    if (user == null || user['password'] != password) {
      throw Exception('Wrong email or password.');
    }
    return UserModel(name: user['name']!, email: key);
  }
}