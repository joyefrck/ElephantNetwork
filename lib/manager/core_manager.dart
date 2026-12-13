import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/core/core.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/features/account/xboard_redaction.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/action.dart';
import 'package:fl_clash/providers/app.dart';
import 'package:fl_clash/providers/config.dart';
import 'package:fl_clash/providers/geo_resource.dart';
import 'package:fl_clash/providers/state.dart';
import 'package:fl_clash/state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class CoreManager extends ConsumerStatefulWidget {
  final Widget child;
  final CoreController controller;

  CoreManager({super.key, required this.child, CoreController? controller})
    : controller = controller ?? coreController;

  @override
  ConsumerState<CoreManager> createState() => _CoreContainerState();
}

class _CoreContainerState extends ConsumerState<CoreManager>
    with CoreEventListener {
  Object? _logWorker;
  int _logRevision = 0;

  void _requestLogSync() {
    _logRevision++;
    if (ref.read(coreStatusProvider) != CoreStatus.connected) {
      _logWorker = null;
      return;
    }
    if (_logWorker != null) return;
    final token = Object();
    _logWorker = token;
    unawaited(_syncLogs(token));
  }

  Future<void> _syncLogs(Object token) async {
    try {
      while (mounted &&
          identical(_logWorker, token) &&
          ref.read(coreStatusProvider) == CoreStatus.connected) {
        final revision = _logRevision;
        final enabled = ref.read(appSettingProvider).openLogs;
        try {
          if (enabled) {
            await widget.controller.startLog();
          } else {
            await widget.controller.stopLog();
          }
        } catch (error) {
          commonPrint.log(
            'Core log subscription: $error',
            logLevel: coreFailureLogLevel(error),
          );
        }
        if (revision == _logRevision) return;
      }
    } finally {
      if (identical(_logWorker, token)) _logWorker = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    return widget.child;
  }

  @override
  void initState() {
    super.initState();
    coreEventManager.addListener(this);
    ref.listenManual(currentProfileIdProvider, (prev, next) {
      if (prev != next) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          ref.read(setupActionProvider.notifier).fullSetup();
        });
      }
    });
    ref.listenManual(updateParamsProvider, (prev, next) {
      if (prev != next) {
        ref.read(setupActionProvider.notifier).updateConfigDebounce();
      }
    });
    ref.listenManual(
      patchClashConfigProvider.select(
        (value) => (
          value.dns,
          value.hosts,
          value.generalOverrideKeys,
          value.dnsOverrideKeys,
          value.tunOverrideKeys,
          value.ntp,
          value.ntpOverrideKeys,
          value.sniffer,
          value.snifferOverrideKeys,
          value.port,
          value.socksPort,
          value.redirPort,
          value.tproxyPort,
          value.globalUa,
          value.keepAliveInterval,
          value.geodataLoader,
          value.tun.dnsMode,
          value.tun.mtu,
          value.tun.strictRoute,
          value.tun.autoDetectInterface,
          value.tun.routeExcludeAddress,
          value.tun.includeInterface,
          value.tun.excludeInterface,
          value.tun.includeUid,
          value.tun.excludeUid,
          value.tun.excludeSrcPort,
          value.tun.excludeDstPort,
          value.tun.udpTimeout,
          value.tun.disableIcmpForwarding,
          value.tun.gso,
          value.tun.congestionController,
        ),
      ),
      (previous, next) {
        if (previous != next && ref.read(initProvider)) {
          ref
              .read(setupActionProvider.notifier)
              .applyProfileDebounce(silence: true);
        }
      },
    );
    ref.listenManual(
      networkSettingProvider.select(
        (value) => (value.includeApns, value.apnsRoute, value.apnsProxy),
      ),
      (previous, next) {
        if (previous != next && ref.read(initProvider)) {
          ref
              .read(setupActionProvider.notifier)
              .applyProfileDebounce(silence: true);
        }
      },
    );
    ref.listenManual(overrideDnsProvider, (previous, next) {
      if (previous != next && ref.read(initProvider)) {
        ref
            .read(setupActionProvider.notifier)
            .applyProfileDebounce(silence: true);
      }
    });
    ref.listenManual(
      appSettingProvider.select((state) => state.openLogs),
      (_, _) => _requestLogSync(),
    );
    ref.listenManual(
      coreStatusProvider,
      (_, _) => _requestLogSync(),
      fireImmediately: true,
    );
  }

  @override
  void dispose() {
    _logWorker = null;
    coreEventManager.removeListener(this);
    super.dispose();
  }

  @override
  Future<void> onDelay(Delay delay) async {
    super.onDelay(delay);
    final proxiesAction = ref.read(proxiesActionProvider.notifier);
    proxiesAction.setDelay(delay);
    debouncer.call(FunctionTag.updateDelay, () async {
      proxiesAction.updateGroupsDebounce();
    }, duration: const Duration(milliseconds: 5000));
  }

  @override
  void onLog(Log log) {
    log = log.copyWith(payload: XboardRedaction.text(log.payload));
    ref.read(logsProvider.notifier).add(log);
    if (log.logLevel == LogLevel.error) {
      globalState.showNotifier(log.payload);
    }
    super.onLog(log);
  }

  @override
  void onRequest(TrackerInfo trackerInfo) async {
    ref.read(requestsProvider.notifier).addRequest(trackerInfo);
    super.onRequest(trackerInfo);
  }

  @override
  Future<void> onLoaded(String providerName) async {
    final ref = globalState.container;
    ref
        .read(providersProvider.notifier)
        .setProvider(await widget.controller.getExternalProvider(providerName));
    debouncer.call(FunctionTag.loadedProvider, () async {
      ref.read(proxiesActionProvider.notifier).updateGroupsDebounce();
    }, duration: const Duration(milliseconds: 5000));
    super.onLoaded(providerName);
  }

  @override
  Future<void> onCrash(String message) async {
    if (ref.read(coreStatusProvider) != CoreStatus.connected) {
      return;
    }
    ref.read(coreStatusProvider.notifier).value = CoreStatus.disconnected;
    if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
      context.showNotifier(message);
    }
    super.onCrash(message);
  }

  @override
  void onGeoUpdate(String geoType, bool updating, bool skipped, String? error) {
    final geoResource = GeoResource.fromJson(geoType.toLowerCase());
    final key = geoResource.updatingKey;
    final l10n = currentAppLocalizations;
    if (updating) {
      globalState.showNotifier(l10n.geoUpdating(geoResource.name));
    } else if (error != null && error.isNotEmpty) {
      globalState.showNotifier(error);
    } else if (skipped) {
      globalState.showNotifier(l10n.geoSkipped(geoResource.name));
    } else {
      globalState.showNotifier(l10n.geoUpdated(geoResource.name));
    }
    ref.read(isUpdatingProvider(key).notifier).value = updating;
    if (!updating) ref.invalidate(geoFileInfoProvider(geoResource));
    super.onGeoUpdate(geoType, updating, skipped, error);
  }
}
