import 'dart:io';

import 'package:dio/dio.dart';

import 'xboard_config.dart';
import 'xboard_domain_resolver.dart';
import 'xboard_models.dart';

enum XboardApiFailureKind {
  noNetwork,
  dnsLookupFailed,
  connectionTimeout,
  responseTimeout,
  localProxyFailed,
  connectionRefused,
  connectionReset,
  sslHandshakeFailed,
  gatewayBadGateway,
  gatewayUnavailable,
  gatewayTimeout,
  gatewayError,
  serverError,
  rateLimited,
  networkUnavailable,
  requestFailed,
}

abstract interface class XboardTransport {
  Future<Object?> request(
    String method,
    String path, {
    String? token,
    Map<String, Object?>? data,
  });
}

String _bareToken(String value) {
  final token = value.trim().replaceFirst(
    RegExp(r'^(?:bearer\s+)+', caseSensitive: false),
    '',
  );
  if (token.isEmpty ||
      token.toLowerCase() == 'bearer' ||
      token.contains(RegExp(r'\s'))) {
    throw const XboardApiException(message: 'invalid_token');
  }
  return token;
}

class DioXboardTransport implements XboardTransport {
  DioXboardTransport({
    String? baseUrl,
    Dio? dio,
    XboardDomainResolver? domainResolver,
    XboardNetworkConnectivityCheck? hasNetworkConnection,
  }) : _domainResolver = domainResolver ?? xboardDomainResolver,
       _hasNetworkConnection =
           hasNetworkConnection ?? defaultXboardNetworkConnectivityCheck,
       _dio =
           dio ??
           Dio(
             BaseOptions(
               baseUrl: baseUrl ?? XboardConfig.baseUrl,
               connectTimeout: const Duration(seconds: 8),
               receiveTimeout: const Duration(seconds: 12),
               sendTimeout: const Duration(seconds: 8),
               responseType: ResponseType.json,
               validateStatus: (status) => status != null && status < 500,
             ),
           );

  final Dio _dio;
  final XboardDomainResolver _domainResolver;
  final XboardNetworkConnectivityCheck _hasNetworkConnection;

  @override
  Future<Object?> request(
    String method,
    String path, {
    String? token,
    Map<String, Object?>? data,
  }) async {
    var base = await _domainResolver.resolve();
    for (var attempt = 0; ; attempt++) {
      try {
        final response = await _dio.request<Object?>(
          Uri.parse(base).resolve(path).toString(),
          data: data,
          options: Options(
            method: method,
            validateStatus: (code) => code != null && code >= 200 && code < 300,
            headers: {
              'Accept': 'application/json',
              if (token != null) 'Authorization': 'Bearer ${_bareToken(token)}',
            },
          ),
        );
        if (path == XboardConfig.quickLoginPath) {
          return (payload: response.data, origin: response.realUri);
        }
        return response.data;
      } on DioException catch (error) {
        if (attempt != 0 || !_canRetry(method, path, error)) {
          throw await _apiException(error);
        }
        final next = await _domainResolver.resolve(
          force: true,
          excludedBaseUrls: {base},
        );
        if (next == base || !_domainResolver.healthyBaseUrls.contains(next)) {
          throw await _apiException(error);
        }
        base = next;
      }
    }
  }

  bool _isSafeRetry(String method) {
    return const {'GET', 'HEAD', 'OPTIONS'}.contains(method.toUpperCase());
  }

  bool _canRetry(String method, String path, DioException error) {
    final code = error.response?.statusCode;
    if (code != null) {
      return _isSafeRetry(method) &&
          (const {502, 503, 504}.contains(code) ||
              code >= 520 && code <= 526 ||
              (code == 401 || code == 403) &&
                  !_isSessionRejection(error.response?.data));
    }
    if (error.type == DioExceptionType.cancel) return false;
    if (_isSafeRetry(method)) return true;
    if (method.toUpperCase() != 'POST' || path != XboardConfig.loginPath) {
      return false;
    }
    if (_isConnectionResetError(error.error)) return false;
    return const {
      DioExceptionType.connectionTimeout,
      DioExceptionType.connectionError,
      DioExceptionType.badCertificate,
    }.contains(error.type);
  }

  bool _isSessionRejection(Object? data) {
    if (data is! Map || data['status'] != 'fail') return false;
    return RegExp(
      r'未登[录陸陆]|登[录陸陆].*过期|封禁|unauthenticated|not logged in|login expired|suspended|banned',
      caseSensitive: false,
    ).hasMatch(data['message']?.toString() ?? '');
  }

