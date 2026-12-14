import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:flutter/material.dart';

import '../xboard_api.dart';
import '../xboard_domain_resolver.dart';

class XboardDomainPicker extends StatelessWidget {
  const XboardDomainPicker({super.key, required this.resolver});

  final XboardDomainResolver resolver;

  String _status(BuildContext context, XboardDomainChoice choice) {
    final l10n = context.appLocalizations;
    if (choice.checking) return l10n.loginRouteChecking;
    if (choice.available) return '${choice.latency} ms';
    if (choice.statusCode != null) return 'HTTP ${choice.statusCode}';
    return switch (choice.failure) {
      null => l10n.loginRouteUntested,
      XboardApiFailureKind.dnsLookupFailed => l10n.loginRouteDns,
      XboardApiFailureKind.sslHandshakeFailed => l10n.loginRouteTls,
      XboardApiFailureKind.localProxyFailed => l10n.loginRouteProxy,
      XboardApiFailureKind.connectionRefused => l10n.loginRouteRefused,
      XboardApiFailureKind.connectionReset => l10n.loginRouteReset,
      XboardApiFailureKind.connectionTimeout ||
      XboardApiFailureKind.responseTimeout => l10n.timeout,
      _ => l10n.loginRouteFailed,
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.appLocalizations;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      backgroundColor: colors.surface,
      child: SizedBox(
        width: 400,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 8, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.loginRoutePicker,
                      style: theme.textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    tooltip: MaterialLocalizations.of(
                      context,
                    ).closeButtonTooltip,
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 4, 8, 12),
                      child: Text(
                        l10n.loginRouteHint,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                    ValueListenableBuilder(
                      valueListenable: resolver.choices,
                      builder: (context, choices, _) => Column(
                        children: [
                          _option(context, label: l10n.loginRouteAuto),
                          const Divider(height: 12),
                          for (final choice in choices)
                            _option(
                              context,
                              label: Uri.parse(choice.candidate.url).authority,
                              choice: choice,
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _option(
    BuildContext context, {
    required String label,
    XboardDomainChoice? choice,
  }) {
    final url = choice?.candidate.url;
    final selected = resolver.manualUrl == url;
    final colors = context.colorScheme;
    const accent = Color(0xFF146344);
    return ListTile(
      key: ValueKey('xboard-domain-${url ?? 'auto'}'),
      selected: selected,
      selectedColor: accent,
      selectedTileColor: const Color(0xFFE6F7EF),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 10),
      horizontalTitleGap: 8,
      minLeadingWidth: 20,
      leading: Icon(
        selected ? Icons.radio_button_checked : Icons.radio_button_unchecked,
        size: 20,
      ),
      title: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        runSpacing: 2,
        children: [
          Text(
            label,
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
          ),
          if (choice != null)
            Text(
              _status(context, choice),
              style: context.textTheme.bodySmall?.copyWith(
                color: choice.available
                    ? accent
                    : choice.failure != null
                    ? const Color(0xFF9A4914)
                    : colors.onSurfaceVariant,
              ),
            ),
        ],
      ),
      onTap: () {
        if (url == null) {
          unawaited(resolver.useAutomatic());
        } else {
          unawaited(resolver.selectManual(url));
        }
        Navigator.pop(context);
      },
    );
  }
}
