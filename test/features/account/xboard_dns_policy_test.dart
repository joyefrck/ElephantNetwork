import 'package:fl_clash/features/account/xboard_dns_policy.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _config({List<String>? rules}) => {
  'proxy-groups': [
    {'name': 'Proxy', 'type': 'select'},
  ],
  'proxies': <Map<String, dynamic>>[],
  'rules':
      rules ??
      ['DOMAIN-SUFFIX,163.com,DIRECT', 'GEOIP,CN,DIRECT', 'MATCH,Proxy'],
};

void main() {
  test('domestic domains bypass fake-ip so apps receive real addresses', () {
    final config = _config();
    applyXboardDnsPolicy(config);
    final filter = List<String>.from(config['dns']['fake-ip-filter'] as List);
    expect(
      filter,
      containsAll(['geosite:cn', 'geosite:private', '+.za.group']),
    );
    expect(filter, containsAll(['+.msftncsi.com', '+.msftconnecttest.com']));
  });

  test('ZA Bank resolves through domestic DNS and connects directly', () {
    final config = _config();
    applyXboardDnsPolicy(config);
    final policy = config['dns']['nameserver-policy'] as Map;
    expect(policy['+.za.group'], ['https://223.5.5.5/dns-query#RULES']);
    expect(policy['geosite:cn'], ['https://223.5.5.5/dns-query#RULES']);
    expect(config['rules'], [
      'IP-CIDR,1.1.1.1/32,Proxy,no-resolve',
      'IP-CIDR,8.8.8.8/32,Proxy,no-resolve',
      'DOMAIN-SUFFIX,za.group,DIRECT',
      'DOMAIN-SUFFIX,163.com,DIRECT',
      'GEOIP,CN,DIRECT',
      'MATCH,Proxy',
    ]);
  });

  test('reapplying the policy keeps a single copy of injected rules', () {
    final config = _config();
    applyXboardDnsPolicy(config);
    applyXboardDnsPolicy(config);
    final rules = List<String>.from(config['rules'] as List);
    expect(
      rules.where((rule) => rule == 'DOMAIN-SUFFIX,za.group,DIRECT'),
      hasLength(1),
    );
    expect(
      rules.where((rule) => rule.startsWith('IP-CIDR,1.1.1.1/32')),
      hasLength(1),
    );
  });

  test('profiles without a proxy fallback are rejected', () {
    expect(
      () => applyXboardDnsPolicy(_config(rules: ['MATCH,DIRECT'])),
      throwsStateError,
    );
  });
}