  Future<XboardApiException> _apiException(DioException error) async {
    final requestHost = error.requestOptions.uri.host;
    final host = requestHost.isNotEmpty
        ? requestHost
        : Uri.tryParse(_dio.options.baseUrl)?.host;
    final statusCode = error.response?.statusCode;
    if (statusCode != null) {
      final body = error.response?.data;
      final message = body is Map ? body['message']?.toString() ?? '' : '';
      if (statusCode == 403 &&
          _isSessionRejection(body) &&
          RegExp(
            '封禁|banned|suspended',
            caseSensitive: false,
          ).hasMatch(message)) {
        return XboardApiException(
          statusCode: statusCode,
          message: 'account_suspended',
          host: host,
        );
      }
      if (error.requestOptions.uri.path == XboardConfig.loginPath &&
          statusCode != 429 &&
          statusCode < 500) {
        String? reason;
        if (RegExp(
          'captcha|turnstile|验证码|驗證碼|人机|invalid code',
          caseSensitive: false,
        ).hasMatch(message)) {
          reason = 'captcha_required';
        } else if (RegExp(
          'suspended|banned|封禁|禁用|停止使用',
          caseSensitive: false,
        ).hasMatch(message)) {
          reason = 'account_suspended';
        } else if (RegExp(
          'incorrect email or password|invalid credentials|邮箱或密码|郵箱或密碼',
          caseSensitive: false,
        ).hasMatch(message)) {
          reason = 'invalid_credentials';
        }
        if (reason != null) {
          return XboardApiException(
            statusCode: statusCode,
            host: host,
            message: reason,
          );
        }
      }
      if ((statusCode == 401 || statusCode == 403) &&
          !_isSessionRejection(body)) {
        return XboardApiException(
          statusCode: statusCode,
          host: host,
          message: 'gateway_denied',
          failureKind: XboardApiFailureKind.gatewayError,
        );
      }
      return _statusCodeException(statusCode, host: host);
    }
    final underlying = error.error;
    if (await _hasNetworkConnection() == false ||
        _isNoNetworkError(underlying)) {
      return XboardApiException(
        message: 'network_unavailable',
        failureKind: XboardApiFailureKind.noNetwork,
        host: host,
      );
    }
    if (error.type == DioExceptionType.badCertificate ||
        _isSslError(underlying)) {
      return XboardApiException(
        message: 'network_unavailable',
        failureKind: XboardApiFailureKind.sslHandshakeFailed,
        host: host,
      );
    }
    if (_isDnsLookupError(underlying)) {
      return XboardApiException(
        message: 'network_unavailable',
        failureKind: XboardApiFailureKind.dnsLookupFailed,
        host: host,
      );
    }
    if (_isConnectionRefusedError(underlying)) {
      return XboardApiException(
        message: 'network_unavailable',
        failureKind: _isLoopbackSocketError(underlying)
            ? XboardApiFailureKind.localProxyFailed
            : XboardApiFailureKind.connectionRefused,
        host: host,
      );
    }
    if (_isConnectionResetError(underlying)) {
      return XboardApiException(
        message: 'network_unavailable',
        failureKind: XboardApiFailureKind.connectionReset,
        host: host,
      );
    }
    if (error.type == DioExceptionType.connectionTimeout) {
      return XboardApiException(
        message: 'connection_timeout',
        failureKind: XboardApiFailureKind.connectionTimeout,
        host: host,
      );
    }
    if (error.type == DioExceptionType.sendTimeout ||
        error.type == DioExceptionType.receiveTimeout) {
      return XboardApiException(
        message: 'connection_timeout',
        failureKind: XboardApiFailureKind.responseTimeout,
        host: host,
      );
    }
    if (error.type == DioExceptionType.connectionError) {
      return XboardApiException(
        message: 'network_unavailable',
        failureKind: XboardApiFailureKind.networkUnavailable,
        host: host,
      );
    }
    return XboardApiException(
      message: 'request_failed',
      failureKind: XboardApiFailureKind.requestFailed,
      host: host,
    );
  }

  XboardApiException _statusCodeException(int statusCode, {String? host}) {
    if (statusCode == 429) {
      return XboardApiException(
        statusCode: statusCode,
        message: 'request_failed',
        failureKind: XboardApiFailureKind.rateLimited,
        host: host,
      );
    }
    if (statusCode == 502) {
      return XboardApiException(
        statusCode: statusCode,
        message: 'server_unavailable',
        failureKind: XboardApiFailureKind.gatewayBadGateway,
        host: host,
      );
    }
    if (statusCode == 503) {
      return XboardApiException(
        statusCode: statusCode,
        message: 'server_unavailable',
        failureKind: XboardApiFailureKind.gatewayUnavailable,
        host: host,
      );
    }
    if (statusCode == 504) {
      return XboardApiException(
        statusCode: statusCode,
        message: 'server_unavailable',
        failureKind: XboardApiFailureKind.gatewayTimeout,
        host: host,
      );
    }
    if (statusCode >= 520 && statusCode <= 526) {
      return XboardApiException(
        statusCode: statusCode,
        message: 'server_unavailable',
        failureKind: XboardApiFailureKind.gatewayError,
        host: host,
      );
    }
    if (statusCode >= 500) {
      return XboardApiException(
        statusCode: statusCode,
        message: 'server_unavailable',
        failureKind: XboardApiFailureKind.serverError,
        host: host,
      );
    }
    return XboardApiException(statusCode: statusCode, host: host);
  }

