import 'dart:async';
import 'dart:convert';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'xboard_config.dart';
import 'xboard_network_error.dart';

typedef XboardNetworkConnectivityCheck = Future<bool?> Function();

Future<bool?> defaultXboardNetworkConnectivityCheck() async {
  try {
    final results = await Connectivity().checkConnectivity();
    if (results.isEmpty ||
        results.every((item) => item == ConnectivityResult.none)) {
      return false;
    }
    return true;
  } catch (_) {
    return null;
  }
}

enum XboardDomainResolutionPhase {
  idle,
  loadingConfig,
  probing,
  selected,
  manual,
  fallback,
  offline,
}

class XboardDomainResolutionState {
  const XboardDomainResolutionState({
    required this.phase,
    this.selectedUrl,
    this.latencyMs,
    this.candidateCount = 0,
  });

  const XboardDomainResolutionState.idle()
    : phase = XboardDomainResolutionPhase.idle,
      selectedUrl = null,
      latencyMs = null,
      candidateCount = 0;

  final XboardDomainResolutionPhase phase;
  final String? selectedUrl;
  final int? latencyMs;
  final int candidateCount;

  String? get host {
    final value = selectedUrl;
    if (value == null || value.isEmpty) return null;
    final host = Uri.tryParse(value)?.host;
    return host == null || host.isEmpty ? null : host;
  }

  bool get isResolving =>
      phase == XboardDomainResolutionPhase.loadingConfig ||
      phase == XboardDomainResolutionPhase.probing;
}

abstract interface class XboardDomainTransport {
  Future<Object?> fetchConfig(Uri uri);

  Future<bool> probe(Uri uri);
}

class DioXboardDomainTransport implements XboardDomainTransport {
  DioXboardDomainTransport({Dio? dio})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 4),
              receiveTimeout: const Duration(seconds: 4),
            ),
          );

  final Dio _dio;

  @override
  Future<Object?> fetchConfig(Uri uri) async {
    final response = await _dio.getUri<Object?>(
      uri,
      options: Options(
        sendTimeout: const Duration(seconds: 3),
        receiveTimeout: const Duration(seconds: 3),
      ),
    );
    return response.data;
  }

  @override
  Future<bool> probe(Uri uri) async {
    await _dio.getUri<Object?>(
      uri,
      options: Options(
        sendTimeout: const Duration(seconds: 4),
        receiveTimeout: const Duration(seconds: 4),
        headers: const {'Cache-Control': 'no-cache', 'Pragma': 'no-cache'},
        validateStatus: (status) =>
            status != null && status >= 200 && status < 400,
      ),
    );
    return true;
  }
}

abstract interface class XboardDomainStore {
  Future<String?> read();

  Future<void> write(String value);
}

abstract interface class XboardDomainCandidatesStore {
  Future<List<XboardDomainCandidate>> readCandidates();

  Future<void> writeCandidates(List<XboardDomainCandidate> candidates);
}

abstract interface class XboardManualDomainStore {
  Future<String?> readManual();
  Future<void> writeManual(String? url);
}

class PreferencesXboardDomainStore
    implements
        XboardDomainStore,
        XboardDomainCandidatesStore,
        XboardManualDomainStore {
  static const _manualKey = 'xboard.manual_api_base_url';

  @override
  Future<String?> readManual() async =>
      (await SharedPreferences.getInstance()).getString(_manualKey);

  @override
  Future<void> writeManual(String? url) async {
    final prefs = await SharedPreferences.getInstance();
    if (url == null) {
      await prefs.remove(_manualKey);
    } else {
      await prefs.setString(_manualKey, url);
    }
  }

  static const _key = 'xboard.runtime_api_base_url';
  static const _candidatesKey = 'xboard.runtime_api_domain_candidates';

  @override
  Future<String?> read() async {
    return (await SharedPreferences.getInstance()).getString(_key);
  }

  @override
  Future<void> write(String value) async {
    await (await SharedPreferences.getInstance()).setString(_key, value);
  }

  @override
  Future<List<XboardDomainCandidate>> readCandidates() async {
    final raw = (await SharedPreferences.getInstance()).getString(
      _candidatesKey,
    );
    if (raw == null || raw.trim().isEmpty) return const [];
    final decoded = jsonDecode(raw);
    if (decoded is! List) return const [];
    return XboardDomainResolver.parseCandidates(decoded);
  }

  @override
  Future<void> writeCandidates(List<XboardDomainCandidate> candidates) async {
    final encoded = jsonEncode([
      for (final item in candidates)
        {'url': item.url, 'weight': item.weight, 'healthPath': item.healthPath},
    ]);
    await (await SharedPreferences.getInstance()).setString(
      _candidatesKey,
      encoded,
    );
  }
}

