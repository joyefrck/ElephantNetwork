import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:fl_clash/common/http.dart';
import 'package:fl_clash/state.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dio/dio.dart';
import 'package:fl_clash/features/account/account.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:url_launcher/url_launcher.dart';

void main() {
  group('session recovery', () {
    const email = 'a@example.invalid';
    const ok = {
      'data': {'email': email},
    };
    const forbidden = XboardApiException(statusCode: 403);
    late XboardSessionStore store;
    late _FakeManagedProfileGateway gateway;
    late _FakeTransport transport;
    XboardSessionCoordinator create({
      XboardApi? api,
      Future<String> Function()? resolve,
    }) => XboardSessionCoordinator(
      store: store,
      api: api ?? XboardApi(transport: transport),
      managedProfile: gateway,
      resolveDomain: resolve,
    );
    setUp(() async {
      store = XboardSessionStore(
        secureStore: _MemorySecureStore(),
        legacyStore: _MemoryLegacyStore(null),
      );
      await store.saveSession('fixture', email);
      gateway = _FakeManagedProfileGateway();
      transport = _FakeTransport({
        XboardConfig.userInfoPath: ok,
        XboardConfig.loginPath: {
          'data': {'auth_data': 'fixture'},
        },
      });
    });
    test('subscription rejection requires identity confirmation', () async {
      final c = create();
      expect(await c.restore(), true);
      transport.responses[XboardConfig.subscribeInfoPath] = forbidden;
      expect(await c.syncManagedProfile(maxRetries: 3), false);
      expect(c.state.isAuthenticated, true);
      expect(gateway.removed, false);
      expect(await store.readToken(), isNotNull);
      transport.responses[XboardConfig.userInfoPath] = forbidden;
      await c.syncManagedProfile();
      expect(c.state.isAuthenticated, false);
      expect(gateway.removed, true);
    });
    test(
      'business 403 clears session but an unrelated denial keeps it',
      () async {
        final resolver = XboardDomainResolver(
          transport: _FakeDomainTransport(config: {}, healthyHosts: {}),
          store: _MemoryDomainStore(),
          hasNetworkConnection: () async => true,
        );
        var message = 'Request blocked';
        final dio = Dio()
          ..httpClientAdapter = _ResponseAdapter(
            (_) => _jsonResponse({
              'status': 'fail',
              'message': message,
            }, status: 403),
          );
        final c = create(
          api: XboardApi(
            transport: DioXboardTransport(dio: dio, domainResolver: resolver),
          ),
        );
        expect(await c.restore(), isFalse);
        expect(c.state.status, XboardSessionStatus.unavailable);
        expect(await store.readToken(), isNotNull);
        message = '未登录或登陆已过期';
        expect(await c.restore(), isFalse);
        expect(c.state.status, XboardSessionStatus.unauthenticated);
        expect(await store.readToken(), isNull);
        expect(gateway.removed, isTrue);
      },
    );

    test(
      'revocation rejects ambiguous sessions and never targets a different device',
      () async {
        final c = create();
        expect(await c.restore(), isTrue);
        transport.responses[XboardConfig.sessionsPath] = {
          'data': [
            {'id': '11', 'is_current': true},
            {'id': '22', 'is_current': true},
          ],
        };
        await c.logout();
        expect(
          transport.requests.where(
            (r) => r.path == XboardConfig.revokeSessionPath,
          ),
          isEmpty,
        );
        expect(await store.readToken(), isNull);
        expect((c.state.error as XboardApiException).message, 'revoke_failed');
      },
    );

    test('runtime failure retains the session for startup retry', () async {
      final c = create();
      expect(await c.restore(), isTrue);
      c.runtimeFailed('stale');
      expect(c.state.isAuthenticated, isTrue);
      c.runtimeFailed('fixture');
      expect(c.state.status, XboardSessionStatus.unavailable);
      expect(await store.readToken(), 'fixture');
      expect(await c.restore(), isTrue);
      expect(gateway.removed, isFalse);
    });

    test('account mismatch cannot replace a saved session', () async {
      final c = create();
      transport.responses[XboardConfig.loginPath] = {
        'data': {'auth_data': 'other'},
      };
      expect(await c.login('other@example.invalid', 'fixture'), isFalse);
      expect(c.state.isAuthenticated, isFalse);
      expect(await store.readToken(), 'fixture');
      expect(await store.readEmail(), email);
    });

    test(
      'login distinguishes captcha, suspended account and incorrect password without retrying server errors',
      () async {
        final resolver = XboardDomainResolver(
          transport: _FakeDomainTransport(config: {}, healthyHosts: {}),
          store: _MemoryDomainStore(),
          hasNetworkConnection: () async => true,
        );
        for (final item in [
          ('验证码有误', 400, 'captcha_required'),
          ('该账户已被停止使用', 400, 'account_suspended'),
          ('Incorrect email or password', 400, 'invalid_credentials'),
          ('unknown', 400, 'request_failed'),
          ('Busy', 502, 'server_unavailable'),
        ]) {
          var calls = 0;
          final dio = Dio()
            ..httpClientAdapter = _ResponseAdapter((_) {
              calls++;
              return _jsonResponse({
                'status': 'fail',
                'message': item.$1,
              }, status: item.$2);
            });
          final api = XboardApi(
            transport: DioXboardTransport(dio: dio, domainResolver: resolver),
          );
          await expectLater(
            api.login(email, 'fixture'),
            throwsA(
              isA<XboardApiException>().having(
                (e) => e.message,
                'reason',
                item.$3,
              ),
            ),
          );
          expect(calls, 1);
        }
      },
    );

    test(
      'interactive challenge result is sent only in the configured field',
      () async {
        final api = XboardApi(transport: transport);
        for (final scheme in [
          ('turnstile', 'turnstile_site_key', 'turnstile_token'),
          ('recaptcha', 'recaptcha_site_key', 'recaptcha_data'),
          ('recaptcha-v3', 'recaptcha_v3_site_key', 'recaptcha_v3_token'),
        ]) {
          transport.responses['/api/v1/guest/comm/config'] = {
            'data': {'captcha_type': scheme.$1, scheme.$2: 'public-fixture'},
          };
          final challenge = await api.loginChallenge('https://fixture.invalid');
          await api.login(
            email,
            'fixture',
            verification: (field: challenge.field, value: 'test-response'),
          );
          expect(transport.requests.last.data, {
            'email': email,
            'password': 'fixture',
            scheme.$3: 'test-response',
          });
        }
      },
    );

    test(
      'logs discard URL credentials, paths, fragments, cookies and JSON secrets',
      () {
        for (final value in [
          'https://marker@foo.invalid/s/marker?x=marker#/login?verify=marker',
          'Authorization: Bearer Bearer marker',
          '{"password":"two words marker"}',
          'cookie: session=marker',
          'https://example.invalid/app#/login?verify=marker',
        ]) {
          expect(XboardRedaction.text(value), isNot(contains('marker')));
        }
      },
    );
    test('logout guard survives failed deletion and restart', () async {
      SharedPreferences.setMockInitialValues({});
      final secure = _BrokenDelete();
      store = XboardSessionStore(secureStore: secure);
      await store.saveSession('fixture', email);
      final c = create();
      await c.restore();
      await c.logout();
      expect(c.state.isAuthenticated, false);
      expect(c.state.error, isA<XboardApiException>());
      store = XboardSessionStore(secureStore: secure);
      expect(await create().restore(), false);
    });
    test(
      'failed account switch preserves previous credential and email',
      () async {
        final c = create();
        transport.responses[XboardConfig.userInfoPath] =
            const XboardApiException(statusCode: 503);
        expect(await c.restore(), false);
        expect(c.state.error, isNotNull);
        transport.responses[XboardConfig.loginPath] = const XboardApiException(
          statusCode: 400,
        );
        expect(await c.login('b@example.invalid', 'fixture'), false);
        expect(await store.readEmail(), email);
        expect(await store.readToken(), 'fixture');
        transport.responses[XboardConfig.userInfoPath] = ok;
        final next = create();
        expect(await next.restore(), true);
        expect(next.state.session!.account.email, email);
        expect(await store.readEmail(), email);
      },
    );
    test('restore fails closed on missing identity', () async {
      transport.responses[XboardConfig.userInfoPath] = {
        'data': <String, dynamic>{},
      };
      final c = create();
      expect(await c.restore(), false);
      expect(c.state.session, isNull);
    });
    test('two simultaneous submissions send one login', () async {
      final c = create();
      await Future.wait([c.login(email, 'fixture'), c.login(email, 'fixture')]);
      expect(
        transport.requests
            .where((r) => r.path == XboardConfig.loginPath)
            .length,
        1,
      );
    });
    testWidgets('logout cancels pending preparation', (tester) async {
      final slow = _SlowPrepare();
      gateway = slow;
      final c = create();
      await c.restore();
      slow.hang = true;
      final sync = c.syncManagedProfile();
      await tester.pump();
      var done = false;
      final logout = c.logout().then((_) {
        done = true;
      });
      await tester.pump(const Duration(minutes: 2));
      expect(done, true);
      expect(c.state.isAuthenticated, false);
      slow.pending.complete();
      await sync;
      await logout;
    });
    testWidgets('unresponsive resolver times out and cannot reactivate', (
      tester,
    ) async {
      final gate = Completer<String>();
      final c = create(resolve: () => gate.future);
      final task = c.restore();
      await tester.pump();
      await tester.pump(const Duration(minutes: 2));
      expect(c.state.status, XboardSessionStatus.unavailable);
      gate.complete('https://fixture.invalid');
      expect(await task, false);
      expect(c.state.isAuthenticated, false);
    });
    test('gateway HTML 403 preserves credentials for retry', () async {
      final resolver = XboardDomainResolver(
        transport: _FakeDomainTransport(config: {}, healthyHosts: {}),
        store: _MemoryDomainStore(),
        hasNetworkConnection: () async => true,
      );
      final dio = Dio(BaseOptions(validateStatus: (s) => s != null && s < 500))
        ..httpClientAdapter = _ResponseAdapter(
          (o) => ResponseBody.fromString(
            '<html>Denied</html>',
            403,
            headers: {
              'content-type': ['text/html'],
            },
          ),
        );
      final c = create(
        api: XboardApi(
          transport: DioXboardTransport(dio: dio, domainResolver: resolver),
        ),
      );
      expect(await c.restore(), false);
      expect(await store.readToken(), isNotNull);
      expect(gateway.removed, false);
    });
    test('authorization has exactly one bearer prefix', () async {
      final resolver = XboardDomainResolver(
        transport: _FakeDomainTransport(config: {}, healthyHosts: {}),
        store: _MemoryDomainStore(),
        hasNetworkConnection: () async => true,
      );
      String? header;
      final dio = Dio()
        ..httpClientAdapter = _ResponseAdapter((o) {
          if (o.uri.path == XboardConfig.loginPath) {
            return _jsonResponse({
              'data': {'auth_data': 'Bearer fixture'},
            });
          }
          header = o.headers['Authorization'] as String?;
          return _jsonResponse(ok);
        });
      final c = create(
        api: XboardApi(
          transport: DioXboardTransport(dio: dio, domainResolver: resolver),
        ),
      );
      expect(await c.login(email, 'fixture'), true);
      expect(header, 'Bearer fixture');
    });
    test('login joins forced domain detection', () async {
      final gate = Completer<bool>();
      var second = false;
      final resolver = XboardDomainResolver(
        transport: _AsyncProbeDomainTransport(
          config: {
            'domains': [
              {'url': 'https://first.invalid'},
              {'url': 'https://second.invalid'},
            ],
          },
          onProbe: (uri) async => second
              ? (uri.host == 'second.invalid' ? await gate.future : false)
              : uri.host == 'first.invalid',
        ),
        store: _MemoryDomainStore(),
        hasNetworkConnection: () async => true,
      );
      expect(await resolver.resolve(), 'https://first.invalid');
      second = true;
      final task = resolver.resolve(force: true);
      await pumpEventQueue();
      expect(resolver.state.isResolving, true);
      final joined = resolver.resolve();
      gate.complete(true);
      expect(await joined, 'https://second.invalid');
      expect(await task, 'https://second.invalid');
    });
    test('proxy log does not include subscription path', () {
      final container = ProviderContainer();
      globalState.container = container;
      addTearDown(container.dispose);
      final previous = debugPrint;
      var logged = false;
      try {
        debugPrint = (message, {wrapWidth}) {
          logged = message?.contains('fixtureMarker') ?? false;
        };
        FlClashHttpOverrides.handleFindProxy(
          Uri.https('example.invalid', '/s/fixtureMarker'),
        );
        expect(logged, false);
      } finally {
        debugPrint = previous;
      }
    });
    test('logout revokes only the current device', () async {
      final c = create();
      await c.restore();
      transport.responses[XboardConfig.sessionsPath] = {
        'data': [
          {'id': '11', 'is_current': false},
          {'id': '22', 'is_current': true},
        ],
      };
      transport.responses[XboardConfig.revokeSessionPath] = {'data': true};
      transport.requests.clear();
      await c.logout();
      expect(transport.requests.map((r) => r.path), [
        XboardConfig.sessionsPath,
        XboardConfig.revokeSessionPath,
      ]);
      expect(transport.requests.last.data, {'session_id': 22});
      expect(c.state.error, isNull);
      expect(await store.readToken(), isNull);
    });
    test('login isolates profiles before returning', () async {
      final c = create();
      await c.login(email, 'fixture');
      expect(c.state.isAuthenticated, true);
      expect(gateway.preparedAccount?.accountId, email);
    });
    test('account GET uses healthy backup after 502', () async {
      final resolver = XboardDomainResolver(
        transport: _FakeDomainTransport(
          config: {
            'domains': [
              {'url': 'https://first.invalid'},
              {'url': 'https://second.invalid'},
            ],
          },
          healthyHosts: {'first.invalid', 'second.invalid'},
        ),
        store: _MemoryDomainStore(),
        hasNetworkConnection: () async => true,
      );
      await resolver.resolve();
      await pumpEventQueue();
      expect(resolver.healthyBaseUrls.length, 2);
      final requests = <String>[];
      final dio = Dio(BaseOptions(validateStatus: (s) => s != null && s < 500))
        ..httpClientAdapter = _ResponseAdapter((o) {
          requests.add(o.uri.host);
          if (requests.length == 1) return ResponseBody.fromString('Busy', 502);
          return _jsonResponse(ok);
        });
      final c = create(
        api: XboardApi(
          transport: DioXboardTransport(dio: dio, domainResolver: resolver),
        ),
      );
      expect(await c.restore(), true);
      expect(requests.toSet().length, 2);
      expect(c.state.error, isNull);
      expect(await store.readToken(), isNotNull);
    });
  });

  group('XboardApi', () {
    test('logs in and requests account with bearer token', () async {
      final transport = _FakeTransport({
        XboardConfig.loginPath: {
          'status': 'success',
          'data': {'auth_data': 'secret-token'},
        },
        XboardConfig.userInfoPath: {
          'status': 'success',
          'data': {
            'email': 'user@example.com',
            'balance': 1234,
            'active_product_name': '标准月付套餐',
            'active_product_type': 'plan',
            'has_active_plan': true,
            'u': 100,
            'd': 200,
            'transfer_enable': 1000,
            'plan_transfer_enable': 800,
            'traffic_package_remaining': 100,
            'effective_transfer_enable': 900,
          },
        },
      });
      final api = XboardApi(transport: transport);

      final token = await api.login(' user@example.com ', 'password');
      final account = await api.account(token);

      expect(token, 'secret-token');
      expect(account.accountId, 'user@example.com');
      expect(account.activeProductName, '标准月付套餐');
      expect(account.planUsedTraffic, 300);
      expect(account.planRemainingTraffic, 500);
      expect(account.effectiveRemainingTraffic, 600);
      expect(transport.requests[0].data, {
        'email': 'user@example.com',
        'password': 'password',
      });
      expect(transport.requests[1].token, 'secret-token');
    });

    test(
      'uses the effective product name without falling back to an old plan',
      () {
        final package = XboardAccount.fromJson({
          'has_active_plan': false,
          'active_product_type': 'traffic_package',
          'active_product_name': '  独立流量包 180G  ',
          'plan_id': 10,
          'expired_at': 1,
        });
        expect(package.activeProductName, '独立流量包 180G');
        for (final name in [null, '', '   ']) {
          final expired = XboardAccount.fromJson({
            'has_active_plan': false,
            'active_product_type': 'none',
            'active_product_name': name,
            'plan_id': 10,
            'expired_at': 1,
          });
          expect(expired.activeProductName, isNull);
        }
      },
    );

    test('managed subscription requests the Mihomo renderer', () async {
      final api = XboardApi(
        transport: _FakeTransport({
          XboardConfig.subscribeInfoPath: {
            'data': {
              'subscribe_url':
                  'https://example.com/api/v1/client/subscribe?token=secret&flag=flclash',
            },
          },
        }),
      );

      final uri = await api.managedSubscription('auth-token');

      expect(uri.queryParameters['token'], 'secret');
      expect(uri.queryParameters['flag'], 'meta');
    });

    test('managed subscription rejects an insecure URL', () async {
      final api = XboardApi(
        transport: _FakeTransport({
          XboardConfig.subscribeInfoPath: {
            'data': {
              'subscribe_url': 'http://example.com/subscribe?token=secret',
            },
          },
        }),
      );

      await expectLater(
        api.managedSubscription('auth-token'),
        throwsA(isA<XboardApiException>()),
      );
    });

    test('quick-login URL must be HTTPS', () async {
      final api = XboardApi(
        transport: _FakeTransport({
          XboardConfig.quickLoginPath: {'data': 'http://example.com/app#/plan'},
        }),
      );

      await expectLater(
        api.quickLogin('token', '/app#/plan'),
        throwsA(isA<XboardApiException>()),
      );
    });

    for (final redirect in ['plan', 'order', 'ticket']) {
      test(
        'quick login for $redirect keeps the working API origin and skips the homepage',
        () async {
          final resolver = XboardDomainResolver(
            transport: _FakeDomainTransport(
              config: {
                'domains': [
                  {'url': 'https://working.example:8443', 'weight': 10},
                ],
              },
              healthyHosts: {'working.example'},
            ),
            store: _MemoryDomainStore(),
          );
          final dio = Dio()
            ..httpClientAdapter = _ResponseAdapter((options) {
              expect(options.uri.host, 'working.example');
              expect(options.data, {'redirect': redirect});
              return _jsonResponse({
                'data':
                    'https://slow.example/#/login?verify=one-time-code&redirect=$redirect',
              });
            });
          final api = XboardApi(
            transport: DioXboardTransport(dio: dio, domainResolver: resolver),
          );

          expect(
            await api.quickLogin('token', redirect),
            Uri.parse(
              'https://working.example:8443/app#/login?verify=one-time-code&redirect=$redirect',
            ),
          );
        },
      );
    }

    test(
      'quick login preserves an explicit application path and encoded grant',
      () async {
        final api = XboardApi(
          transport: _FakeTransport({
            XboardConfig.quickLoginPath: {
              'data':
                  'https://active.example/custom/app?lang=en#/login?verify=a%2Bb&redirect=ticket',
            },
          }),
        );

        expect(
          (await api.quickLogin('token', 'ticket')).toString(),
          'https://active.example/custom/app?lang=en#/login?verify=a%2Bb&redirect=ticket',
        );
      },
    );

    test('website launcher opens a signed dashboard URL externally', () async {
      final transport = _FakeTransport({
        XboardConfig.quickLoginPath: {
          'data': 'https://active.example/#/login?verify=one-time-code',
        },
      });
      final api = XboardApi(transport: transport);
      Uri? launchedUri;
      LaunchMode? launchedMode;

      final launched = await launchXboardWebsite(
        api: api,
        token: 'session-token',
        launcher: (uri, {mode = LaunchMode.platformDefault}) async {
          launchedUri = uri;
          launchedMode = mode;
          return true;
        },
      );

      expect(launched, isTrue);
      expect(
        launchedUri,
        Uri.parse('https://active.example/app#/login?verify=one-time-code'),
      );
      expect(launchedMode, LaunchMode.externalApplication);
      expect(transport.requests.single.token, 'session-token');
      expect(transport.requests.single.data, {'redirect': 'dashboard'});
    });

    test(
      'login retries a pre-response connection failure on another domain',
      () async {
        final domainTransport = _FakeDomainTransport(
          config: {
            'domains': [
              {
                'url': 'https://primary.example.com',
                'weight': 10,
                'enabled': true,
              },
              {
                'url': 'https://backup.example.com',
                'weight': 5,
                'enabled': true,
              },
            ],
          },
          healthyHosts: {'primary.example.com', 'backup.example.com'},
        );
        final resolver = XboardDomainResolver(
          transport: domainTransport,
          store: _MemoryDomainStore(),
        );
        final requestedHosts = <String>[];
        final dio = Dio()
          ..httpClientAdapter = _ResponseAdapter((options) {
            requestedHosts.add(options.uri.host);
            if (options.uri.host == 'primary.example.com') {
              throw DioException(
                requestOptions: options,
                type: DioExceptionType.connectionError,
              );
            }
            return _jsonResponse({
              'status': 'success',
              'data': {'auth_data': 'token'},
            });
          });
        final api = XboardApi(
          transport: DioXboardTransport(dio: dio, domainResolver: resolver),
        );

        expect(await api.login('owner@example.com', 'password'), 'token');
        expect(requestedHosts, ['primary.example.com', 'backup.example.com']);
      },
    );

    test('login does not retry after an uncertain receive timeout', () async {
      final resolver = XboardDomainResolver(
        transport: _FakeDomainTransport(
          config: {
            'domains': [
              {
                'url': 'https://primary.example.com',
                'weight': 10,
                'enabled': true,
              },
              {
                'url': 'https://backup.example.com',
                'weight': 5,
                'enabled': true,
              },
            ],
          },
          healthyHosts: {'primary.example.com', 'backup.example.com'},
        ),
        store: _MemoryDomainStore(),
      );
      final adapter = _ResponseAdapter(
        (options) => throw DioException(
          requestOptions: options,
          type: DioExceptionType.receiveTimeout,
        ),
      );
      final dio = Dio()..httpClientAdapter = adapter;
      final api = XboardApi(
        transport: DioXboardTransport(dio: dio, domainResolver: resolver),
      );

      await expectLater(
        api.login('owner@example.com', 'password'),
        throwsA(
          isA<XboardApiException>().having(
            (error) => error.message,
            'message',
            'connection_timeout',
          ),
        ),
      );
      expect(adapter.requestCount, 1);
    });

    test('classifies transport and gateway failures accurately', () async {
      XboardDomainResolver resolver() => XboardDomainResolver(
        transport: _FakeDomainTransport(
          config: {
            'domains': [
              {
                'url': 'https://primary.example.com',
                'weight': 10,
                'enabled': true,
              },
            ],
          },
          healthyHosts: {'primary.example.com'},
        ),
        store: _MemoryDomainStore(),
        hasNetworkConnection: () async => true,
      );

      Future<XboardApiException> captureDioError(
        DioException Function(RequestOptions options) buildError, {
        Future<bool?> Function()? hasNetworkConnection,
      }) async {
        final dio = Dio()
          ..httpClientAdapter = _ResponseAdapter(
            (options) => throw buildError(options),
          );
        final api = XboardApi(
          transport: DioXboardTransport(
            dio: dio,
            domainResolver: resolver(),
            hasNetworkConnection: hasNetworkConnection ?? () async => true,
          ),
        );
        try {
          await api.account('token');
          fail('Expected XboardApiException');
        } on XboardApiException catch (error) {
          return error;
        }
      }

      Future<XboardApiException> captureStatusError(int statusCode) async {
        final dio = Dio()
          ..httpClientAdapter = _ResponseAdapter(
            (_) => ResponseBody.fromString('{}', statusCode),
          );
        final api = XboardApi(
          transport: DioXboardTransport(
            dio: dio,
            domainResolver: resolver(),
            hasNetworkConnection: () async => true,
          ),
        );
        try {
          await api.account('token');
          fail('Expected XboardApiException');
        } on XboardApiException catch (error) {
          return error;
        }
      }

      final offlineError = await captureDioError(
        (options) => DioException(
          requestOptions: options,
          type: DioExceptionType.connectionError,
          error: const SocketException('Connection failed'),
        ),
        hasNetworkConnection: () async => false,
      );
      expect(offlineError.failureKind, XboardApiFailureKind.noNetwork);

      final unreachableError = await captureDioError(
        (options) => DioException(
          requestOptions: options,
          type: DioExceptionType.connectionError,
          error: const SocketException('Network is unreachable'),
        ),
      );
      expect(unreachableError.failureKind, XboardApiFailureKind.noNetwork);

      final dnsError = await captureDioError(
        (options) => DioException(
          requestOptions: options,
          type: DioExceptionType.connectionError,
          error: const SocketException(
            'Failed host lookup: primary.example.com',
          ),
        ),
      );
      expect(dnsError.failureKind, XboardApiFailureKind.dnsLookupFailed);
      expect(dnsError.host, 'primary.example.com');

      final connectTimeoutError = await captureDioError(
        (options) => DioException(
          requestOptions: options,
          type: DioExceptionType.connectionTimeout,
        ),
      );
      expect(
        connectTimeoutError.failureKind,
        XboardApiFailureKind.connectionTimeout,
      );

      final responseTimeoutError = await captureDioError(
        (options) => DioException(
          requestOptions: options,
          type: DioExceptionType.receiveTimeout,
        ),
      );
      expect(responseTimeoutError.message, 'connection_timeout');
      expect(
        responseTimeoutError.failureKind,
        XboardApiFailureKind.responseTimeout,
      );

      final localProxyError = await captureDioError(
        (options) => DioException(
          requestOptions: options,
          type: DioExceptionType.connectionError,
          error: SocketException(
            'Connection refused',
            address: InternetAddress.loopbackIPv4,
            port: 7890,
          ),
        ),
      );
      expect(
        localProxyError.failureKind,
        XboardApiFailureKind.localProxyFailed,
      );

      final refusedError = await captureDioError(
        (options) => DioException(
          requestOptions: options,
          type: DioExceptionType.connectionError,
          error: const SocketException('Connection refused'),
        ),
      );
      expect(refusedError.failureKind, XboardApiFailureKind.connectionRefused);

      final resetError = await captureDioError(
        (options) => DioException(
          requestOptions: options,
          type: DioExceptionType.connectionError,
          error: const SocketException('Connection reset by peer'),
        ),
      );
      expect(resetError.failureKind, XboardApiFailureKind.connectionReset);

      final badCertError = await captureDioError(
        (options) => DioException(
          requestOptions: options,
          type: DioExceptionType.badCertificate,
        ),
      );
      expect(badCertError.failureKind, XboardApiFailureKind.sslHandshakeFailed);

      final handshakeError = await captureDioError(
        (options) => DioException(
          requestOptions: options,
          type: DioExceptionType.connectionError,
          error: const HandshakeException('CERTIFICATE_VERIFY_FAILED'),
        ),
      );
      expect(
        handshakeError.failureKind,
        XboardApiFailureKind.sslHandshakeFailed,
      );

      final statusExpectations = <int, XboardApiFailureKind>{
        502: XboardApiFailureKind.gatewayBadGateway,
        503: XboardApiFailureKind.gatewayUnavailable,
        504: XboardApiFailureKind.gatewayTimeout,
        522: XboardApiFailureKind.gatewayError,
        500: XboardApiFailureKind.serverError,
        429: XboardApiFailureKind.rateLimited,
      };
      for (final entry in statusExpectations.entries) {
        final error = await captureStatusError(entry.key);
        expect(error.statusCode, entry.key);
        expect(error.failureKind, entry.value);
      }
    });
  });

  test('redaction removes secrets and sensitive URLs', () {
    final result = XboardRedaction.text(
      'Authorization: Bearer abc token=def password=hello '
      'https://example.com/api/v1/client/subscribe?token=ghi',
    );

    expect(result, isNot(contains('abc')));
    expect(result, isNot(contains('def')));
    expect(result, isNot(contains('hello')));
    expect(result, isNot(contains('ghi')));
    expect(result, contains('[REDACTED]'));
  });

  test('secure URI resolves signed relative update URLs', () {
    final uri = XboardConfig.secureUri(
      '/api/v1/app-downloads/12/download?signature=abc',
      baseUrl: 'https://www.elephant111.org',
    );

    expect(
      uri.toString(),
      'https://www.elephant111.org/api/v1/app-downloads/12/download?signature=abc',
    );
    expect(
      XboardConfig.secureUri(
        'http://example.com/update.apk',
        baseUrl: 'https://www.elephant111.org',
      ),
      isNull,
    );
  });

  group('XboardSessionStore', () {
    test('clearing credentials preserves the remembered email', () async {
      final store = XboardSessionStore(
        secureStore: _MemorySecureStore(),
        legacyStore: _MemoryLegacyStore(null),
      );
      await store.saveSession('token', 'owner@example.com');

      await store.clear();

      expect(await store.readToken(), isNull);
      expect(await store.readEmail(), 'owner@example.com');
    });

    test(
      'stores the account email with the token for session restore',
      () async {
        final secure = _MemorySecureStore();
        final store = XboardSessionStore(
          secureStore: secure,
          legacyStore: _MemoryLegacyStore(null),
        );

        await store.saveSession('secure-token', ' owner@example.com ');

        expect(await store.readToken(), 'secure-token');
        expect(await store.readEmail(), 'owner@example.com');
      },
    );

    test('migrates and deletes a legacy plaintext token', () async {
      final secure = _MemorySecureStore();
      final legacy = _MemoryLegacyStore('legacy-token');
      final store = XboardSessionStore(
        secureStore: secure,
        legacyStore: legacy,
      );

      expect(await store.readToken(), 'legacy-token');
      expect(secure.values.values.single, 'legacy-token');
      expect(legacy.token, isNull);
    });

    test('clears both secure and legacy token locations', () async {
      final secure = _MemorySecureStore();
      final legacy = _MemoryLegacyStore('legacy-token');
      final store = XboardSessionStore(
        secureStore: secure,
        legacyStore: legacy,
      );
      await store.saveToken('secure-token');

      await store.clear();

      expect(secure.values, isEmpty);
      expect(legacy.token, isNull);
    });
  });

  group('XboardSessionCoordinator', () {
    test('rejected login remembers the email across app restarts', () async {
      final store = XboardSessionStore(
        secureStore: _MemorySecureStore(),
        legacyStore: _MemoryLegacyStore(null),
      );
      final api = XboardApi(
        transport: _FakeTransport({
          XboardConfig.loginPath: const XboardApiException(statusCode: 400),
        }),
      );
      final coordinator = XboardSessionCoordinator(
        api: api,
        store: store,
        managedProfile: _FakeManagedProfileGateway(),
      );

      expect(await coordinator.login(' owner@example.com ', 'wrong'), isFalse);
      expect(coordinator.state.email, 'owner@example.com');
      expect(coordinator.state.error, isA<XboardApiException>());
      expect(await store.readToken(), isNull);

      final restarted = XboardSessionCoordinator(
        api: api,
        store: store,
        managedProfile: _FakeManagedProfileGateway(),
      );
      expect(await restarted.restore(), isFalse);
      expect(restarted.state.email, 'owner@example.com');
    });

    test('logout retains the email while removing the session', () async {
      final gateway = _FakeManagedProfileGateway();
      final store = XboardSessionStore(
        secureStore: _MemorySecureStore(),
        legacyStore: _MemoryLegacyStore(null),
      );
      final coordinator = _authenticatedCoordinator(gateway, store: store);
      expect(await coordinator.login('owner@example.com', 'password'), isTrue);

      await coordinator.logout();

      expect(coordinator.state.status, XboardSessionStatus.unauthenticated);
      expect(coordinator.state.session, isNull);
      expect(coordinator.state.email, 'owner@example.com');
      expect(gateway.removed, isTrue);
      expect(await store.readToken(), isNull);

      final restarted = XboardSessionCoordinator(
        api: XboardApi(transport: _FakeTransport(const {})),
        store: store,
        managedProfile: gateway,
      );
      expect(await restarted.restore(), isFalse);
      expect(restarted.state.email, 'owner@example.com');
    });

    test('login completes before managed profile reconciliation', () async {
      final gateway = _BlockingManagedProfileGateway();
      addTearDown(() {
        if (!gateway.release.isCompleted) gateway.release.complete();
      });
      final coordinator = XboardSessionCoordinator(
        api: XboardApi(
          transport: _FakeTransport({
            XboardConfig.loginPath: {
              'status': 'success',
              'data': {'auth_data': 'token'},
            },
            XboardConfig.userInfoPath: {
              'data': {'email': 'owner@example.com'},
            },
            XboardConfig.subscribeInfoPath: {
              'data': {
                'subscribe_url':
                    'https://example.com/subscribe?token=profile-token',
              },
            },
          }),
        ),
        store: XboardSessionStore(
          secureStore: _MemorySecureStore(),
          legacyStore: _MemoryLegacyStore(null),
        ),
        managedProfile: gateway,
      );

      expect(
        await coordinator
            .login('owner@example.com', 'password')
            .timeout(const Duration(milliseconds: 200)),
        isTrue,
      );
      expect(coordinator.state.isAuthenticated, isTrue);
      expect(gateway.started.isCompleted, isFalse);
    });

    test('managed profile synchronization runs after authentication', () async {
      final gateway = _FakeManagedProfileGateway();
      final coordinator = _authenticatedCoordinator(gateway);

      expect(await coordinator.login('owner@example.com', 'password'), isTrue);
      expect(gateway.subscription, isNull);

      expect(await coordinator.syncManagedProfile(), isTrue);
      expect(gateway.account?.accountId, 'owner@example.com');
      expect(gateway.subscription?.queryParameters['flag'], 'meta');
    });

    test(
      'manual sync fetches a new URL after initial subscription failure',
      () async {
        final gateway = _FakeManagedProfileGateway();
        final transport = _FakeTransport({
          XboardConfig.loginPath: {
            'status': 'success',
            'data': {'auth_data': 'token'},
          },
          XboardConfig.userInfoPath: {
            'data': {'email': 'owner@example.com'},
          },
          XboardConfig.subscribeInfoPath: const XboardApiException(
            statusCode: 503,
          ),
        });
        final coordinator = XboardSessionCoordinator(
          api: XboardApi(transport: transport),
          store: XboardSessionStore(
            secureStore: _MemorySecureStore(),
            legacyStore: _MemoryLegacyStore(null),
          ),
          managedProfile: gateway,
        );
        expect(
          await coordinator.login('owner@example.com', 'password'),
          isTrue,
        );
        expect(await coordinator.syncManagedProfile(), isFalse);
        expect(gateway.subscription, isNull);
        expect(coordinator.state.isAuthenticated, isTrue);
        expect(coordinator.state.error, isA<XboardApiException>());

        transport.responses[XboardConfig.subscribeInfoPath] = {
          'data': {
            'subscribe_url': 'https://example.com/subscribe?token=fresh-token',
          },
        };
        expect(await coordinator.syncManagedProfile(), isTrue);
        expect(gateway.subscription?.queryParameters, {
          'token': 'fresh-token',
          'flag': 'meta',
        });
        expect(gateway.account?.accountId, 'owner@example.com');
        expect(coordinator.state.error, isNull);
        expect(
          transport.requests.where(
            (request) => request.path == XboardConfig.subscribeInfoPath,
          ),
          hasLength(2),
        );
      },
    );

    test('startup managed profile sync retries three times', () async {
      final gateway = _FlakyManagedProfileGateway(failuresBeforeSuccess: 3);
      final retryDelays = <Duration>[];
      final coordinator = _authenticatedCoordinator(
        gateway,
        retryDelay: (delay) async => retryDelays.add(delay),
      );

      expect(await coordinator.login('owner@example.com', 'password'), isTrue);
      expect(await coordinator.syncManagedProfile(maxRetries: 3), isTrue);
      expect(gateway.attempts, 4);
      expect(retryDelays, const [
        Duration(seconds: 1),
        Duration(seconds: 2),
        Duration(seconds: 4),
      ]);
      expect(coordinator.state.isAuthenticated, isTrue);
      expect(coordinator.state.error, isNull);
    });

    test('startup managed profile sync stops after three retries', () async {
      final gateway = _FlakyManagedProfileGateway(failuresBeforeSuccess: 4);
      final coordinator = _authenticatedCoordinator(
        gateway,
        retryDelay: (_) async {},
      );

      expect(await coordinator.login('owner@example.com', 'password'), isTrue);
      expect(await coordinator.syncManagedProfile(maxRetries: 3), isFalse);
      expect(gateway.attempts, 4);
      expect(coordinator.state.isAuthenticated, isTrue);
      expect(coordinator.state.error, isA<StateError>());
    });

    test('managed profile authorization failure is not retried', () async {
      final gateway = _FlakyManagedProfileGateway(
        failuresBeforeSuccess: 1,
        error: const XboardApiException(statusCode: 401),
      );
      final retryDelays = <Duration>[];
      final coordinator = _authenticatedCoordinator(
        gateway,
        retryDelay: (delay) async => retryDelays.add(delay),
      );

      expect(await coordinator.login('owner@example.com', 'password'), isTrue);
      expect(await coordinator.syncManagedProfile(maxRetries: 3), isFalse);
      expect(gateway.attempts, 1);
      expect(retryDelays, isEmpty);
    });

    test(
      'managed profile failure preserves the authenticated session',
      () async {
        final coordinator = _authenticatedCoordinator(
          _ThrowingManagedProfileGateway(),
        );

        expect(
          await coordinator.login('owner@example.com', 'password'),
          isTrue,
        );
        expect(await coordinator.syncManagedProfile(), isFalse);
        expect(coordinator.state.isAuthenticated, isTrue);
        expect(coordinator.state.error, isA<StateError>());
      },
    );

    test(
      'prepares profile isolation even when subscription lookup fails',
      () async {
        final gateway = _FakeManagedProfileGateway();
        final coordinator = XboardSessionCoordinator(
          api: XboardApi(
            transport: _FakeTransport({
              XboardConfig.loginPath: {
                'data': {'auth_data': 'token'},
              },
              XboardConfig.userInfoPath: {
                'data': {'email': 'owner@example.com'},
              },
              XboardConfig.subscribeInfoPath: {'data': <String, Object?>{}},
            }),
          ),
          store: XboardSessionStore(
            secureStore: _MemorySecureStore(),
            legacyStore: _MemoryLegacyStore(null),
          ),
          managedProfile: gateway,
        );

        expect(
          await coordinator.login('owner@example.com', 'password'),
          isTrue,
        );
        expect(await coordinator.syncManagedProfile(), isFalse);
        expect(gateway.preparedAccount?.accountId, 'owner@example.com');
        expect(gateway.subscription, isNull);
        expect(coordinator.state.isAuthenticated, isTrue);
      },
    );

    test('restores account before reconciling the managed profile', () async {
      final secure = _MemorySecureStore();
      final store = XboardSessionStore(
        secureStore: secure,
        legacyStore: _MemoryLegacyStore(null),
      );
      await store.saveToken('stored-token');
      final gateway = _FakeManagedProfileGateway();
      final coordinator = XboardSessionCoordinator(
        api: XboardApi(
          transport: _FakeTransport({
            XboardConfig.userInfoPath: {
              'data': {'email': 'owner@example.com'},
            },
            XboardConfig.subscribeInfoPath: {
              'data': {
                'subscribe_url':
                    'https://example.com/subscribe?token=profile-token',
              },
            },
          }),
        ),
        store: store,
        managedProfile: gateway,
      );

      expect(await coordinator.restore(), isTrue);
      expect(coordinator.state.isAuthenticated, isTrue);
      expect(gateway.account, isNull);

      expect(await coordinator.syncManagedProfile(), isTrue);
      expect(gateway.account?.accountId, 'owner@example.com');
      expect(gateway.subscription?.queryParameters['flag'], 'meta');
    });

    test(
      'restore resolves available domain only when a stored token exists',
      () async {
        final store = XboardSessionStore(
          secureStore: _MemorySecureStore(),
          legacyStore: _MemoryLegacyStore(null),
        );
        final events = <String>[];
        final transport = _RecordingOrderTransport(
          onRequest: (path) => events.add('api:$path'),
          responses: {
            XboardConfig.userInfoPath: {
              'data': {'email': 'owner@example.com'},
            },
          },
        );
        XboardSessionCoordinator buildCoordinator() => XboardSessionCoordinator(
          api: XboardApi(transport: transport),
          store: store,
          managedProfile: _FakeManagedProfileGateway(),
          resolveDomain: () async {
            events.add('resolveDomain');
            return 'https://fast.example.com';
          },
        );

        await store.saveEmail('owner@example.com');
        final unauthenticatedCoordinator = buildCoordinator();
        expect(await unauthenticatedCoordinator.restore(), isFalse);
        expect(events, isEmpty);
        expect(unauthenticatedCoordinator.state.email, 'owner@example.com');

        await store.saveSession('stored-token', 'owner@example.com');
        final authenticatedCoordinator = buildCoordinator();
        expect(await authenticatedCoordinator.restore(), isTrue);
        expect(events, ['resolveDomain', 'api:${XboardConfig.userInfoPath}']);
      },
    );

    test('secure storage failure offers a retry', () async {
      final coordinator = XboardSessionCoordinator(
        api: XboardApi(transport: _FakeTransport(const {})),
        store: XboardSessionStore(
          secureStore: _ThrowingSecureStore(),
          legacyStore: _MemoryLegacyStore(null),
        ),
        managedProfile: _FakeManagedProfileGateway(),
      );

      expect(await coordinator.restore(), isFalse);
      expect(coordinator.state.status, XboardSessionStatus.unavailable);
      expect(coordinator.state.error, isNotNull);
    });

    test('session restore network failure offers a retry', () async {
      final secure = _MemorySecureStore();
      final store = XboardSessionStore(
        secureStore: secure,
        legacyStore: _MemoryLegacyStore(null),
      );
      await store.saveSession('stored-token', 'owner@example.com');
      final coordinator = XboardSessionCoordinator(
        api: XboardApi(
          transport: _FakeTransport({
            XboardConfig.userInfoPath: const XboardApiException(
              message: 'network_unavailable',
            ),
          }),
        ),
        store: store,
        managedProfile: _FakeManagedProfileGateway(),
      );

      expect(await coordinator.restore(), isFalse);
      expect(coordinator.state.status, XboardSessionStatus.unavailable);
      expect(coordinator.state.error, isNotNull);
      expect(coordinator.state.email, 'owner@example.com');
    });

    test('rejected restore leaves loading even when stopping fails', () async {
      final store = XboardSessionStore(
        secureStore: _MemorySecureStore(),
        legacyStore: _MemoryLegacyStore(null),
      );
      await store.saveSession('stored-token', 'owner@example.com');
      final coordinator = XboardSessionCoordinator(
        api: XboardApi(
          transport: _FakeTransport({
            XboardConfig.userInfoPath: const XboardApiException(
              statusCode: 403,
            ),
          }),
        ),
        store: store,
        managedProfile: _FailingStopGateway(),
      );

      expect(await coordinator.restore(), isFalse);
      expect(coordinator.state.status, XboardSessionStatus.unauthenticated);
      expect(coordinator.state.email, 'owner@example.com');
      expect(await store.readToken(), isNull);
      expect(await coordinator.restore(), isFalse);
      expect(coordinator.state.status, XboardSessionStatus.unauthenticated);
    });

    test('unauthorized refresh clears session and managed profile', () async {
      final secure = _MemorySecureStore();
      final store = XboardSessionStore(
        secureStore: secure,
        legacyStore: _MemoryLegacyStore(null),
      );
      await store.saveSession('stored-token', 'owner@example.com');
      final gateway = _FakeManagedProfileGateway();
      final coordinator = XboardSessionCoordinator(
        api: XboardApi(
          transport: _FakeTransport({
            XboardConfig.userInfoPath: const XboardApiException(
              statusCode: 401,
            ),
          }),
        ),
        store: store,
        managedProfile: gateway,
      );

      expect(await coordinator.restore(), isFalse);
      expect(coordinator.state.status, XboardSessionStatus.unauthenticated);
      expect(gateway.removed, isTrue);
      expect(await store.readToken(), isNull);
      expect(await store.readEmail(), 'owner@example.com');
      expect(coordinator.state.email, 'owner@example.com');
    });

    test('logout preempts in-flight profile sync and remains final', () async {
      final secure = _MemorySecureStore();
      final store = XboardSessionStore(
        secureStore: secure,
        legacyStore: _MemoryLegacyStore(null),
      );
      await store.saveToken('stored-token');
      final gateway = _BlockingManagedProfileGateway();
      final coordinator = XboardSessionCoordinator(
        api: XboardApi(
          transport: _FakeTransport({
            XboardConfig.userInfoPath: {
              'data': {'email': 'owner@example.com'},
            },
            XboardConfig.subscribeInfoPath: {
              'data': {
                'subscribe_url':
                    'https://example.com/subscribe?token=profile-token',
              },
            },
          }),
        ),
        store: store,
        managedProfile: gateway,
      );

      expect(await coordinator.restore(), isTrue);
      final sync = coordinator.syncManagedProfile();
      await gateway.started.future;
      final logout = coordinator.logout();
      await Future<void>.delayed(Duration.zero);
      expect(gateway.removed, isTrue);
      gateway.release.complete();

      expect(await sync, isFalse);
      await logout;
      expect(coordinator.state.status, XboardSessionStatus.unauthenticated);
      expect(gateway.removed, isTrue);
      expect(secure.values, isEmpty);
    });

    test(
      'logout cancels active sync and aborts remaining retry loops immediately',
      () async {
        final secure = _MemorySecureStore();
        final store = XboardSessionStore(
          secureStore: secure,
          legacyStore: _MemoryLegacyStore(null),
        );
        await store.saveToken('stored-token');
        final gateway = _BlockingManagedProfileGateway();
        var cancelCalls = 0;
        var retrySleeps = 0;
        final coordinator = XboardSessionCoordinator(
          api: XboardApi(
            transport: _FakeTransport({
              XboardConfig.userInfoPath: {
                'data': {'email': 'owner@example.com'},
              },
              XboardConfig.subscribeInfoPath: {
                'data': {
                  'subscribe_url':
                      'https://example.com/subscribe?token=profile-token',
                },
              },
            }),
          ),
          store: store,
          managedProfile: gateway,
          retryDelay: (_) async {
            retrySleeps++;
          },
          onCancelSync: () {
            cancelCalls++;
            if (!gateway.release.isCompleted) {
              gateway.release.completeError(StateError('cancelled'));
            }
          },
        );

        expect(await coordinator.restore(), isTrue);
        final sync = coordinator.syncManagedProfile(maxRetries: 3);
        await gateway.started.future;

        final logout = coordinator.logout();
        expect(await sync, isFalse);
        await logout;

        expect(cancelCalls, 1);
        expect(retrySleeps, 0);
        expect(coordinator.state.status, XboardSessionStatus.unauthenticated);
        expect(gateway.removed, isTrue);
      },
    );
  });

  group('XboardDomainResolver', () {
    test(
      'manual domain survives late probes and directs login and account calls',
      () async {
        final slow = Completer<bool>();
        final store = _MemoryDomainStore();
        final resolver = XboardDomainResolver(
          transport: _AsyncProbeDomainTransport(
            config: {
              'domains': [
                {'url': 'https://slow.invalid'},
                {'url': 'https://manual.invalid'},
              ],
            },
            onProbe: (uri) =>
                uri.host == 'slow.invalid' ? slow.future : Future.value(false),
          ),
          store: store,
          hasNetworkConnection: () async => true,
        );
        final automatic = resolver.resolve();
        await pumpEventQueue();
        expect(
          () => resolver.selectManual('https://unlisted.invalid'),
          throwsArgumentError,
        );
        await resolver.selectManual('https://manual.invalid');
        expect(await resolver.resolve(force: true), 'https://manual.invalid');
        slow.complete(true);
        expect(await automatic, 'https://manual.invalid');
        expect(store.value, isNull);
        final hosts = <String>[];
        final dio = Dio()
          ..httpClientAdapter = _ResponseAdapter((options) {
            hosts.add(options.uri.host);
            if (options.uri.path == XboardConfig.loginPath) {
              return _jsonResponse({
                'data': {'auth_data': 'fixture'},
              });
            }
            return ResponseBody.fromString('Busy', 502);
          });
        final transport = DioXboardTransport(
          dio: dio,
          domainResolver: resolver,
        );
        await transport.request('POST', XboardConfig.loginPath);
        await expectLater(
          transport.request('GET', XboardConfig.userInfoPath),
          throwsA(isA<XboardApiException>()),
        );
        expect(hosts, ['manual.invalid', 'manual.invalid']);
        expect(await resolver.useAutomatic(), 'https://slow.invalid');
        expect(resolver.manualUrl, isNull);
        expect(store.value, 'https://slow.invalid');
      },
    );

    test(
      'all failures use the new default without persisting a failed probe',
      () async {
        final store = _MemoryDomainStore();
        final resolver = XboardDomainResolver(
          transport: _FakeDomainTransport(config: {}, healthyHosts: {}),
          store: store,
          hasNetworkConnection: () async => true,
        );
        expect(await resolver.resolve(), 'https://dx.elphantroute.com');
        expect(store.value, isNull);
        store.value = 'https://www.elephant111.org';
        expect(
          await resolver.resolve(force: true),
          'https://dx.elphantroute.com',
        );
        expect(resolver.choices.value, hasLength(6));
      },
    );

    test(
      'manual selection persists separately and refresh never unlocks it',
      () async {
        SharedPreferences.setMockInitialValues({});
        XboardDomainResolver create() => XboardDomainResolver(
          transport: _FakeDomainTransport(
            config: {},
            healthyHosts: {'dx.elphantroute.com'},
          ),
          hasNetworkConnection: () async => true,
        );
        final resolver = create();
        await resolver.resolve();
        const choice = 'https://dx.elephant111.org';
        await resolver.selectManual(choice);
        final restored = create();
        expect(await restored.resolve(), choice);
        await restored.refresh();
        expect(restored.manualUrl, choice);
        expect(
          await PreferencesXboardDomainStore().read(),
          'https://dx.elphantroute.com',
        );
        await restored.useAutomatic();
        expect(await create().resolve(), 'https://dx.elphantroute.com');
      },
    );

    test(
      'Windows probes even if the adapter reports no internet and shows per-host errors',
      () async {
        debugDefaultTargetPlatformOverride = TargetPlatform.windows;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        final dio = Dio()
          ..httpClientAdapter = _ResponseAdapter((options) {
            if (options.uri.path == '/api/domains') return _jsonResponse({});
            switch (options.uri.host) {
              case 'dx.elphantroute.com':
                return _jsonResponse({'ok': true});
              case 'dx.elephant111.org':
                throw const SocketException(
                  'lookup',
                  osError: OSError('lookup', 11001),
                );
              case 'www.elephant111.org':
                throw const HandshakeException('handshake');
              case 'www.elephant111.com':
                throw const SocketException(
                  'time',
                  osError: OSError('time', 10060),
                );
              default:
                return ResponseBody.fromString('Busy', 503);
            }
          });
        final resolver = XboardDomainResolver(
          transport: DioXboardDomainTransport(dio: dio),
          store: _MemoryDomainStore(),
          hasNetworkConnection: () async => false,
        );
        expect(await resolver.resolve(), 'https://dx.elphantroute.com');
        expect(resolver.state.phase, XboardDomainResolutionPhase.selected);
        await pumpEventQueue();
        final results = {
          for (final c in resolver.choices.value)
            Uri.parse(c.candidate.url).host: c,
        };
        expect(
          results['dx.elephant111.org']?.failure,
          XboardApiFailureKind.dnsLookupFailed,
        );
        expect(
          results['www.elephant111.org']?.failure,
          XboardApiFailureKind.sslHandshakeFailed,
        );
        expect(
          results['www.elephant111.com']?.failure,
          XboardApiFailureKind.connectionTimeout,
        );
        expect(results['www.elphantroute.com']?.statusCode, 503);
      },
    );

    test(
      'the picker only accepts enabled HTTPS origins from the current list',
      () async {
        SharedPreferences.setMockInitialValues({});
        final store = PreferencesXboardDomainStore();
        await store.writeManual('https://removed.invalid');
        await store.write('https://removed.invalid');
        final resolver = XboardDomainResolver(
          transport: _FakeDomainTransport(
            config: {
              'domains': [
                {'url': 'https://removed.invalid', 'enabled': false},
                {'url': 'http://plain.invalid'},
                {'url': 'https://user@unsafe.invalid'},
                {'url': 'https://unsafe.invalid/path'},
                {'url': 'https://active.invalid/'},
              ],
            },
            healthyHosts: {'active.invalid'},
          ),
          store: store,
          hasNetworkConnection: () async => true,
        );
        expect(await resolver.resolve(), 'https://active.invalid');
        expect(resolver.manualUrl, isNull);
        expect(
          resolver.choices.value.single.candidate.url,
          'https://active.invalid',
        );
        expect(await store.readManual(), isNull);
      },
    );

    test('selects the highest-weight healthy HTTPS candidate', () async {
      final store = _MemoryDomainStore();
      final transport = _FakeDomainTransport(
        config: {
          'domains': [
            {'url': 'https://low.example.com', 'weight': 1, 'enabled': true},
            {'url': 'https://high.example.com/', 'weight': 10, 'enabled': true},
            {
              'url': 'http://unsafe.example.com',
              'weight': 100,
              'enabled': true,
            },
          ],
        },
        healthyHosts: {'low.example.com', 'high.example.com'},
      );
      final resolver = XboardDomainResolver(transport: transport, store: store);

      expect(await resolver.resolve(), 'https://high.example.com');
      expect(store.value, 'https://high.example.com');
      expect(
        transport.probed.map((uri) => uri.host),
        isNot(contains('unsafe.example.com')),
      );
    });

    test('falls back to the cached HTTPS domain', () async {
      final store = _MemoryDomainStore('https://cached.example.com');
      final resolver = XboardDomainResolver(
        transport: _FakeDomainTransport(
          config: const {},
          healthyHosts: const {},
        ),
        store: store,
      );

      expect(await resolver.resolve(), 'https://cached.example.com');
    });

    test('forced resolution excludes the failed domain', () async {
      final store = _MemoryDomainStore('https://primary.example.com');
      final resolver = XboardDomainResolver(
        transport: _FakeDomainTransport(
          config: {
            'domains': [
              {
                'url': 'https://primary.example.com',
                'weight': 10,
                'enabled': true,
              },
              {
                'url': 'https://backup.example.com',
                'weight': 5,
                'enabled': true,
              },
            ],
          },
          healthyHosts: {'primary.example.com', 'backup.example.com'},
        ),
        store: store,
      );

      expect(
        await resolver.resolve(
          force: true,
          excludedBaseUrls: {'https://primary.example.com'},
        ),
        'https://backup.example.com',
      );
      expect(store.value, 'https://backup.example.com');
      await resolver.selectManual('https://primary.example.com');
      expect(resolver.current, 'https://primary.example.com');
    });

    test('emits loading, probing, and selected resolution phases', () async {
      final resolver = XboardDomainResolver(
        transport: _FakeDomainTransport(
          config: {
            'domains': [
              {
                'url': 'https://primary.example.com',
                'weight': 10,
                'enabled': true,
              },
            ],
          },
          healthyHosts: {'primary.example.com'},
        ),
        store: _MemoryDomainStore(),
        hasNetworkConnection: () async => true,
      );
      final phases = <XboardDomainResolutionPhase>[];
      resolver.stateListenable.addListener(() {
        phases.add(resolver.state.phase);
      });

      final url = await resolver.resolve();

      expect(url, 'https://primary.example.com');
      expect(phases, [
        XboardDomainResolutionPhase.loadingConfig,
        XboardDomainResolutionPhase.probing,
        XboardDomainResolutionPhase.selected,
      ]);
      expect(resolver.state.host, 'primary.example.com');
      expect(resolver.state.latencyMs, isNotNull);
    });

    test('emits fallback and re-probes on next resolve', () async {
      var healthy = false;
      final resolver = XboardDomainResolver(
        transport: _ToggleDomainTransport(
          config: {
            'domains': [
              {
                'url': 'https://primary.example.com',
                'weight': 10,
                'enabled': true,
              },
            ],
          },
          isHealthy: (_) => healthy,
        ),
        store: _MemoryDomainStore('https://cached.example.com'),
        hasNetworkConnection: () async => true,
        retryCooldown: Duration.zero,
      );

      expect(await resolver.resolve(), 'https://cached.example.com');
      expect(resolver.state.phase, XboardDomainResolutionPhase.fallback);
      expect(resolver.state.host, 'cached.example.com');

      healthy = true;
      expect(await resolver.resolve(), 'https://primary.example.com');
      expect(resolver.state.phase, XboardDomainResolutionPhase.selected);
      expect(resolver.state.host, 'primary.example.com');
    });

    test(
      'emits offline when connectivity is absent and recovers later',
      () async {
        var connected = false;
        final resolver = XboardDomainResolver(
          transport: _FakeDomainTransport(
            config: {
              'domains': [
                {
                  'url': 'https://primary.example.com',
                  'weight': 10,
                  'enabled': true,
                },
              ],
            },
            healthyHosts: {'primary.example.com'},
          ),
          store: _MemoryDomainStore('https://cached.example.com'),
          hasNetworkConnection: () async => connected,
          retryCooldown: Duration.zero,
        );

        expect(await resolver.resolve(), 'https://cached.example.com');
        expect(resolver.state.phase, XboardDomainResolutionPhase.offline);

        connected = true;
        expect(await resolver.resolve(), 'https://primary.example.com');
        expect(resolver.state.phase, XboardDomainResolutionPhase.selected);
      },
    );

    test(
      'tracks unhealthy hosts and respects retryCooldown unless forced',
      () async {
        var configCalls = 0;
        final resolver = XboardDomainResolver(
          transport: _CountingDomainTransport(
            onFetchConfig: () {
              configCalls++;
              return {
                'domains': [
                  {
                    'url': 'https://dead.example.com',
                    'weight': 100,
                    'enabled': true,
                  },
                  {
                    'url': 'https://alive.example.com',
                    'weight': 50,
                    'enabled': true,
                  },
                ],
              };
            },
            healthyHosts: {'alive.example.com'},
          ),
          store: _MemoryDomainStore('https://alive.example.com'),
          hasNetworkConnection: () async => true,
          retryCooldown: const Duration(minutes: 5),
        );

        expect(await resolver.resolve(), 'https://alive.example.com');
        expect(resolver.healthyBaseUrls, ['https://alive.example.com']);
        expect(resolver.unhealthyHosts, {'dead.example.com'});

        final fallbackResolver = XboardDomainResolver(
          transport: _CountingDomainTransport(
            onFetchConfig: () {
              configCalls++;
              return {
                'domains': [
                  {
                    'url': 'https://dead.example.com',
                    'weight': 10,
                    'enabled': true,
                  },
                ],
              };
            },
            healthyHosts: const {},
          ),
          store: _MemoryDomainStore('https://fallback.example.com'),
          hasNetworkConnection: () async => true,
          retryCooldown: const Duration(minutes: 5),
        );
        final beforeFallbackCalls = configCalls;
        expect(
          await fallbackResolver.resolve(),
          'https://fallback.example.com',
        );
        final afterFirstFallback = configCalls - beforeFallbackCalls;
        expect(afterFirstFallback, greaterThan(0));
        expect(
          await fallbackResolver.resolve(),
          'https://fallback.example.com',
        );
        expect(configCalls - beforeFallbackCalls, afterFirstFallback);

        expect(
          await fallbackResolver.resolve(force: true),
          'https://fallback.example.com',
        );
        expect(
          configCalls - beforeFallbackCalls,
          greaterThan(afterFirstFallback),
        );
      },
    );

    test(
      'uses cached candidates and built-in seed domains when remote config fails',
      () async {
        expect(
          XboardConfig.fallbackDomains.map((item) => item.url).toSet(),
          const {
            'https://www.elephant223.com',
            'https://www.elephant111.com',
            'https://www.elphantroute.com',
            'https://www.elephant111.org',
            'https://dx.elphantroute.com',
            'https://dx.elephant111.org',
          },
        );

        final resolverWithSeeds = XboardDomainResolver(
          transport: _FailingConfigDomainTransport(
            healthyHosts: {'dx.elephant111.org'},
          ),
          store: _MemoryDomainStore('https://dx.elphantroute.com'),
          hasNetworkConnection: () async => true,
        );

        expect(await resolverWithSeeds.resolve(), 'https://dx.elephant111.org');
        expect(
          resolverWithSeeds.state.phase,
          XboardDomainResolutionPhase.selected,
        );

        final cachedStore = _MemoryCandidatesDomainStore();
        var failConfig = false;
        final cachedResolver = XboardDomainResolver(
          transport: _UriAwareDomainTransport(
            onFetchConfig: (_) async {
              if (failConfig) throw StateError('config_timeout');
              return {
                'domains': [
                  {
                    'url': 'https://custom-a.example.com',
                    'weight': 90,
                    'enabled': true,
                  },
                  {
                    'url': 'https://custom-b.example.com',
                    'weight': 50,
                    'enabled': true,
                  },
                ],
              };
            },
            healthyHosts: {'custom-b.example.com'},
          ),
          store: cachedStore,
          hasNetworkConnection: () async => true,
        );

        expect(await cachedResolver.resolve(), 'https://custom-b.example.com');
        expect(cachedStore.candidates, hasLength(2));

        failConfig = true;
        expect(
          await cachedResolver.resolve(force: true),
          'https://custom-b.example.com',
        );
        expect(
          cachedResolver.state.phase,
          XboardDomainResolutionPhase.selected,
        );
      },
    );

    test('races primary and fallback config endpoints', () async {
      final resolver = XboardDomainResolver(
        transport: _UriAwareDomainTransport(
          onFetchConfig: (uri) async {
            if (uri.host == 'www.elephant-ipcheck.com') {
              throw StateError('primary_config_failed');
            }
            return {
              'domains': [
                {
                  'url': 'https://raced.example.com',
                  'weight': 80,
                  'enabled': true,
                },
              ],
            };
          },
          healthyHosts: {'raced.example.com'},
        ),
        store: _MemoryDomainStore(),
        hasNetworkConnection: () async => true,
      );

      expect(await resolver.resolve(), 'https://raced.example.com');
      expect(resolver.state.phase, XboardDomainResolutionPhase.selected);
    });

    test(
      'selects the first healthy domain immediately without waiting for slow probes',
      () async {
        final slowPrimary = Completer<bool>();
        final slowBackup = Completer<bool>();
        final store = _MemoryDomainStore();
        final resolver = XboardDomainResolver(
          transport: _AsyncProbeDomainTransport(
            config: {
              'domains': [
                {
                  'url': 'https://hanging.example.com',
                  'weight': 100,
                  'enabled': true,
                },
                {
                  'url': 'https://fast.example.com',
                  'weight': 60,
                  'enabled': true,
                },
                {
                  'url': 'https://later-healthy.example.com',
                  'weight': 40,
                  'enabled': true,
                },
              ],
            },
            onProbe: (uri) {
              if (uri.host == 'hanging.example.com') {
                return slowPrimary.future;
              }
              if (uri.host == 'fast.example.com') {
                return Future.value(true);
              }
              if (uri.host == 'later-healthy.example.com') {
                return slowBackup.future;
              }
              return Future.value(false);
            },
          ),
          store: store,
          hasNetworkConnection: () async => true,
        );

        final selected = await resolver.resolve().timeout(
          const Duration(milliseconds: 200),
        );

        expect(selected, 'https://fast.example.com');
        expect(store.value, 'https://fast.example.com');
        expect(resolver.state.phase, XboardDomainResolutionPhase.selected);
        expect(resolver.state.host, 'fast.example.com');
        expect(slowPrimary.isCompleted, isFalse);
        expect(slowBackup.isCompleted, isFalse);

        slowBackup.complete(true);
        slowPrimary.complete(false);
        await Future<void>.delayed(Duration.zero);

        expect(resolver.current, 'https://fast.example.com');
        expect(resolver.state.host, 'fast.example.com');
        expect(resolver.healthyBaseUrls, [
          'https://fast.example.com',
          'https://later-healthy.example.com',
        ]);
        expect(resolver.unhealthyHosts, contains('hanging.example.com'));
      },
    );
  });
}