  bool _isNoNetworkError(Object? error) {
    final details = _socketDetails(error);
    final code = details.$1;
    final text = details.$2;
    if (code != null &&
        const {
          50,
          51,
          65,
          100,
          101,
          113,
          1231,
          10050,
          10051,
          10065,
        }.contains(code)) {
      return true;
    }
    return text.contains('network is unreachable') ||
        text.contains('no route to host') ||
        text.contains('network is down') ||
        text.contains('software caused connection abort');
  }

  bool _isSslError(Object? error) {
    if (error is HandshakeException || error is TlsException) return true;
    final text = (error?.toString() ?? '').toLowerCase();
    return text.contains('certificate_verify_failed') ||
        text.contains('handshake_failure') ||
        text.contains('wrong_version_number') ||
        text.contains('tlsv1') ||
        text.contains('ssl');
  }

  bool _isDnsLookupError(Object? error) {
    final details = _socketDetails(error);
    final code = details.$1;
    final text = details.$2;
    if (code != null && const {7, 8, 11001, 11002, 11004}.contains(code)) {
      return true;
    }
    return text.contains('failed host lookup') ||
        text.contains('name or service not known') ||
        text.contains('nodename nor servname') ||
        text.contains('temporary failure in name resolution') ||
        text.contains('no address associated with hostname') ||
        text.contains('getaddrinfo');
  }

  bool _isConnectionRefusedError(Object? error) {
    final details = _socketDetails(error);
    final code = details.$1;
    final text = details.$2;
    if (code != null && const {61, 111, 10061}.contains(code)) {
      return true;
    }
    return text.contains('connection refused');
  }

  bool _isLoopbackSocketError(Object? error) {
    if (error is SocketException) {
      final address = error.address;
      if (address != null && address.isLoopback) return true;
    }
    final text = (error?.toString() ?? '').toLowerCase();
    return text.contains('127.0.0.1') ||
        text.contains('localhost') ||
        text.contains('::1');
  }

  bool _isConnectionResetError(Object? error) {
    final details = _socketDetails(error);
    final code = details.$1;
    final text = details.$2;
    if (code != null && const {54, 104, 10053, 10054}.contains(code)) {
      return true;
    }
    return text.contains('connection reset') ||
        text.contains('connection closed before full header') ||
        text.contains('broken pipe') ||
        text.contains('connection terminated during handshake') ||
        text.contains('unexpected eof');
  }

  (int?, String) _socketDetails(Object? error) {
    if (error is SocketException) {
      final code = error.osError?.errorCode;
      final text = '${error.message} ${error.osError?.message ?? ''}'
          .toLowerCase();
      return (code, text);
    }
    if (error is HttpException) {
      return (null, error.message.toLowerCase());
    }
    return (null, (error?.toString() ?? '').toLowerCase());
  }
}

typedef LoginVerificationResult = ({String field, String value});

class LoginChallenge {
  const LoginChallenge._(this.field, this.siteKey, this.origin);
  final String field;
  final String siteKey;
  final String origin;
}

class XboardApi {
  XboardApi({XboardTransport? transport})
    : _transport = transport ?? DioXboardTransport();

  final XboardTransport _transport;

  Future<LoginChallenge> loginChallenge(String origin) async {
    final config = _dataMap(
      await _transport.request('GET', '/api/v1/guest/comm/config'),
    );
    final (key, field) = switch (config['captcha_type']) {
      'turnstile' => ('turnstile_site_key', 'turnstile_token'),
      'recaptcha-v3' => ('recaptcha_v3_site_key', 'recaptcha_v3_token'),
      'recaptcha' => ('recaptcha_site_key', 'recaptcha_data'),
      _ => throw const XboardApiException(message: 'invalid_captcha'),
    };
    final site = config[key];
    if (site is! String ||
        !RegExp(r'^[a-zA-Z0-9_-]+$').hasMatch(site) ||
        Uri.parse(origin).scheme != 'https') {
      throw const XboardApiException(message: 'invalid_captcha');
    }
    return LoginChallenge._(field, site, '${Uri.parse(origin).origin}/');
  }

