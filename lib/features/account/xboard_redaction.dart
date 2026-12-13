class XboardRedaction {
  const XboardRedaction._();

  static final _urls = RegExp(r'''https?://[^\s"'<>]+''', caseSensitive: false);
  static final _credentials = RegExp(
    r'''((?:authorization|cookie|password|token|auth_data|secret|api_key)["']?\s*[:=]\s*)[^\r\n]*|\bbearer\s+[^\r\n]*''',
    caseSensitive: false,
  );

  static String text(Object? value) {
    final output = (value?.toString() ?? '').replaceAllMapped(
      _credentials,
      (match) => '${match.group(1) ?? ''}[REDACTED]',
    );
    return output.replaceAllMapped(_urls, (match) {
      final uri = Uri.tryParse(match[0]!);
      if (uri == null || uri.host.isEmpty) return '[REDACTED_URL]';
      return '${uri.scheme}://${uri.host}/[REDACTED]';
    });
  }
}