class _Request {
  const _Request({required this.path, this.token, this.data});

  final String path;
  final String? token;
  final Map<String, Object?>? data;
}

class _FakeTransport implements XboardTransport {
  _FakeTransport(this.responses);

  final Map<String, Object?> responses;
  final List<_Request> requests = [];

  @override
  Future<Object?> request(
    String method,
    String path, {
    String? token,
    Map<String, Object?>? data,
  }) async {
    requests.add(_Request(path: path, token: token, data: data));
    final response = responses[path];
    if (response is Exception) throw response;
    return response;
  }
}

class _MemorySecureStore implements SecureKeyValueStore {
  final Map<String, String> values = {};

  @override
  Future<void> delete(String key) async {
    values.remove(key);
  }

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async {
    values[key] = value;
  }
}

class _ThrowingSecureStore implements SecureKeyValueStore {
  @override
  Future<void> delete(String key) async {}

  @override
  Future<String?> read(String key) {
    throw StateError('secure_storage_unavailable');
  }

  @override
  Future<void> write(String key, String value) async {}
}

class _MemoryLegacyStore implements LegacyTokenStore {
  _MemoryLegacyStore(this.token);

  String? token;

  @override
  Future<void> deleteToken() async {
    token = null;
  }

  @override
  Future<String?> readToken() async => token;
}

