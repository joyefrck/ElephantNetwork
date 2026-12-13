import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/features/account/account.dart';
import 'package:fl_clash/features/account/xboard_managed_profile.dart';
import 'package:fl_clash/models/models.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import 'action.dart';
import 'app.dart';
import 'config.dart';
import 'database.dart';

part 'generated/account.g.dart';

@Riverpod(keepAlive: true)
XboardDomainResolver accountDomainResolver(Ref ref) => xboardDomainResolver;

@Riverpod(keepAlive: true)
XboardApi xboardApi(Ref ref) {
  return XboardApi(
    transport: DioXboardTransport(
      domainResolver: ref.read(accountDomainResolverProvider),
    ),
  );
}

@Riverpod(keepAlive: true)
XboardSessionStore xboardSessionStore(Ref ref) => XboardSessionStore();

@Riverpod(keepAlive: true)
XboardManagedProfileGateway xboardManagedProfileGateway(Ref ref) {
  return RiverpodXboardManagedProfileGateway(ref);
}

@Riverpod(keepAlive: true)
class XboardSessionController extends _$XboardSessionController {
  late final XboardSessionCoordinator _coordinator;

  @override
  XboardSessionState build() {
    final domainResolver = ref.read(accountDomainResolverProvider);
    final managedProfile = ref.read(xboardManagedProfileGatewayProvider);
    _coordinator = XboardSessionCoordinator(
      api: ref.read(xboardApiProvider),
      store: ref.read(xboardSessionStoreProvider),
      managedProfile: managedProfile,
      resolveDomain: () =>
          domainResolver.resolve(force: !domainResolver.state.isResolving),
      onChanged: (value) {
        if (!ref.mounted) return;
        if (!value.isAuthenticated) {
          ref.read(initProvider.notifier).value = false;
        }
        state = value;
      },
      onCancelSync: managedProfile is RiverpodXboardManagedProfileGateway
          ? managedProfile.cancelActiveReconcile
          : null,
    );
    return _coordinator.state;
  }

  Future<bool> restore() => _coordinator.restore();

  Future<bool> login(
    String email,
    String password, {
    LoginVerificationResult? verification,
  }) async {
    final authenticated = await _coordinator.login(
      email,
      password,
      verification: verification,
    );
    if (authenticated) {
      ref.read(currentPageLabelProvider.notifier).toPage(PageLabel.dashboard);
    }
    return authenticated;
  }

  Future<bool> refresh() => _coordinator.refresh();

  Future<bool> syncManagedProfile({int maxRetries = 0}) {
    return _coordinator.syncManagedProfile(maxRetries: maxRetries);
  }

  void runtimeFailed(String token) => _coordinator.runtimeFailed(token);

  Future<void> logout() => _coordinator.logout();
}

