import 'dart:async';

import 'xboard_api.dart';
import 'xboard_models.dart';
import 'xboard_session_store.dart';

abstract interface class XboardManagedProfileGateway {
  Future<void> prepare(XboardAccount account);

  Future<void> reconcile(Uri subscription, XboardAccount account);

  Future<void> stopAndRemove();
}

class XboardSessionCoordinator {
  XboardSessionCoordinator({
    required XboardApi api,
    required XboardSessionStore store,
    required XboardManagedProfileGateway managedProfile,
    Future<String> Function()? resolveDomain,
    void Function(XboardSessionState state)? onChanged,
    Future<void> Function(Duration delay)? retryDelay,
    void Function()? onCancelSync,
  }) : _api = api,
       _store = store,
       _managedProfile = managedProfile,
       _resolveDomain = resolveDomain,
       _onChanged = onChanged,
       _retryDelay = retryDelay ?? Future<void>.delayed,
       _onCancelSync = onCancelSync;

  static const _managedProfileRetryDelays = [
    Duration(seconds: 1),
    Duration(seconds: 2),
    Duration(seconds: 4),
  ];

  final XboardApi _api;
  final XboardSessionStore _store;
  final XboardManagedProfileGateway _managedProfile;
  final Future<String> Function()? _resolveDomain;
  final void Function(XboardSessionState state)? _onChanged;
  final Future<void> Function(Duration delay) _retryDelay;
  final void Function()? _onCancelSync;
  Future<void> _pending = Future.value();
  int _logoutEpoch = 0;

  XboardSessionState state = const XboardSessionState.loading();

  Future<bool> restore() => _serialized(_restore);

  Future<bool> _restore() async {
    _setState(const XboardSessionState.loading());
    String? email;
    String? token;
    try {
      email = await _store.readEmail();
      token = await _store.readToken();
    } catch (_) {
      _setUnauthenticated();
      return false;
    }
    if (token == null || token.isEmpty) {
      _setState(
        XboardSessionState(
          status: XboardSessionStatus.unauthenticated,
          email: email,
        ),
      );
      return false;
    }
    _setState(XboardSessionState.loading(email: email));
    try {
      await _resolveDomain?.call();
    } catch (_) {}
    return _activate(token, persist: false, exposeFailure: false);
  }

  Future<bool> login(String email, String password) {
    return _serialized(() => _login(email, password));
  }

  Future<bool> _login(String email, String password) async {
    _setState(XboardSessionState.authenticating(email.trim()));
    try {
      await _store.saveEmail(email);
      final token = await _api.login(email, password);
      return await _activate(token, persist: true);
    } catch (error) {
      _setUnauthenticated(error);
      return false;
    }
  }

  Future<bool> refresh() => _serialized(_refresh);

  Future<bool> _refresh() async {
    final session = state.session;
    if (session == null) return false;
    return _activate(session.token, persist: false, keepSessionOnFailure: true);
  }

  Future<bool> syncManagedProfile({int maxRetries = 0}) {
    return _serialized(
      () => _syncManagedProfile(maxRetries: maxRetries.clamp(0, 3)),
    );
  }

  Future<bool> _syncManagedProfile({required int maxRetries}) async {
    final session = state.session;
    if (session == null) return false;
    final epoch = _logoutEpoch;
    Object? lastError;
    for (var attempt = 0; attempt <= maxRetries; attempt++) {
      if (epoch != _logoutEpoch) return false;
      try {
        await _managedProfile.prepare(session.account);
        if (epoch != _logoutEpoch) return false;
        final subscription = await _api.managedSubscription(session.token);
        if (epoch != _logoutEpoch) return false;
        await _managedProfile
            .reconcile(subscription, session.account)
            .timeout(
              const Duration(seconds: 30),
              onTimeout: () {
                _onCancelSync?.call();
                throw TimeoutException('managed_profile_reconcile_timeout');
              },
            );
        _setState(XboardSessionState.authenticated(session));
        return true;
      } catch (error) {
        lastError = error;
        if (epoch != _logoutEpoch) return false;
        if (attempt == maxRetries || !_isRetryableProfileError(error)) break;
        await _retryDelay(_managedProfileRetryDelays[attempt]);
        if (epoch != _logoutEpoch) return false;
      }
    }
    if (epoch != _logoutEpoch) return false;
    _setState(XboardSessionState.authenticated(session, error: lastError));
    return false;
  }

  bool _isRetryableProfileError(Object error) {
    if (error is! XboardApiException) return true;
    final statusCode = error.statusCode;
    if (statusCode != null) return statusCode >= 500;
    return !const {
      'missing_subscribe_url',
      'invalid_subscribe_url',
    }.contains(error.message);
  }

  Future<void> logout() {
    _logoutEpoch++;
    _onCancelSync?.call();
    return _serialized(_logout);
  }

  Future<void> _logout() async {
    Object? failure;
    try {
      await _managedProfile.stopAndRemove();
    } catch (error) {
      failure = error;
    }
    try {
      await _store.clear();
    } catch (error) {
      failure ??= error;
    }
    _setUnauthenticated(failure);
  }

  Future<bool> _activate(
    String token, {
    required bool persist,
    bool keepSessionOnFailure = false,
    bool exposeFailure = true,
  }) async {
    try {
      final account = await _api.account(token);
      if (persist) {
        await _store.saveSession(token, account.email);
      }
      _setState(
        XboardSessionState.authenticated(
          XboardSession(token: token, account: account),
        ),
      );
      return true;
    } on XboardApiException catch (error) {
      if (error.isUnauthorized) {
        await _managedProfile.stopAndRemove();
        await _store.clear();
        _setUnauthenticated(exposeFailure ? error : null);
        return false;
      }
      if (keepSessionOnFailure && state.session != null) {
        _setState(
          XboardSessionState.authenticated(state.session, error: error),
        );
      } else if (exposeFailure) {
        _setState(
          XboardSessionState(
            status: XboardSessionStatus.unavailable,
            email: state.email,
            error: error,
          ),
        );
      } else {
        _setUnauthenticated();
      }
      return false;
    } catch (error) {
      if (keepSessionOnFailure && state.session != null) {
        _setState(
          XboardSessionState.authenticated(state.session, error: error),
        );
      } else if (exposeFailure) {
        _setState(
          XboardSessionState(
            status: XboardSessionStatus.unavailable,
            email: state.email,
            error: error,
          ),
        );
      } else {
        _setUnauthenticated();
      }
      return false;
    }
  }

  void _setUnauthenticated([Object? error]) {
    _setState(
      XboardSessionState(
        status: XboardSessionStatus.unauthenticated,
        email: state.email ?? state.session?.account.email,
        error: error,
      ),
    );
  }

  void _setState(XboardSessionState value) {
    state = value;
    _onChanged?.call(value);
  }

  Future<T> _serialized<T>(Future<T> Function() operation) {
    final completer = Completer<T>();
    _pending = _pending.then((_) async {
      try {
        completer.complete(await operation());
      } catch (error, stackTrace) {
        completer.completeError(error, stackTrace);
      }
    });
    return completer.future;
  }
}
