import 'dart:async';
import 'dart:convert';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'xboard_config.dart';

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
    try {
      final response = await _dio.getUri<Object?>(
        uri,
        options: Options(
          sendTimeout: const Duration(seconds: 4),
          receiveTimeout: const Duration(seconds: 4),
          headers: const {'Cache-Control': 'no-cache', 'Pragma': 'no-cache'},
          validateStatus: (status) => status != null && status < 500,
        ),
      );
      final status = response.statusCode ?? 0;
      return status >= 200 && status < 400;
    } catch (_) {
      return false;
    }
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

class PreferencesXboardDomainStore
    implements XboardDomainStore, XboardDomainCandidatesStore {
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

  Future<String> resolve({
    bool force = false,
    Set<String> excludedBaseUrls = const {},
  }) async {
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
    final fallback = cached ?? _normalize(XboardConfig.baseUrl)!;
    if (await _connectivity() == false) {
      if (generation == _generation) {
        _current = fallback;
        _lastResolvedAt = DateTime.now();
        _unhealthyHosts = const {};
        _healthyBaseUrls = const [];
        _emitState(
          generation,
          XboardDomainResolutionState(
            phase: XboardDomainResolutionPhase.offline,
            selectedUrl: fallback,
          ),
        );
      }
      return fallback;
    }
    final excluded = excludedBaseUrls.map(_normalize).nonNulls.toSet();
    final candidates = (await _candidates(
      fallback,
    )).where((candidate) => !excluded.contains(candidate.url)).toList();
    _emitState(
      generation,
      XboardDomainResolutionState(
        phase: XboardDomainResolutionPhase.probing,
        selectedUrl: _current,
        candidateCount: candidates.length,
      ),
    );
    final winner = await _probeFirstAvailable(
      generation: generation,
      candidates: candidates,
    );
    if (winner != null) {
      if (generation == _generation) {
        _current = winner.candidate.url;
        _lastResolvedAt = DateTime.now();
        await _writeCachedUrl(winner.candidate.url);
        _emitState(
          generation,
          XboardDomainResolutionState(
            phase: XboardDomainResolutionPhase.selected,
            selectedUrl: winner.candidate.url,
            latencyMs: winner.latency,
            candidateCount: candidates.length,
          ),
        );
      }
      return winner.candidate.url;
    }
    final connected = await _connectivity();
    if (generation == _generation) {
      _current = fallback;
      _lastResolvedAt = DateTime.now();
      _unhealthyHosts = const {};
      _healthyBaseUrls = const [];
      if (connected == false) {
        _emitState(
          generation,
          XboardDomainResolutionState(
            phase: XboardDomainResolutionPhase.offline,
            selectedUrl: fallback,
            candidateCount: candidates.length,
          ),
        );
      } else {
        await _writeCachedUrl(fallback);
        _emitState(
          generation,
          XboardDomainResolutionState(
            phase: XboardDomainResolutionPhase.fallback,
            selectedUrl: fallback,
            candidateCount: candidates.length,
          ),
        );
      }
    }
    return fallback;
  }

  void _emitState(int generation, XboardDomainResolutionState nextState) {
    if (generation == _generation) {
      _state.value = nextState;
    }
  }

  Future<_Probe?> _probeFirstAvailable({
    required int generation,
    required List<XboardDomainCandidate> candidates,
  }) {
    if (generation == _generation) {
      _healthyBaseUrls = const [];
      _unhealthyHosts = const {};
    }
    if (candidates.isEmpty) {
      return Future.value(null);
    }
    final completer = Completer<_Probe?>();
    final healthyUrls = <String>[];
    final unhealthyHosts = <String>{};
    var remaining = candidates.length;
    for (final candidate in candidates) {
      unawaited(
        _runProbe(candidate)
            .then((probe) {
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

  Future<_Probe> _runProbe(XboardDomainCandidate candidate) async {
    final stopwatch = Stopwatch()..start();
    try {
      final available = await _transport
          .probe(Uri.parse(candidate.url).resolve(candidate.healthPath))
          .timeout(const Duration(seconds: 5));
      stopwatch.stop();
      return _Probe(candidate, available, stopwatch.elapsedMilliseconds);
    } catch (_) {
      stopwatch.stop();
      return _Probe(candidate, false, stopwatch.elapsedMilliseconds);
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

  Future<List<XboardDomainCandidate>> _candidates(String fallback) async {
    final remote = await _fetchRemoteCandidates();
    final result = <XboardDomainCandidate>[];
    if (remote.isNotEmpty) {
      await _writeCachedCandidates(remote);
      result.addAll(remote);
    } else {
      final cachedCandidates = await _readCachedCandidates();
      result.addAll(cachedCandidates);
      for (final seed in XboardConfig.fallbackDomains) {
        final url = _normalize(seed.url);
        if (url == null) continue;
        result.add(
          XboardDomainCandidate(
            url: url,
            weight: seed.weight,
            healthPath: XboardConfig.healthPath,
          ),
        );
      }
    }
    result.add(
      XboardDomainCandidate(
        url: fallback,
        weight: 0,
        healthPath: XboardConfig.healthPath,
      ),
    );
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
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return null;
    return uri
        .replace(path: uri.path.replaceAll(RegExp(r'/+$'), ''))
        .toString();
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

class _Probe {
  const _Probe(this.candidate, this.available, this.latency);

  final XboardDomainCandidate candidate;
  final bool available;
  final int latency;
}

final xboardDomainResolver = XboardDomainResolver();