  Future<String> login(
    String email,
    String password, {
    LoginVerificationResult? verification,
  }) async {
    final payload = await _transport.request(
      'POST',
      XboardConfig.loginPath,
      data: {
        'email': email.trim(),
        'password': password,
        if (verification != null &&
            const {
              'turnstile_token',
              'recaptcha_data',
              'recaptcha_v3_token',
            }.contains(verification.field))
          verification.field: verification.value,
      },
    );
    final data = _dataMap(payload);
    final token = data['auth_data'] as String?;
    if (token == null || token.trim().isEmpty) {
      throw const XboardApiException(message: 'missing_auth_data');
    }
    return _bareToken(token);
  }

  Future<void> revokeCurrentSession(String token) async {
    final sessions = _data(
      await _transport.request('GET', XboardConfig.sessionsPath, token: token),
    );
    final current = sessions is List
        ? sessions
              .whereType<Map>()
              .where((entry) => entry['is_current'] == true)
              .singleOrNull
        : null;
    final id = int.tryParse(current?['id']?.toString() ?? '');
    if (id == null || id <= 0) {
      throw const XboardApiException(message: 'unknown_session');
    }
    final result = await _transport.request(
      'POST',
      XboardConfig.revokeSessionPath,
      token: token,
      data: {'session_id': id},
    );
    if (_data(result) != true) {
      throw const XboardApiException(message: 'revoke_failed');
    }
  }

  Future<XboardAccount> account(String token) async {
    final payload = await _transport.request(
      'GET',
      XboardConfig.userInfoPath,
      token: token,
    );
    final data = _dataMap(payload);
    final email = data['email'];
    if (email is! String ||
        !RegExp(r'^[^@\s]+@[^@\s]+$').hasMatch(email.trim())) {
      throw const XboardApiException(message: 'invalid_account');
    }
    return XboardAccount.fromJson({...data, 'email': email.trim()});
  }

  Future<Uri> managedSubscription(String token) async {
    final payload = await _transport.request(
      'GET',
      XboardConfig.subscribeInfoPath,
      token: token,
    );
    final source = _dataMap(payload)['subscribe_url'] as String?;
    if (source == null || source.trim().isEmpty) {
      throw const XboardApiException(message: 'missing_subscribe_url');
    }
    final uri = XboardConfig.managedSubscriptionUri(source);
    if (uri.scheme != 'https' || uri.host.isEmpty) {
      throw const XboardApiException(message: 'invalid_subscribe_url');
    }
    return uri;
  }

  Future<Uri> quickLogin(String token, String redirect) async {
    final payload = await _transport.request(
      'POST',
      XboardConfig.quickLoginPath,
      token: token,
      data: {'redirect': redirect},
    );
    final result = payload is ({Object? payload, Uri origin}) ? payload : null;
    final value = _data(result == null ? payload : result.payload);
    if (value is! String) {
      throw const XboardApiException(message: 'missing_quick_login_url');
    }
    final uri = Uri.tryParse(value);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
      throw const XboardApiException(message: 'invalid_quick_login_url');
    }
    final baseUri = result?.origin;
    if (baseUri != null &&
        (baseUri.scheme != 'https' || baseUri.host.isEmpty)) {
      throw const XboardApiException(message: 'invalid_quick_login_url');
    }
    return uri.replace(
      scheme: baseUri?.scheme,
      host: baseUri?.host,
      port: baseUri?.port,
      path: uri.path.isEmpty || uri.path == '/' ? '/app' : uri.path,
    );
  }

  static Map<String, Object?> _dataMap(Object? payload) {
    final value = _data(payload);
    if (value is! Map) {
      throw const XboardApiException(message: 'invalid_response');
    }
    return value.map((key, value) => MapEntry(key.toString(), value));
  }

  static Object? _data(Object? payload) {
    if (payload is! Map) {
      throw const XboardApiException(message: 'invalid_response');
    }
    final status = payload['status'];
    if (status is String && status != 'success') {
      throw const XboardApiException(message: 'request_rejected');
    }
    return payload['data'];
  }
}

class XboardApiException implements Exception {
  const XboardApiException({
    this.statusCode,
    this.message = 'request_failed',
    this.failureKind,
    this.host,
  });

  final int? statusCode;
  final String message;
  final XboardApiFailureKind? failureKind;
  final String? host;

  bool get isUnauthorized =>
      (statusCode == 401 || statusCode == 403) &&
      (message == 'request_failed' || message == 'account_suspended');

  @override
  String toString() =>
      'XboardApiException($message, $statusCode, $failureKind, $host)';
}
