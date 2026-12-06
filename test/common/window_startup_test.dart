import 'dart:ui';

import 'package:fl_clash/common/window.dart';
import 'package:fl_clash/models/config.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('registerWindowsProtocols continues after registry failure', () {
    final attempted = <String>[];
    registerWindowsProtocols((scheme) {
      attempted.add(scheme);
      if (scheme == 'clash') {
        throw StateError('access denied');
      }
    });
    expect(attempted, ['clash', 'clashmeta', 'flclash']);
  });

  test('isWindowPositionWithinDisplays handles null and valid bounds', () {
    const props = WindowProps(width: 800, height: 600, left: 100, top: 100);
    expect(isWindowPositionWithinDisplays(props, [null]), isFalse);
    expect(
      isWindowPositionWithinDisplays(props, const [
        null,
        Rect.fromLTWH(0, 0, 1920, 1080),
      ]),
      isTrue,
    );
    expect(
      isWindowPositionWithinDisplays(
        const WindowProps(width: 800, height: 600, left: 3000, top: 2000),
        const [Rect.fromLTWH(0, 0, 1920, 1080)],
      ),
      isFalse,
    );
  });

  test('revealDesktopInitErrorWindow runs remaining steps after failure', () async {
    final called = <String>[];
    await revealDesktopInitErrorWindow(
      ensureInitialized: () async {
        called.add('ensureInitialized');
      },
      allowClose: () async {
        called.add('allowClose');
        throw StateError('window not ready');
      },
      show: () async {
        called.add('show');
      },
      focus: () async {
        called.add('focus');
      },
      showInTaskbar: () async {
        called.add('showInTaskbar');
      },
    );
    expect(called, [
      'ensureInitialized',
      'allowClose',
      'show',
      'focus',
      'showInTaskbar',
    ]);
  });
}