class _FakeManagedProfileGateway implements XboardManagedProfileGateway {
  Uri? subscription;
  XboardAccount? account;
  bool removed = false;
  XboardAccount? preparedAccount;

  @override
  Future<void> prepare(XboardAccount account) async {
    preparedAccount = account;
  }

  @override
  Future<void> reconcile(Uri subscription, XboardAccount account) async {
    this.subscription = subscription;
    this.account = account;
  }

  @override
  Future<void> stopAndRemove() async {
    removed = true;
  }
}

XboardSessionCoordinator _authenticatedCoordinator(
  XboardManagedProfileGateway gateway, {
  XboardSessionStore? store,
  Future<void> Function(Duration delay)? retryDelay,
}) {
  return XboardSessionCoordinator(
    api: XboardApi(
      transport: _FakeTransport({
        XboardConfig.loginPath: {
          'status': 'success',
          'data': {'auth_data': 'token'},
        },
        XboardConfig.userInfoPath: {
          'data': {'email': 'owner@example.com'},
        },
        XboardConfig.subscribeInfoPath: {
          'data': {
            'subscribe_url':
                'https://example.com/subscribe?token=profile-token',
          },
        },
      }),
    ),
    store:
        store ??
        XboardSessionStore(
          secureStore: _MemorySecureStore(),
          legacyStore: _MemoryLegacyStore(null),
        ),
    managedProfile: gateway,
    retryDelay: retryDelay,
  );
}

