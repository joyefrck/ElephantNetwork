import 'dart:io';

import 'package:fl_clash/common/path.dart';
import 'package:fl_clash/core/lib.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

class _Paths extends PathProviderPlatform {
  _Paths(this.root);

  final String root;

  @override
  Future<String?> getTemporaryPath() async => root;

  @override
  Future<String?> getApplicationSupportPath() async => root;

  @override
  Future<String?> getApplicationCachePath() async => root;
}

void main() {
  test('cold Android cleanup does not wait for a Core connection', () async {
    final core = CoreLib();
    const budget = Duration(seconds: 1);
    await core.stopListener().timeout(budget);
    await Future<void>.sync(core.resetTraffic).timeout(budget);
  });

  test('cold cleanup removes only the requested profile cache', () async {
    final root = await Directory.systemTemp.createTemp('cold-cleanup-');
    addTearDown(() => root.delete(recursive: true));
    final previous = PathProviderPlatform.instance;
    addTearDown(() => PathProviderPlatform.instance = previous);
    PathProviderPlatform.instance = _Paths(root.path);
    final target = Directory(await appPath.getProvidersDirPath('42'));
    final other = Directory(await appPath.getProvidersDirPath('43'));
    await target.create(recursive: true);
    await other.create(recursive: true);
    final core = CoreLib();
    expect(await core.clearEffect(42).timeout(const Duration(seconds: 1)), '');
    expect(await target.exists(), isFalse);
    expect(await other.exists(), isTrue);
    expect(await core.clearEffect(42), '');
    expect(await core.clearEffect(0), isNotEmpty);
  });
}