class RiverpodXboardManagedProfileGateway
    implements XboardManagedProfileGateway {
  RiverpodXboardManagedProfileGateway(
    this.ref, {
    Future<Profile> Function(Profile profile)? updateProfile,
    bool Function()? hasNodes,
    XboardDomainResolver? domainResolver,
  }) : _updateProfile = updateProfile,
       _hasNodes = hasNodes ?? (() => ref.read(groupsProvider).isNotEmpty),
       _domainResolver = domainResolver;

  final Ref ref;
  final Future<Profile> Function(Profile profile)? _updateProfile;
  final bool Function() _hasNodes;
  final XboardDomainResolver? _domainResolver;
  CancelToken? _activeCancelToken;

  void cancelActiveReconcile() {
    final token = _activeCancelToken;
    if (token != null && !token.isCancelled) {
      token.cancel('managed_profile_sync_cancelled');
    }
  }

  XboardDomainResolver get _resolver =>
      _domainResolver ?? ref.read(accountDomainResolverProvider);

  @override
  Future<void> prepare(XboardAccount account) async {
    cancelActiveReconcile();
    final token = _activeCancelToken = CancelToken();
    try {
      await dataMutationQueue.run(() => _prepare(account, token, apply: false));
    } finally {
      if (identical(_activeCancelToken, token)) _activeCancelToken = null;
    }
  }

  Future<void> _prepare(
    XboardAccount account,
    CancelToken token, {
    required bool apply,
  }) async {
    if (token.isCancelled) return;
    final currentId = ref.read(currentProfileIdProvider);
    final current = ref.read(profilesProvider).getProfile(currentId);
    if (isXboardProfileForAccount(current, account.accountId)) {
      return;
    }
    ref.read(currentProfileIdProvider.notifier).value = null;
    _clearNodes();
    final setup = ref.read(setupActionProvider.notifier);
    try {
      if (currentId != null || apply) {
        await setup.setRunning(false).timeout(const Duration(seconds: 6));
      }
      if (apply && !token.isCancelled) {
        await setup
            .applyProfile(silence: true, force: true)
            .timeout(const Duration(seconds: 10));
      }
    } finally {
      _clearNodes();
    }
  }

  void _clearNodes() {
    ref.read(groupsProvider.notifier).value = [];
    ref.read(providersProvider.notifier).value = [];
    ref.read(delayDataSourceProvider.notifier).value = {};
  }

  @override
  Future<void> reconcile(Uri subscription, XboardAccount account) async {
    cancelActiveReconcile();
    final token = _activeCancelToken = CancelToken();
    try {
      await dataMutationQueue.run(() => _prepare(account, token, apply: true));
      if (token.isCancelled) return;
      final existing = ref
          .read(profilesProvider)
          .where(
            (profile) => isXboardProfileForAccount(profile, account.accountId),
          )
          .firstOrNull;
      Object? lastError;
      for (final uri in _subscriptionCandidates(subscription)) {
        if (token.isCancelled) return;
        final candidate = buildXboardManagedProfile(
          existing: existing,
          subscription: uri,
          account: account,
        );
        Profile updated;
        Uint8List? bytes;
        try {
          if (_updateProfile != null) {
            updated = await _updateProfile(candidate);
          } else {
            final download = await candidate.download(cancelToken: token);
            updated = download.profile;
            bytes = download.bytes;
          }
        } catch (error) {
          if (token.isCancelled) return;
          lastError = error;
          continue;
        }
        if (token.isCancelled) return;
        await dataMutationQueue.run(
          () => _commit(updated, bytes, existing, token),
        );
        return;
      }
      throw lastError ?? StateError('managed_subscription_unavailable');
    } finally {
      if (identical(_activeCancelToken, token)) _activeCancelToken = null;
    }
  }

  Future<void> _commit(
    Profile candidate,
    Uint8List? bytes,
    Profile? previous,
    CancelToken token,
  ) async {
    if (token.isCancelled) return;
    final selection = ref.read(currentProfileIdProvider.notifier);
    final profiles = ref.read(profilesProvider.notifier);
    final setup = ref.read(setupActionProvider.notifier);
    final actions = ref.read(profilesActionProvider.notifier);
    final restoreSelection =
        previous != null && ref.read(currentProfileIdProvider) == previous.id;
    File? file;
    Uint8List? backup;
    var replaced = false;
    var staged = false;
    var saved = false;
    try {
      if (bytes != null) {
        file = File(await appPath.getProfilePath(candidate.id.toString()));
        if (await file.exists()) backup = await file.readAsBytes();
        if (token.isCancelled) return;
        candidate = await candidate.saveFile(bytes);
        replaced = true;
      }
      if (token.isCancelled) throw StateError('cancelled');
      profiles.acceptCommitted(candidate);
      staged = true;
      selection.value = candidate.id;
      _clearNodes();
      await setup
          .applyProfile(silence: true, force: true)
          .timeout(const Duration(seconds: 20));
      if (token.isCancelled ||
          ref.read(currentProfileIdProvider) != candidate.id) {
        throw StateError('cancelled');
      }
      if (!_hasNodes()) throw StateError('managed_profile_has_no_nodes');
      await profiles.put(candidate);
      saved = true;
      if (token.isCancelled) throw StateError('cancelled');
    } catch (_) {
      if (staged) {
        selection.value = null;
        _clearNodes();
        profiles.restoreManagedProfile(candidate.id, previous);
      }
      if (replaced && file != null) {
        if (backup == null) {
          await file.safeDelete();
        } else {
          await file.safeWriteAsBytes(backup);
        }
      }
      if (saved) {
        if (previous != null) {
          await profiles.put(previous);
        } else {
          await profiles.del(candidate.id);
        }
      }
      if (staged && !token.isCancelled) {
        if (restoreSelection && (bytes == null || backup != null)) {
          selection.value = previous.id;
        }
        await setup
            .applyProfile(silence: true, force: true)
            .timeout(const Duration(seconds: 8));
        if (token.isCancelled || !_hasNodes()) {
          selection.value = null;
          _clearNodes();
        }
      }
      rethrow;
    }
    for (final stale
        in ref
            .read(profilesProvider)
            .where(
              (profile) =>
                  profile.source == ProfileSource.xboard &&
                  profile.id != candidate.id,
            )) {
      if (token.isCancelled) return;
      await actions.deleteProfile(stale.id);
    }
  }

  List<Uri> _subscriptionCandidates(Uri subscription) {
    final resolver = _resolver;
    final state = resolver.state;
    final healthyBaseUrls = resolver.healthyBaseUrls.isNotEmpty
        ? resolver.healthyBaseUrls
        : [
            if (state.phase == XboardDomainResolutionPhase.selected &&
                state.selectedUrl != null)
              state.selectedUrl!,
          ];
    final alternates = <Uri>[];
    final seen = <String>{subscription.toString()};
    for (final baseUrl in healthyBaseUrls) {
      final resolvedUri = Uri.tryParse(baseUrl);
      if (resolvedUri == null ||
          resolvedUri.scheme != 'https' ||
          resolvedUri.host.isEmpty ||
          resolvedUri.host == subscription.host) {
        continue;
      }
      final alternate = subscription.replace(
        scheme: resolvedUri.scheme,
        host: resolvedUri.host,
        port: resolvedUri.port,
      );
      if (seen.add(alternate.toString())) {
        alternates.add(alternate);
      }
    }
    if (alternates.isEmpty) {
      return [subscription];
    }
    final defaultHost = Uri.tryParse(XboardConfig.baseUrl)?.host;
    final deprioritizeOriginal =
        resolver.unhealthyHosts.contains(subscription.host) ||
        (defaultHost != null &&
            defaultHost.isNotEmpty &&
            subscription.host == defaultHost);
    if (deprioritizeOriginal) {
      return [...alternates, subscription];
    }
    return [subscription, ...alternates];
  }

  @override
  Future<void> stopAndRemove() async {
    cancelActiveReconcile();
    final current = ref
        .read(profilesProvider)
        .getProfile(ref.read(currentProfileIdProvider));
    if (current?.source == ProfileSource.xboard) {
      ref.read(currentProfileIdProvider.notifier).value = null;
    }
    _clearNodes();
    Object? failure;
    try {
      await ref
          .read(setupActionProvider.notifier)
          .setRunning(false)
          .timeout(const Duration(seconds: 4));
    } catch (error) {
      failure = error;
    }
    await dataMutationQueue.run(() async {
      final managed = ref
          .read(profilesProvider)
          .where((p) => p.source == ProfileSource.xboard);
      for (final profile in managed) {
        try {
          await ref
              .read(profilesActionProvider.notifier)
              .deleteProfile(profile.id);
        } catch (error) {
          failure ??= error;
        }
      }
      _clearNodes();
    });
    if (failure != null) throw failure!;
  }
}