class _FailingStopGateway extends _FakeManagedProfileGateway {
  @override
  Future<void> stopAndRemove() async {
    throw TimeoutException('listenerStop');
  }
}

class _ThrowingManagedProfileGateway extends _FakeManagedProfileGateway {
  @override
  Future<void> reconcile(Uri subscription, XboardAccount account) {
    throw StateError('managed_profile_sync_failed');
  }
}

class _FlakyManagedProfileGateway extends _FakeManagedProfileGateway {
  _FlakyManagedProfileGateway({
    required this.failuresBeforeSuccess,
    Object? error,
  }) : error = error ?? StateError('managed_profile_sync_failed');

  final int failuresBeforeSuccess;
  final Object error;
  int attempts = 0;

  @override
  Future<void> reconcile(Uri subscription, XboardAccount account) async {
    attempts++;
    if (attempts <= failuresBeforeSuccess) throw error;
    await super.reconcile(subscription, account);
  }
}

class _BlockingManagedProfileGateway extends _FakeManagedProfileGateway {
  final Completer<void> started = Completer<void>();
  final Completer<void> release = Completer<void>();

  @override
  Future<void> reconcile(Uri subscription, XboardAccount account) async {
    started.complete();
    await release.future;
    await super.reconcile(subscription, account);
  }
}

