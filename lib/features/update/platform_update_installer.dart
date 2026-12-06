import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import 'update_installer.dart';
import 'update_store.dart';

class PlatformUpdateInstaller implements UpdateInstaller {
  static const _channel = MethodChannel('com.elephantroute/app');

  Map<String, Object> _arguments(UpdateTask task) => {
    'id': task.id,
    'path': task.file.path,
    'size': task.release.size,
    'sha256': task.release.sha256,
    'build': task.release.build,
    'version': task.release.version,
    'arch': task.release.arch,
  };

  String get _helper =>
      p.join(p.dirname(Platform.resolvedExecutable), 'ElephantNetworkUpdater');
  File _manifest(UpdateTask task) =>
      File(p.join(task.file.parent.path, 'install.json'));
  File _status(UpdateTask task) =>
      File(p.join(task.file.parent.path, 'install-state.json'));

  Future<ProcessResult> _run(String executable, List<String> arguments) async {
    final result = await Process.run(executable, arguments);
    if (result.exitCode != 0) {
      throw ProcessException(
        executable,
        arguments,
        '${result.stderr}',
        result.exitCode,
      );
    }
    return result;
  }

  @override
  Future<void> prepare(UpdateTask task) async {
    if (Platform.isAndroid) {
      await _channel.invokeMethod<String>('prepareUpdate', _arguments(task));
      return;
    }
    if (Platform.isWindows) {
      await _prepareWindows(task);
      return;
    }
    if (!Platform.isMacOS && !Platform.isLinux) {
      throw UnsupportedError('Unsupported update platform');
    }
    final uid = int.parse(
      '${(await _run('/usr/bin/id', ['-u'])).stdout}'.trim(),
    );
    final executable = File(Platform.resolvedExecutable).absolute.path;
    final application = Platform.isMacOS
        ? p.dirname(p.dirname(p.dirname(executable)))
        : executable;
    await _manifest(task).writeAsString(
      jsonEncode({
        'id': task.id,
        'file': task.file.path,
        'app': application,
        'pid': pid,
        'uid': uid,
        'release': task.release.toJson(),
      }),
      flush: true,
    );
    final helper = await File(
      _helper,
    ).copy(p.join(task.file.parent.path, 'ElephantNetworkUpdater'));
    await _run('/bin/chmod', ['700', helper.path]);
    await _run(helper.path, ['--prepare', _manifest(task).path]);
  }

  @visibleForTesting
  static const windowsPrepareScript = r'''
$ErrorActionPreference = 'Stop'
$source = Get-AuthenticodeSignature -LiteralPath $env:ELEPHANT_CURRENT_EXE
$target = Get-AuthenticodeSignature -LiteralPath $env:ELEPHANT_UPDATE_EXE
if ($source.Status -eq 'Valid') {
  if ($target.Status -ne 'Valid' -or $source.SignerCertificate.Thumbprint -ne $target.SignerCertificate.Thumbprint) { throw 'Installer publisher mismatch' }
}
$info = [Diagnostics.FileVersionInfo]::GetVersionInfo($env:ELEPHANT_UPDATE_EXE)
$productName = "$($info.ProductName)".Trim()
$fileDescription = "$($info.FileDescription)".Trim()
if ($productName -ne 'Elephant Network' -and $productName -ne 'ElephantNetwork') { throw 'Installer product mismatch' }
if ($fileDescription -ne ('Elephant Network Installer (' + $env:ELEPHANT_UPDATE_ARCH + ')')) { throw 'Installer architecture mismatch' }
$expected = [version]$env:ELEPHANT_UPDATE_VERSION
if ($info.FileMajorPart -ne $expected.Major -or $info.FileMinorPart -ne $expected.Minor -or $info.FileBuildPart -ne $expected.Build -or $info.FilePrivatePart -ne [int]$env:ELEPHANT_UPDATE_BUILD) { throw 'Installer version mismatch' }
$currentDir = [IO.Path]::GetFullPath([IO.Path]::GetDirectoryName($env:ELEPHANT_CURRENT_EXE)).TrimEnd('\')
$locations = @(
  'HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\{5F1D7A6E-2B3C-4A91-9D74-E0C8F6B1A245}_is1',
  'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\{5F1D7A6E-2B3C-4A91-9D74-E0C8F6B1A245}_is1',
  'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\{5F1D7A6E-2B3C-4A91-9D74-E0C8F6B1A245}_is1'
)
$installed = $false
foreach ($key in $locations) {
  $record = Get-ItemProperty -LiteralPath $key -ErrorAction SilentlyContinue
  if (-not $record) { continue }
  foreach ($prop in @('InstallLocation', 'Inno Setup: App Path')) {
    $entry = $record.PSObject.Properties[$prop]
    if ($entry) {
      $candidate = "$($entry.Value)".Trim()
      if ($candidate -and ([IO.Path]::GetFullPath($candidate).TrimEnd('\') -eq $currentDir)) {
        $installed = $true
        break
      }
    }
  }
  if ($installed) { break }
}
if (-not $installed) { throw 'Install the official application before using in-app updates' }
''';

