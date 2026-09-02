import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:google_sign_in/google_sign_in.dart';
import '../models/mobile_user.dart';

class AuthService {
  static const String _apiBaseUrl = String.fromEnvironment('API_BASE_URL', defaultValue: 'https://affhan.com/api');
  static const String baseUrl = '$_apiBaseUrl/mobile/auth';

  
  final _storage = const FlutterSecureStorage();
  final _googleSignIn = GoogleSignIn(
    // The Web client ID, not the Android one. Google issues the idToken against this
    // audience, and /api/mobile/auth/google verifies it using the same value from
    // GOOGLE_WEB_CLIENT_ID — the two must stay in sync or verifyIdToken rejects it.
    // Sign-in additionally needs an Android OAuth client in the same Google Cloud
    // project, registered for package com.affhan.app with the signing cert's SHA-1.
    serverClientId: '677184552842-89dji974psu8n8r043r4t0gcg8dett88.apps.googleusercontent.com',
    scopes: ['email'],
  );

  Future<void> _saveToken(String token) async {
    await _storage.write(key: 'auth_token', value: token);
  }

  Future<String?> getToken() async {
    return await _storage.read(key: 'auth_token');
  }

  Future<void> _clearToken() async {
    await _storage.delete(key: 'auth_token');
  }

  Future<MobileUser?> getCurrentUser() async {
    final token = await getToken();
    if (token == null) return null;

    try {
      final response = await http.get(
        Uri.parse('$baseUrl/me/'),
        headers: {'Authorization': 'Bearer $token'},
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        return MobileUser.fromJson(data['user']);
      } else {
        await _clearToken();
        return null;
      }
    } catch (e) {
      return null;
    }
  }

  Future<MobileUser> register(String name, String email, String password) async {
    final response = await http.post(
      Uri.parse('$baseUrl/register/'),
      headers: {'Content-Type': 'application/json'},
      body: json.encode({
        'name': name,
        'email': email,
        'password': password,
      }),
    );

    final data = json.decode(response.body);
    if (response.statusCode == 200) {
      await _saveToken(data['token']);
      return MobileUser.fromJson(data['user']);
    } else {
      throw Exception(data['error'] ?? 'Registration failed');
    }
  }

  Future<MobileUser> login(String email, String password) async {
    final response = await http.post(
      Uri.parse('$baseUrl/login/'),
      headers: {'Content-Type': 'application/json'},
      body: json.encode({
        'email': email,
        'password': password,
      }),
    );

    final data = json.decode(response.body);
    if (response.statusCode == 200) {
      await _saveToken(data['token']);
      return MobileUser.fromJson(data['user']);
    } else {
      throw Exception(data['error'] ?? 'Login failed');
    }
  }

  Future<MobileUser> signInWithGoogle() async {
    try {
      final GoogleSignInAccount? googleUser = await _googleSignIn.signIn();
      if (googleUser == null) {
        throw Exception('Google sign in cancelled');
      }

      final GoogleSignInAuthentication googleAuth = await googleUser.authentication;
      final idToken = googleAuth.idToken;

      if (idToken == null) {
        throw Exception('Failed to get ID token from Google');
      }

      final response = await http.post(
        Uri.parse('$baseUrl/google/'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({'idToken': idToken}),
      );

      final data = json.decode(response.body);
      if (response.statusCode == 200) {
        await _saveToken(data['token']);
        return MobileUser.fromJson(data['user']);
      } else {
        await _googleSignIn.signOut();
        throw Exception(data['error'] ?? 'Google backend auth failed');
      }
    } catch (e) {
      await _googleSignIn.signOut();
      rethrow;
    }
  }

  Future<void> logout() async {
    final token = await getToken();
    if (token != null) {
      try {
        await http.post(
          Uri.parse('$baseUrl/logout/'),
          headers: {'Authorization': 'Bearer $token'},
        );
      } catch (_) {}
    }
    await _clearToken();
    await _googleSignIn.signOut();
  }
}