class _MemoryDomainStore implements XboardDomainStore {
  _MemoryDomainStore([this.value]);

  String? value;

  @override
  Future<String?> read() async => value;

  @override
  Future<void> write(String value) async {
    this.value = value;
  }
}

class _FakeDomainTransport implements XboardDomainTransport {
  _FakeDomainTransport({required this.config, required this.healthyHosts});

  final Object? config;
  final Set<String> healthyHosts;
  final List<Uri> probed = [];

  @override
  Future<Object?> fetchConfig(Uri uri) async => config;

  @override
  Future<bool> probe(Uri uri) async {
    probed.add(uri);
    return healthyHosts.contains(uri.host);
  }
}

class _ToggleDomainTransport implements XboardDomainTransport {
  _ToggleDomainTransport({required this.config, required this.isHealthy});

  final Object? config;
  final bool Function(Uri uri) isHealthy;

  @override
  Future<Object?> fetchConfig(Uri uri) async => config;

  @override
  Future<bool> probe(Uri uri) async => isHealthy(uri);
}

class _CountingDomainTransport implements XboardDomainTransport {
  _CountingDomainTransport({
    required this.onFetchConfig,
    required this.healthyHosts,
  });

  final Object? Function() onFetchConfig;
  final Set<String> healthyHosts;

