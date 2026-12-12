import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ginata_app/services/auth_service.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const storageChannel = MethodChannel(
    'plugins.it_nomads.com/flutter_secure_storage',
  );
  final secureValues = <String, String>{};

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    secureValues.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(storageChannel, (call) async {
          final arguments = Map<String, dynamic>.from(call.arguments as Map);
          switch (call.method) {
            case 'read':
              return secureValues[arguments['key']];
            case 'write':
              secureValues[arguments['key'] as String] =
                  arguments['value'] as String;
              return null;
            case 'delete':
              secureValues.remove(arguments['key']);
              return null;
            case 'deleteAll':
              secureValues.clear();
              return null;
            default:
              return null;
          }
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(storageChannel, null);
  });

  test('PKCE challenge uses SHA-256 and base64url without padding', () {
    expect(
      AuthService.createGoogleCodeChallenge(
        'dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk',
      ),
      'E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM',
    );
  });

  test('web redirect removes empty query and fragment delimiters', () {
    expect(
      AuthService.googleWebRedirectUri(
        Uri.parse('https://ginata-application.pages.dev/'),
      ),
      'https://ginata-application.pages.dev/app/',
    );
    expect(
      AuthService.googleWebRedirectUri(
        Uri.parse(
          'https://ginata-application.pages.dev/app/?mode=signup#section',
        ),
      ),
      'https://ginata-application.pages.dev/app/',
    );
  });

  test(
    'preview and non-local domains use the permanent production callback',
    () {
      for (final url in [
        'https://123159d9.ginata-application.pages.dev/?mode=signup',
        'https://latest.ginata-application.pages.dev/app/?code=old',
        'https://ginata-application.pages.dev/app',
      ]) {
        expect(
          AuthService.googleWebRedirectUri(Uri.parse(url)),
          AuthService.productionGoogleRedirectUri,
        );
      }
      expect(
        AuthService.googleWebRedirectUri(
          Uri.parse('http://localhost:3000/app/?mode=signup'),
        ),
        'http://localhost:3000/app/',
      );
    },
  );

  test(
    'callback without the original verifier reports a restart, not success',
    () async {
      final result = await AuthService.handleGoogleCallback(
        Uri.parse('${AuthService.productionGoogleRedirectUri}?code=orphaned'),
      );
      expect(result?['success'], isFalse);
      expect(result?['message'], contains('start again'));
      expect(await AuthService.getToken(), isEmpty);
    },
  );

  test('Google callback exchanges PKCE code for a Ginata session', () async {
    final requests = <http.Request>[];
    final client = MockClient((request) async {
      requests.add(request);
      if (request.url.path.endsWith('/auth/google/authorize-url')) {
        return _json({
          'url': 'https://supabase.example.test/auth/v1/authorize',
        });
      }
      if (request.url.path.endsWith('/auth/google')) {
        return _json({
          'success': true,
          'token': 'ginata-session-token',
          'organization_id': 'organization-1',
          'host': {
            'email': 'host@example.com',
            'full_name': 'Test Host',
            'is_verified': true,
          },
        });
      }
      if (request.url.path.endsWith('/auth/me')) {
        expect(request.headers['authorization'], 'Bearer ginata-session-token');
        return _json({
          'id': 'host-1',
          'email': 'host@example.com',
          'full_name': 'Test Host',
          'organization_id': 'organization-1',
          'is_active': true,
          'is_verified': true,
        });
      }
      return http.Response('Not found', 404);
    });
    final previousClient = AuthService.client;
    AuthService.client = client;
    addTearDown(() {
      AuthService.client = previousClient;
      client.close();
    });

    final started = await AuthService.beginGoogleSignIn(
      redirectUri: 'https://ginata.example.test/',
    );
    expect(started['success'], isTrue);
    expect(started['url'], startsWith('https://'));

    expect(requests, hasLength(1));
    expect(requests.single.url.path, '/api/v1/auth/google/authorize-url');
    final authorizeBody =
        jsonDecode(requests.single.body) as Map<String, dynamic>;
    expect(authorizeBody['redirect_to'], 'https://ginata.example.test/');

    final callback = await AuthService.handleGoogleCallback(
      Uri.parse('https://ginata.example.test/?code=supabase-auth-code'),
    );
    expect(callback?['success'], isTrue);

    final exchangeBody = jsonDecode(requests[1].body) as Map<String, dynamic>;
    expect(exchangeBody['code'], 'supabase-auth-code');
    final verifier = exchangeBody['code_verifier'] as String;
    expect(verifier, matches(RegExp(r'^[A-Za-z0-9_-]{43}$')));
    expect(
      AuthService.createGoogleCodeChallenge(verifier),
      authorizeBody['code_challenge'],
    );
    expect(await AuthService.getToken(), 'ginata-session-token');
    expect(await AuthService.validateSession(), SessionValidation.valid);
  });

  for (final sessionChanged in [false, true]) {
    test(
      'Google linking stays bound to the original host session ($sessionChanged)',
      () async {
        final requests = <http.Request>[];
        final previousClient = AuthService.client;
        final client = MockClient((request) async {
          requests.add(request);
          if (request.url.path.endsWith('/authorize-url')) {
            return _json({
              'url': 'https://supabase.example.test/auth/v1/authorize',
            });
          }
          expect(request.url.path, '/api/v1/auth/google/link');
          expect(request.headers['authorization'], 'Bearer original-session');
          return _json({'success': true, 'google_email': 'host@example.com'});
        });
        AuthService.client = client;
        addTearDown(() {
          AuthService.client = previousClient;
          client.close();
        });

        secureValues['auth_token'] = 'original-session';
        final started = await AuthService.beginGoogleSignIn(
          redirectUri: AuthService.androidGoogleRedirectUri,
          linkAccount: true,
        );
        expect(started['success'], isTrue);

        if (sessionChanged) secureValues['auth_token'] = 'replacement-session';
        final callback = await AuthService.handleGoogleCallback(
          Uri.parse('${AuthService.androidGoogleRedirectUri}?code=google-code'),
        );
        expect(callback?['link_account'], isTrue);
        expect(callback?['success'], !sessionChanged);
        expect(requests, hasLength(sessionChanged ? 1 : 2));
        expect(
          await AuthService.getToken(),
          sessionChanged ? 'replacement-session' : 'original-session',
        );
      },
    );
  }

  test(
    'admin Google callbacks keep the canonical callback and request admin-only access',
    () async {
      final previousClient = AuthService.client;
      AuthService.client = MockClient((request) async {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        if (request.url.path.endsWith('/authorize-url')) {
          expect(body['redirect_to'], AuthService.productionGoogleRedirectUri);
          return _json({
            'url': 'https://supabase.example.test/auth/v1/authorize',
          });
        }
        expect(body['admin_console'], true);
        return _json({
          'detail': 'Choose your linked Super Admin Google account.',
        }, status: 403);
      });
      addTearDown(() => AuthService.client = previousClient);
      const redirect = AuthService.productionGoogleRedirectUri;
      await AuthService.beginGoogleSignIn(
        redirectUri: redirect,
        adminConsole: true,
      );
      final callback = Uri.parse('$redirect?code=admin-code');
      expect(await AuthService.isAdminGoogleCallback(callback), isTrue);
      expect(
        await AuthService.handleGoogleCallback(callback),
        containsPair('success', false),
      );
      expect(await AuthService.isAdminGoogleCallback(callback), isFalse);
    },
  );

  test(
    'Google cancellation is reported and does not exchange a code',
    () async {
      final requests = <http.Request>[];
      final client = MockClient((request) async {
        requests.add(request);
        if (request.url.path.endsWith('/auth/google/authorize-url')) {
          return _json({
            'url': 'https://supabase.example.test/auth/v1/authorize',
          });
        }
        return http.Response('Unexpected request', 500);
      });
      final previousClient = AuthService.client;
      AuthService.client = client;
      addTearDown(() {
        AuthService.client = previousClient;
        client.close();
      });

      await AuthService.beginGoogleSignIn(
        redirectUri: AuthService.androidGoogleRedirectUri,
      );
      final result = await AuthService.handleGoogleCallback(
        Uri.parse(
          '${AuthService.androidGoogleRedirectUri}?error=access_denied',
        ),
      );

      expect(result?['success'], isFalse);
      expect(result?['message'], 'Google sign-in was cancelled.');
      expect(requests, hasLength(1));
    },
  );

  test(
    'untrusted callback is rejected without consuming the original attempt',
    () async {
      final requests = <http.Request>[];
      final client = MockClient((request) async {
        requests.add(request);
        if (request.url.path.endsWith('/auth/google/authorize-url')) {
          return _json({
            'url': 'https://supabase.example.test/auth/v1/authorize',
          });
        }
        if (request.url.path.endsWith('/auth/google')) {
          return _json({
            'detail': 'Google sign-in expired or was rejected.',
          }, status: 400);
        }
        return http.Response('Unexpected request', 500);
      });
      final previousClient = AuthService.client;
      AuthService.client = client;
      addTearDown(() {
        AuthService.client = previousClient;
        client.close();
      });

      await AuthService.beginGoogleSignIn(
        redirectUri: 'https://ginata.example.test/',
      );
      final untrusted = await AuthService.handleGoogleCallback(
        Uri.parse('https://attacker.example.test/?code=untrusted'),
      );
      expect(untrusted?['success'], isFalse);
      expect(requests, hasLength(1));
      final result = await AuthService.handleGoogleCallback(
        Uri.parse('https://ginata.example.test/?code=expired-code'),
      );
      expect(result?['success'], isFalse);
      expect(result?['message'], 'Google sign-in expired or was rejected.');
      expect(requests, hasLength(2));
      expect(await AuthService.getToken(), isEmpty);
    },
  );
}

http.Response _json(Map<String, dynamic> body, {int status = 200}) =>
    http.Response(
      jsonEncode(body),
      status,
      headers: {'content-type': 'application/json'},
    );
