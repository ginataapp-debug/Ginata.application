import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'api_service.dart';

enum SessionValidation { valid, invalid, unavailable }

class AuthService {
  static String get _baseUrl => ApiService.baseUrl;
  static http.Client client = http.Client();
  static Future<bool> googleAvailable() async {
    try {
      final response = await client
          .get(Uri.parse('$_baseUrl/auth/config'))
          .timeout(const Duration(seconds: 15));
      return response.statusCode == 200 &&
          jsonDecode(response.body)['google_sign_in_enabled'] == true;
    } catch (_) {
      // The optional provider must never block password login.
      return false;
    }
  }

  static const FlutterSecureStorage _secureStorage = FlutterSecureStorage();
  static const String _defaultOrgId = 'org-ginata-prime';

  static const String _keyEmail = 'host_email';
  static const String _keyName = 'host_name';
  static const String _keyPhone = 'host_phone';
  static const String _keyLoggedIn = 'is_logged_in';
  static const String _keyTimestamp = 'login_timestamp';
  static const String _keyToken = 'auth_token';
  static const String _keyOrgId = 'host_org_id';
  static const String _keyLastLogin = 'host_last_login_at';
  static const String _keyVerified = 'host_is_verified';
  static const String _keyGoogleCodeVerifier = 'google_code_verifier';
  static const String _keyGoogleRedirectUri = 'google_redirect_uri';
  static const String _keyGoogleAdminIntent = 'google_admin_intent';
  static const String _keyRole = 'host_workspace_role';
  static const String _keySuperAdmin = 'host_is_super_admin';
  static ({String id, String role, DateTime? createdAt})? tourProfile;

  static void _rememberTourProfile(Map<String, dynamic> host) {
    tourProfile = (
      id: host['id']?.toString() ?? '',
      role: host['role']?.toString() ?? 'owner',
      createdAt: DateTime.tryParse(host['created_at']?.toString() ?? ''),
    );
  }
  static const String androidGoogleRedirectUri =
      String.fromEnvironment('GINATA_ANDROID_CALLBACK', defaultValue: 'com.ginata.app://login-callback');

  static const productionGoogleRedirectUri =
      '${String.fromEnvironment('GINATA_WEB_ORIGIN', defaultValue: 'https://ginata.co.ke')}/app/';

  static String googleWebRedirectUri(Uri currentUri) {
    if (currentUri.host == 'localhost' || currentUri.host == '127.0.0.1') {
      return Uri.parse('${currentUri.origin}${currentUri.path}').toString();
    }
    return productionGoogleRedirectUri;
  }

  static String _base64UrlNoPadding(List<int> bytes) =>
      base64Url.encode(bytes).replaceAll('=', '');

  static String createGoogleCodeChallenge(String verifier) =>
      _base64UrlNoPadding(sha256.convert(utf8.encode(verifier)).bytes);

  static String _newCodeVerifier() {
    final random = Random.secure();
    return _base64UrlNoPadding(
      List<int>.generate(32, (_) => random.nextInt(256)),
    );
  }