  @override
  Future<Object?> fetchConfig(Uri uri) async => onFetchConfig();

  @override
  Future<bool> probe(Uri uri) async => healthyHosts.contains(uri.host);
}

class _FailingConfigDomainTransport implements XboardDomainTransport {
  _FailingConfigDomainTransport({required this.healthyHosts});

  final Set<String> healthyHosts;

  @override
  Future<Object?> fetchConfig(Uri uri) async {
    throw StateError('config_unavailable');
  }

  @override
  Future<bool> probe(Uri uri) async => healthyHosts.contains(uri.host);
}

class _UriAwareDomainTransport implements XboardDomainTransport {
  _UriAwareDomainTransport({
    required this.onFetchConfig,
    required this.healthyHosts,
  });

  final Future<Object?> Function(Uri uri) onFetchConfig;
  final Set<String> healthyHosts;

  @override
  Future<Object?> fetchConfig(Uri uri) => onFetchConfig(uri);

  @override
  Future<bool> probe(Uri uri) async => healthyHosts.contains(uri.host);
}

class _AsyncProbeDomainTransport implements XboardDomainTransport {
  _AsyncProbeDomainTransport({required this.config, required this.onProbe});

  final Object? config;
  final Future<bool> Function(Uri uri) onProbe;

  @override
  Future<Object?> fetchConfig(Uri uri) async => config;

