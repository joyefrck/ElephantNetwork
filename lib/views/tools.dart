import 'dart:io';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/features/account/account.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/providers/update.dart';
import 'package:fl_clash/features/update/update_controller.dart';
import 'package:fl_clash/views/access.dart';
import 'package:fl_clash/views/application_setting.dart';
import 'package:fl_clash/views/config/config.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' show dirname, join;

import 'config/advanced.dart';
import 'developer.dart';
import 'diagnostics.dart';
import 'theme.dart';

class ToolsView extends ConsumerStatefulWidget {
  const ToolsView({super.key});

  @override
  ConsumerState<ToolsView> createState() => _ToolViewState();
}

class _ToolViewState extends ConsumerState<ToolsView> {
  static const _navigationIcons = {
    PageLabel.resources: Icons.storage_outlined,
    PageLabel.logs: Icons.article_outlined,
  };

  Widget _buildNavigationMenuItem(NavigationItem navigationItem) {
    final iconData = _navigationIcons[navigationItem.label];
    return ListItem.open(
      leading: iconData != null ? Icon(iconData) : navigationItem.icon,
      title: Text(Intl.message(navigationItem.label.name)),
      subtitle: navigationItem.description != null
          ? Text(Intl.message(navigationItem.description!))
          : null,
      widget: navigationItem.builder(context),
      maxWidth: 400,
      forceFull: false,
    );
  }

  Widget _buildGridSection(String title, List<Widget> items) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ListHeader(title: title),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: ListItemGrid(children: items),
        ),
      ],
    );
  }

  Widget _buildCommonSection() {
    return _buildGridSection(context.appLocalizations.toolsCommon, [
      ListItem.open(
        leading: const Icon(Icons.monitor_heart_outlined),
        title: Text(context.appLocalizations.networkDiagnostics),
        subtitle: Text(context.appLocalizations.networkDiagnosticsDesc),
        widget: const DiagnosticsView(),
      ),
      const _SubscriptionUpdateItem(),
      const _CheckUpdateItem(),
      const _ThemeItem(),
      const _LocaleItem(),
      const _SettingItem(),
    ]);
  }

  Widget _buildNetworkConfigSection(List<NavigationItem> navigationItems) {
    return _buildGridSection(context.appLocalizations.toolsNetworkConfig, [
      const _ConfigItem(),
      const _AdvancedConfigItem(),
      for (final navigationItem in navigationItems)
        _buildNavigationMenuItem(navigationItem),
      if (system.isAndroid) const _AccessItem(),
      if (system.isWindows) const _LoopbackItem(),
    ]);
  }

  Widget _buildOtherSection(bool enableDeveloperMode) {
    final colorScheme = context.colorScheme;
    final items = <Widget>[
      const _VersionItem(),
      if (enableDeveloperMode) const _DeveloperItem(),
      const _ResetSettingsItem(),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ListHeader(title: context.appLocalizations.other),
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 16),
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: colorScheme.outlineVariant),
          ),
          child: ListTileTheme.merge(
            minTileHeight: 44,
            minVerticalPadding: 0,
            minLeadingWidth: 18,
            horizontalTitleGap: 10,
            iconColor: colorScheme.onSurfaceVariant,
            titleTextStyle: TextStyle(
              fontSize: 14,
              color: colorScheme.onSurface,
            ),
            child: IconTheme.merge(
              data: const IconThemeData(size: 18),
              child: Column(
                children: items.separated(const Divider(height: 0)).toList(),
              ),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final vm2 = ref.watch(
      appSettingProvider.select(
        (state) => VM2(state.locale, state.developerMode),
      ),
    );
    final items = [
      _buildCommonSection(),
      Consumer(
        builder: (_, ref, _) {
          final state = ref.watch(moreToolsSelectorStateProvider);
          return _buildNetworkConfigSection(state.navigationItems);
        },
      ),
      _buildOtherSection(vm2.b),
    ];
    return CommonScaffold(
      title: context.appLocalizations.tools,
      body: ListView.builder(
        key: toolsStoreKey,
        itemCount: items.length,
        itemBuilder: (_, index) => items[index],
        padding: const EdgeInsets.only(bottom: 20),
      ),
    );
  }
}

class _LocaleItem extends ConsumerWidget {
  const _LocaleItem();

  String _getLocaleString(BuildContext context, Locale? locale) {
    if (locale == null) return context.appLocalizations.defaultText;
    return Intl.message(locale.toString());
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final locale = ref.watch(
      appSettingProvider.select((state) => state.locale),
    );
    final subTitle = locale ?? context.appLocalizations.defaultText;
    final currentLocale = utils.getLocaleForString(locale);
    return ListItem<Locale?>.options(
      leading: const Icon(Icons.language_outlined),
      title: Text(context.appLocalizations.language),
      subtitle: Text(Intl.message(subTitle)),
      dialogTitle: context.appLocalizations.language,
      options: [null, ...AppLocalizations.delegate.supportedLocales],
      onChanged: (Locale? locale) {
        ref
            .read(appSettingProvider.notifier)
            .update((state) => state.copyWith(locale: locale?.toString()));
      },
      textBuilder: (locale) => _getLocaleString(context, locale),
      value: currentLocale,
    );
  }
}

class _ThemeItem extends StatelessWidget {
  const _ThemeItem();

  @override
  Widget build(BuildContext context) {
    return ListItem.open(
      leading: const Icon(Icons.palette_outlined),
      title: Text(context.appLocalizations.theme),
      subtitle: Text(context.appLocalizations.themeDesc),
      widget: const ThemeView(),
    );
  }
}

class _SubscriptionUpdateItem extends StatelessWidget {
  const _SubscriptionUpdateItem();

