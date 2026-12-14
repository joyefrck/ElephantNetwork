import 'dart:async';
import 'dart:typed_data';

import 'package:fl_clash/common/data_mutation.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/features/account/account.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/account.dart';
import 'package:fl_clash/providers/action.dart';
import 'package:fl_clash/providers/app.dart';
import 'package:fl_clash/providers/config.dart';
import 'package:fl_clash/providers/database.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riverpod/riverpod.dart';

void main() {
  group('managed account isolation', () {
    final foreign =
        Profile.normal(
          label: 'previous',
          url: 'https://old.invalid/fixture',
        ).copyWith(
          source: ProfileSource.xboard,
          ownerAccountId: 'previous@example.invalid',
        );
    ProviderContainer container(SetupAction setup) {
      final c = ProviderContainer(
        overrides: [
          currentProfileIdProvider.overrideWithBuild((_, _) => foreign.id),
          profilesProvider.overrideWith(() => _TestProfiles([foreign])),
          setupActionProvider.overrideWith(() => setup),
          profilesActionProvider.overrideWith(() => _Record()),
        ],
      );
      addTearDown(c.dispose);
      return c;
    }

    test('generic updates skip previous owner after failed sync', () async {
      final c = container(_ImmediateSetupAction());
      final g = c.read(
        Provider(
          (ref) => RiverpodXboardManagedProfileGateway(
            ref,
            updateProfile: (_) async => throw StateError('offline'),
          ),
        ),
      );
      await expectLater(
        g.reconcile(Uri.https('new.invalid', '/fixture'), _account),
        throwsStateError,
      );
      expect(c.read(currentProfileIdProvider), isNull);
      final actions = c.read(profilesActionProvider.notifier) as _Record;
      await actions.autoUpdateProfiles();
      await actions.updateProfiles();
      expect(actions.updates, isEmpty);
      await expectLater(
        actions.importProfileData(foreign, Uint8List(1)),
        throwsStateError,
      );
      expect(c.read(currentProfileIdProvider), isNull);
    });
    test('stop failure still detaches and deletes managed profiles', () async {
      final c = container(_FailedStop());
      final g = c.read(xboardManagedProfileGatewayProvider);
      await expectLater(g.stopAndRemove(), throwsA(isA<TimeoutException>()));
      expect(c.read(currentProfileIdProvider), isNull);
      expect((c.read(profilesActionProvider.notifier) as _Record).deletes, [
        foreign.id,
      ]);
    });
    test('failed node validation discards unverified profile', () async {
      final c = container(_ImmediateSetupAction());
      final g = c.read(
        Provider(
          (ref) => RiverpodXboardManagedProfileGateway(
            ref,
            updateProfile: (v) async => v,
            hasNodes: () => false,
          ),
        ),
      );
      await expectLater(
        g.reconcile(Uri.https('new.invalid', '/fixture'), _account),
        throwsStateError,
      );
      final current = c.read(currentProfileIdProvider);
      expect(current, isNull);
      expect(c.read(profilesProvider), [foreign]);
    });
    test('cancellation during prepare prevents download and commit', () async {
      final setup = _SlowApply();
      final c = container(setup);
      var downloads = 0;
      final g = c.read(
        Provider(
          (ref) => RiverpodXboardManagedProfileGateway(
            ref,
            updateProfile: (v) async {
              downloads++;
              return v;
            },
            hasNodes: () => true,
          ),
        ),
      );
      final work = g.reconcile(Uri.https('new.invalid', '/fixture'), _account);
      await setup.started.future;
      g.cancelActiveReconcile();
      setup.release.complete();
      await work;
      expect(downloads, 0);
      expect(c.read(currentProfileIdProvider), isNull);
      expect(c.read(currentProfileIdProvider), isNot(foreign.id));
    });
  });
  test('successful login returns navigation to the dashboard', () async {
    final container = ProviderContainer(
      overrides: [
        xboardApiProvider.overrideWithValue(
          XboardApi(transport: _LoginTransport()),
        ),
        xboardSessionStoreProvider.overrideWithValue(
          XboardSessionStore(
            secureStore: _MemorySecureStore(),
            legacyStore: _MemoryLegacyStore(),
          ),
        ),
        xboardManagedProfileGatewayProvider.overrideWithValue(
          _NoopManagedProfileGateway(),
        ),
      ],
    );
    addTearDown(container.dispose);
    container.read(currentPageLabelProvider.notifier).toPage(PageLabel.account);

    final authenticated = await container
        .read(xboardSessionControllerProvider.notifier)
        .login('owner@example.com', 'password');

    expect(authenticated, isTrue);
    expect(container.read(currentPageLabelProvider), PageLabel.dashboard);
  });

  test('managed subscription sync reapplies the current profile', () async {
    final profile =
        Profile.normal(
          label: 'Managed',
          url: 'https://example.com/old',
        ).copyWith(
          source: ProfileSource.xboard,
          ownerAccountId: _account.accountId,
        );
    final container = ProviderContainer(
      overrides: [
        currentProfileIdProvider.overrideWithBuild((_, _) => profile.id),
        profilesProvider.overrideWith(() => _TestProfiles([profile])),
        setupActionProvider.overrideWith(() => _RecordingSetupAction()),
      ],
    );
    addTearDown(container.dispose);
    final gatewayProvider = Provider<XboardManagedProfileGateway>((ref) {
      return RiverpodXboardManagedProfileGateway(
        ref,
        updateProfile: (candidate) async =>
            candidate.copyWith(lastUpdateDate: DateTime(2026)),
        hasNodes: () => true,
      );
    });
    final setupAction =
        container.read(setupActionProvider.notifier) as _RecordingSetupAction;

    var completed = false;
    final reconciliation = container
        .read(gatewayProvider)
        .reconcile(Uri.parse('https://example.com/new'), _account)
        .whenComplete(() => completed = true);

    await setupAction.started.future;
    expect(completed, isFalse);
    setupAction.release.complete();
    await reconciliation;

    final updated = container.read(profilesProvider).single;
    expect(updated.url, 'https://example.com/new');
    expect(setupAction.applyProfileCount, 1);
  });

  test(
    'managed subscription sync replaces an active third-party profile',
    () async {
      final userProfile = Profile.normal(label: 'User');
      final managedProfile = Profile.normal(label: 'Managed').copyWith(
        source: ProfileSource.xboard,
        ownerAccountId: _account.accountId,
      );
      final container = ProviderContainer(
        overrides: [
          currentProfileIdProvider.overrideWithBuild((_, _) => userProfile.id),
          profilesProvider.overrideWith(
            () => _TestProfiles([userProfile, managedProfile]),
          ),
          setupActionProvider.overrideWith(() => _ImmediateSetupAction()),
        ],
      );
      addTearDown(container.dispose);
      final gatewayProvider = Provider<XboardManagedProfileGateway>((ref) {
        return RiverpodXboardManagedProfileGateway(
          ref,
          updateProfile: (candidate) async => candidate,
          hasNodes: () => true,
        );
      });

      await container
          .read(gatewayProvider)
          .reconcile(Uri.parse('https://example.com/new'), _account);

      final setupAction =
          container.read(setupActionProvider.notifier) as _ImmediateSetupAction;
      expect(container.read(currentProfileIdProvider), managedProfile.id);
      expect(setupAction.applyProfileCount, 2);
    },
  );

  test('managed subscription sync rejects an empty applied profile', () async {
    final profile = Profile.normal(label: 'Managed').copyWith(
      source: ProfileSource.xboard,
      ownerAccountId: _account.accountId,
    );
    final container = ProviderContainer(
      overrides: [
        currentProfileIdProvider.overrideWithBuild((_, _) => profile.id),
        profilesProvider.overrideWith(() => _TestProfiles([profile])),
        setupActionProvider.overrideWith(() => _ImmediateSetupAction()),
      ],
    );
    addTearDown(container.dispose);
    final gatewayProvider = Provider<XboardManagedProfileGateway>((ref) {
      return RiverpodXboardManagedProfileGateway(
        ref,
        updateProfile: (candidate) async => candidate,
        hasNodes: () => false,
      );
    });

    await expectLater(
      container
          .read(gatewayProvider)
          .reconcile(Uri.parse('https://example.com/new'), _account),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          'managed_profile_has_no_nodes',
        ),
      ),
    );
  });

  for (final source in [ProfileSource.user, ProfileSource.xboard]) {
    test(
      'failed download cannot leave a foreign $source profile active',
      () async {
        final foreign = Profile.normal(
          label: 'Foreign',
        ).copyWith(source: source, ownerAccountId: 'other@example.com');
        final container = ProviderContainer(
          overrides: [
            currentProfileIdProvider.overrideWithBuild((_, _) => foreign.id),
            profilesProvider.overrideWith(() => _TestProfiles([foreign])),
            setupActionProvider.overrideWith(() => _ImmediateSetupAction()),
          ],
        );
        addTearDown(container.dispose);
        container.read(groupsProvider.notifier).value = [
          const Group(name: 'Foreign nodes', type: GroupType.Selector),
        ];
        final gatewayProvider = Provider<XboardManagedProfileGateway>((ref) {
          return RiverpodXboardManagedProfileGateway(
            ref,
            updateProfile: (_) async {
              expect(ref.read(currentProfileIdProvider), isNull);
              expect(ref.read(groupsProvider), isEmpty);
              throw StateError('download_failed');
            },
          );
        });

        await expectLater(
          container
              .read(gatewayProvider)
              .reconcile(Uri.parse('https://example.com/new'), _account),
          throwsA(isA<StateError>()),
        );

        final setup =
            container.read(setupActionProvider.notifier)
                as _ImmediateSetupAction;
        expect(setup.runningRequests, [false]);
        expect(setup.appliedProfileIds, [null]);
        expect(container.read(currentProfileIdProvider), isNull);
        expect(container.read(groupsProvider), isEmpty);
        expect(container.read(profilesProvider), [foreign]);
      },
    );
  }

  test(
    'old displayed groups cannot make a failed apply look successful',
    () async {
      final profile = Profile.normal(label: 'Managed').copyWith(
        source: ProfileSource.xboard,
        ownerAccountId: _account.accountId,
      );
      final container = ProviderContainer(
        overrides: [
          currentProfileIdProvider.overrideWithBuild((_, _) => profile.id),
          profilesProvider.overrideWith(() => _TestProfiles([profile])),
          setupActionProvider.overrideWith(() => _ImmediateSetupAction()),
        ],
      );
      addTearDown(container.dispose);
      container.read(groupsProvider.notifier).value = [
        const Group(name: 'Stale nodes', type: GroupType.Selector),
      ];
      final gatewayProvider = Provider<XboardManagedProfileGateway>((ref) {
        return RiverpodXboardManagedProfileGateway(
          ref,
          updateProfile: (candidate) async => candidate,
        );
      });

      await expectLater(
        container
            .read(gatewayProvider)
            .reconcile(Uri.parse('https://example.com/new'), _account),
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'message',
            'managed_profile_has_no_nodes',
          ),
        ),
      );
      expect(container.read(groupsProvider), isEmpty);
    },
  );

  test(
    'reconcile does not hold dataMutationQueue during download and respects cancel',
    () async {
      final profile = Profile.normal(label: 'Managed').copyWith(
        source: ProfileSource.xboard,
        ownerAccountId: _account.accountId,
      );
      final container = ProviderContainer(
        overrides: [
          currentProfileIdProvider.overrideWithBuild((_, _) => profile.id),
          profilesProvider.overrideWith(() => _TestProfiles([profile])),
          setupActionProvider.overrideWith(() => _ImmediateSetupAction()),
        ],
      );
      addTearDown(container.dispose);

      final downloadStarted = Completer<void>();
      final releaseDownload = Completer<void>();
      late final RiverpodXboardManagedProfileGateway gateway;
      final gatewayProvider = Provider<RiverpodXboardManagedProfileGateway>((
        ref,
      ) {
        return gateway = RiverpodXboardManagedProfileGateway(
          ref,
          updateProfile: (candidate) async {
            downloadStarted.complete();
            await releaseDownload.future;
            return candidate;
          },
          hasNodes: () => true,
        );
      });

      final reconciliation = container
          .read(gatewayProvider)
          .reconcile(Uri.parse('https://example.com/new'), _account);
      await downloadStarted.future;

      final queuedResult = await dataMutationQueue
          .run(() async => 'unblocked')
          .timeout(const Duration(milliseconds: 200));
      expect(queuedResult, 'unblocked');

      gateway.cancelActiveReconcile();
      releaseDownload.complete();
      await reconciliation;

      final setupAction =
          container.read(setupActionProvider.notifier) as _ImmediateSetupAction;
      expect(setupAction.applyProfileCount, 0);
    },
  );

  test(
    'reconcile falls back to resolved domain and prioritizes healthy host',
    () async {
      final profile = Profile.normal(label: 'Managed').copyWith(
        source: ProfileSource.xboard,
        ownerAccountId: _account.accountId,
      );
      final container = ProviderContainer(
        overrides: [
          currentProfileIdProvider.overrideWithBuild((_, _) => profile.id),
          profilesProvider.overrideWith(() => _TestProfiles([profile])),
          setupActionProvider.overrideWith(() => _ImmediateSetupAction()),
        ],
      );
      addTearDown(container.dispose);

      final resolver = XboardDomainResolver(
        transport: _FakeDomainTransport(
          config: {
            'domains': [
              {
                'url': 'https://dead.example.com',
                'weight': 100,
                'enabled': true,
              },
              {
                'url': 'https://healthy.example.com',
                'weight': 60,
                'enabled': true,
              },
              {
                'url': 'https://backup.example.com',
                'weight': 50,
                'enabled': true,
              },
            ],
          },
          healthyHosts: {'healthy.example.com', 'backup.example.com'},
        ),
        store: _MemoryDomainStore(),
        hasNetworkConnection: () async => true,
      );
      await resolver.resolve();

      final requestedHosts = <String>[];
      var acceptPrimaryHealthy = true;
      final gatewayProvider = Provider<XboardManagedProfileGateway>((ref) {
        return RiverpodXboardManagedProfileGateway(
          ref,
          domainResolver: resolver,
          updateProfile: (candidate) async {
            final uri = Uri.parse(candidate.url);
            requestedHosts.add(uri.host);
            if (uri.host == 'healthy.example.com' && acceptPrimaryHealthy) {
              return candidate;
            }
            if (uri.host == 'backup.example.com') {
              return candidate;
            }
            throw StateError('host_unreachable');
          },
          hasNodes: () => true,
        );
      });

      await container
          .read(gatewayProvider)
          .reconcile(
            Uri.parse('https://dead.example.com/s/short-token'),
            _account,
          );
      expect(requestedHosts, ['healthy.example.com']);

      requestedHosts.clear();
      acceptPrimaryHealthy = false;
      await container
          .read(gatewayProvider)
          .reconcile(
            Uri.parse('${XboardConfig.baseUrl}/s/short-token'),
            _account,
          );
      expect(requestedHosts, ['healthy.example.com', 'backup.example.com']);

      requestedHosts.clear();
      acceptPrimaryHealthy = true;
      await container
          .read(gatewayProvider)
          .reconcile(
            Uri.parse('https://other.example.com/s/short-token'),
            _account,
          );
      expect(requestedHosts, ['other.example.com', 'healthy.example.com']);

      requestedHosts.clear();
      await resolver.selectManual('https://backup.example.com');
      await container
          .read(gatewayProvider)
          .reconcile(
            Uri.parse('${XboardConfig.legacyBaseUrl}/s/short-token'),
            _account,
          );
      expect(requestedHosts, ['backup.example.com']);
    },
  );

  test(
    'session controller restore re-detects available domain immediately for logged-in account',
    () async {
      var activeHost = 'stale.example.com';
      final hangingProbe = Completer<bool>();
      addTearDown(() {
        if (!hangingProbe.isCompleted) hangingProbe.complete(false);
      });
      final resolver = XboardDomainResolver(
        transport: _AsyncProviderDomainTransport(
          configBuilder: () => {
            'domains': [
              {
                'url': 'https://hanging.example.com',
                'weight': 100,
                'enabled': true,
              },
              {'url': 'https://$activeHost', 'weight': 60, 'enabled': true},
            ],
          },
          onProbe: (uri) {
            if (uri.host == 'hanging.example.com') {
              return hangingProbe.future;
            }
            return Future.value(uri.host == activeHost);
          },
        ),
        store: _MemoryDomainStore(),
        hasNetworkConnection: () async => true,
      );
      expect(await resolver.resolve(), 'https://stale.example.com');

      activeHost = 'fresh.example.com';
      final secureStore = _MemorySecureStore();
      final sessionStore = XboardSessionStore(
        secureStore: secureStore,
        legacyStore: _MemoryLegacyStore(),
      );
      await sessionStore.saveSession('stored-token', 'owner@example.com');

      String? usedHost;
      final container = ProviderContainer(
        overrides: [
          accountDomainResolverProvider.overrideWithValue(resolver),
          xboardSessionStoreProvider.overrideWithValue(sessionStore),
          xboardManagedProfileGatewayProvider.overrideWithValue(
            _NoopManagedProfileGateway(),
          ),
          xboardApiProvider.overrideWith((ref) {
            return XboardApi(
              transport: _ResolverInspectingTransport(
                resolver: ref.read(accountDomainResolverProvider),
                onHostUsed: (host) => usedHost = host,
              ),
            );
          }),
        ],
      );
      addTearDown(container.dispose);

      final restored = await container
          .read(xboardSessionControllerProvider.notifier)
          .restore()
          .timeout(const Duration(milliseconds: 200));

      expect(restored, isTrue);
      expect(resolver.current, 'https://fresh.example.com');
      expect(usedHost, 'fresh.example.com');
      expect(hangingProbe.isCompleted, isFalse);
    },
  );
}

