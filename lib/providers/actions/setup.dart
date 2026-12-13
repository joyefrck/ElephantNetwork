part of '../action.dart';

enum _SetupTaskResult { completed, failed, handoffToCoreRestart }

class _RunRequest {
  final bool running;
  final bool initialize;
  final bool resume;

  const _RunRequest({
    required this.running,
    required this.initialize,
    this.resume = false,
  });
}

@Riverpod(keepAlive: true)
class SetupAction extends _$SetupAction {
  Timer? _runtimeTimer;
  final _setupScheduler = SerialTaskScheduler();
  final _listenerScheduler = SerialTaskScheduler();
  _RunRequest? _latestRunRequest;
  DateTime? _startTime;
  String? _appliedStructureMd5;
  int? _appliedProfileId;

  bool get _isRunning => _startTime != null && _startTime!.isBeforeNow;

  @override
  void build() {
    ref.onDispose(() => _runtimeTimer?.cancel());
  }

  SetupParams get _setupParams {
    final selectedMap = ref.read(selectedMapProvider);
    final testUrl = ref.read(
      appSettingProvider.select((state) => state.testUrl),
    );
    return SetupParams(
      selectedMap: selectedMap,
      testUrl: testUrl,
      delayTestTimeout: ref.read(appSettingProvider).testTimeout,
    );
  }

  void fullSetup() {
    if (!ref.read(initProvider)) return;
    ref.read(delayDataSourceProvider.notifier).value = {};
    unawaited(_runSetup(force: true));
    ref.read(logsProvider.notifier).value = FixedList(500);
    ref.read(requestsProvider.notifier).value = FixedList(500);
  }

  void _setLocalRunning(bool running) {
    _runtimeTimer?.cancel();
    _runtimeTimer = null;
    if (!running) {
      _startTime = null;
      debouncer.cancel(FunctionTag.applyProfile);
      _updateRunTime();
      return;
    }

    _startTime ??= DateTime.now();
    _refreshRunningState();
    _runtimeTimer = Timer.periodic(
      const Duration(seconds: 1),
      (_) => _refreshRunningState(),
    );
  }

  void _refreshRunningState() {
    _updateRunTime();
    unawaited(ref.read(commonActionProvider.notifier).updateTraffic());
  }

  void _updateRunTime() {
    final startTime = _startTime;
    ref.read(runTimeProvider.notifier).value = startTime == null
        ? null
        : DateTime.now().millisecondsSinceEpoch -
              startTime.millisecondsSinceEpoch;
  }

  @protected
  Future<DateTime?> serviceStartTime() async => service?.getRunTime();

  Future<void> initStatus() async {
    if (!globalState.needInitStatus) {
      commonPrint.log('init status cancel');
      return;
    }
    commonPrint.log('init status');
    final intent = _latestRunRequest;
    final startTime = await serviceStartTime();
    if (intent != _latestRunRequest) return;
    _startTime = startTime;
    if (_isRunning) {
      final md5 = await preferences.getAppliedConfigMd5();
      if (intent != _latestRunRequest) return;
      globalState.lastConfigMd5 = md5;
      await _run(true, initialize: true, resume: true);
    } else if (ref.read(appSettingProvider).autoRun) {
      await setRunning(true, initialize: true);
    } else {
      await applyProfile(force: true);
    }
  }

  Future<void> setRunning(bool running, {bool initialize = false}) {
    if (running && !initialize && !ref.read(initProvider)) {
      return Future.value();
    }

    return _run(running, initialize: running && initialize);
  }

  Future<void> _run(
    bool running, {
    required bool initialize,
    bool resume = false,
  }) {
    final request = _RunRequest(
      running: running,
      initialize: initialize,
      resume: resume,
    );
    _latestRunRequest = request;
    _setLocalRunning(running);
    if (request.initialize) {
      globalState.needInitStatus = false;
    }
    return running ? _start(request) : _stop(request);
  }

