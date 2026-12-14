import 'dart:io';

import 'package:dio/dio.dart';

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

XboardApiFailureKind classifyXboardNetworkError(Object error) {
  final type = error is DioException ? error.type : null;
  final cause = error is DioException ? error.error : error;
  if (_isNoNetworkError(cause)) return XboardApiFailureKind.noNetwork;
  if (type == DioExceptionType.badCertificate || _isSslError(cause)) {
    return XboardApiFailureKind.sslHandshakeFailed;
  }
  if (_isDnsLookupError(cause)) return XboardApiFailureKind.dnsLookupFailed;
  if (_isConnectionRefusedError(cause)) {
    return _isLoopbackSocketError(cause)
        ? XboardApiFailureKind.localProxyFailed
        : XboardApiFailureKind.connectionRefused;
  }
  if (isXboardConnectionReset(cause)) {
    return XboardApiFailureKind.connectionReset;
  }
  if (type == DioExceptionType.connectionTimeout ||
      _socketDetails(cause).$1 == 10060) {
    return XboardApiFailureKind.connectionTimeout;
  }
  if (type == DioExceptionType.sendTimeout ||
      type == DioExceptionType.receiveTimeout) {
    return XboardApiFailureKind.responseTimeout;
  }
  return type == DioExceptionType.connectionError
      ? XboardApiFailureKind.networkUnavailable
      : XboardApiFailureKind.requestFailed;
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
  if (code != null && const {7, 8, 11001, 11002, 11003, 11004}.contains(code)) {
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

bool isXboardConnectionReset(Object? error) {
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