  @override
  Widget build(BuildContext context) {
    return ListItem.open(
      leading: const Icon(Icons.sync_outlined),
      title: Text(context.appLocalizations.subscriptionUpdate),
      subtitle: Text(context.appLocalizations.subscriptionUpdateDesc),
      widget: const ManagedSubscriptionUpdateView(),
    );
  }
}

class _LoopbackItem extends StatelessWidget {
  const _LoopbackItem();

  @override
  Widget build(BuildContext context) {
    return ListItem(
      leading: const Icon(Icons.lock_open_outlined),
      title: Text(context.appLocalizations.loopback),
      subtitle: Text(context.appLocalizations.loopbackDesc),
      onTap: () {
        windows?.runas(
          '"${join(dirname(Platform.resolvedExecutable), "EnableLoopback.exe")}"',
          '',
        );
      },
    );
  }
}

class _AccessItem extends StatelessWidget {
  const _AccessItem();

  @override
  Widget build(BuildContext context) {
    return ListItem.open(
      leading: const Icon(Icons.apps_outlined),
      title: Text(context.appLocalizations.accessControl),
      subtitle: Text(context.appLocalizations.accessControlDesc),
      widget: const AccessView(),
    );
  }
}

class _ConfigItem extends StatelessWidget {
  const _ConfigItem();

  @override
  Widget build(BuildContext context) {
    return ListItem.open(
      leading: const Icon(Icons.tune_outlined),
      title: Text(context.appLocalizations.basicConfig),
      subtitle: Text(context.appLocalizations.basicConfigDesc),
      widget: const ConfigView(),
    );
  }
}

class _AdvancedConfigItem extends StatelessWidget {
  const _AdvancedConfigItem();

  @override
  Widget build(BuildContext context) {
    return ListItem.open(
      leading: const Icon(Icons.build_outlined),
      title: Text(context.appLocalizations.advancedConfig),
      subtitle: Text(context.appLocalizations.advancedConfigDesc),
      widget: const AdvancedConfigView(),
    );
  }
}

class _SettingItem extends StatelessWidget {
  const _SettingItem();

  @override
  Widget build(BuildContext context) {
    return ListItem.open(
      leading: const Icon(Icons.settings_outlined),
      title: Text(context.appLocalizations.application),
      subtitle: Text(context.appLocalizations.applicationDesc),
      widget: const ApplicationSettingView(),
    );
  }
}

class _ResetSettingsItem extends ConsumerStatefulWidget {
  const _ResetSettingsItem();

  @override
  ConsumerState<_ResetSettingsItem> createState() => _ResetSettingsItemState();
}

class _ResetSettingsItemState extends ConsumerState<_ResetSettingsItem> {
  bool _busy = false;
  bool _confirming = false;

  Future<void> _restoreDefaults() async {
    if (_busy || _confirming) return;
    _confirming = true;
    try {
      final confirmed = await globalState.showMessage(
        context: context,
        title: context.appLocalizations.restoreDefaultSettings,
        message: TextSpan(
          text: context.appLocalizations.restoreDefaultsConfirm,
        ),
        confirmText: context.appLocalizations.reset,
      );
      if (confirmed != true || !mounted) return;
      setState(() => _busy = true);
      await ref.read(systemActionProvider.notifier).restoreDefaultSettings();
      if (mounted) {
        context.showNotifier(context.appLocalizations.restoreDefaultsSuccess);
      }
    } catch (error) {
      if (mounted) {
        context.showNotifier(
          '${context.appLocalizations.restoreDefaultsFailed}: $error',
        );
      }
    } finally {
      _confirming = false;
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final errorColor = context.colorScheme.error;
    return ListTileTheme.merge(
      textColor: errorColor,
      iconColor: errorColor,
      child: _buildItem(context),
    );
  }

  Widget _buildItem(BuildContext context) {
    return ListItem(
      leading: _busy
          ? const SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.restore_outlined),
      title: Text(context.appLocalizations.restoreDefaultSettings),
      subtitle: Text(context.appLocalizations.restoreDefaultSettingsDesc),
      onTap: _busy ? null : _restoreDefaults,
    );
  }
}

class _VersionItem extends StatelessWidget {
  const _VersionItem();

  @override
  Widget build(BuildContext context) {
    return ListItem(
      leading: const Icon(Icons.info_outline),
      title: Text(
        context.appLocalizations.versionWithBuild(
          globalState.packageInfo.version,
          globalState.packageInfo.buildNumber,
        ),
      ),
    );
  }
}

class _CheckUpdateItem extends ConsumerWidget {
  const _CheckUpdateItem();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.watch(updateTaskProvider);
    return ValueListenableBuilder<UpdateSnapshot>(
      valueListenable: controller,
      builder: (context, snapshot, _) => ListItem(
        leading: const Icon(Icons.download_outlined),
        title: Text(context.appLocalizations.checkUpdate),
        subtitle: snapshot.release == null
            ? null
            : Text(
                snapshot.phase == UpdatePhase.ready
                    ? context.appLocalizations.updateReady
                    : snapshot.busy
                    ? context.appLocalizations.updateDownloading
                    : context.appLocalizations.versionWithBuild(
                        snapshot.release!.version,
                        '${snapshot.release!.build}',
                      ),
              ),
        onTap: () async {
          await ref.read(commonActionProvider.notifier).checkUpdate();
        },
      ),
    );
  }
}

class _DeveloperItem extends StatelessWidget {
  const _DeveloperItem();

  @override
  Widget build(BuildContext context) {
    return ListItem.open(
      leading: const Icon(Icons.code_outlined),
      title: Text(context.appLocalizations.developerMode),
      widget: const DeveloperView(),
    );
  }
}
