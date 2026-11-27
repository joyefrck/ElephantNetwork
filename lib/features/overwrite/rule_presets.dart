import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/clash_config.dart';

import 'rule.dart';

class RulePreset {
  final String id;
  final String title;
  final List<Rule> rules;

  const RulePreset({
    required this.id,
    required this.title,
    required this.rules,
  });

  bool _sameCondition(Rule a, Rule b) {
    return a.ruleAction == b.ruleAction &&
        a.content?.trim().toLowerCase() == b.content?.trim().toLowerCase();
  }

  bool isEnabledIn(List<Rule> rules) {
    return this.rules.every(
      (preset) => rules.any((rule) => _sameCondition(rule, preset)),
    );
  }

  List<int> matchingIds(List<Rule> rules) {
    return [
      for (final rule in rules)
        if (this.rules.any((preset) => _sameCondition(rule, preset))) rule.id,
    ];
  }

  List<Rule> missingRules(List<Rule> rules) {
    return [
      for (final preset in this.rules)
        if (!rules.any((rule) => _sameCondition(rule, preset)))
          preset.copyWith(id: snowflake.id),
    ];
  }
}

const rulePresets = [
  RulePreset(
    id: 'google-ai',
    title: 'Google AI (Gemini / Antigravity)',
    rules: [
      Rule(
        ruleAction: RuleAction.GEOSITE,
        content: 'google-gemini',
        ruleTarget: ruleTargetProxy,
      ),
      Rule(
        ruleAction: RuleAction.DOMAIN_SUFFIX,
        content: 'googleapis.com',
        ruleTarget: ruleTargetProxy,
      ),
    ],
  ),
  RulePreset(
    id: 'openai',
    title: 'ChatGPT / OpenAI',
    rules: [
      Rule(
        ruleAction: RuleAction.GEOSITE,
        content: 'openai',
        ruleTarget: ruleTargetProxy,
      ),
    ],
  ),
  RulePreset(
    id: 'anthropic',
    title: 'Claude',
    rules: [
      Rule(
        ruleAction: RuleAction.GEOSITE,
        content: 'anthropic',
        ruleTarget: ruleTargetProxy,
      ),
    ],
  ),
];