  static Future<Map<String, dynamic>> beginGoogleSignIn({
    required String redirectUri,
    bool adminConsole = false,
  }) async {
    final verifier = _newCodeVerifier();
    try {
      if (adminConsole) {
        await _secureStorage.write(key: _keyGoogleAdminIntent, value: 'true');
      } else {
        await _secureStorage.delete(key: _keyGoogleAdminIntent);
      }
      await _secureStorage.write(key: _keyGoogleCodeVerifier, value: verifier);
      await _secureStorage.write(
        key: _keyGoogleRedirectUri,
        value: redirectUri,
      );

      final response = await client
          .post(
            Uri.parse('$_baseUrl/auth/google/authorize-url'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'redirect_to': redirectUri,
              'code_challenge': createGoogleCodeChallenge(verifier),
            }),
          )
          .timeout(const Duration(seconds: 90));
      final body = _decodeBody(response);
      if (response.statusCode != 200) {
        await _clearGoogleSignInAttempt();
        return _responseError(response, 'Could not start Google sign-in.');
      }
      final url = body['url']?.toString();
      final parsedUrl = url == null ? null : Uri.tryParse(url);
      if (parsedUrl == null ||
          parsedUrl.scheme != 'https' ||
          parsedUrl.host.isEmpty ||
          parsedUrl.userInfo.isNotEmpty) {
        await _clearGoogleSignInAttempt();
        return {
          'success': false,
          'message':
              'The Ginata server returned an invalid Google sign-in URL.',
        };
      }
      return {'success': true, 'url': url};
    } catch (error) {
      await _clearGoogleSignInAttempt();
      return _requestFailure('start Google sign-in', error);
    }
  }

  static bool _matchesRedirect(Uri actual, Uri expected) =>
      actual.scheme == expected.scheme &&
      actual.host == expected.host &&
      actual.port == expected.port &&
      actual.path == expected.path;

  static Future<void> _clearGoogleSignInAttempt() async {
    await _secureStorage.delete(key: _keyGoogleCodeVerifier);
    await _secureStorage.delete(key: _keyGoogleRedirectUri);
    await _secureStorage.delete(key: _keyGoogleAdminIntent);
  }

  static Future<bool> isAdminGoogleCallback(Uri uri) async {
    final target = await _secureStorage.read(key: _keyGoogleRedirectUri);
    final expected = target == null ? null : Uri.tryParse(target);
    return expected != null &&
        _matchesRedirect(uri, expected) &&
        await _secureStorage.read(key: _keyGoogleAdminIntent) == 'true';
  }

  static Future<void> cancelGoogleSignIn() => _clearGoogleSignInAttempt();

  static Future<Map<String, dynamic>?> handleGoogleCallback(Uri uri) async {
    final hasOAuthResult =
        uri.queryParameters.containsKey('code') ||
        uri.queryParameters.containsKey('error');
    if (!hasOAuthResult) return null;

    final verifier = await _secureStorage.read(key: _keyGoogleCodeVerifier);
    final redirectValue = await _secureStorage.read(key: _keyGoogleRedirectUri);
    if (verifier == null || redirectValue == null) {
      return {
        'success': false,
        'message':
            'This Google sign-in attempt is no longer available in this browser. Please start again from Ginata.',
      };
    }

    final expectedRedirect = Uri.tryParse(redirectValue);
    if (expectedRedirect == null || !_matchesRedirect(uri, expectedRedirect)) {
      return {
        'success': false,
        'message':
            'Google returned to a different Ginata address. Please restart sign-in from the original app or website.',
      };
    }

    final adminConsole = await isAdminGoogleCallback(uri);
    await _clearGoogleSignInAttempt();
    final providerError = uri.queryParameters['error'];
    if (providerError != null) {
      return {
        'success': false,
        'message': providerError == 'access_denied'
            ? 'Google sign-in was cancelled.'
            : 'Google sign-in was not completed. Please try again.',
      };
    }

    final code = uri.queryParameters['code'];
    if (code == null || code.isEmpty) {
      return {
        'success': false,
        'message':
            'Google sign-in returned an expired or incomplete response. Please try again.',
      };
    }

    try {
      final response = await client
          .post(
            Uri.parse('$_baseUrl/auth/google'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'code': code,
              'code_verifier': verifier,
              if (adminConsole) 'admin_console': true,
            }),
          )
          .timeout(const Duration(seconds: 45));
      final body = _decodeBody(response);
      if (response.statusCode == 200) return await _acceptSession(body);
      return _responseError(
        response,
        'Google sign-in failed. Please try again.',
      );
    } catch (error) {
      return _requestFailure('complete Google sign-in', error);
    }
  }

  static Future<Map<String, dynamic>> signUp({
    required String fullName,
    required String email,
    required String password,
    String? phone,
    String? organizationName,
    String? inviteToken,
  }) async {
    final cleanEmail = email.trim().toLowerCase();
    final cleanName = fullName.trim();
    final cleanPhone = phone?.trim();

    if (cleanEmail.isEmpty || password.isEmpty || cleanName.isEmpty) {
      return {
        'success': false,
        'message': 'Name, email, and password are required.',
      };
    }
    if (password.length < 10) {
      return {
        'success': false,
        'message': 'Password must be at least 10 characters.',
      };
    }

    try {
      final response = await http
          .post(
            Uri.parse('$_baseUrl/auth/signup'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'full_name': cleanName,
              'email': cleanEmail,
              'password': password,
              'phone': cleanPhone,
              if (organizationName != null &&
                  organizationName.trim().isNotEmpty)
                'organization_name': organizationName.trim(),
              if (inviteToken != null && inviteToken.trim().isNotEmpty)
                'invite_token': inviteToken.trim(),
            }),
          )
          .timeout(const Duration(seconds: 45));

      final body = _decodeBody(response);
      if (response.statusCode == 201) {
        if (body['verification_required'] == true) {
          // No token is issued or persisted until the server accepts the code.
          return body;
        }
        return await _acceptSession(body);
      }
      return _responseError(response, 'Registration failed. Please try again.');
    } catch (error) {
      return _requestFailure('create your account', error);
    }
  }

  static Future<Map<String, dynamic>> login(
    String email,
    String password,
  ) async {
    final cleanEmail = email.trim().toLowerCase();
    if (cleanEmail.isEmpty || password.isEmpty) {
      return {
        'success': false,
        'message': 'Please enter both email and password.',
      };
    }

    try {
      final response = await client
          .post(
            Uri.parse('$_baseUrl/auth/login'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'email': cleanEmail, 'password': password}),
          )
          .timeout(const Duration(seconds: 45));

      final body = _decodeBody(response);
      if (response.statusCode == 200) {
        return await _acceptSession(body);
      }
      return _responseError(response, 'Invalid email or password.');
    } catch (error) {
      return _requestFailure('sign in', error);
    }
  }

  static Map<String, dynamic> _decodeBody(http.Response response) {
    try {
      final body = jsonDecode(utf8.decode(response.bodyBytes));
      if (body is Map) return Map<String, dynamic>.from(body);
    } catch (_) {}
    return {};
  }

  static Map<String, dynamic> _requestFailure(String action, Object error) {
    final message = switch (error) {
      TimeoutException() =>
        'The Ginata server took too long to respond. It may be waking up. Check your connection and try again.',
      http.ClientException() =>
        'Could not connect to Ginata. Check your internet connection and try again.',
      _ => 'Could not $action. Check your connection and try again.',
    };
    return {'success': false, 'message': message};
  }

  static Map<String, dynamic> _responseError(
    http.Response response,
    String fallback,
  ) {
    final body = _decodeBody(response);
    if (body.isEmpty) {
      final message = response.statusCode >= 500
          ? 'The Ginata server is temporarily unavailable (HTTP ${response.statusCode}). Please try again shortly.'
          : '$fallback (HTTP ${response.statusCode})';
      return {'success': false, 'message': message};
    }
    return _errorResponse(body, fallback);
  }

  static Map<String, dynamic> _errorResponse(
    Map<String, dynamic> body,
    String fallback,
  ) {
    final detail = body['detail'];
    if (detail is Map) {
      return {
        'success': false,
        'message': detail['message']?.toString() ?? fallback,
        'verification_required': detail['verification_required'] == true,
      };
    }
    if (detail is List && detail.isNotEmpty) {
      final first = detail.first;
      if (first is Map && first['msg'] != null) {
        return {'success': false, 'message': first['msg'].toString()};
      }
    }
    return {'success': false, 'message': detail is String ? detail : fallback};
  }

  static Future<Map<String, dynamic>> requestPasswordReset(String email) async {
    try {
      final response = await client
          .post(
            Uri.parse('$_baseUrl/auth/password/forgot'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'email': email.trim().toLowerCase()}),
          )
          .timeout(const Duration(seconds: 45));
      final body = _decodeBody(response);
      if (response.statusCode == 200) return body;
      return _responseError(response, 'Could not request a password reset.');
    } catch (error) {
      return _requestFailure('request a password reset', error);
    }
  }

  static Future<Map<String, dynamic>> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  }) async {
    if (newPassword.length < 10) {
      return {
        'success': false,
        'message': 'Password must be at least 10 characters.',
      };
    }
    try {
      final response = await client
          .post(
            Uri.parse('$_baseUrl/auth/password/reset'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'email': email.trim().toLowerCase(),
              'code': code.trim(),
              'new_password': newPassword,
            }),
          )
          .timeout(const Duration(seconds: 45));
      final body = _decodeBody(response);
      if (response.statusCode == 200) return body;
      return _responseError(response, 'Could not reset your password.');
    } catch (error) {
      return _requestFailure('reset your password', error);
    }
  }

  static Future<Map<String, dynamic>> changePassword({
    String? currentPassword,
    required String newPassword,
  }) async {
    if (newPassword.length < 10) {
      return {
        'success': false,
        'message': 'Password must be at least 10 characters.',
      };
    }
    try {
      final token = await getToken();
      if (token.isEmpty) {
        return {
          'success': false,
          'message': 'Your session has expired. Sign in again.',
        };
      }
      final response = await client
          .post(
            Uri.parse('$_baseUrl/auth/password/change'),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
            },
            body: jsonEncode({
              if (currentPassword != null && currentPassword.isNotEmpty)
                'current_password': currentPassword,
              'new_password': newPassword,
            }),
          )
          .timeout(const Duration(seconds: 45));
      final body = _decodeBody(response);
      if (response.statusCode == 200) return body;
      return _responseError(response, 'Could not change your password.');
    } catch (error) {
      return _requestFailure('change your password', error);
    }
  }

  static Future<Map<String, dynamic>> _acceptSession(
    Map<String, dynamic> body,
  ) async {
    final host = body['host'] as Map<String, dynamic>? ?? {};
    final token = body['token'] as String?;
    final orgId = body['organization_id'] as String?;
    if (body['success'] != true ||
        token == null ||
        token.isEmpty ||
        orgId == null ||
        orgId.isEmpty) {
      return {
        'success': false,
        'message':
            'The server did not issue a valid session. Please sign in again.',
      };
    }
    await _saveSession(
      email: host['email']?.toString() ?? '',
      name: host['full_name']?.toString() ?? 'Host',
      phone: host['phone']?.toString(),
      token: token,
      orgId: orgId,
      lastLoginAt: host['last_login_at']?.toString(),
      isVerified: host['is_verified'] == true,
      isSuperAdmin: host['is_super_admin'] == true,
      role: host['role']?.toString() ?? 'owner',
      avatarUrl: host['avatar_url']?.toString(),
    );
    _rememberTourProfile(host);
    return body;
  }

  static Future<Map<String, dynamic>> sendVerification(
    String email,
    String password,
  ) async {
    try {
      final response = await http
          .post(
            Uri.parse('$_baseUrl/auth/verification/send'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'email': email.trim().toLowerCase(),
              'password': password,
            }),
          )
          .timeout(const Duration(seconds: 45));
      final body = _decodeBody(response);
      if (response.statusCode == 200) return body;
      return _responseError(response, 'Could not send a confirmation code.');
    } catch (error) {
      return _requestFailure('send a confirmation code', error);
    }
  }

  static Future<Map<String, dynamic>> verifyEmail(
    String email,
    String code,
  ) async {
    try {
      final response = await http
          .post(
            Uri.parse('$_baseUrl/auth/verification/verify'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'email': email.trim().toLowerCase(),
              'code': code,
            }),
          )
          .timeout(const Duration(seconds: 45));
      final body = _decodeBody(response);
      if (response.statusCode == 200) return await _acceptSession(body);
      return _responseError(response, 'Could not confirm your email.');
    } catch (error) {
      return _requestFailure('confirm your email', error);
    }
  }

  static Future<SessionValidation> validateSession() async {
    final prefs = await SharedPreferences.getInstance();
    final token = await getToken();
    if (token.isEmpty ||
        token.startsWith('local-') ||
        token == 'offline-token') {
      await logout();
      return SessionValidation.invalid;
    }
    try {
      // Retry only the read-only session lookup while a sleeping API starts.
      Future<http.Response> lookup(int seconds) => client
          .get(
            Uri.parse('$_baseUrl/auth/me'),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
            },
          )
          .timeout(Duration(seconds: seconds));

      http.Response? first;
      try {
        first = await lookup(30);
      } on TimeoutException {
        // Allow one more attempt without clearing the stored session.
      }
      if (first == null || const {502, 503, 504}.contains(first.statusCode)) {
        await Future<void>.delayed(const Duration(seconds: 1));
        if (await getToken() != token) return SessionValidation.unavailable;
        first = await lookup(45);
      }
      final response = first;
      if (await getToken() != token) return SessionValidation.unavailable;
      if (response.statusCode == 200) {
        final host = _decodeBody(response);
        if (host['id'] is! String ||
            host['email'] is! String ||
            host['organization_id'] is! String ||
            host['is_active'] != true) {
          return SessionValidation.unavailable;
        }
        await _saveSession(
          email: host['email'] ?? '',
          name: host['full_name'] ?? 'Host',
          phone: host['phone'],
          token: token,
          orgId:
              host['organization_id'] ??
              prefs.getString(_keyOrgId) ??
              _defaultOrgId,
          lastLoginAt: host['last_login_at']?.toString(),
          isVerified: host['is_verified'] == true,
          isSuperAdmin: host['is_super_admin'] == true,
          role: host['role']?.toString() ?? 'owner',
          avatarUrl: host['avatar_url']?.toString(),
        );
        _rememberTourProfile(host);
        return SessionValidation.valid;
      }
      if (response.statusCode == 401 || response.statusCode == 403) {
        await logout();
        return SessionValidation.invalid;
      }
      return SessionValidation.unavailable;
    } catch (_) {
      return SessionValidation.unavailable;
    }
  }

  static Future<void> _saveSession({
    required String email,
    required String name,
    String? phone,
    required String token,
    required String orgId,
    String? lastLoginAt,
    bool? isVerified,
    bool? isSuperAdmin,
    String? avatarUrl,
    required String role,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyToken);
    await _secureStorage.write(key: _keyToken, value: token);
    await Future.wait([
      _secureStorage.write(key: _keyEmail, value: email),
      _secureStorage.write(key: _keyName, value: name),
      _secureStorage.write(key: _keyPhone, value: phone ?? ''),
      prefs.remove(_keyEmail),
      prefs.remove(_keyName),
      prefs.remove(_keyPhone),
      prefs.setBool(_keyLoggedIn, true),
      prefs.setString(_keyTimestamp, DateTime.now().toIso8601String()),
      prefs.setString(_keyOrgId, orgId),
      prefs.setString(_keyRole, role.toLowerCase()),
      if (lastLoginAt != null) prefs.setString(_keyLastLogin, lastLoginAt),
      if (isVerified != null) prefs.setBool(_keyVerified, isVerified),
      if (isSuperAdmin != null) prefs.setBool(_keySuperAdmin, isSuperAdmin),
    ]);
    await ApiService.loadSession();
    if (ApiService.authToken == token) {
      ApiService.profileAvatar.value = ApiService.mediaUrl(avatarUrl);
    }
  }

  static Future<bool> isStaff() async {
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getString(_keyRole) ?? 'owner') != 'owner';
  }

  static Future<bool> isSuperAdmin() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keySuperAdmin) ?? false;
  }

  static Future<void> logout() async {
    tourProfile = null;
    final prefs = await SharedPreferences.getInstance();
    final token = await getToken();
    if (token.isNotEmpty &&
        !token.startsWith('local-') &&
        token != 'offline-token') {
      try {
        await client
            .post(
              Uri.parse('$_baseUrl/auth/logout'),
              headers: {
                'Content-Type': 'application/json',
                'Authorization': 'Bearer $token',
              },
            )
            .timeout(const Duration(seconds: 8));
      } catch (_) {}
    }
    await _secureStorage.delete(key: _keyToken);
    await Future.wait([
      _secureStorage.delete(key: _keyEmail),
      _secureStorage.delete(key: _keyName),
      _secureStorage.delete(key: _keyPhone),
      prefs.remove(_keyEmail),
      prefs.remove(_keyName),
      prefs.remove(_keyPhone),
      prefs.remove(_keyLoggedIn),
      prefs.remove(_keyTimestamp),
      prefs.remove(_keyToken),
      prefs.remove(_keyOrgId),
      prefs.remove(_keyLastLogin),
      prefs.remove(_keyVerified),
      prefs.remove(_keySuperAdmin),
      prefs.remove(_keyRole),
    ]);
    await ApiService.loadSession();
  }

  static Future<bool> isLoggedIn() async {
    final token = await getToken();
    return token.isNotEmpty;
  }

  static Future<String> getToken() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(
      _keyToken,
    ); // Old insecure sessions require a fresh sign-in.
    try {
      return await _secureStorage.read(key: _keyToken) ?? '';
    } catch (_) {
      return '';
    }
  }

  static Future<String> getHostName() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyName);
    return await _secureStorage.read(key: _keyName) ?? 'Host';
  }

  static Future<String> getHostEmail() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyEmail);
    return await _secureStorage.read(key: _keyEmail) ?? '';
  }

  static Future<String> getHostPhone() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyPhone);
    return await _secureStorage.read(key: _keyPhone) ?? '';
  }

  static Future<String> getHostOrgId() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyOrgId) ?? _defaultOrgId;
  }

  static Future<String> getLastLoginAt() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyLastLogin) ?? '';
  }

  static Future<bool> isVerified() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyVerified) ?? false;
  }

  static Future<Map<String, dynamic>> updateProfile({
    String? fullName,
    String? phone,
    String? email,
    String? themePreference,
  }) async {
    final token = await getToken();
    try {
      final response = await http
          .patch(
            Uri.parse('$_baseUrl/auth/profile'),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
            },
            body: jsonEncode({
              if (fullName != null) 'full_name': fullName.trim(),
              if (phone != null) 'phone': phone.trim(),
              if (email != null) 'email': email.trim(),
              'theme_preference': ?themePreference,
            }),
          )
          .timeout(const Duration(seconds: 15));
      final body = _decodeBody(response);
      if (response.statusCode == 200) {
        final prefs = await SharedPreferences.getInstance();
        await Future.wait([
          if (body['full_name'] != null)
            _secureStorage.write(key: _keyName, value: body['full_name']),
          _secureStorage.write(key: _keyPhone, value: body['phone'] ?? ''),
          if (body['email'] != null)
            _secureStorage.write(key: _keyEmail, value: body['email']),
          prefs.setBool(_keyVerified, body['is_verified'] == true),
        ]);
        await ApiService.loadSession();
        return {'success': true, 'host': body};
      }
      return {
        'success': false,
        'message': body['detail'] ?? 'Could not update profile.',
      };
    } catch (error) {
      return _requestFailure('update your profile', error);
    }
  }
}
