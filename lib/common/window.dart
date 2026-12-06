import 'dart:io';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/config.dart';
import 'package:flutter/material.dart';
import 'package:screen_retriever/screen_retriever.dart';
import 'package:window_manager/window_manager.dart';

void registerWindowsProtocols(void Function(String scheme) register) {
  for (final scheme in const ['clash', 'clashmeta', 'flclash']) {
    try {
      register(scheme);
    } catch (error) {
      commonPrint.log(
        'Failed to register protocol $scheme: $error',
        logLevel: LogLevel.warning,
      );
    }
  }
}

bool isWindowPositionWithinDisplays(
  WindowProps props,
  Iterable<Rect?> displayBounds,
) {
  final left = props.left ?? 0;
  final top = props.top ?? 0;
  final right = left + props.width;
  final bottom = top + props.height;
  return displayBounds.any((bounds) {
    if (bounds == null) return false;
    return bounds.contains(Offset(left, top)) ||
        bounds.contains(Offset(right, bottom));
  });
}

Future<void> revealDesktopInitErrorWindow({
  required Future<void> Function() ensureInitialized,
  required Future<void> Function() allowClose,
  required Future<void> Function() show,
  required Future<void> Function() focus,
  required Future<void> Function() showInTaskbar,
}) async {
  for (final step in [
    ensureInitialized,
    allowClose,
    show,
    focus,
    showInTaskbar,
  ]) {
    try {
      await step();
    } catch (_) {}
  }
}

class Window {
  static Window? _instance;

  Window._internal();

  factory Window() {
    _instance ??= Window._internal();
    return _instance!;
  }

  Future<void> init(int version, WindowProps props) async {
    if (system.isWindows) {
      registerWindowsProtocols(protocol.register);
    }
    await windowManager.ensureInitialized();
    final WindowOptions windowOptions = WindowOptions(
      size: props.size,
      minimumSize: const Size(380, 400),
    );
    if (!system.isMacOS || version > 10) {
      await windowManager.setTitleBarStyle(TitleBarStyle.hidden);
    }
    await windowManager.setMaximizable(true);
    await _windowPosition(props);
    await windowManager.waitUntilReadyToShow(windowOptions, () async {
      await windowManager.setPreventClose(true);
    });
  }

  Future<void> _windowPosition(WindowProps props) async {
    if (!system.isMacOS) {
      final left = props.left ?? 0;
      final top = props.top ?? 0;
      if (left == 0 && top == 0) {
        await windowManager.setAlignment(Alignment.center);
        return;
      }
      try {
        final displays = await screenRetriever.getAllDisplays();
        final displayBounds = displays.map((display) {
          final visiblePosition = display.visiblePosition;
          if (visiblePosition == null) return null;
          return Rect.fromLTWH(
            visiblePosition.dx,
            visiblePosition.dy,
            display.size.width,
            display.size.height,
          );
        });
        if (isWindowPositionWithinDisplays(props, displayBounds)) {
          await windowManager.setPosition(Offset(left, top));
        } else {
          await windowManager.setAlignment(Alignment.center);
        }
      } catch (error) {
        commonPrint.log(
          'Failed to restore window position: $error',
          logLevel: LogLevel.warning,
        );
        await windowManager.setAlignment(Alignment.center);
      }
    }
  }

  Future<void> show() async {
    render?.resume();
    await windowManager.show();
    await windowManager.focus();
    await windowManager.setSkipTaskbar(false);
  }

  Future<void> showInitError() async {
    await revealDesktopInitErrorWindow(
      ensureInitialized: windowManager.ensureInitialized,
      allowClose: () => windowManager.setPreventClose(false),
      show: windowManager.show,
      focus: windowManager.focus,
      showInTaskbar: () => windowManager.setSkipTaskbar(false),
    );
  }

  Future<bool> get isVisible async {
    final value = await windowManager.isVisible();
    commonPrint.log('window visible check: $value');
    return value;
  }

  Future<void> close() async {
    await windowManager.close();
  }

  void forceExit() {
    exit(0);
  }

  Future<void> hide() async {
    render?.pause();
    await windowManager.hide();
    if (!system.isMacOS) {
      await windowManager.setSkipTaskbar(true);
    }
  }
}

final window = system.isDesktop ? Window() : null;