class XboardDomainResolver {
  XboardDomainResolver({
    XboardDomainTransport? transport,
    XboardDomainStore? store,
    XboardNetworkConnectivityCheck? hasNetworkConnection,
    Duration retryCooldown = const Duration(seconds: 10),
  }) : _transport = transport ?? DioXboardDomainTransport(),
       _store = store ?? PreferencesXboardDomainStore(),
       _hasNetworkConnection =
           hasNetworkConnection ?? defaultXboardNetworkConnectivityCheck,
       _retryCooldown = retryCooldown;

  final XboardDomainTransport _transport;
  final XboardDomainStore _store;
  final XboardNetworkConnectivityCheck _hasNetworkConnection;
  final Duration _retryCooldown;
  final ValueNotifier<XboardDomainResolutionState> _state = ValueNotifier(
    const XboardDomainResolutionState.idle(),
  );
  Future<String>? _activeResolve;
  String? _current;
  DateTime? _lastResolvedAt;
  Set<String> _unhealthyHosts = const {};
  List<String> _healthyBaseUrls = const [];
  int _generation = 0;

  String get current => _current ?? XboardConfig.baseUrl;

  Set<String> get unhealthyHosts => _unhealthyHosts;

  List<String> get healthyBaseUrls => _healthyBaseUrls;

  ValueListenable<XboardDomainResolutionState> get stateListenable => _state;

  XboardDomainResolutionState get state => _state.value;

  String? _manualUrl;
  bool _preferenceLoaded = false;
  Future<void> _preferenceWrite = Future.value();
  final _choices = ValueNotifier<List<XboardDomainChoice>>([
    for (final candidate in _seeds) XboardDomainChoice(candidate),
  ]);

  ValueListenable<List<XboardDomainChoice>> get choices => _choices;
  String? get manualUrl => _manualUrl;

  static final _seeds = [
    for (final seed in XboardConfig.fallbackDomains)
      XboardDomainCandidate(
        url: seed.url,
        weight: seed.weight,
        healthPath: XboardConfig.healthPath,
      ),
  ];

  Future<void> selectManual(String url) {
    if (!_choices.value.any((item) => item.candidate.url == url)) {
      throw ArgumentError.value(url, 'url');
    }
    _setManual(url);
    return _saveManual(url);
  }

  void _setManual(String url) {
    _preferenceLoaded = true;
    _manualUrl = url;
    _current = url;
    _state.value = XboardDomainResolutionState(
      phase: XboardDomainResolutionPhase.manual,
      selectedUrl: url,
      candidateCount: _choices.value.length,
    );
  }

  Future<void> _saveManual(String? url) {
    final store = _store;
    if (store is! XboardManualDomainStore) return Future.value();
    return _preferenceWrite = _preferenceWrite.then((_) async {
      try {
        await (store as XboardManualDomainStore)
            .writeManual(url)
            .timeout(const Duration(seconds: 1));
      } catch (_) {}
    });
  }

  Future<String> useAutomatic() async {
    _preferenceLoaded = true;
    _manualUrl = null;
    final saved = _saveManual(null);
    final next = resolve(force: true);
    await saved;
    return next;
  }

  Future<void> refresh() async {
    if (_manualUrl == null) {
      await resolve(force: true);
      return;
    }
    await _probeFirstAvailable(
      generation: ++_generation,
      candidates: [for (final choice in _choices.value) choice.candidate],
    );
  }