  Future<void> _start(_RunRequest request) async {
    if (request.initialize) {
      try {
        await applyProfile(
          force: !request.resume,
          preloadInvoke: () => _setCoreRunning(request),
        );
      } catch (_) {
        if (_isCurrent(request)) {
          await setRunning(false);
        }
      }
      return;
    }

    await _setCoreRunning(request);
    if (_isCurrent(request)) {
      applyProfileDebounce(force: true, silence: true);
    }
  }

  Future<void> _stop(_RunRequest request) async {
    await _setCoreRunning(request);
    if (!_isCurrent(request)) {
      return;
    }
    try {
      await resetCoreTraffic();
    } catch (error) {
      commonPrint.log(
        'Reset Core traffic: $error',
        logLevel: coreFailureLogLevel(error),
      );
    }
    if (!_isCurrent(request)) return;
    ref.read(trafficsProvider.notifier).clear();
    ref.read(totalTrafficProvider.notifier).value = const Traffic();
    ref.read(checkIpNumProvider.notifier).add();
  }

  Future<void> _setCoreRunning(_RunRequest request) {
    return _listenerScheduler.run(() async {
      if (!_isCurrent(request)) {
        return;
      }
      if (request.running && ref.read(suspendProvider)) {
        return;
      }
      await setCoreRunning(request.running);
    });
  }

  bool _isCurrent(_RunRequest request) => identical(_latestRunRequest, request);

  Future<void> updateConfigDebounce() async {
    debouncer.call(FunctionTag.updateConfig, updateConfig);
  }

  @protected
  Future<bool> setCoreRunning(bool running) {
    return running
        ? coreController.startListener()
        : coreController.stopListener();
  }

  @protected
  Future<void> resetCoreTraffic() => coreController.resetTraffic();

  @visibleForTesting
  Future<void> updateConfig() async {
    final patch = ref.read(patchClashConfigProvider);
    if (patch.generalOverrideKeys != null || patch.tunOverrideKeys != null) {
      await applyProfile(silence: true);
      return;
    }
    await globalState.safeRun(() async {
      final updateParams = ref.read(updateParamsProvider);
      final shouldContinueSetup = await requestAdmin(updateParams.tun.enable);
      if (!shouldContinueSetup) {
        await _restartCoreAfterAuthorization();
        return;
      }
      final message = await coreController.updateConfig(
        updateParams.copyWith.tun(
          enable: _getEffectiveTunEnable(updateParams.tun.enable),
        ),
      );
      ref.read(checkIpNumProvider.notifier).add();
      if (message.isNotEmpty) throw message;
    });
  }

  void tryCheckIp() {
    final isTimeout = ref.read(
      networkDetectionProvider.select(
        (state) => state.ipInfo == null && state.isLoading == false,
      ),
    );
    if (!isTimeout) return;
    ref.read(checkIpNumProvider.notifier).add();
  }

  void applyProfileDebounce({bool silence = false, bool force = false}) {
    debouncer.call(FunctionTag.applyProfile, (silence, force) {
      applyProfile(silence: silence, force: force);
    }, args: [silence, force]);
  }

  void changeMode(Mode mode) {
    String? initialGlobalProxyName;
    if (mode == Mode.global) {
      initialGlobalProxyName = _getInitialGlobalProxyName();
      if (initialGlobalProxyName != null) {
        ref
            .read(profilesActionProvider.notifier)
            .updateCurrentSelectedMap(
              GroupName.GLOBAL.name,
              initialGlobalProxyName,
            );
      }
      ref
          .read(proxiesActionProvider.notifier)
          .updateCurrentGroupName(GroupName.GLOBAL.name);
    }
    ref
        .read(patchClashConfigProvider.notifier)
        .update((state) => state.copyWith(mode: mode));
    if (initialGlobalProxyName != null) {
      unawaited(_applyInitialGlobalProxySelection(initialGlobalProxyName));
    }
  }

  Future<void> _applyInitialGlobalProxySelection(String proxyName) async {
    await globalState.safeRun(
      () => applyProxySelection(GroupName.GLOBAL.name, proxyName),
    );
  }

