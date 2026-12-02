import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/core/controller.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/features/account/xboard_config.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

import 'clash_config.dart';

part 'generated/profile.freezed.dart';
part 'generated/profile.g.dart';

@freezed
abstract class SubscriptionInfo with _$SubscriptionInfo {
  const factory SubscriptionInfo({
    @Default(0) int upload,
    @Default(0) int download,
    @Default(0) int total,
    @Default(0) int expire,
  }) = _SubscriptionInfo;

  factory SubscriptionInfo.fromJson(Map<String, Object?> json) =>
      _$SubscriptionInfoFromJson(json);

  factory SubscriptionInfo.formHString(String? info) {
    if (info == null) return const SubscriptionInfo();
    final list = info.split(';');
    final Map<String, int?> map = {};
    for (final i in list) {
      final separator = i.indexOf('=');
      if (separator <= 0) continue;
      map[i.substring(0, separator).trim()] = int.tryParse(
        i.substring(separator + 1).trim(),
      );
    }
    return SubscriptionInfo(
      upload: map['upload'] ?? 0,
      download: map['download'] ?? 0,
      total: map['total'] ?? 0,
      expire: map['expire'] ?? 0,
    );
  }
}

@freezed
abstract class Profile with _$Profile {
  const factory Profile({
    required int id,
    @Default('') String label,
    String? currentGroupName,
    @Default('') String url,
    @JsonKey(name: 'type') ProfileType? profileType,
    DateTime? lastUpdateDate,
    required Duration autoUpdateDuration,
    SubscriptionInfo? subscriptionInfo,
    @Default(true) bool autoUpdate,
    @Default({}) Map<String, String> selectedMap,
    @Default({}) Set<String> unfoldSet,
    @Default(OverwriteType.standard) OverwriteType overwriteType,
    @Default(ProfileSource.user) ProfileSource source,
    String? ownerAccountId,
    int? scriptId,
    int? order,
  }) = _Profile;

  factory Profile.fromJson(Map<String, Object?> json) =>
      _$ProfileFromJson(json);

  factory Profile.normal({String? label, String url = ''}) {
    final id = snowflake.id;
    return Profile(
      label: label ?? '',
      url: url,
      id: id,
      autoUpdateDuration: defaultUpdateDuration,
    );
  }

  factory Profile.custom({String? label}) => Profile.normal(
    label: label,
  ).copyWith(profileType: ProfileType.custom, autoUpdate: false);
}

@freezed
abstract class ProfileRuleLink with _$ProfileRuleLink {
  const factory ProfileRuleLink({
    int? profileId,
    required int ruleId,
    RuleScene? scene,
    String? order,
  }) = _ProfileRuleLink;
}

extension ProfileRuleLinkExt on ProfileRuleLink {
  String get key {
    final splits = <String?>[
      profileId?.toString(),
      ruleId.toString(),
      scene?.name,
    ];
    return splits.where((item) => item != null).join('_');
  }
}

@freezed
abstract class StandardOverwrite with _$StandardOverwrite {
  const factory StandardOverwrite({
    @Default([]) List<Rule> addedRules,
    @Default([]) List<int> disabledRuleIds,
  }) = _StandardOverwrite;

  factory StandardOverwrite.fromJson(Map<String, Object?> json) =>
      _$StandardOverwriteFromJson(json);
}

@freezed
abstract class ScriptOverwrite with _$ScriptOverwrite {
  const factory ScriptOverwrite({int? scriptId}) = _ScriptOverwrite;

  factory ScriptOverwrite.fromJson(Map<String, Object?> json) =>
      _$ScriptOverwriteFromJson(json);
}

extension ProfilesExt on List<Profile> {
  Profile? getProfile(int? profileId) {
    final index = indexWhere((profile) => profile.id == profileId);
    return index == -1 ? null : this[index];
  }

  String _getLabel(String label, int id) {
    final realLabel = label.takeFirstValid([id.toString()]);
    final hasDup =
        indexWhere(
          (element) => element.label == realLabel && element.id != id,
        ) !=
        -1;
    if (hasDup) {
      return _getLabel(utils.getOverwriteLabel(realLabel), id);
    } else {
      return label;
    }
  }

  Profile optimizeLabel(Profile profile) {
    return profile.copyWith(label: _getLabel(profile.label, profile.id));
  }
}

extension ProfileExtension on Profile {
  ProfileType get type =>
      profileType ?? (url.isEmpty ? ProfileType.file : ProfileType.url);

  bool get realAutoUpdate => type == ProfileType.url && autoUpdate;

  String get realLabel => label.takeFirstValid([id.toString()]);

  String get fileName => '$id.yaml';

  String get updatingKey => 'profile_$id';

  Future<Profile?> checkAndUpdateAndCopy() async {
    final mFile = await _getFile(false);
    final isExists = await mFile.exists();
    if (isExists || type != ProfileType.url) {
      return null;
    }
    return update();
  }

  Future<File> _getFile([bool autoCreate = true]) async {
    final path = await appPath.getProfilePath(id.toString());
    final file = File(path);
    final isExists = await file.exists();
    if (!isExists && autoCreate) {
      return file.create(recursive: true);
    }
    return file;
  }

  Future<File> get file async {
    return _getFile();
  }

  Future<({Profile profile, Uint8List bytes})> download({
    CancelToken? cancelToken,
  }) async {
    if (type != ProfileType.url) {
      throw StateError('Only URL profiles can be downloaded');
    }
    final subscriptionUrl = source == ProfileSource.xboard
        ? XboardConfig.managedSubscriptionUri(url).toString()
        : url;
    final response = await request.getFileResponseForUrl(
      subscriptionUrl,
      cancelToken: cancelToken,
    );
    final disposition = response.headers.value('content-disposition');
    final userinfo = response.headers.value('subscription-userinfo');
    return (
      profile: copyWith(
        url: subscriptionUrl,
        label: label.takeFirstValid([
          utils.getFileNameForDisposition(disposition),
          id.toString(),
        ]),
        subscriptionInfo: SubscriptionInfo.formHString(userinfo),
      ),
      bytes: response.data ?? Uint8List.fromList([]),
    );
  }

  Future<Profile> update({CancelToken? cancelToken}) async {
    final result = await download(cancelToken: cancelToken);
    return result.profile.saveFile(result.bytes);
  }

  Future<Profile> saveFile(Uint8List bytes) {
    return dataMutationQueue.run(() async {
      final tempFile = File(await appPath.tempFilePath);
      try {
        await tempFile.safeWriteAsBytes(bytes);
        return await saveFileWithPath(tempFile.path);
      } finally {
        await tempFile.safeDelete();
      }
    });
  }

  Future<Profile> saveFileWithPath(String path) {
    return dataMutationQueue.run(() async {
      final message = await coreController.validateConfig(path);
      if (message.isNotEmpty) throw message;
      final file = await _getFile(false);
      await replaceDataFile(File(path), file);
      return copyWith(lastUpdateDate: DateTime.now());
    });
  }
}