  Future<String> resolve({
    bool force = false,
    Set<String> excludedBaseUrls = const {},
  }) async {
    if (_manualUrl != null) return _manualUrl!;
    if (!force && _activeResolve != null) return _activeResolve!;
    if (!force && _current != null) {
      if (_state.value.phase == XboardDomainResolutionPhase.selected) {
        return _current!;
      }
      if (_lastResolvedAt != null &&
          DateTime.now().difference(_lastResolvedAt!) < _retryCooldown) {
        return _current!;
      }
    }
    final future = _resolve(excludedBaseUrls);
    _activeResolve = future;
    try {
      return await future;
    } finally {
      if (identical(_activeResolve, future)) _activeResolve = null;
    }
  }

  Future<String> _resolve(Set<String> excludedBaseUrls) async {
    final generation = ++_generation;
    _emitState(
      generation,
      XboardDomainResolutionState(
        phase: XboardDomainResolutionPhase.loadingConfig,
        selectedUrl: _current,
      ),
    );
    final cached = _normalize(await _readCachedUrl());
    final fallback = cached == null || cached == XboardConfig.legacyBaseUrl
        ? _normalize(XboardConfig.baseUrl)!
        : cached;
    final offline =
        defaultTargetPlatform != TargetPlatform.windows &&
        await _connectivity() == false;
    if (generation != _generation) return current;
    final excluded = excludedBaseUrls.map(_normalize).nonNulls.toSet();
    final candidates = await _candidates(offline: offline);
    if (generation != _generation) return current;
    final store = _store;
    if (!_preferenceLoaded && store is XboardManualDomainStore) {
      String? saved;
      try {
        saved = await (store as XboardManualDomainStore).readManual().timeout(
          const Duration(seconds: 1),
        );
      } catch (_) {}
      if (generation != _generation) return current;
      if (!_preferenceLoaded && saved != null) {
        if (candidates.any((item) => item.url == saved)) {
          _setManual(saved);
        } else {
          unawaited(_saveManual(null));
        }
      }
    }
    _preferenceLoaded = true;
    final manual = _manualUrl;
    if (manual != null && !candidates.any((item) => item.url == manual)) {
      candidates.add(
        _choices.value
            .firstWhere((item) => item.candidate.url == manual)
            .candidate,
      );
    }
    if (offline) {
      _choices.value = [
        for (final candidate in candidates) XboardDomainChoice(candidate),
      ];
      if (manual != null) return manual;
      _current = fallback;
      _lastResolvedAt = DateTime.now();
      _unhealthyHosts = const {};
      _healthyBaseUrls = const [];
      _emitState(
        generation,
        XboardDomainResolutionState(
          phase: XboardDomainResolutionPhase.offline,
          selectedUrl: fallback,
          candidateCount: candidates.length,
        ),
      );
      return fallback;
    }
    if (manual == null) {
      _emitState(
        generation,
        XboardDomainResolutionState(
          phase: XboardDomainResolutionPhase.probing,
          selectedUrl: _current,
          candidateCount: candidates.length,
        ),
      );
    }
    final probes = _probeFirstAvailable(
      generation: generation,
      candidates: candidates,
      excluded: excluded,
    );
    if (manual != null) return manual;
    final winner = await probes;
    if (generation != _generation || _manualUrl != null) return current;
    if (winner != null) {
      _current = winner.candidate.url;
      _lastResolvedAt = DateTime.now();
      await _writeCachedUrl(winner.candidate.url);
      if (generation != _generation || _manualUrl != null) return current;
      _emitState(
        generation,
        XboardDomainResolutionState(
          phase: XboardDomainResolutionPhase.selected,
          selectedUrl: winner.candidate.url,
          latencyMs: winner.latency,
          candidateCount: candidates.length,
        ),
      );
      return winner.candidate.url;
    }
    final connected = await _connectivity();
    if (generation != _generation || _manualUrl != null) return current;
    _current = fallback;
    _lastResolvedAt = DateTime.now();
    _emitState(
      generation,
      XboardDomainResolutionState(
        phase: connected == false
            ? XboardDomainResolutionPhase.offline
            : XboardDomainResolutionPhase.fallback,
        selectedUrl: fallback,
        candidateCount: candidates.length,
      ),
    );
    return fallback;
  }

