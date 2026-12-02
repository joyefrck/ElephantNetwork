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
  Uri? _websiteBaseUri;

  Uri? get websiteBaseUri => _websiteBaseUri;

  @override
  Future<Object?> request(
    String method,
    String path, {
    String? token,
    Map<String, Object?>? data,
  }) async {
    _dio.options.baseUrl = await _domainResolver.resolve();
    Response<Object?> response;
    try {
      response = await _send(method, path, token: token, data: data);
    } on DioException catch (error) {
      if (!_canRetry(method, path, error)) {
        throw await _apiException(error);
      }
      final previous = _dio.options.baseUrl;
      final next = await _domainResolver.resolve(
        force: true,
        excludedBaseUrls: {previous},
      );
      if (next == previous) throw await _apiException(error);
      _dio.options.baseUrl = next;
      try {
        response = await _send(method, path, token: token, data: data);
      } on DioException catch (retryError) {
        throw await _apiException(retryError);
      }
    }
    final statusCode = response.statusCode ?? 0;
    if (statusCode < 200 || statusCode >= 300) {
      final host = response.requestOptions.uri.host.isNotEmpty
          ? response.requestOptions.uri.host
          : Uri.tryParse(_dio.options.baseUrl)?.host;
      throw _statusCodeException(statusCode, host: host);
    }
    if (path == XboardConfig.quickLoginPath) {
      _websiteBaseUri = response.realUri;
    }
    return response.data;
  }

  Future<Response<Object?>> _send(
    String method,
    String path, {
    String? token,
    Map<String, Object?>? data,
  }) {
    return _dio.request<Object?>(
      path,
      data: data,
      options: Options(
        method: method,
        headers: {
          'Accept': 'application/json',
          if (token != null) 'Authorization': 'Bearer $token',
        },
      ),
    );
  }

  bool _isSafeRetry(String method) {
    return const {'GET', 'HEAD', 'OPTIONS'}.contains(method.toUpperCase());
  }

  bool _canRetry(String method, String path, DioException error) {
    if (error.response != null) return false;
    if (_isSafeRetry(method)) return true;
    if (method.toUpperCase() != 'POST' || path != XboardConfig.loginPath) {
      return false;
    }
    return const {
      DioExceptionType.connectionTimeout,
      DioExceptionType.connectionError,
      DioExceptionType.badCertificate,
    }.contains(error.type);
  }

  Future<XboardApiException> _apiException(DioException error) async {
    final requestHost = error.requestOptions.uri.host;
    final host = requestHost.isNotEmpty
        ? requestHost
        : Uri.tryParse(_dio.options.baseUrl)?.host;
    final statusCode = error.response?.statusCode;
    if (statusCode != null) {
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
      final text =
          '${error.message} ${error.osError?.message ?? ''}'.toLowerCase();
      return (code, text);
    }
    if (error is HttpException) {
      return (null, error.message.toLowerCase());
    }
    return (null, (error?.toString() ?? '').toLowerCase());
  }
}

class XboardApi {
  XboardApi({XboardTransport? transport})
    : _transport = transport ?? DioXboardTransport();

  final XboardTransport _transport;

  Future<String> login(String email, String password) async {
    final payload = await _transport.request(
      'POST',
      XboardConfig.loginPath,
      data: {'email': email.trim(), 'password': password},
    );
    final data = _dataMap(payload);
    final token = data['auth_data'] as String?;
    if (token == null || token.trim().isEmpty) {
      throw const XboardApiException(message: 'missing_auth_data');
    }
    return token;
  }

  Future<XboardAccount> account(String token) async {
    final payload = await _transport.request(
      'GET',
      XboardConfig.userInfoPath,
      token: token,
    );
    return XboardAccount.fromJson(_dataMap(payload));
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
    final value = _data(payload);
    if (value is! String) {
      throw const XboardApiException(message: 'missing_quick_login_url');
    }
    final uri = Uri.tryParse(value);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
      throw const XboardApiException(message: 'invalid_quick_login_url');
    }
    final transport = _transport;
    final baseUri = transport is DioXboardTransport
        ? transport.websiteBaseUri
        : null;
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

  bool get isUnauthorized => statusCode == 401 || statusCode == 403;

  @override
  String toString() =>
      'XboardApiException($message, $statusCode, $failureKind, $host)';
}
