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
  Future<bool>? _loginPending;
  int _generation = 0;
  _SessionOperation? _active;

  XboardSessionState state = const XboardSessionState.loading();

  Future<bool> restore() => _run((op) async {
    _setState(const XboardSessionState.loading());
    final email = await op.wait(_store.readEmail());
    _setState(XboardSessionState.loading(email: email));
    final token = await op.wait(_store.readToken());
    if (token == null || token.isEmpty) {
      _setUnauthenticated();
      return false;
    }
    if (_resolveDomain != null) await op.wait(_resolveDomain());
    return _activate(op, token);
  });

  Future<bool> login(
    String email,
    String password, {
    LoginVerificationResult? verification,
  }) {
    if (_loginPending != null) return _loginPending!;
    final address = email.trim();
    final request = _run((op) async {
      _setState(XboardSessionState.authenticating(address));
      final previous = await op.wait(_store.readToken());
      if (previous == null) await op.wait(_store.saveEmail(address));
      String token;
      try {
        token = await op.wait(
          _api.login(address, password, verification: verification),
        );
      } on XboardApiException catch (error) {
        if (op.active) _setUnauthenticated(error);
        return false;
      }
      return _activate(op, token, loginEmail: address);
    });
    _loginPending = request;
    return request.whenComplete(() {
      if (identical(_loginPending, request)) _loginPending = null;
    });
  }

  Future<bool> refresh() => _run((op) async {
    final session = state.session;
    if (session == null) return false;
    return _activate(op, session.token, previous: session);
  });

  Future<bool> _activate(
    _SessionOperation op,
    String token, {
    String? loginEmail,
    XboardSession? previous,
  }) async {
    XboardAccount account;
    try {
      account = await op.wait(_api.account(token));
    } on XboardApiException catch (error) {
      if (!error.isUnauthorized) rethrow;
      if (op.active) {
        if (loginEmail == null) {
          await _endSession(reason: error);
        } else {
          _setUnauthenticated(error);
        }
      }
      return false;
    }
    final expected = loginEmail?.toLowerCase() ?? previous?.account.accountId;
    if (expected != null && expected != account.accountId) {
      throw const XboardApiException(message: 'invalid_account');
    }
    if (previous == null) await op.wait(_managedProfile.prepare(account));
    if (loginEmail != null) {
      await op.wait(
        _store.saveSession(token, account.email, isCurrent: () => op.active),
      );
    }
    if (!op.active) return false;
    _setState(
      XboardSessionState.authenticated(
        XboardSession(token: token, account: account),
      ),
    );
    return true;
  }

  Future<bool> syncManagedProfile({int maxRetries = 0}) => _run((op) async {
    final session = state.session;
    if (session == null) return false;
    final limit = maxRetries.clamp(0, _managedProfileRetryDelays.length);
    for (var attempt = 0; ; attempt++) {
      try {
        await op.wait(_managedProfile.prepare(session.account));
        Uri subscription;
        try {
          subscription = await op.wait(_api.managedSubscription(session.token));
        } on XboardApiException catch (error) {
          if (!error.isUnauthorized) rethrow;
          try {
            await op.wait(_api.account(session.token));
          } on XboardApiException catch (confirmation) {
            if (op.active && confirmation.isUnauthorized) {
              await _endSession(reason: confirmation);
              return false;
            }
            rethrow;
          }
          rethrow;
        }
        await op.wait(_managedProfile.reconcile(subscription, session.account));
        if (!op.active) return false;
        _setState(XboardSessionState.authenticated(session));
        return true;
      } catch (error) {
        if (!op.active) return false;
        if (error is TimeoutException ||
            attempt >= limit ||
            !_isRetryableProfileError(error)) {
          rethrow;
        }
        await op.wait(_retryDelay(_managedProfileRetryDelays[attempt]));
      }
    }
  });

  bool _isRetryableProfileError(Object error) {
    if (error is! XboardApiException) return true;
    final statusCode = error.statusCode;
    if (statusCode != null) return statusCode >= 500;
    return !const {
      'missing_subscribe_url',
      'invalid_subscribe_url',
    }.contains(error.message);
  }

  void _cancel() {
    _generation++;
    _active?.cancel();
    _loginPending = null;
    _onCancelSync?.call();
  }

  Future<void> logout() {
    final token = state.session?.token;
    _cancel();
    _setUnauthenticated();
    return _serialized(() => _endSession(revoke: token));
  }

  Future<void> _endSession({String? revoke, Object? reason}) async {
    _setUnauthenticated(reason);
    Object? failure;
    Future<void> cleanup(Future<void> Function() task, String code) async {
      try {
        await task().timeout(const Duration(seconds: 8));
      } catch (_) {
        if (failure == null || code == 'local_cleanup_failed') {
          failure = XboardApiException(message: code);
        }
      }
    }

    await Future.wait([
      cleanup(_store.clear, 'local_cleanup_failed'),
      cleanup(_managedProfile.stopAndRemove, 'local_cleanup_failed'),
      if (revoke != null)
        cleanup(() => _api.revokeCurrentSession(revoke), 'revoke_failed'),
    ]);
    _setUnauthenticated(failure ?? reason);
  }

  void runtimeFailed(String token) {
    if (state.session?.token != token) return;
    _cancel();
    _unavailable(const XboardApiException(message: 'runtime_failed'));
  }

  void _unavailable(Object error) {
    _setState(
      XboardSessionState(
        status: XboardSessionStatus.unavailable,
        email: state.email ?? state.session?.account.email,
        error: error,
      ),
    );
  }

  Future<bool> _run(Future<bool> Function(_SessionOperation op) action) {
    final generation = _generation;
    return _serialized(() async {
      if (generation != _generation) return false;
      final op = _SessionOperation();
      _active = op;
      try {
        return await action(op);
      } catch (error) {
        if (generation != _generation) return false;
        if (error is TimeoutException) _onCancelSync?.call();
        if (state.isAuthenticated) {
          _setState(
            XboardSessionState.authenticated(state.session, error: error),
          );
        } else {
          _unavailable(error);
        }
        return false;
      } finally {
        op.cancel();
        _active = null;
      }
    });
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

class _SessionOperation {
  final _cancelled = Completer<void>();
  final _elapsed = Stopwatch()..start();

  bool get active => !_cancelled.isCompleted;

  void cancel() {
    if (active) _cancelled.complete();
  }

  Future<T> wait<T>(Future<T> future) async {
    final remaining = const Duration(seconds: 30) - _elapsed.elapsed;
    final value = await Future.any<T>([
      future,
      _cancelled.future.then<T>((_) => throw StateError('cancelled')),
    ]).timeout(remaining);
    if (!active) throw StateError('cancelled');
    return value;
  }
}