  @visibleForTesting
  static const windowsInstallScript = r'''
$ErrorActionPreference = 'Stop'
$installDir = "$($env:ELEPHANT_INSTALL_DIR)".TrimEnd('\')
$argsList = @(
  '/INAPPUPDATE=1',
  ('/UPDATEPID=' + $env:ELEPHANT_UPDATE_PID),
  ('/UPDATETASK=' + $env:ELEPHANT_UPDATE_TASK),
  ('/DIR="' + $installDir + '"'),
  '/SILENT',
  '/NOICONS'
)
try {
  $proc = Start-Process -FilePath $env:ELEPHANT_UPDATE_EXE -ArgumentList $argsList -Verb RunAs -PassThru
} catch [System.ComponentModel.Win32Exception] {
  if ($_.Exception.NativeErrorCode -eq 1223) { exit 1223 }
  throw
} catch {
  if ($_.Exception.InnerException -is [System.ComponentModel.Win32Exception] -and $_.Exception.InnerException.NativeErrorCode -eq 1223) { exit 1223 }
  throw
}
if ($null -eq $proc) { exit 1 }
try {
  $proc.WaitForExit()
  exit $proc.ExitCode
} catch {
  exit 0
}
''';

  Future<void> _prepareWindows(UpdateTask task) async {
    final result = await Process.run(
      'powershell.exe',
      ['-NoProfile', '-NonInteractive', '-Command', windowsPrepareScript],
      environment: {
        'ELEPHANT_CURRENT_EXE': Platform.resolvedExecutable,
        'ELEPHANT_UPDATE_EXE': task.file.path,
        'ELEPHANT_UPDATE_VERSION': task.release.version,
        'ELEPHANT_UPDATE_BUILD': '${task.release.build}',
        'ELEPHANT_UPDATE_ARCH': task.release.arch,
      },
    );
    if (result.exitCode != 0) throw StateError('${result.stderr}');
  }

  @override
  Future<UpdateInstallResult> install(UpdateTask task) async {
    if (Platform.isAndroid) {
      final result = await _channel.invokeMethod<String>(
        'installUpdate',
        _arguments(task),
      );
      return UpdateInstallResult.values.firstWhere(
        (value) => value.name == result,
      );
    }
    if (Platform.isWindows) {
      final status = _status(task);
      if (await status.exists()) await status.delete();
      final process = await Process.start(
        'powershell.exe',
        ['-NoProfile', '-NonInteractive', '-Command', windowsInstallScript],
        environment: {
          'ELEPHANT_UPDATE_EXE': task.file.path,
          'ELEPHANT_UPDATE_PID': '$pid',
          'ELEPHANT_UPDATE_TASK': task.id,
          'ELEPHANT_INSTALL_DIR': p.dirname(Platform.resolvedExecutable),
        },
      );
      unawaited(process.stdout.drain<void>());
      final stderrBuffer = StringBuffer();
      final stderrDone = process.stderr
          .transform(utf8.decoder)
          .listen(stderrBuffer.write)
          .asFuture<void>();
      var exited = false;
      int? exitCode;
      unawaited(
        process.exitCode.then((code) {
          exitCode = code;
          exited = true;
        }),
      );
      final deadline = DateTime.now().add(const Duration(minutes: 5));
      while (DateTime.now().isBefore(deadline)) {
        if (await status.exists()) {
          final data = jsonDecode(await status.readAsString()) as Map;
          if (data['state'] == 'waitingForExit') {
            return UpdateInstallResult.launched;
          }
        }
        if (exited) {
          await stderrDone.catchError((_) {});
          if (await status.exists()) {
            final data = jsonDecode(await status.readAsString()) as Map;
            if (data['state'] == 'waitingForExit') {
              return UpdateInstallResult.launched;
            }
          }
          if (exitCode == 0 || exitCode == 1223) {
            return UpdateInstallResult.cancelled;
          }
          final detail = stderrBuffer.toString().trim();
          throw StateError(
            detail.isEmpty
                ? 'Installer failed to launch (exit $exitCode)'
                : detail,
          );
        }
        await Future<void>.delayed(const Duration(milliseconds: 200));
      }
      throw StateError('Installer authorization timed out');
    }
    final status = _status(task);
    if (await status.exists()) await status.delete();
    await Process.start(
      p.join(task.file.parent.path, 'ElephantNetworkUpdater'),
      ['--install', _manifest(task).path],
      mode: ProcessStartMode.detached,
    );
    final deadline = DateTime.now().add(const Duration(minutes: 5));
    while (DateTime.now().isBefore(deadline)) {
      if (await status.exists()) {
        final data = jsonDecode(await status.readAsString()) as Map;
        if (data['state'] == 'waitingForExit') {
          return UpdateInstallResult.launched;
        }
        if (data['state'] == 'failed') {
          throw StateError(data['error']?.toString() ?? 'Installation failed');
        }
      }
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    throw StateError('Installer did not become ready');
  }

  @override
  Future<UpdateInstallResult?> recover(UpdateTask task) async {
    if (Platform.isAndroid) {
      final result = await _channel.invokeMethod<String>('recoverUpdate', {
        'id': task.id,
      });
      if (result == 'failed') {
        throw StateError('System installer rejected the update');
      }
      return switch (result) {
        'installed' => UpdateInstallResult.installed,
        'cancelled' => UpdateInstallResult.cancelled,
        'installing' => UpdateInstallResult.launched,
        _ => null,
      };
    }
    final status = _status(task);
    if (!await status.exists()) return null;
    final data = jsonDecode(await status.readAsString()) as Map;
    if (data['state'] == 'failed') {
      throw StateError(data['error']?.toString() ?? 'Installation failed');
    }
    return switch (data['state']) {
      'installed' => UpdateInstallResult.installed,
      _ => null,
    };
  }
}