  void _emitState(int generation, XboardDomainResolutionState nextState) {
    if (generation == _generation) {
      _state.value = nextState;
    }
  }

  Future<XboardDomainChoice?> _probeFirstAvailable({
    required int generation,
    required List<XboardDomainCandidate> candidates,
    Set<String> excluded = const {},
  }) {
    if (generation == _generation) {
      _healthyBaseUrls = const [];
      _unhealthyHosts = const {};
      _choices.value = [
        for (final candidate in candidates)
          XboardDomainChoice(
            candidate,
            checking: !excluded.contains(candidate.url),
          ),
      ];
    }
    final pending = candidates
        .where((item) => !excluded.contains(item.url))
        .toList();
    if (pending.isEmpty) {
      return Future.value(null);
    }
    final completer = Completer<XboardDomainChoice?>();
    final healthyUrls = <String>[];
    final unhealthyHosts = <String>{};
    var remaining = pending.length;
    for (final candidate in pending) {
      unawaited(
        _runProbe(candidate)
            .then((probe) {
              if (generation == _generation) {
                _choices.value = [
                  for (final item in _choices.value)
                    if (item.candidate == candidate) probe else item,
                ];
              }
              if (probe.available) {
                if (!healthyUrls.contains(probe.candidate.url)) {
                  healthyUrls.add(probe.candidate.url);
                }
                if (generation == _generation) {
                  _healthyBaseUrls = List<String>.unmodifiable(healthyUrls);
                }
                if (!completer.isCompleted) {
                  if (generation == _generation) {
                    _unhealthyHosts = Set<String>.unmodifiable(unhealthyHosts);
                  }
                  completer.complete(probe);
                }
              } else {
                final host = Uri.tryParse(probe.candidate.url)?.host;
                if (host != null && host.isNotEmpty) {
                  unhealthyHosts.add(host);
                  if (generation == _generation) {
                    _unhealthyHosts = Set<String>.unmodifiable(unhealthyHosts);
                  }
                }
              }
            })
            .whenComplete(() {
              remaining--;
              if (remaining == 0 && !completer.isCompleted) {
                completer.complete(null);
              }
            }),
      );
    }
    return completer.future;
  }

  Future<XboardDomainChoice> _runProbe(XboardDomainCandidate candidate) async {
    final stopwatch = Stopwatch()..start();
    try {
      final available = await _transport
          .probe(Uri.parse(candidate.url).resolve(candidate.healthPath))
          .timeout(const Duration(seconds: 5));
      return XboardDomainChoice(
        candidate,
        latency: available ? stopwatch.elapsedMilliseconds : null,
        failure: available ? null : XboardApiFailureKind.networkUnavailable,
      );
    } catch (error) {
      return XboardDomainChoice(
        candidate,
        statusCode: error is DioException ? error.response?.statusCode : null,
        failure: error is TimeoutException
            ? XboardApiFailureKind.responseTimeout
            : classifyXboardNetworkError(error),
      );
    }
  }

  Future<bool?> _connectivity() async {
    try {
      return await _hasNetworkConnection().timeout(const Duration(seconds: 2));
    } catch (_) {
      return null;
    }
  }

  Future<String?> _readCachedUrl() async {
    try {
      return await _store.read().timeout(const Duration(seconds: 1));
    } catch (_) {
      return null;
    }
  }

  Future<void> _writeCachedUrl(String value) async {
    try {
      await _store.write(value).timeout(const Duration(seconds: 1));
    } catch (_) {}
  }

  Future<List<XboardDomainCandidate>> _candidates({
    required bool offline,
  }) async {
    final remote = offline
        ? const <XboardDomainCandidate>[]
        : await _fetchRemoteCandidates();
    final result = <XboardDomainCandidate>[];
    if (remote.isNotEmpty) {
      await _writeCachedCandidates(remote);
      result.addAll(remote);
    } else {
      final cachedCandidates = await _readCachedCandidates();
      result.addAll(cachedCandidates);
      result.addAll(_seeds);
      result.add(
        XboardDomainCandidate(
          url: _normalize(XboardConfig.baseUrl)!,
          weight: 0,
          healthPath: XboardConfig.healthPath,
        ),
      );
    }
    final seen = <String>{};
    final unique = result.where((candidate) => seen.add(candidate.url)).toList()
      ..sort((left, right) => right.weight.compareTo(left.weight));
    return unique;
  }