const _account = XboardAccount(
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

class _TestProfiles extends Profiles {
  _TestProfiles(this.initial);

  final List<Profile> initial;

  @override
  List<Profile> build() => initial;

  @override
  Future<void> put(Profile profile) async {
    final exists = state.any((item) => item.id == profile.id);
    state = exists
        ? [
            for (final item in state)
              if (item.id == profile.id) profile else item,
          ]
        : [...state, profile];
  }
}

class _RecordingSetupAction extends SetupAction {
  int applyProfileCount = 0;
  final started = Completer<void>();
  final release = Completer<void>();

  @override
  Future<void> applyProfile({
    bool silence = false,
    bool force = false,
    Future<void> Function()? preloadInvoke,
  }) async {
    applyProfileCount++;
    started.complete();
    await release.future;
  }
}

class _ImmediateSetupAction extends SetupAction {
  int applyProfileCount = 0;
  final runningRequests = <bool>[];
  final appliedProfileIds = <int?>[];

  @override
  Future<void> setRunning(bool running, {bool initialize = false}) async {
    runningRequests.add(running);
  }

  @override
  Future<void> applyProfile({
    bool silence = false,
    bool force = false,
    Future<void> Function()? preloadInvoke,
  }) async {
    applyProfileCount++;
    appliedProfileIds.add(ref.read(currentProfileIdProvider));
  }
}

class _LoginTransport implements XboardTransport {
  @override
  Future<Object?> request(
    String method,
    String path, {
    String? token,
    Map<String, Object?>? data,
  }) async {
    return switch (path) {
      XboardConfig.loginPath => {
        'status': 'success',
        'data': {'auth_data': 'token'},
      },
      XboardConfig.userInfoPath => {
        'data': {'email': 'owner@example.com'},
      },
      _ => throw StateError('unexpected_path'),
    };
  }
}

class _MemorySecureStore implements SecureKeyValueStore {
  final values = <String, String>{};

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

class _MemoryLegacyStore implements LegacyTokenStore {
  @override
  Future<void> deleteToken() async {}

  @override
  Future<String?> readToken() async => null;
}

class _NoopManagedProfileGateway implements XboardManagedProfileGateway {
  @override
  Future<void> prepare(XboardAccount account) async {}

  @override
  Future<void> reconcile(Uri subscription, XboardAccount account) async {}

  @override
  Future<void> stopAndRemove() async {}
}

class _MemoryDomainStore implements XboardDomainStore {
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

  @override
  Future<Object?> fetchConfig(Uri uri) async => config;

  @override
  Future<bool> probe(Uri uri) async => healthyHosts.contains(uri.host);
}

class _AsyncProviderDomainTransport implements XboardDomainTransport {
  _AsyncProviderDomainTransport({
    required this.configBuilder,
    required this.onProbe,
  });

  final Object? Function() configBuilder;
  final Future<bool> Function(Uri uri) onProbe;

  @override
  Future<Object?> fetchConfig(Uri uri) async => configBuilder();

  @override
  Future<bool> probe(Uri uri) => onProbe(uri);
}

class _ResolverInspectingTransport implements XboardTransport {
  _ResolverInspectingTransport({
    required this.resolver,
    required this.onHostUsed,
  });

  final XboardDomainResolver resolver;
  final void Function(String host) onHostUsed;

  @override
  Future<Object?> request(
    String method,
    String path, {
    String? token,
    Map<String, Object?>? data,
  }) async {
    final baseUrl = await resolver.resolve();
    onHostUsed(Uri.parse(baseUrl).host);
    return {
      'data': {'email': 'owner@example.com'},
    };
  }
}

class _Record extends ProfilesAction {
  final List<int> updates = [];
  final List<int> deletes = [];
  @override
  Future<void> updateProfile(
    Profile profile, {
    bool showLoading = false,
  }) async {
    updates.add(profile.id);
  }

  @override
  Future<void> deleteProfile(int id) async {
    deletes.add(id);
  }
}

class _FailedStop extends _ImmediateSetupAction {
  @override
  Future<void> setRunning(bool running, {bool initialize = false}) async =>
      throw TimeoutException('stop');
}

class _SlowApply extends _ImmediateSetupAction {
  final started = Completer<void>();
  final release = Completer<void>();
  @override
  Future<void> applyProfile({
    bool silence = false,
    bool force = false,
    Future<void> Function()? preloadInvoke,
  }) async {
    if (!started.isCompleted) started.complete();
    await release.future;
  }
}
