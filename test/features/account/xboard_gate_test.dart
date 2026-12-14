import 'dart:async';
import 'dart:io';

import 'package:fl_clash/features/account/account.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';

void main() {
  setUpAll(() {
    globalState.packageInfo = PackageInfo(
      appName: 'Elephant Network',
      packageName: 'com.elphantroute.elephantNetwork',
      version: '2.0.1',
      buildNumber: '20001',
    );
  });

  Future<_Controller> mount(WidgetTester tester) async {
    final resolver = XboardDomainResolver(
      transport: _GateDomainTransport(config: {}, healthyHosts: {}),
      store: _GateDomainStore(),
      hasNetworkConnection: () async => true,
    );
    await resolver.resolve();
    final notifier = _Controller();
    final container = ProviderContainer(
      overrides: [
        coreActionProvider.overrideWith(() => _FailedStart()),
        xboardSessionControllerProvider.overrideWith(() => notifier),
        accountDomainResolverProvider.overrideWithValue(resolver),
      ],
    );
    globalState.container = container;
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.delegate.supportedLocales,
          home: const XboardGate(child: Builder(builder: _authenticatedChild)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return notifier;
  }

  testWidgets('runtime startup failure after form disposal allows retry', (
    tester,
  ) async {
    final controller = await mount(tester);
    controller.reset();
    controller.pending = Completer<bool>();
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextFormField).first,
      'a@example.invalid',
    );
    await tester.enterText(find.byType(TextFormField).last, 'fixture');
    final call =
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed
            as Future<void> Function();
    final work = call();
    await tester.pump();
    expect(find.byType(XboardLoginView), findsNothing);
    controller.finish();
    await tester.pumpAndSettle();
    await work;
    expect(controller.status, XboardSessionStatus.unavailable);
    expect(find.text('Retry'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('session loss closes a protected route covering the gate', (
    tester,
  ) async {
    final controller = await mount(tester);
    final nav = Navigator.of(tester.element(find.byKey(const Key('child'))));
    unawaited(
      nav.push<void>(
        MaterialPageRoute(
          builder: (_) => const Scaffold(body: Text('Account page')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Account page'), findsOneWidget);
    controller.reset();
    await tester.pumpAndSettle();
    expect(find.text('Account page'), findsNothing);
    expect(find.byType(XboardLoginView), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('two submissions before repaint reach the controller once', (
    tester,
  ) async {
    final controller = await mount(tester);
    controller.reset();
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextFormField).first,
      'a@example.invalid',
    );
    await tester.enterText(find.byType(TextFormField).last, 'fixture');
    final button = tester.widget<FilledButton>(find.byType(FilledButton));
    button.onPressed!();
    button.onPressed!();
    await tester.pump();
    expect(controller.submissions, 1);
    expect(find.byType(XboardLoginView), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
  final entryStates = <String, XboardSessionState>{
    'unauthenticated': const XboardSessionState.unauthenticated(),
    'unavailable': XboardSessionState.unavailable(
      StateError('secure_storage_unavailable'),
    ),
  };

  for (final entry in entryStates.entries) {
    testWidgets('${entry.key} uses the light login entry', (tester) async {
      await _pumpGate(tester, entry.value);

      expect(find.byType(TextFormField), findsNWidgets(2));
      expect(find.text('Sign in'), findsOneWidget);
      final fieldContext = tester.element(find.byType(TextFormField).first);
      expect(Theme.of(fieldContext).brightness, Brightness.light);
      expect(
        Theme.of(fieldContext).scaffoldBackgroundColor,
        const Color(0xFFF6F8F5),
      );
      expect(find.text('v2.0.1'), findsOneWidget);
    });
  }

  for (final platform in [
    TargetPlatform.android,
    TargetPlatform.windows,
    TargetPlatform.macOS,
  ]) {
    testWidgets('login shows the package version on ${platform.name}', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = platform;
      try {
        await _pumpGate(tester, const XboardSessionState.unauthenticated());

        expect(find.byKey(const Key('xboard-login-version')), findsOneWidget);
        expect(find.text('v2.0.1'), findsOneWidget);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  }

  testWidgets('session wait shows branding and the login email only', (
    tester,
  ) async {
    await _pumpGate(
      tester,
      const XboardSessionState.loading(email: 'owner@example.com'),
    );

    expect(find.text('Elephant Network'), findsOneWidget);
    expect(find.text('Hello, owner@example.com'), findsOneWidget);
    expect(find.byType(TextFormField), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('active login wait shows the submitted email only', (
    tester,
  ) async {
    await _pumpGate(
      tester,
      const XboardSessionState.authenticating('owner@example.com'),
    );

    expect(find.text('Hello, owner@example.com'), findsOneWidget);
    expect(find.byType(TextFormField), findsNothing);
  });

  testWidgets('authenticated child keeps the parent dark theme', (
    tester,
  ) async {
    await _pumpGate(
      tester,
      XboardSessionState.authenticated(
        XboardSession(token: 'token', account: _account()),
      ),
    );

    final childContext = tester.element(find.byKey(const Key('child')));
    expect(Theme.of(childContext).brightness, Brightness.dark);
    expect(find.byType(TextFormField), findsNothing);
  });

  testWidgets('rejected login shows a credential-specific error', (
    tester,
  ) async {
    await _pumpGate(
      tester,
      const XboardSessionState.unauthenticated(
        XboardApiException(statusCode: 400, message: 'invalid_credentials'),
      ),
    );

    expect(find.text('Invalid email or password'), findsOneWidget);
    expect(
      find.text('Elephant Network is temporarily unavailable'),
      findsNothing,
    );
  });

  testWidgets('rejected login restores the email after the wait screen', (
    tester,
  ) async {
    await _pumpGate(tester, const XboardSessionState.unauthenticated());
    await tester.enterText(
      find.byType(TextFormField).first,
      'owner@example.com',
    );
    await tester.enterText(find.byType(TextFormField).last, 'wrong-password');
    await _pumpGate(
      tester,
      const XboardSessionState.authenticating('owner@example.com'),
    );
    expect(find.byType(TextFormField), findsNothing);

    await _pumpGate(
      tester,
      const XboardSessionState(
        status: XboardSessionStatus.unauthenticated,
        email: 'owner@example.com',
        error: XboardApiException(
          statusCode: 400,
          message: 'invalid_credentials',
        ),
      ),
    );

    final fields = tester.widgetList<TextFormField>(find.byType(TextFormField));
    expect(fields.first.controller?.text, 'owner@example.com');
    expect(fields.last.controller?.text, isEmpty);
    expect(find.text('Invalid email or password'), findsOneWidget);
  });

  testWidgets('connection failure shows a network-specific error', (
    tester,
  ) async {
    await _pumpGate(
      tester,
      const XboardSessionState.unauthenticated(
        XboardApiException(message: 'network_unavailable'),
      ),
    );

    expect(
      find.text(
        'Network exception, please check your connection and try again',
      ),
      findsOneWidget,
    );
    expect(
      find.text('Elephant Network is temporarily unavailable'),
      findsNothing,
    );
  });

  testWidgets(
    'route banner progresses slowly through loading to selected host',
    (tester) async {
      final resolver = XboardDomainResolver(
        transport: _GateDomainTransport(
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
        store: _GateDomainStore(),
        hasNetworkConnection: () async => true,
      );

      await _pumpGate(
        tester,
        const XboardSessionState.unauthenticated(),
        domainResolver: resolver,
      );

      expect(
        find.text('Loading system route configuration...'),
        findsOneWidget,
      );

      await tester.pump(const Duration(milliseconds: 650));
      await tester.pump();
      expect(
        find.text('Checking available sign-in domains...'),
        findsOneWidget,
      );

      await tester.pump(const Duration(milliseconds: 650));
      await tester.pump();
      expect(find.text('Sign-in domain: primary.example.com'), findsOneWidget);
    },
  );

  testWidgets('route banner shows fallback and offline states', (tester) async {
    final fallbackResolver = XboardDomainResolver(
      transport: _GateDomainTransport(
        config: {
          'domains': [
            {
              'url': 'https://primary.example.com',
              'weight': 10,
              'enabled': true,
            },
          ],
        },
        healthyHosts: const {},
      ),
      store: _GateDomainStore('https://fallback.example.com'),
      hasNetworkConnection: () async => true,
    );

    await _pumpGate(
      tester,
      const XboardSessionState.unauthenticated(),
      domainResolver: fallbackResolver,
    );
    await tester.pump(const Duration(milliseconds: 1400));
    await tester.pump();
    expect(
      find.text('Route check failed, using: fallback.example.com'),
      findsOneWidget,
    );

    final offlineResolver = XboardDomainResolver(
      transport: _GateDomainTransport(config: const {}, healthyHosts: const {}),
      store: _GateDomainStore('https://fallback.example.com'),
      hasNetworkConnection: () async => false,
    );

    await _pumpGate(
      tester,
      const XboardSessionState.unauthenticated(),
      domainResolver: offlineResolver,
    );
    await tester.pump(const Duration(milliseconds: 1400));
    await tester.pump();
    expect(
      find.text('No internet connection, unable to detect domain'),
      findsOneWidget,
    );
  });

  testWidgets(
    'choose a failed domain, keep the form and switch back to automatic',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(340, 580));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      var online = false;
      final resolver = XboardDomainResolver(
        transport: _AsyncGateDomainTransport(
          config: {},
          onProbe: (uri) async {
            if (uri.host == 'dx.elphantroute.com') {
              if (online) return true;
              throw const SocketException(
                'lookup',
                osError: OSError('lookup', 11001),
              );
            }
            if (uri.host == 'dx.elephant111.org') {
              throw const HandshakeException('handshake');
            }
            return false;
          },
        ),
        store: _GateDomainStore(),
        hasNetworkConnection: () async => true,
      );
      await resolver.resolve();
      await _pumpGate(
        tester,
        const XboardSessionState.unauthenticated(),
        domainResolver: resolver,
      );
      await tester.enterText(
        find.byType(TextFormField).first,
        'a@example.invalid',
      );
      final picker = find.byKey(const Key('xboard-login-route-picker'));
      await tester.ensureVisible(picker);
      await tester.tap(picker);
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(Dialog),
          matching: find.byType(EditableText),
        ),
        findsNothing,
      );
      expect(find.text('DNS lookup failed'), findsOneWidget);
      expect(find.text('TLS check failed'), findsOneWidget);
      await tester.tap(find.text('dx.elephant111.org'));
      await tester.pumpAndSettle();
      expect(find.text('Manual: dx.elephant111.org'), findsOneWidget);
      expect(find.text('a@example.invalid'), findsOneWidget);
      online = true;
      await tester.tap(find.byKey(const Key('xboard-login-route-refresh')));
      await tester.pumpAndSettle();
      expect(resolver.manualUrl, 'https://dx.elephant111.org');
      await tester.tap(picker);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Automatic'));
      await tester.pumpAndSettle();
      expect(resolver.manualUrl, isNull);
      expect(find.text('Sign-in domain: dx.elphantroute.com'), findsOneWidget);
    },
  );

  testWidgets(
    'manual choice is available before probes finish or when offline',
    (tester) async {
      final pending = Completer<bool>();
      final resolver = XboardDomainResolver(
        transport: _AsyncGateDomainTransport(
          config: {},
          onProbe: (_) => pending.future,
        ),
        store: _GateDomainStore(),
        hasNetworkConnection: () async => true,
      );
      await _pumpGate(
        tester,
        const XboardSessionState.unauthenticated(),
        domainResolver: resolver,
      );
      final picker = find.byKey(const Key('xboard-login-route-picker'));
      await tester.tap(picker);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('dx.elephant111.org'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Manual: dx.elephant111.org'), findsOneWidget);
      expect(resolver.choices.value.any((choice) => choice.checking), isTrue);
      pending.complete(true);
      await tester.pumpAndSettle();
      expect(resolver.current, 'https://dx.elephant111.org');

      final offline = XboardDomainResolver(
        transport: _GateDomainTransport(config: {}, healthyHosts: {}),
        store: _GateDomainStore(),
        hasNetworkConnection: () async => false,
      );
      await offline.resolve();
      await _pumpGate(
        tester,
        const XboardSessionState.unauthenticated(),
        domainResolver: offline,
      );
      await tester.tap(picker);
      await tester.pumpAndSettle();
      await tester.tap(find.text('dx.elphantroute.com'));
      await tester.pumpAndSettle();
      expect(offline.manualUrl, 'https://dx.elphantroute.com');
    },
  );

  testWidgets('tapping refresh re-runs domain detection and updates host', (
    tester,
  ) async {
    var activeHost = 'first.example.com';
    final resolver = XboardDomainResolver(
      transport: _DynamicGateDomainTransport(
        configBuilder: () => {
          'domains': [
            {'url': 'https://$activeHost', 'weight': 10, 'enabled': true},
          ],
        },
        isHealthy: (uri) => uri.host == activeHost,
      ),
      store: _GateDomainStore(),
      hasNetworkConnection: () async => true,
    );
    await resolver.resolve();

    await _pumpGate(
      tester,
      const XboardSessionState.unauthenticated(),
      domainResolver: resolver,
    );
    expect(find.text('Sign-in domain: first.example.com'), findsOneWidget);

    activeHost = 'second.example.com';
    await tester.tap(find.byKey(const Key('xboard-login-route-refresh')));
    await tester.pump();
    expect(find.text('Loading system route configuration...'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 650));
    await tester.pump();
    expect(find.text('Checking available sign-in domains...'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 650));
    await tester.pump();
    expect(find.text('Sign-in domain: second.example.com'), findsOneWidget);
  });

  testWidgets(
    'disposing login view mid-animation cancels pacing timers cleanly',
    (tester) async {
      final resolver = XboardDomainResolver(
        transport: _GateDomainTransport(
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
        store: _GateDomainStore(),
        hasNetworkConnection: () async => true,
      );

      await _pumpGate(
        tester,
        const XboardSessionState.unauthenticated(),
        domainResolver: resolver,
      );
      await _pumpGate(
        tester,
        XboardSessionState.authenticated(
          XboardSession(token: 'token', account: _account()),
        ),
        domainResolver: resolver,
      );
      await tester.pump(const Duration(seconds: 2));
      expect(find.byKey(const Key('child')), findsOneWidget);
    },
  );

  testWidgets('renders specific network and gateway error messages', (
    tester,
  ) async {
    final cases = <(XboardApiException, String)>[
      (
        const XboardApiException(
          message: 'network_unavailable',
          failureKind: XboardApiFailureKind.noNetwork,
        ),
        'No network connection. Please check your Wi-Fi or mobile data and try again.',
      ),
      (
        const XboardApiException(
          message: 'network_unavailable',
          failureKind: XboardApiFailureKind.dnsLookupFailed,
          host: 'api.example.com',
        ),
        'DNS lookup failed for api.example.com. Please check your DNS settings or refresh the route.',
      ),
      (
        const XboardApiException(
          message: 'connection_timeout',
          failureKind: XboardApiFailureKind.connectionTimeout,
          host: 'api.example.com',
        ),
        'Connection timed out (api.example.com). The route may be unreachable; try refreshing the route or switching networks.',
      ),
      (
        const XboardApiException(
          message: 'connection_timeout',
          failureKind: XboardApiFailureKind.responseTimeout,
          host: 'api.example.com',
        ),
        'Server response timed out (api.example.com). The gateway or server is slow to respond; please try again later.',
      ),
      (
        const XboardApiException(
          message: 'network_unavailable',
          failureKind: XboardApiFailureKind.localProxyFailed,
        ),
        'Local proxy connection failed. Please disable other proxy apps or system proxy and try again.',
      ),
      (
        const XboardApiException(
          message: 'network_unavailable',
          failureKind: XboardApiFailureKind.connectionRefused,
          host: 'api.example.com',
        ),
        'Connection refused by api.example.com. Please refresh the route or try again later.',
      ),
      (
        const XboardApiException(
          message: 'network_unavailable',
          failureKind: XboardApiFailureKind.connectionReset,
          host: 'api.example.com',
        ),
        'Connection was reset or interrupted (api.example.com). It may be blocked by your network or firewall; try switching networks or refreshing the route.',
      ),
      (
        const XboardApiException(
          message: 'network_unavailable',
          failureKind: XboardApiFailureKind.sslHandshakeFailed,
          host: 'api.example.com',
        ),
        'Secure connection (SSL/TLS) failed for api.example.com. Please verify your system clock or network environment.',
      ),
      (
        const XboardApiException(
          statusCode: 502,
          message: 'server_unavailable',
          failureKind: XboardApiFailureKind.gatewayBadGateway,
        ),
        'Bad gateway (HTTP 502). The upstream server did not respond; please refresh the route or try again later.',
      ),
      (
        const XboardApiException(
          statusCode: 503,
          message: 'server_unavailable',
          failureKind: XboardApiFailureKind.gatewayUnavailable,
        ),
        'Service unavailable (HTTP 503). The server may be under maintenance; please try again later.',
      ),
      (
        const XboardApiException(
          statusCode: 504,
          message: 'server_unavailable',
          failureKind: XboardApiFailureKind.gatewayTimeout,
        ),
        'Gateway timeout (HTTP 504). The upstream server took too long to respond; please try again later.',
      ),
      (
        const XboardApiException(
          statusCode: 522,
          message: 'server_unavailable',
          failureKind: XboardApiFailureKind.gatewayError,
        ),
        'Gateway connection error (HTTP 522). Please refresh the route or try again later.',
      ),
      (
        const XboardApiException(
          statusCode: 500,
          message: 'server_unavailable',
          failureKind: XboardApiFailureKind.serverError,
        ),
        'Internal server error (HTTP 500). Please try again later.',
      ),
      (
        const XboardApiException(
          statusCode: 429,
          message: 'request_failed',
          failureKind: XboardApiFailureKind.rateLimited,
        ),
        'Too many sign-in attempts (HTTP 429). Please wait a moment and try again.',
      ),
    ];

    for (final entry in cases) {
      await _pumpGate(tester, XboardSessionState.unauthenticated(entry.$1));
      expect(find.text(entry.$2), findsOneWidget);
    }
  });

  testWidgets(
    'logged-in startup shows dynamic route detection and reveals home after selecting first healthy domain',
    (tester) async {
      final hangingProbe = Completer<bool>();
      addTearDown(() {
        if (!hangingProbe.isCompleted) hangingProbe.complete(false);
      });
      final resolver = XboardDomainResolver(
        transport: _AsyncGateDomainTransport(
          config: {
            'domains': [
              {
                'url': 'https://slow.example.com',
                'weight': 100,
                'enabled': true,
              },
              {
                'url': 'https://fast.example.com',
                'weight': 60,
                'enabled': true,
              },
            ],
          },
          onProbe: (uri) {
            if (uri.host == 'slow.example.com') {
              return hangingProbe.future;
            }
            return Future.value(uri.host == 'fast.example.com');
          },
        ),
        store: _GateDomainStore(),
        hasNetworkConnection: () async => true,
      );

      await _pumpGate(
        tester,
        const XboardSessionState.loading(email: 'owner@example.com'),
        domainResolver: resolver,
      );

      expect(find.text('Hello, owner@example.com'), findsOneWidget);
      expect(
        find.text('Loading system route configuration...'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('xboard-login-route-refresh')), findsNothing);

      await _pumpGate(
        tester,
        XboardSessionState.authenticated(
          XboardSession(token: 'token', account: _account()),
        ),
        domainResolver: resolver,
      );
      expect(find.byKey(const Key('child')), findsNothing);
      expect(
        find.text('Loading system route configuration...'),
        findsOneWidget,
      );

      await tester.pump(const Duration(milliseconds: 650));
      await tester.pump();
      expect(
        find.text('Checking available sign-in domains...'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('child')), findsNothing);

      await tester.pump(const Duration(milliseconds: 650));
      await tester.pump();
      expect(find.text('Sign-in domain: fast.example.com'), findsOneWidget);
      expect(find.byKey(const Key('child')), findsNothing);

      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump();
      expect(find.byKey(const Key('child')), findsOneWidget);
      expect(hangingProbe.isCompleted, isFalse);
      await tester.pump(const Duration(seconds: 5));
      expect(resolver.unhealthyHosts, contains('slow.example.com'));
    },
  );

  testWidgets(
    'failed startup session restore opens login immediately without startup hold',
    (tester) async {
      final resolver = XboardDomainResolver(
        transport: _GateDomainTransport(
          config: {
            'domains': [
              {
                'url': 'https://fast.example.com',
                'weight': 60,
                'enabled': true,
              },
            ],
          },
          healthyHosts: {'fast.example.com'},
        ),
        store: _GateDomainStore(),
        hasNetworkConnection: () async => true,
      );

      await _pumpGate(
        tester,
        const XboardSessionState.loading(email: 'owner@example.com'),
        domainResolver: resolver,
      );
      expect(
        find.text('Loading system route configuration...'),
        findsOneWidget,
      );

      await _pumpGate(
        tester,
        const XboardSessionState(
          status: XboardSessionStatus.unauthenticated,
          email: 'owner@example.com',
        ),
        domainResolver: resolver,
      );

      expect(find.byType(TextFormField), findsNWidgets(2));
      expect(find.text('Sign in'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
    },
  );
}

Future<void> _pumpGate(
  WidgetTester tester,
  XboardSessionState state, {
  XboardDomainResolver? domainResolver,
}) async {
  late final XboardDomainResolver resolver;
  if (domainResolver != null) {
    resolver = domainResolver;
  } else {
    resolver = XboardDomainResolver(
      transport: _GateDomainTransport(
        config: {
          'domains': [
            {
              'url': 'https://default.example.com',
              'weight': 10,
              'enabled': true,
            },
          ],
        },
        healthyHosts: {'default.example.com'},
      ),
      store: _GateDomainStore(),
      hasNetworkConnection: () async => true,
    );
    await resolver.resolve();
  }
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        xboardSessionControllerProvider.overrideWithValue(state),
        accountDomainResolverProvider.overrideWithValue(resolver),
      ],
      child: MaterialApp(
        theme: ThemeData.dark(),
        locale: const Locale('en'),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.delegate.supportedLocales,
        home: const XboardGate(child: Builder(builder: _authenticatedChild)),
      ),
    ),
  );
  await tester.pump();
}

class _GateDomainStore implements XboardDomainStore {
  _GateDomainStore([this.value]);

  String? value;

  @override
  Future<String?> read() async => value;

  @override
  Future<void> write(String value) async {
    this.value = value;
  }
}

class _GateDomainTransport implements XboardDomainTransport {
  _GateDomainTransport({required this.config, required this.healthyHosts});

  final Object? config;
  final Set<String> healthyHosts;

  @override
  Future<Object?> fetchConfig(Uri uri) async => config;

  @override
  Future<bool> probe(Uri uri) async => healthyHosts.contains(uri.host);
}

class _DynamicGateDomainTransport implements XboardDomainTransport {
  _DynamicGateDomainTransport({
    required this.configBuilder,
    required this.isHealthy,
  });

  final Object? Function() configBuilder;
  final bool Function(Uri uri) isHealthy;

  @override
  Future<Object?> fetchConfig(Uri uri) async => configBuilder();

  @override
  Future<bool> probe(Uri uri) async => isHealthy(uri);
}

class _AsyncGateDomainTransport implements XboardDomainTransport {
  _AsyncGateDomainTransport({required this.config, required this.onProbe});

  final Object? config;
  final Future<bool> Function(Uri uri) onProbe;

  @override
  Future<Object?> fetchConfig(Uri uri) async => config;

  @override
  Future<bool> probe(Uri uri) => onProbe(uri);
}

Widget _authenticatedChild(BuildContext context) {
  return const Text('authenticated', key: Key('child'));
}

XboardAccount _account() {
  return const XboardAccount(
    email: 'owner@example.com',
    balance: 0,
    upload: 0,
    download: 0,
    planTransferEnable: 0,
    planUsedTraffic: 0,
    planRemainingTraffic: 0,
    trafficPackageTotal: 0,
    trafficPackageRemaining: 0,
    effectiveTransferEnable: 0,
    effectiveRemainingTraffic: 0,
  );
}

class _FailedStart extends CoreAction {
  @override
  Future<void> startCore() async => throw StateError('fixture startup failed');
}

class _Controller extends XboardSessionController {
  @override
  void runtimeFailed(String token) {
    state = const XboardSessionState.unavailable(
      XboardApiException(message: 'runtime_failed'),
    );
  }

  int submissions = 0;
  Completer<bool>? pending;
  void finish() {
    state = build();
    pending!.complete(true);
  }

  XboardSessionStatus get status => state.status;
  void reset() => state = const XboardSessionState.unauthenticated();
  @override
  XboardSessionState build() => XboardSessionState.authenticated(
    XboardSession(token: 'fixture', account: _account()),
  );
  @override
  Future<bool> login(
    String email,
    String password, {
    LoginVerificationResult? verification,
  }) async {
    submissions++;
    state = XboardSessionState.authenticating(email);
    if (pending != null) return pending!.future;
    return false;
  }
}