  Future<List<XboardDomainCandidate>> _fetchRemoteCandidates() async {
    final uris = <Uri>[];
    final seen = <String>{};
    for (final raw in [
      XboardConfig.domainConfigUrl,
      XboardConfig.domainConfigFallbackUrl,
    ]) {
      final uri = Uri.tryParse(raw.trim());
      if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) continue;
      if (seen.add(uri.toString())) {
        uris.add(uri);
      }
    }
    if (uris.isEmpty) return const [];
    final completer = Completer<List<XboardDomainCandidate>>();
    var remaining = uris.length;
    for (final uri in uris) {
      unawaited(
        _transport
            .fetchConfig(uri)
            .then((payload) {
              final parsed = _parsePayload(payload);
              if (parsed.isNotEmpty && !completer.isCompleted) {
                completer.complete(parsed);
              }
            })
            .catchError((_) {})
            .whenComplete(() {
              remaining--;
              if (remaining == 0 && !completer.isCompleted) {
                completer.complete(const []);
              }
            }),
      );
    }
    return completer.future.timeout(
      const Duration(seconds: 4),
      onTimeout: () => const [],
    );
  }

  Future<List<XboardDomainCandidate>> _readCachedCandidates() async {
    final store = _store;
    if (store is XboardDomainCandidatesStore) {
      try {
        return await (store as XboardDomainCandidatesStore)
            .readCandidates()
            .timeout(const Duration(seconds: 1));
      } catch (_) {
        return const [];
      }
    }
    return const [];
  }

  Future<void> _writeCachedCandidates(
    List<XboardDomainCandidate> candidates,
  ) async {
    final store = _store;
    if (store is XboardDomainCandidatesStore) {
      try {
        await (store as XboardDomainCandidatesStore)
            .writeCandidates(candidates)
            .timeout(const Duration(seconds: 1));
      } catch (_) {}
    }
  }

  static List<XboardDomainCandidate> _parsePayload(Object? payload) {
    if (payload is Map && payload['domains'] is List) {
      return parseCandidates(payload['domains'] as List);
    }
    return const [];
  }

  static List<XboardDomainCandidate> parseCandidates(List<Object?> items) {
    final result = <XboardDomainCandidate>[];
    for (final item in items) {
      if (item is! Map || item['enabled'] == false) continue;
      final url = _normalize(item['url']?.toString());
      if (url == null) continue;
      final healthPath = item['healthPath']?.toString().trim();
      result.add(
        XboardDomainCandidate(
          url: url,
          weight: int.tryParse(item['weight']?.toString() ?? '') ?? 0,
          healthPath: healthPath == null || healthPath.isEmpty
              ? XboardConfig.healthPath
              : healthPath.startsWith('/')
              ? healthPath
              : '/$healthPath',
        ),
      );
    }
    return result;
  }

  static String? _normalize(String? value) {
    final uri = Uri.tryParse(value?.trim() ?? '');
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        uri.path.replaceAll('/', '').isNotEmpty) {
      return null;
    }
    return uri.replace(path: '').toString();
  }
}

class XboardDomainCandidate {
  const XboardDomainCandidate({
    required this.url,
    required this.weight,
    required this.healthPath,
  });

  final String url;
  final int weight;
  final String healthPath;
}

class XboardDomainChoice {
  const XboardDomainChoice(
    this.candidate, {
    this.checking = false,
    this.latency,
    this.failure,
    this.statusCode,
  });

  final XboardDomainCandidate candidate;
  final bool checking;
  final int? latency;
  final XboardApiFailureKind? failure;
  final int? statusCode;

  bool get available => latency != null;
}

final xboardDomainResolver = XboardDomainResolver();
