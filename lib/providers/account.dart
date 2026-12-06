import 'package:dio/dio.dart';
import 'package:fl_clash/common/data_mutation.dart';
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
      resolveDomain: () => domainResolver.resolve(
        force: !domainResolver.state.isResolving,
      ),
      onChanged: (value) => state = value,
      onCancelSync: managedProfile is RiverpodXboardManagedProfileGateway
          ? managedProfile.cancelActiveReconcile
          : null,
    );
    return _coordinator.state;
  }

  Future<bool> restore() => _coordinator.restore();

  Future<bool> login(String email, String password) async {
    final authenticated = await _coordinator.login(email, password);
    if (authenticated) {
      ref.read(currentPageLabelProvider.notifier).toPage(PageLabel.dashboard);
    }
    return authenticated;
  }

  Future<bool> refresh() => _coordinator.refresh();

  Future<bool> syncManagedProfile({int maxRetries = 0}) {
    return _coordinator.syncManagedProfile(maxRetries: maxRetries);
  }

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
  Future<void> prepare(XboardAccount account) =>
      dataMutationQueue.run(() => _prepare(account));

  Future<void> _prepare(XboardAccount account) async {
    final currentId = ref.read(currentProfileIdProvider);
    final current = ref.read(profilesProvider).getProfile(currentId);
    if (isXboardProfileForAccount(current, account.accountId)) {
      return;
    }
    ref.read(currentProfileIdProvider.notifier).value = null;
    _clearNodes();
    final setup = ref.read(setupActionProvider.notifier);
    try {
      await setup.setRunning(false);
      await setup.applyProfile(silence: true, force: true);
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
    await prepare(account);
    final cancelToken = CancelToken();
    _activeCancelToken = cancelToken;
    try {
      final managedProfiles = ref
          .read(profilesProvider)
          .where((profile) => profile.source == ProfileSource.xboard)
          .toList();
      final existing = managedProfiles
          .where((profile) => profile.ownerAccountId == account.accountId)
          .firstOrNull;
      final uris = _subscriptionCandidates(subscription);
      Profile? updated;
      Object? lastError;
      for (final uri in uris) {
        if (cancelToken.isCancelled) {
          throw DioException.requestCancelled(
            requestOptions: RequestOptions(path: uri.toString()),
            reason: cancelToken.cancelError?.error,
          );
        }
        final candidate = buildXboardManagedProfile(
          existing: existing,
          subscription: uri,
          account: account,
        );
        try {
          updated = await (_updateProfile != null
              ? _updateProfile(candidate)
              : candidate.update(cancelToken: cancelToken));
          break;
        } catch (error) {
          if (cancelToken.isCancelled ||
              (error is DioException &&
                  error.type == DioExceptionType.cancel)) {
            rethrow;
          }
          lastError = error;
        }
      }
      if (updated == null) {
        throw lastError!;
      }
      if (cancelToken.isCancelled) {
        return;
      }
      final committed = updated;
      await dataMutationQueue.run(() async {
        if (cancelToken.isCancelled) return;
        final currentManagedProfiles = ref
            .read(profilesProvider)
            .where((profile) => profile.source == ProfileSource.xboard)
            .toList();
        await ref.read(profilesActionProvider.notifier).putProfile(committed);
        ref.read(currentProfileIdProvider.notifier).value = committed.id;
        for (final stale in currentManagedProfiles.where(
          (profile) => profile.id != committed.id,
        )) {
          await ref
              .read(profilesActionProvider.notifier)
              .deleteProfile(stale.id);
        }
        _clearNodes();
        await ref
            .read(setupActionProvider.notifier)
            .applyProfile(silence: true, force: true);
        if (!_hasNodes()) throw StateError('managed_profile_has_no_nodes');
      });
    } finally {
      if (identical(_activeCancelToken, cancelToken)) {
        _activeCancelToken = null;
      }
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
  Future<void> stopAndRemove() => dataMutationQueue.run(() => _stopAndRemove());

  Future<void> _stopAndRemove() async {
    final profiles = ref.read(profilesProvider);
    final managedProfiles = profiles
        .where((profile) => profile.source == ProfileSource.xboard)
        .toList();
    final currentId = ref.read(currentProfileIdProvider);
    if (managedProfiles.any((profile) => profile.id == currentId)) {
      await ref.read(setupActionProvider.notifier).setRunning(false);
    }
    for (final profile in managedProfiles) {
      await ref.read(profilesActionProvider.notifier).deleteProfile(profile.id);
    }
  }
}