  @override
  Future<bool> probe(Uri uri) => onProbe(uri);
}

class _RecordingOrderTransport implements XboardTransport {
  _RecordingOrderTransport({required this.onRequest, required this.responses});

  final void Function(String path) onRequest;
  final Map<String, Object?> responses;

  @override
  Future<Object?> request(
    String method,
    String path, {
    String? token,
    Map<String, Object?>? data,
  }) async {
    onRequest(path);
    final response = responses[path];
    if (response is Exception) throw response;
    return response;
  }
}

class _MemoryCandidatesDomainStore
    implements XboardDomainStore, XboardDomainCandidatesStore {
  String? value;
  List<XboardDomainCandidate> candidates = const [];

  @override
  Future<String?> read() async => value;

  @override
  Future<void> write(String value) async {
    this.value = value;
  }

  @override
  Future<List<XboardDomainCandidate>> readCandidates() async => candidates;

  @override
  Future<void> writeCandidates(List<XboardDomainCandidate> candidates) async {
    this.candidates = List<XboardDomainCandidate>.of(candidates);
  }
}

ResponseBody _jsonResponse(Map<String, Object?> body, {int status = 200}) {
  return ResponseBody.fromString(
    jsonEncode(body),
    status,
    headers: {
      Headers.contentTypeHeader: ['application/json'],
    },
  );
}

final class _ResponseAdapter implements HttpClientAdapter {
  _ResponseAdapter(this.response);

  final ResponseBody Function(RequestOptions options) response;
  int requestCount = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requestCount++;
    return response(options);
  }

  @override
  void close({bool force = false}) {}
}

class _BrokenDelete extends _MemorySecureStore {
  @override
  Future<void> write(String key, String value) async {
    if (value.isEmpty) throw StateError('write failed');
    await super.write(key, value);
  }

  @override
  Future<void> delete(String key) async => throw StateError('unavailable');
}

class _SlowPrepare extends _FakeManagedProfileGateway {
  bool hang = false;
  final pending = Completer<void>();
  @override
  Future<void> prepare(XboardAccount account) =>
      hang ? pending.future : Future.value();
}
