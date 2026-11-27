import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/features/features.dart';
import 'package:fl_clash/models/clash_config.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class AddedRulesView extends ConsumerStatefulWidget {
  const AddedRulesView({super.key});

  @override
  ConsumerState<AddedRulesView> createState() => _AddedRulesViewState();
}

class _AddedRulesViewState extends ConsumerState<AddedRulesView> {
  final _key = utils.id;
  bool _isSelecting = false;

  void _exitSelecting() {
    ref.read(itemsProvider(_key).notifier).value = {};
    setState(() {
      _isSelecting = false;
    });
  }

  Future<void> _handleAddOrUpdate([Rule? rule]) async {
    final res = await globalState.showCommonDialog<Rule>(
      child: AddOrEditRuleDialog(rule: rule),
    );
    if (res == null) {
      return;
    }
    ref.read(globalRulesProvider.notifier).put(res);
  }

  void _handleTogglePreset(RulePreset preset, bool enabled) {
    final notifier = ref.read(globalRulesProvider.notifier);
    final rules = notifier.value;
    if (enabled) {
      for (final rule in preset.missingRules(rules)) {
        notifier.put(rule);
      }
    } else {
      notifier.delAll(preset.matchingIds(rules));
    }
  }

  bool _isInvalidTarget(Rule rule) {
    final target = rule.ruleTarget ?? '';
    return !ref.read(groupsProvider).any((group) => group.name == target);
  }

  Widget _buildPresets(List<Rule> rules) {
    final appLocalizations = context.appLocalizations;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ListHeader(
          title: appLocalizations.commonServices,
          subTitle: appLocalizations.commonServicesDesc,
        ),
        for (final preset in rulePresets)
          ListItem.toggle(
            title: Text(preset.title),
            value: preset.isEnabledIn(rules),
            onChanged: (value) {
              _handleTogglePreset(preset, value);
            },
          ),
        ListHeader(title: appLocalizations.customRules),
      ],
    );
  }

  void _handleSelected(int ruleId) {
    ref.read(itemsProvider(_key).notifier).update((selectedRules) {
      final newSelectedRules = Set<int>.from(selectedRules)
        ..addOrRemove(ruleId);
      return newSelectedRules;
    });
  }

  void _handleSelectAll() {
    final ids =
        ref.read(globalRulesProvider).value?.map((item) => item.id).toSet() ??
        {};
    ref.read(itemsProvider(_key).notifier).update((selected) {
      return selected.containsAll(ids) ? {} : ids;
    });
  }

  Future<void> _handleDelete() async {
    final appLocalizations = context.appLocalizations;
    final res = await globalState.showMessage(
      title: appLocalizations.tip,
      message: TextSpan(
        text: appLocalizations.deleteMultipTip(appLocalizations.rule),
      ),
    );
    if (res != true) {
      return;
    }
    final selectedRules = ref.read(itemsProvider(_key));
    ref.read(globalRulesProvider.notifier).delAll(selectedRules.cast<int>());
    _exitSelecting();
  }

  @override
  Widget build(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    final rules = ref.watch(globalRulesProvider).value ?? [];
    final selectedRules = ref.watch(itemsProvider(_key));
    final isSelecting = _isSelecting || selectedRules.isNotEmpty;
    return CommonPopScope(
      onPop: (_) {
        if (isSelecting) {
          _exitSelecting();
          return false;
        }
        Navigator.of(context).pop();
        return false;
      },

      child: BaseScaffold(
        title: appLocalizations.addedRules,
        actions: [
          if (selectedRules.isNotEmpty) ...[
            CommonMinIconButtonTheme(
              child: IconButton.filledTonal(
                onPressed: _handleDelete,
                icon: const Icon(Icons.delete),
              ),
            ),
            const SizedBox(width: 2),
          ],
          if (isSelecting) ...[
            CommonMinFilledButtonTheme(
              child: FilledButton.tonal(
                onPressed: _handleSelectAll,
                child: Text(appLocalizations.selectAll),
              ),
            ),
            const SizedBox(width: 2),
            CommonMinFilledButtonTheme(
              child: FilledButton(
                onPressed: _exitSelecting,
                child: Text(appLocalizations.finishSelect),
              ),
            ),
          ] else ...[
            if (rules.isNotEmpty) ...[
              CommonMinFilledButtonTheme(
                child: TextButton(
                  onPressed: () {
                    setState(() {
                      _isSelecting = true;
                    });
                  },
                  child: Text(appLocalizations.selectRules),
                ),
              ),
              const SizedBox(width: 2),
            ],
            CommonMinFilledButtonTheme(
              child: FilledButton.tonal(
                onPressed: () {
                  _handleAddOrUpdate();
                },
                child: Text(appLocalizations.add),
              ),
            ),
          ],
          const SizedBox(width: 8),
        ],
        body: Column(
          children: [
            _buildPresets(rules),
            Expanded(child: _buildRuleList(rules, selectedRules, isSelecting)),
          ],
        ),
      ),
    );
  }

  Widget _buildRuleList(
    List<Rule> rules,
    Set<dynamic> selectedRules,
    bool isSelecting,
  ) {
    final appLocalizations = context.appLocalizations;
    return rules.isEmpty
        ? NullStatus(
            label: appLocalizations.nullTip(appLocalizations.rule),
            illustration: const RuleEmptyIllustration(),
          )
        : ReorderableList(
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
            itemBuilder: (context, index) {
              final rule = rules[index];
              final position = ItemPosition.get(index, rules.length);
              return ReorderableDelayedDragStartListener(
                key: ObjectKey(rule),
                index: index,
                child: ItemPositionProvider(
                  position: position,
                  child: RuleItem(
                    hasMatch: true,
                    isEditing: isSelecting,
                    showCheckBox: isSelecting,
                    rule: rule,
                    isSelected: selectedRules.contains(rule.id),
                    onSelected: () {
                      _handleSelected(rule.id);
                    },
                    onEdit: (Rule rule) {
                      _handleAddOrUpdate(rule);
                    },
                    checkInvalidHandler: _isInvalidTarget,
                  ),
                ),
              );
            },
            itemExtent: ruleItemHeight,
            itemCount: rules.length,
            onReorderItem: ref.read(globalRulesProvider.notifier).order,
          );
  }
}
