import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/features/features.dart';
import 'package:fl_clash/models/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final googleAi = rulePresets.firstWhere((item) => item.id == 'google-ai');

  test('preset is enabled only when every rule exists', () {
    const gemini = Rule(
      id: 1,
      ruleAction: RuleAction.GEOSITE,
      content: 'Google-Gemini',
      ruleTarget: 'US',
    );
    const apis = Rule(
      id: 2,
      ruleAction: RuleAction.DOMAIN_SUFFIX,
      content: 'googleapis.com',
      ruleTarget: ruleTargetProxy,
    );
    const other = Rule(
      id: 3,
      ruleAction: RuleAction.DOMAIN,
      content: 'googleapis.com',
      ruleTarget: ruleTargetProxy,
    );

    expect(googleAi.isEnabledIn(const [gemini]), isFalse);
    expect(googleAi.isEnabledIn(const [gemini, apis, other]), isTrue);
    expect(googleAi.matchingIds(const [gemini, apis, other]), [1, 2]);
  });

  test('missing rules get fresh ids and proxy target', () {
    final missing = googleAi.missingRules(const []);

    expect(missing.map((item) => item.rawValue), [
      'GEOSITE,google-gemini,MATCH',
      'DOMAIN-SUFFIX,googleapis.com,MATCH',
    ]);
    expect(missing.every((item) => item.id != -1), isTrue);
    expect(missing.map((item) => item.id).toSet(), hasLength(2));
  });
}