  String? _getInitialGlobalProxyName() {
    final profile = ref.read(currentProfileProvider);
    if (profile == null ||
        profile.selectedMap[GroupName.GLOBAL.name]?.isNotEmpty == true) {
      return null;
    }
    final groups = ref.read(groupsProvider);
    final globalGroup = groups.getGroup(GroupName.GLOBAL.name);
    final currentGroupName = profile.currentGroupName;
    if (currentGroupName != null &&
        currentGroupName != GroupName.GLOBAL.name &&
        (globalGroup == null ||
            globalGroup.all.any((proxy) => proxy.name == currentGroupName))) {
      return currentGroupName;
    }
    for (final group in groups) {
      if (group.name == GroupName.GLOBAL.name || group.hidden == true) {
        continue;
      }
      if (globalGroup == null ||
          globalGroup.all.any((proxy) => proxy.name == group.name)) {
        return group.name;
      }
    }
    return null;
  }

  @protected
  Future<void> applyProxySelection(String groupName, String proxyName) {
    return ref
        .read(proxiesActionProvider.notifier)
        .changeProxy(groupName: groupName, proxyName: proxyName);
  }

  void autoApplyProfile() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      applyProfile();
    });
  }

  Future<void> applyProfile({
    bool silence = false,
    bool force = false,
    Future<void> Function()? preloadInvoke,
  }) {
    return _runSetup(
      force: force,
      silence: silence,
      preloadInvoke: preloadInvoke,
    );
  }

  Future<void> applyProfileChecked() =>
      _runSetup(silence: true, throwOnFailure: true);

  Future<void> _runSetup({
    bool throwOnFailure = false,
    bool silence = false,
    bool force = false,
    Future<void> Function()? preloadInvoke,
  }) async {
    final result = await _setupScheduler.run(() {
      return _setupConfig(
        force: force,
        silence: silence,
        preloadInvoke: preloadInvoke,
        onUpdated: () async {
          await ref.read(proxiesActionProvider.notifier).updateGroups();
          await ref.read(providersProvider.notifier).syncProviders();
        },
      );
    });
    if (result == _SetupTaskResult.failed && throwOnFailure) {
      throw StateError(currentAppLocalizations.apnsApplyFailed);
    }
    if (result != _SetupTaskResult.handoffToCoreRestart) {
      return;
    }
    await _restartCoreAfterAuthorization();
  }

  Future<void> _restartCoreAfterAuthorization() async {
    try {
      await ref.read(coreActionProvider.notifier).restartCore();
    } catch (_) {
      ref.read(authorizedTunEnableProvider.notifier).value =
          TunAuthorizationState.none;
      _fallbackToSystemProxy();
      rethrow;
    }
  }

  Future<VM2<String, String>> getProfile({
    required SetupState setupState,
    required PatchClashConfig patchConfig,
    Map<String, dynamic>? baseConfig,
    void Function(CompiledProfile)? onCompiled,
  }) async {
    final profileId = setupState.profileId;
    if (profileId == null) {
      const yaml = '{}';
      return VM2(yaml, yaml.toMd5());
    }
    final defaultUA = globalState.packageInfo.ua;
    final networkVM2 = ref.read(
      networkSettingProvider.select(
        (state) => VM2(state.appendSystemDns, state.routeMode),
      ),
    );
    final overrideDns = ref.read(overrideDnsProvider);
    final appendSystemDns = networkVM2.a;
    final routeMode = networkVM2.b;
    final configMap = baseConfig ?? await coreController.getConfig(profileId);
    String? scriptContent;
    final List<Rule> addedRules = [];
    final List<ProxyGroup> proxyGroups = [];
    final List<Rule> rules = [];
    if (setupState.overwriteType == OverwriteType.script) {
      scriptContent = await setupState.script?.content;
    } else if (setupState.overwriteType == OverwriteType.standard) {
      addedRules.addAll(setupState.addedRules);
    } else {
      proxyGroups.addAll(setupState.proxyGroups);
      rules.addAll(setupState.rules);
    }
    final realPatchConfig = patchConfig.copyWith(
      tun: patchConfig.tun.getRealTun(
        routeMode,
        preserveRouteAddress: patchConfig.tunOverrideKeys != null,
      ),
    );
    Map<String, dynamic> rawConfig = configMap;
    if (scriptContent?.isNotEmpty == true) {
      rawConfig = await handleEvaluate(scriptContent!, rawConfig);
    }
    final directory = await appPath.profilesPath;
    final res = await compileProfileTask(
      MakeRealProfileState(
        rules: rules,
        proxyGroups: proxyGroups,
        profilesPath: directory,
        profileId: profileId,
        rawConfig: rawConfig,
        realPatchConfig: realPatchConfig,
        overrideDns: overrideDns,
        appendSystemDns: appendSystemDns,
        networkProps: ref.read(networkSettingProvider),
        authentication: ref
            .read(networkSettingProvider)
            .authentication
            .credentials,
        safeMode: appSafeMode,
        profileSource: setupState.profileSource,
        addedRules: addedRules,
        defaultUA: defaultUA,
      ),
    );
    onCompiled?.call(res);
    return VM2(res.yaml, res.md5);
  }

  Future<String> getProfileWithId(int profileId) async {
    try {
      final setupState = await ref.read(setupStateProvider(profileId).future);
      final patchClashConfig = ref.read(patchClashConfigProvider);
      final res = await getProfile(
        setupState: setupState,
        patchConfig: patchClashConfig,
      );
      return res.a;
    } catch (e) {
      globalState.showNotifier(e.toString());
    }
    return '';
  }

  bool _getEffectiveTunEnable(bool enableTun) {
    final authorizationState = ref.read(authorizedTunEnableProvider);
    return enableTun && authorizationState == TunAuthorizationState.authorized;
  }

  @protected
  Future<AuthorizeCode> authorizeCore() {
    return system.authorizeCore();
  }

  Future<void> prepareDesktopTun() async {
    if (ref.read(authorizedTunEnableProvider) ==
        TunAuthorizationState.unauthorized) {
      ref.read(authorizedTunEnableProvider.notifier).value =
          TunAuthorizationState.none;
    }
    final ready = await requestAdmin(true);
    if (ref.read(authorizedTunEnableProvider) !=
        TunAuthorizationState.authorized) {
      throw StateError(currentAppLocalizations.tunAuthorizationFailed);
    }
    if (!ready) await _restartCoreAfterAuthorization();
  }

  Future<void> applyDesktopTun(bool enable) async {
    if (!ref.read(initProvider)) return;
    await coreController.setTunEnabled(enable);
    ref.read(checkIpNumProvider.notifier).add();
  }

  void _fallbackToSystemProxy() {
    if (!system.isDesktop) return;
    ref
        .read(patchClashConfigProvider.notifier)
        .update((state) => state.copyWith.tun(enable: false));
    ref
        .read(networkSettingProvider.notifier)
        .update((state) => state.copyWith(systemProxy: true));
  }

  @visibleForTesting
  Future<bool> requestAdmin(bool enableTun) async {
    if (!enableTun) {
      return true;
    }
    final authorizationState = ref.read(authorizedTunEnableProvider);
    if (authorizationState != TunAuthorizationState.none) {
      return true;
    }

    final authorizationNotifier = ref.read(
      authorizedTunEnableProvider.notifier,
    );
    authorizationNotifier.value = TunAuthorizationState.unauthorized;

    final code = await authorizeCore();

    switch (code) {
      case AuthorizeCode.success:
        authorizationNotifier.value = TunAuthorizationState.authorized;
        return false;
      case AuthorizeCode.none:
        authorizationNotifier.value = TunAuthorizationState.authorized;
        return true;
      case AuthorizeCode.error:
        _fallbackToSystemProxy();
        return true;
    }
  }

  @protected
  Future<String> applyRuntimeSections(Map<String, dynamic> config) =>
      coreController.updateRuntimeConfig(config);

  @protected
  Future<void> writeRuntimeProfile(String yaml, String md5) async {
    final path = await appPath.configFilePath;
    await File(path).safeWriteAsString(yaml);
    if (system.isAndroid) await preferences.saveAppliedConfigMd5(md5);
  }

  Future<_SetupTaskResult> _setupConfig({
    bool force = false,
    bool silence = false,
    Future<void> Function()? preloadInvoke,
    FutureOr Function()? onUpdated,
  }) async {
    var profile = ref.read(currentProfileProvider);
    final managed = profile?.source == ProfileSource.xboard;
    final session = managed
        ? ref.read(xboardSessionControllerProvider).session
        : null;
    bool current() =>
        !managed ||
        session != null &&
            session.account.accountId == profile?.ownerAccountId &&
            ref.read(xboardSessionControllerProvider).session?.token ==
                session.token &&
            ref.read(currentProfileIdProvider) == profile?.id;
    if (!current()) return _SetupTaskResult.failed;
    final nextProfile = managed ? null : await profile?.checkAndUpdateAndCopy();
    if (nextProfile != null) {
      profile = nextProfile;
      ref.read(profilesProvider.notifier).put(nextProfile);
    }
    commonPrint.log('setup ===> ${profile?.realLabel}');
    final patchConfig = ref.read(patchClashConfigProvider);
    final shouldContinueSetup = await requestAdmin(patchConfig.tun.enable);
    if (!shouldContinueSetup) {
      return _SetupTaskResult.handoffToCoreRestart;
    }
    final effectiveTunEnable = _getEffectiveTunEnable(patchConfig.tun.enable);
    final realPatchConfig = patchConfig.copyWith.tun(
      enable: effectiveTunEnable,
    );
    final setupState = await ref.read(setupStateProvider(profile?.id).future);
    CompiledProfile? compiled;
    final vm2 = await getProfile(
      setupState: setupState,
      patchConfig: realPatchConfig,
      onCompiled: (value) => compiled = value,
    );
    if (!current()) return _SetupTaskResult.failed;
    final yamlString = vm2.a;
    final yamlMd5 = vm2.b;
    if (yamlMd5 == globalState.lastConfigMd5 && force == false) {
      _appliedStructureMd5 = compiled?.structureMd5;
      _appliedProfileId = profile?.id;
      await preloadInvoke?.call();
      return _SetupTaskResult.completed;
    }
    final built = compiled;
    if (!force &&
        built != null &&
        built.structureMd5 == _appliedStructureMd5 &&
        profile?.id == _appliedProfileId &&
        supportsRuntimeConfig(built.runtimeConfig)) {
      final applied = await globalState.safeRun(() async {
        if (!current()) return false;
        final message = await applyRuntimeSections(built.runtimeConfig);
        if (!current()) return false;
        if (message.isNotEmpty) throw StateError(message);
        await writeRuntimeProfile(yamlString, yamlMd5);
        globalState.lastConfigMd5 = yamlMd5;
        await preloadInvoke?.call();
        return true;
      });
      return applied == true
          ? _SetupTaskResult.completed
          : _SetupTaskResult.failed;
    }
    if (system.isAndroid) {
      globalState.lastVpnState = ref.read(vpnStateProvider);
      final sharedState = ref.read(sharedStateProvider);
      await preferences.saveShareState(sharedState);
      await preferences.saveAppliedConfigMd5(null);
    }
    final applied = await globalState.loadingRun(
      () async {
        final configFilePath = await appPath.configFilePath;
        if (!current()) return false;
        await File(configFilePath).safeWriteAsString(yamlString);
        if (!current()) return false;
        final String message;
        try {
          message = await coreController.setupConfig(
            params: _setupParams,
            preloadInvoke: preloadInvoke,
          );
        } catch (_) {
          if (effectiveTunEnable) _fallbackToSystemProxy();
          rethrow;
        }
        if (message.isNotEmpty) {
          if (effectiveTunEnable) _fallbackToSystemProxy();
          throw message;
        }
        if (!current()) return false;
        globalState.lastConfigMd5 = yamlMd5;
        _appliedStructureMd5 = compiled?.structureMd5;
        _appliedProfileId = profile?.id;
        if (system.isAndroid) {
          await preferences.saveAppliedConfigMd5(yamlMd5);
        }
        ref.read(checkIpNumProvider.notifier).add();
        await onUpdated?.call();
        return true;
      },
      silence: true,
      tag: !silence ? LoadingTag.proxies : null,
    );
    return applied == true
        ? _SetupTaskResult.completed
        : _SetupTaskResult.failed;
  }
}
