// DO NOT EDIT. This is code generated via package:intl/generate_localized.dart
// This is a library that provides messages for a zh_CN locale. All the
// messages from the main program should be duplicated here with the same
// function name.

// Ignore issues from commonly used lints in this file.
// ignore_for_file:unnecessary_brace_in_string_interps, unnecessary_new
// ignore_for_file:prefer_single_quotes,comment_references, directives_ordering
// ignore_for_file:annotate_overrides,prefer_generic_function_type_aliases
// ignore_for_file:unused_import, file_names, avoid_escaping_inner_quotes
// ignore_for_file:unnecessary_string_interpolations, unnecessary_string_escapes

import 'package:intl/intl.dart';
import 'package:intl/message_lookup_by_library.dart';

final messages = new MessageLookup();

typedef String MessageIfAbsent(String messageStr, List<dynamic> args);

class MessageLookup extends MessageLookupByLibrary {
  String get localeName => 'zh_CN';

  static String m0(name) => "当前套餐：${name}";

  static String m1(count) => "${count} 天前";

  static String m2(label) => "确定删除选中的${label}吗？";

  static String m3(label) => "确定删除当前${label}吗？";

  static String m4(label) => "${label}详情";

  static String m5(label) => "${label}不能为空";

  static String m6(count) => "${count} 个条目";

  static String m7(label) => "${label}当前已存在";

  static String m8(name) => "${name} 已是最新版本";

  static String m9(name) => "${name} 已更新";

  static String m10(name) => "正在更新 ${name}...";

  static String m11(email) => "你好，${email}";

  static String m12(count) => "${count} 小时前";

  static String m13(count) => "${count} 小时";

  static String m14(target) => "${target} 是一个无效的策略";

  static String m15(proxyName) => "${proxyName} 是一个无效的代理";

  static String m16(providerName) => "${providerName} 是一个无效的代理集";

  static String m17(subRule) => "${subRule} 是一个无效的SUB_RULE";

  static String m18(appName) =>
      "1. 打开 系统设置 > 隐私与安全性\n2. 选择 定位服务\n3. 在右侧列表中找到并勾选 ${appName}\n\n完成设置后，返回应用即可正常使用。感谢您的配合。";

  static String m19(statusCode) =>
      "网关错误（HTTP ${statusCode}），上游服务无响应，请刷新线路或稍后重试";

  static String m20(host) => "目标服务器拒绝连接（${host}），请刷新线路或稍后重试";

  static String m21(host) => "网络连接被中断或重置（${host}），可能被当前网络或防火墙拦截，请切换网络或刷新线路";

  static String m22(host) => "连接服务器超时（${host}），当前线路可能无法直连，请刷新线路或切换网络";

  static String m23(host) => "域名解析失败（DNS 无法解析 ${host}），请检查网络 DNS 或刷新线路重试";

  static String m24(statusCode) => "网关连接异常（HTTP ${statusCode}），请刷新线路或稍后重试";

  static String m25(statusCode) => "网关超时（HTTP ${statusCode}），上游服务器响应过慢，请稍后重试";

  static String m26(statusCode) =>
      "网关/服务暂不可用（HTTP ${statusCode}），服务器可能正在维护，请稍后重试";

  static String m27(host) => "服务器响应超时（${host}），网关或后端处理过慢，请稍后重试";

  static String m28(statusCode) => "服务器内部错误（HTTP ${statusCode}），请稍后重试";

  static String m29(host) => "安全连接（SSL/TLS）校验失败（${host}），请检查系统时间是否正确或网络是否受限";

  static String m30(host) => "线路检测未通过，当前使用：${host}";

  static String m31(host) => "手动选择：${host}";

  static String m32(host) => "当前登录域名：${host}";

  static String m33(count) => "${count} 分钟前";

  static String m34(count) => "${count} 个月前";

  static String m35(label) => "暂无${label}";

  static String m36(label) => "${label}必须为数字";

  static String m37(label) => "${label} 必须在 1024 到 49151 之间";

  static String m38(count) => "${count} 秒";

  static String m39(count) => "已选择 ${count} 项";

  static String m40(label) => "${label}必须为URL";

  static String m41(version, build) => "v${version}（构建号 ${build}）";

  static String m42(count) => "${count} 年前";

  final messages = _notInlinedMessages(_notInlinedMessages);
  static Map<String, Function> _notInlinedMessages(_) => <String, Function>{
    "about": MessageLookupByLibrary.simpleMessage("关于"),
    "accessControl": MessageLookupByLibrary.simpleMessage("访问控制"),
    "accessControlAllowDesc": MessageLookupByLibrary.simpleMessage(
      "只允许选中应用进入VPN",
    ),
    "accessControlDesc": MessageLookupByLibrary.simpleMessage("配置应用访问代理"),
    "accessControlNotAllowDesc": MessageLookupByLibrary.simpleMessage(
      "选中应用将会被排除在VPN之外",
    ),
    "accessControlSettings": MessageLookupByLibrary.simpleMessage("访问控制设置"),
    "account": MessageLookupByLibrary.simpleMessage("账号"),
    "accountOverview": MessageLookupByLibrary.simpleMessage("个人概览"),
    "action": MessageLookupByLibrary.simpleMessage("操作"),
    "action_mode": MessageLookupByLibrary.simpleMessage("切换模式"),
    "action_proxy": MessageLookupByLibrary.simpleMessage("系统代理"),
    "action_start": MessageLookupByLibrary.simpleMessage("启动/停止"),
    "action_tun": MessageLookupByLibrary.simpleMessage("虚拟网卡"),
    "action_view": MessageLookupByLibrary.simpleMessage("显示/隐藏"),
    "add": MessageLookupByLibrary.simpleMessage("添加"),
    "addProfile": MessageLookupByLibrary.simpleMessage("添加配置"),
    "addProxies": MessageLookupByLibrary.simpleMessage("添加代理"),
    "addProxyGroup": MessageLookupByLibrary.simpleMessage("添加策略组"),
    "addProxyProviders": MessageLookupByLibrary.simpleMessage("添加代理集"),
    "addRule": MessageLookupByLibrary.simpleMessage("添加规则"),
    "addSsid": MessageLookupByLibrary.simpleMessage("添加SSID"),
    "addedRules": MessageLookupByLibrary.simpleMessage("附加规则"),
    "additionalParameters": MessageLookupByLibrary.simpleMessage("附加参数"),
    "address": MessageLookupByLibrary.simpleMessage("地址"),
    "addressHelp": MessageLookupByLibrary.simpleMessage("WebDAV服务器地址"),
    "addressTip": MessageLookupByLibrary.simpleMessage("请输入有效的WebDAV地址"),
    "advancedConfig": MessageLookupByLibrary.simpleMessage("进阶配置"),
    "advancedConfigDesc": MessageLookupByLibrary.simpleMessage("附加规则、DNS 等"),
    "agree": MessageLookupByLibrary.simpleMessage("同意"),
    "allowBypass": MessageLookupByLibrary.simpleMessage("允许应用绕过VPN"),
    "allowBypassDesc": MessageLookupByLibrary.simpleMessage("开启后部分应用可绕过VPN"),
    "allowLan": MessageLookupByLibrary.simpleMessage("局域网代理"),
    "allowLanDesc": MessageLookupByLibrary.simpleMessage("允许通过局域网访问代理"),
    "apnsApplyFailed": MessageLookupByLibrary.simpleMessage("推送设置应用失败"),
    "apnsApplying": MessageLookupByLibrary.simpleMessage("正在应用…"),
    "apnsAutomatic": MessageLookupByLibrary.simpleMessage("自动（订阅默认出口）"),
    "apnsConnection": MessageLookupByLibrary.simpleMessage("APNs 连接方式"),
    "apnsDirect": MessageLookupByLibrary.simpleMessage("直连"),
    "apnsFollowRules": MessageLookupByLibrary.simpleMessage("跟随规则"),
    "apnsInclude": MessageLookupByLibrary.simpleMessage("包括 APNs"),
    "apnsIncludeDesc": MessageLookupByLibrary.simpleMessage(
      "将推送服务网段纳入 TUN；关闭后恢复原有路由配置。",
    ),
    "apnsModeNotice": MessageLookupByLibrary.simpleMessage(
      "全局／直连模式优先于此连接设置；APNs 单独分流需使用规则模式。",
    ),
    "apnsOneClick": MessageLookupByLibrary.simpleMessage("一键开启苹果推送代理"),
    "apnsOneClickDesc": MessageLookupByLibrary.simpleMessage(
      "启用 TUN、切换到规则模式，并让 APNs 通过所选代理出口连接。",
    ),
    "apnsProxyTarget": MessageLookupByLibrary.simpleMessage("代理出口"),
    "apnsSaved": MessageLookupByLibrary.simpleMessage("设置已保存"),
    "apnsTunRequired": MessageLookupByLibrary.simpleMessage(
      "需要 TUN 模式。点击上方按钮会启用 TUN 并配置代理出口。",
    ),
    "apnsTunnelNotice": MessageLookupByLibrary.simpleMessage(
      "设置影响新连接，重新连接后请验证通知到达情况；当前接管方式不等同于苹果原生 VPN。",
    ),
    "apnsViaProxy": MessageLookupByLibrary.simpleMessage("代理"),
    "app": MessageLookupByLibrary.simpleMessage("应用"),
    "appAccessControl": MessageLookupByLibrary.simpleMessage("应用访问控制"),
    "appendSystemDns": MessageLookupByLibrary.simpleMessage("追加系统DNS"),
    "appendSystemDnsTip": MessageLookupByLibrary.simpleMessage("强制为配置附加系统DNS"),
    "application": MessageLookupByLibrary.simpleMessage("应用程序"),
    "applicationDesc": MessageLookupByLibrary.simpleMessage("开机启动、退出行为等"),
    "authorize": MessageLookupByLibrary.simpleMessage("授权"),
    "authorized": MessageLookupByLibrary.simpleMessage("已授权"),
    "auto": MessageLookupByLibrary.simpleMessage("自动"),
    "autoCheckUpdate": MessageLookupByLibrary.simpleMessage("自动检查更新"),
    "autoCheckUpdateDesc": MessageLookupByLibrary.simpleMessage("应用启动时自动检查更新"),
    "autoCloseConnections": MessageLookupByLibrary.simpleMessage("自动关闭连接"),
    "autoCloseConnectionsDesc": MessageLookupByLibrary.simpleMessage(
      "切换节点后自动关闭连接",
    ),
    "autoLaunch": MessageLookupByLibrary.simpleMessage("自启动"),
    "autoLaunchDesc": MessageLookupByLibrary.simpleMessage("跟随系统自启动"),
    "autoRun": MessageLookupByLibrary.simpleMessage("自动运行"),
    "autoRunDesc": MessageLookupByLibrary.simpleMessage("应用打开时自动运行"),
    "autoSetSystemDns": MessageLookupByLibrary.simpleMessage("自动设置系统DNS"),
    "autoUpdate": MessageLookupByLibrary.simpleMessage("自动更新"),
    "autoUpdateInterval": MessageLookupByLibrary.simpleMessage("自动更新间隔（分钟）"),
    "backup": MessageLookupByLibrary.simpleMessage("备份"),
    "backupAndRestore": MessageLookupByLibrary.simpleMessage("备份与恢复"),
    "backupAndRestoreDesc": MessageLookupByLibrary.simpleMessage(
      "通过WebDAV或者文件同步数据",
    ),
    "backupSuccess": MessageLookupByLibrary.simpleMessage("备份成功"),
    "balance": MessageLookupByLibrary.simpleMessage("余额"),
    "basicConfig": MessageLookupByLibrary.simpleMessage("基本配置"),
    "basicConfigDesc": MessageLookupByLibrary.simpleMessage("端口、局域网、日志等"),
    "basicInfo": MessageLookupByLibrary.simpleMessage("基础信息"),
    "basicStrategy": MessageLookupByLibrary.simpleMessage("基础策略"),
    "batteryOptimizationDesc": MessageLookupByLibrary.simpleMessage(
      "为保证后台运行，请关闭本应用的电池优化。点击前往设置。",
    ),
    "batteryOptimizationStatusTip": MessageLookupByLibrary.simpleMessage(
      "受系统影响，不代表一定准确",
    ),
    "bind": MessageLookupByLibrary.simpleMessage("绑定"),
    "blacklistMode": MessageLookupByLibrary.simpleMessage("黑名单模式"),
    "bypassDomain": MessageLookupByLibrary.simpleMessage("排除域名"),
    "bypassDomainDesc": MessageLookupByLibrary.simpleMessage("仅在系统代理启用时生效"),
    "cacheCorrupt": MessageLookupByLibrary.simpleMessage("缓存已损坏，是否清空？"),
    "cancel": MessageLookupByLibrary.simpleMessage("取消"),
    "cancelSelectAll": MessageLookupByLibrary.simpleMessage("取消全选"),
    "checkUpdate": MessageLookupByLibrary.simpleMessage("检查更新"),
    "checkUpdateError": MessageLookupByLibrary.simpleMessage("当前应用已经是最新版了"),
    "clearData": MessageLookupByLibrary.simpleMessage("清除数据"),
    "clipboardExport": MessageLookupByLibrary.simpleMessage("导出剪贴板"),
    "clipboardImport": MessageLookupByLibrary.simpleMessage("剪贴板导入"),
    "clipboardNoPackageNames": MessageLookupByLibrary.simpleMessage(
      "剪贴板中没有有效的应用包名",
    ),
    "color": MessageLookupByLibrary.simpleMessage("颜色"),
    "columns": MessageLookupByLibrary.simpleMessage("列数"),
    "commonServices": MessageLookupByLibrary.simpleMessage("常用服务"),
    "commonServicesDesc": MessageLookupByLibrary.simpleMessage("打开后，该服务会走代理"),
    "compatible": MessageLookupByLibrary.simpleMessage("兼容模式"),
    "configDataDetected": MessageLookupByLibrary.simpleMessage("检测到配置中存在数据"),
    "confirm": MessageLookupByLibrary.simpleMessage("确定"),
    "confirmClearAllData": MessageLookupByLibrary.simpleMessage("确定要清除所有数据？"),
    "confirmDeleteProxyGroup": MessageLookupByLibrary.simpleMessage(
      "确定要删除当前策略组吗？",
    ),
    "confirmExitWindow": MessageLookupByLibrary.simpleMessage("确定要退出当前窗口吗?"),
    "confirmForceCrashCore": MessageLookupByLibrary.simpleMessage("确定要强制崩溃核心？"),
    "confirmOverwriteTip": MessageLookupByLibrary.simpleMessage("确定后将会覆盖已有数据"),
    "connected": MessageLookupByLibrary.simpleMessage("已连接"),
    "connecting": MessageLookupByLibrary.simpleMessage("连接中..."),
    "connection": MessageLookupByLibrary.simpleMessage("连接"),
    "connections": MessageLookupByLibrary.simpleMessage("连接"),
    "connectionsDesc": MessageLookupByLibrary.simpleMessage("查看当前连接数据"),
    "connectivity": MessageLookupByLibrary.simpleMessage("连通性："),
    "content": MessageLookupByLibrary.simpleMessage("内容"),
    "contentNotEmpty": MessageLookupByLibrary.simpleMessage("内容不能为空"),
    "controlGlobalAddedRules": MessageLookupByLibrary.simpleMessage("控制全局附加规则"),
    "controllerSecret": MessageLookupByLibrary.simpleMessage("控制接口密钥"),
    "copy": MessageLookupByLibrary.simpleMessage("复制"),
    "copyEnvVar": MessageLookupByLibrary.simpleMessage("复制环境变量"),
    "copyLink": MessageLookupByLibrary.simpleMessage("复制链接"),
    "copySuccess": MessageLookupByLibrary.simpleMessage("复制成功"),
    "core": MessageLookupByLibrary.simpleMessage("内核"),
    "coreStatus": MessageLookupByLibrary.simpleMessage("核心状态"),
    "country": MessageLookupByLibrary.simpleMessage("区域"),
    "crashDetected": MessageLookupByLibrary.simpleMessage("检测到崩溃"),
    "crashDetectedTip": MessageLookupByLibrary.simpleMessage(
      "检测到应用上次运行发生崩溃。为避免重复崩溃，已清除当前配置选择，并跳过本次自动配置。",
    ),
    "crashTest": MessageLookupByLibrary.simpleMessage("崩溃测试"),
    "crashlytics": MessageLookupByLibrary.simpleMessage("崩溃分析"),
    "crashlyticsTip": MessageLookupByLibrary.simpleMessage(
      "开启后，应用崩溃时自动上传不包含敏感信息的崩溃日志",
    ),
    "create": MessageLookupByLibrary.simpleMessage("创建"),
    "createCustomProfile": MessageLookupByLibrary.simpleMessage("创建自定义配置"),
    "createCustomProfileDesc": MessageLookupByLibrary.simpleMessage(
      "创建本地配置，并编辑 YAML 内容。",
    ),
    "createProfile": MessageLookupByLibrary.simpleMessage("创建配置"),
    "creationTime": MessageLookupByLibrary.simpleMessage("创建时间"),
    "currentNodeLabel": MessageLookupByLibrary.simpleMessage("当前节点："),
    "currentPlanName": m0,
    "custom": MessageLookupByLibrary.simpleMessage("自定义"),
    "customRules": MessageLookupByLibrary.simpleMessage("自定义规则"),
    "cut": MessageLookupByLibrary.simpleMessage("剪切"),
    "dark": MessageLookupByLibrary.simpleMessage("深色"),
    "dashboard": MessageLookupByLibrary.simpleMessage("仪表盘"),
    "dashboardAccelerationGuide": MessageLookupByLibrary.simpleMessage(
      "点击右下角“开启加速”，开始使用",
    ),
    "dataChangedSave": MessageLookupByLibrary.simpleMessage("检测到数据有更改，是否保存"),
    "dataCollectionContent": MessageLookupByLibrary.simpleMessage(
      "本应用不接入第三方崩溃分析或行为统计。诊断日志仅保存在本机，并会过滤账号令牌、快速登录链接和订阅链接。",
    ),
    "dataCollectionTip": MessageLookupByLibrary.simpleMessage("数据收集说明"),
    "daysAgo": m1,
    "defaultNameserver": MessageLookupByLibrary.simpleMessage("默认域名服务器"),
    "defaultNameserverDesc": MessageLookupByLibrary.simpleMessage("用于解析DNS服务器"),
    "defaultText": MessageLookupByLibrary.simpleMessage("默认"),
    "delay": MessageLookupByLibrary.simpleMessage("延迟"),
    "delayTest": MessageLookupByLibrary.simpleMessage("延迟测试"),
    "delete": MessageLookupByLibrary.simpleMessage("删除"),
    "deleteMultipTip": m2,
    "deleteTip": m3,
    "desc": MessageLookupByLibrary.simpleMessage(
      "基于ClashMeta的多平台代理客户端，简单易用，开源无广告。",
    ),
    "destination": MessageLookupByLibrary.simpleMessage("目标地址"),
    "destinationGeoIP": MessageLookupByLibrary.simpleMessage("目标地理定位"),
    "destinationIPASN": MessageLookupByLibrary.simpleMessage("目标IP ASN"),
    "details": m4,
    "detectionTip": MessageLookupByLibrary.simpleMessage("依赖第三方api，仅供参考"),
    "developerMode": MessageLookupByLibrary.simpleMessage("开发者模式"),
    "developerModeEnableTip": MessageLookupByLibrary.simpleMessage("开发者模式已启用。"),
    "diagnosticsDirect": MessageLookupByLibrary.simpleMessage("代理已停止，探测使用直连。"),
    "diagnosticsFailed": MessageLookupByLibrary.simpleMessage("部分探测失败，可刷新重试。"),
    "diagnosticsNotReady": MessageLookupByLibrary.simpleMessage(
      "内核未连接，请就绪后重试。",
    ),
    "diagnosticsRefresh": MessageLookupByLibrary.simpleMessage("刷新"),
    "diagnosticsRoute": MessageLookupByLibrary.simpleMessage("实际路径"),
    "diagnosticsRouteChanged": MessageLookupByLibrary.simpleMessage(
      "路由已变化，旧结果已清除，请重新检测。",
    ),
    "diagnosticsRouting": MessageLookupByLibrary.simpleMessage("探测遵循当前分流规则。"),
    "diagnosticsSource": MessageLookupByLibrary.simpleMessage("数据来源"),
    "direct": MessageLookupByLibrary.simpleMessage("直连"),
    "disableUDP": MessageLookupByLibrary.simpleMessage("禁用UDP"),
    "disclaimer": MessageLookupByLibrary.simpleMessage("免责声明"),
    "disclaimerDesc": MessageLookupByLibrary.simpleMessage(
      "本软件仅供学习交流、科研等非商业性质的用途，严禁将本软件用于商业目的。如有任何商业行为，均与本软件无关。",
    ),
    "disconnected": MessageLookupByLibrary.simpleMessage("已断开"),
    "discoverNewVersion": MessageLookupByLibrary.simpleMessage("发现新版本"),
    "dnsDesc": MessageLookupByLibrary.simpleMessage("更新DNS相关设置"),
    "dnsHijacking": MessageLookupByLibrary.simpleMessage("DNS劫持"),
    "dnsMode": MessageLookupByLibrary.simpleMessage("DNS模式"),
    "doYouWantToPass": MessageLookupByLibrary.simpleMessage("是否要通过"),
    "domain": MessageLookupByLibrary.simpleMessage("域名"),
    "download": MessageLookupByLibrary.simpleMessage("下载"),
    "edit": MessageLookupByLibrary.simpleMessage("编辑"),
    "editGlobalRules": MessageLookupByLibrary.simpleMessage("编辑全局规则"),
    "editProxy": MessageLookupByLibrary.simpleMessage("编辑代理"),
    "editProxyGroup": MessageLookupByLibrary.simpleMessage("编辑策略组"),
    "editRule": MessageLookupByLibrary.simpleMessage("编辑规则"),
    "editSsid": MessageLookupByLibrary.simpleMessage("编辑SSID"),
    "emailAddress": MessageLookupByLibrary.simpleMessage("邮箱地址"),
    "emptyTip": m5,
    "en": MessageLookupByLibrary.simpleMessage("英语"),
    "enableAcceleration": MessageLookupByLibrary.simpleMessage("开启加速"),
    "entries": MessageLookupByLibrary.simpleMessage("个条目"),
    "entriesCount": m6,
    "exclude": MessageLookupByLibrary.simpleMessage("从最近任务中隐藏"),
    "excludeDesc": MessageLookupByLibrary.simpleMessage("应用在后台时,从最近任务中隐藏应用"),
    "excludeProxyFilter": MessageLookupByLibrary.simpleMessage("排除节点过滤器"),
    "excludeSsids": MessageLookupByLibrary.simpleMessage("排除SSIDs"),
    "excludeSsidsDesc": MessageLookupByLibrary.simpleMessage(
      "连接到被排除SSID的WIFI时，将会自动切换应用运行状态",
    ),
    "excludeType": MessageLookupByLibrary.simpleMessage("排除类型"),
    "existsTip": m7,
    "exit": MessageLookupByLibrary.simpleMessage("退出"),
    "expand": MessageLookupByLibrary.simpleMessage("标准"),
    "expectedStatus": MessageLookupByLibrary.simpleMessage("预期状态"),
    "expiration": MessageLookupByLibrary.simpleMessage("到期时间"),
    "exportFile": MessageLookupByLibrary.simpleMessage("导出文件"),
    "exportLogs": MessageLookupByLibrary.simpleMessage("导出日志"),
    "exportSuccess": MessageLookupByLibrary.simpleMessage("导出成功"),
    "externalController": MessageLookupByLibrary.simpleMessage("外部控制器"),
    "externalControllerDesc": MessageLookupByLibrary.simpleMessage(
      "开启后将可以通过9090端口控制Clash内核",
    ),
    "externalFetch": MessageLookupByLibrary.simpleMessage("外部获取"),
    "externalLink": MessageLookupByLibrary.simpleMessage("外部链接"),
    "fakeipFilter": MessageLookupByLibrary.simpleMessage("Fakeip过滤"),
    "fakeipRange": MessageLookupByLibrary.simpleMessage("Fakeip范围"),
    "fallback": MessageLookupByLibrary.simpleMessage("Fallback"),
    "fallbackDesc": MessageLookupByLibrary.simpleMessage("一般情况下使用境外DNS"),
    "fallbackFilter": MessageLookupByLibrary.simpleMessage("Fallback过滤"),
    "file": MessageLookupByLibrary.simpleMessage("文件"),
    "fileDesc": MessageLookupByLibrary.simpleMessage("直接上传配置文件"),
    "fileIsUpdate": MessageLookupByLibrary.simpleMessage("文件有修改，是否保存修改"),
    "findProcessMode": MessageLookupByLibrary.simpleMessage("查找进程"),
    "findProcessModeDesc": MessageLookupByLibrary.simpleMessage("开启后会有一定性能损耗"),
    "finishSelect": MessageLookupByLibrary.simpleMessage("完成"),
    "fontFamily": MessageLookupByLibrary.simpleMessage("字体"),
    "forceRestartCoreTip": MessageLookupByLibrary.simpleMessage("您确定要强制重启核心吗？"),
    "general": MessageLookupByLibrary.simpleMessage("常规"),
    "geoAutoUpdate": MessageLookupByLibrary.simpleMessage("自动更新"),
    "geoAutoUpdateInterval": MessageLookupByLibrary.simpleMessage("自动更新间隔"),
    "geoAutoUpdateIntervalTip": MessageLookupByLibrary.simpleMessage(
      "自动更新间隔必须大于0",
    ),
    "geoOptions": MessageLookupByLibrary.simpleMessage("Geo 选项"),
    "geoResources": MessageLookupByLibrary.simpleMessage("Geo 资源"),
    "geoSkipped": m8,
    "geoUpdated": m9,
    "geoUpdating": m10,
    "geodataLoader": MessageLookupByLibrary.simpleMessage("Geo低内存模式"),
    "geodataLoaderDesc": MessageLookupByLibrary.simpleMessage("开启将使用Geo低内存加载器"),
    "geoipCode": MessageLookupByLibrary.simpleMessage("Geoip代码"),
    "global": MessageLookupByLibrary.simpleMessage("全局"),
    "go": MessageLookupByLibrary.simpleMessage("前往"),
    "goDownload": MessageLookupByLibrary.simpleMessage("前往下载"),
    "goToConfigureScript": MessageLookupByLibrary.simpleMessage("前往配置脚本"),
    "hasCacheChange": MessageLookupByLibrary.simpleMessage("是否缓存修改"),
    "helloUser": m11,
    "helperCorruptTip": MessageLookupByLibrary.simpleMessage(
      "Helper 服务不可用，无法启用 TUN 模式，请重新安装大象网络。",
    ),
    "hideFromList": MessageLookupByLibrary.simpleMessage("从列表中隐藏"),
    "host": MessageLookupByLibrary.simpleMessage("主机"),
    "hostsDesc": MessageLookupByLibrary.simpleMessage("追加Hosts"),
    "hotkeyConflict": MessageLookupByLibrary.simpleMessage("快捷键冲突"),
    "hotkeyManagement": MessageLookupByLibrary.simpleMessage("快捷键管理"),
    "hotkeyManagementDesc": MessageLookupByLibrary.simpleMessage("使用键盘控制应用程序"),
    "hours": MessageLookupByLibrary.simpleMessage("小时"),
    "hoursAgo": m12,
    "hoursCount": m13,
    "icon": MessageLookupByLibrary.simpleMessage("图片"),
    "iconRecords": MessageLookupByLibrary.simpleMessage("图标记录"),
    "iconStyle": MessageLookupByLibrary.simpleMessage("图标样式"),
    "iconUrl": MessageLookupByLibrary.simpleMessage("图标链接"),
    "ignoreBatteryOptimization": MessageLookupByLibrary.simpleMessage("忽略电池优化"),
    "import": MessageLookupByLibrary.simpleMessage("导入"),
    "importFile": MessageLookupByLibrary.simpleMessage("通过文件导入"),
    "importFromURL": MessageLookupByLibrary.simpleMessage("从URL导入"),
    "importUrl": MessageLookupByLibrary.simpleMessage("通过URL导入"),
    "includeAllProxies": MessageLookupByLibrary.simpleMessage("包含所有代理"),
    "includeAllProxiesTip": MessageLookupByLibrary.simpleMessage(
      "引入不包含策略组的所有代理，可在下方额外添加策略组",
    ),
    "includeAllProxyProviders": MessageLookupByLibrary.simpleMessage("包含所有代理集"),
    "includeAllProxyProvidersTip": MessageLookupByLibrary.simpleMessage(
      "开启后将覆盖引入的代理集",
    ),
    "infiniteTime": MessageLookupByLibrary.simpleMessage("长期有效"),
    "init": MessageLookupByLibrary.simpleMessage("初始化"),
    "inputCorrectHotkey": MessageLookupByLibrary.simpleMessage("请输入正确的快捷键"),
    "inputProxyGroupName": MessageLookupByLibrary.simpleMessage("输入策略组名称"),
    "inputRuleContent": MessageLookupByLibrary.simpleMessage("输入规则内容"),
    "installedAppsPermissionRequired": MessageLookupByLibrary.simpleMessage(
      "请授权读取应用列表，以管理分应用代理",
    ),
    "intelligentSelected": MessageLookupByLibrary.simpleMessage("智能选择"),
    "internet": MessageLookupByLibrary.simpleMessage("互联网"),
    "interval": MessageLookupByLibrary.simpleMessage("间隔"),
    "intranetIP": MessageLookupByLibrary.simpleMessage("内网 IP"),
    "invalidBackupFile": MessageLookupByLibrary.simpleMessage("无效备份文件"),
    "invalidCredentials": MessageLookupByLibrary.simpleMessage("邮箱或密码错误"),
    "invalidPolicy": m14,
    "invalidProxy": m15,
    "invalidProxyCredentials": MessageLookupByLibrary.simpleMessage(
      "请输入有效的用户名和密码，用户名不能包含空格或冒号。",
    ),
    "invalidProxyProvider": m16,
    "invalidSubRule": m17,
    "ipAbuser": MessageLookupByLibrary.simpleMessage("存在滥用记录"),
    "ipBusiness": MessageLookupByLibrary.simpleMessage("企业网络"),
    "ipHosting": MessageLookupByLibrary.simpleMessage("托管 / 数据中心"),
    "ipMobile": MessageLookupByLibrary.simpleMessage("移动网络"),
    "ipProxy": MessageLookupByLibrary.simpleMessage("代理"),
    "ipQuality": MessageLookupByLibrary.simpleMessage("IP 质量"),
    "ipQualityUnavailable": MessageLookupByLibrary.simpleMessage(
      "暂时无法获取 IP 质量；失败后暂停查询五分钟。",
    ),
    "ipReportedFlags": MessageLookupByLibrary.simpleMessage("数据源报告的标记"),
    "ipResidential": MessageLookupByLibrary.simpleMessage("住宅网络"),
    "ipcidr": MessageLookupByLibrary.simpleMessage("IP/掩码"),
    "ipv6Desc": MessageLookupByLibrary.simpleMessage("开启后将可以接收IPv6流量"),
    "ipv6InboundDesc": MessageLookupByLibrary.simpleMessage("允许IPv6入站"),
    "ja": MessageLookupByLibrary.simpleMessage("日语"),
    "justNow": MessageLookupByLibrary.simpleMessage("刚刚"),
    "keepAliveIntervalDesc": MessageLookupByLibrary.simpleMessage("TCP保持活动间隔"),
    "key": MessageLookupByLibrary.simpleMessage("键"),
    "language": MessageLookupByLibrary.simpleMessage("语言"),
    "layout": MessageLookupByLibrary.simpleMessage("布局"),
    "light": MessageLookupByLibrary.simpleMessage("浅色"),
    "list": MessageLookupByLibrary.simpleMessage("列表"),
    "listen": MessageLookupByLibrary.simpleMessage("监听"),
    "loadTest": MessageLookupByLibrary.simpleMessage("加载测试"),
    "loading": MessageLookupByLibrary.simpleMessage("加载中..."),
    "local": MessageLookupByLibrary.simpleMessage("本地"),
    "localBackupDesc": MessageLookupByLibrary.simpleMessage("备份数据到本地"),
    "localProxyAuthentication": MessageLookupByLibrary.simpleMessage("本地代理认证"),
    "localProxyAuthenticationDesc": MessageLookupByLibrary.simpleMessage(
      "HTTP 和 SOCKS 代理连接需要用户名和密码。开启后 Android 不声明系统 HTTP 代理。",
    ),
    "localProxyUsername": MessageLookupByLibrary.simpleMessage("代理用户名"),
    "locationPermission": MessageLookupByLibrary.simpleMessage("位置权限"),
    "locationPermissionDeniedMessage": MessageLookupByLibrary.simpleMessage(
      "位置权限已被拒绝，无法获取当前 Wi-Fi 名称。请前往系统设置手动开启位置权限。",
    ),
    "locationPermissionDesc": MessageLookupByLibrary.simpleMessage(
      "根据系统要求，获取Wi-Fi名称需要您授予位置权限。",
    ),
    "locationPermissionGuide": m18,
    "locationPermissionRequired": MessageLookupByLibrary.simpleMessage(
      "需要位置权限",
    ),
    "log": MessageLookupByLibrary.simpleMessage("日志"),
    "logLevel": MessageLookupByLibrary.simpleMessage("日志等级"),
    "logcat": MessageLookupByLibrary.simpleMessage("日志捕获"),
    "logcatDesc": MessageLookupByLibrary.simpleMessage("禁用将会隐藏日志入口"),
    "loginAccountSuspended": MessageLookupByLibrary.simpleMessage(
      "账号已被停用，请联系客服。",
    ),
    "loginCleanupFailed": MessageLookupByLibrary.simpleMessage(
      "本机退出清理未完成，请检查设备会话和网络连接。",
    ),
    "loginErrorBadGateway": m19,
    "loginErrorConnectionRefused": m20,
    "loginErrorConnectionReset": m21,
    "loginErrorConnectionTimeout": m22,
    "loginErrorDnsFailed": m23,
    "loginErrorGatewayError": m24,
    "loginErrorGatewayTimeout": m25,
    "loginErrorGatewayUnavailable": m26,
    "loginErrorLocalProxy": MessageLookupByLibrary.simpleMessage(
      "本地代理连接失败，请关闭其他代理软件或系统代理后重试",
    ),
    "loginErrorNoNetwork": MessageLookupByLibrary.simpleMessage(
      "当前设备未连接网络，请检查 Wi-Fi 或移动数据后重试",
    ),
    "loginErrorRateLimited": MessageLookupByLibrary.simpleMessage(
      "登录请求过于频繁（HTTP 429），请稍后再试",
    ),
    "loginErrorResponseTimeout": m27,
    "loginErrorServerError": m28,
    "loginErrorSslFailed": m29,
    "loginRevokeFailed": MessageLookupByLibrary.simpleMessage(
      "已在本机退出，未能确认服务器已撤销本次会话。请在账号的设备管理中检查。",
    ),
    "loginRouteAuto": MessageLookupByLibrary.simpleMessage("自动选择"),
    "loginRouteChecking": MessageLookupByLibrary.simpleMessage("检测中"),
    "loginRouteChoose": MessageLookupByLibrary.simpleMessage("切换域名"),
    "loginRouteDns": MessageLookupByLibrary.simpleMessage("DNS 解析失败"),
    "loginRouteFailed": MessageLookupByLibrary.simpleMessage("无法连接"),
    "loginRouteFallback": m30,
    "loginRouteHint": MessageLookupByLibrary.simpleMessage(
      "检测失败的域名也可以选。手动选择后，客户端会记住该域名，直到你切回自动选择。",
    ),
    "loginRouteLoadingConfig": MessageLookupByLibrary.simpleMessage(
      "正在加载系统线路配置...",
    ),
    "loginRouteManual": m31,
    "loginRouteOffline": MessageLookupByLibrary.simpleMessage(
      "当前未连接网络，暂无法检测登录域名",
    ),
    "loginRoutePicker": MessageLookupByLibrary.simpleMessage("选择登录域名"),
    "loginRouteProbing": MessageLookupByLibrary.simpleMessage("正在检测可用登录域名..."),
    "loginRouteProxy": MessageLookupByLibrary.simpleMessage("本地代理异常"),
    "loginRouteRefresh": MessageLookupByLibrary.simpleMessage("重新检测线路"),
    "loginRouteRefused": MessageLookupByLibrary.simpleMessage("连接被拒绝"),
    "loginRouteReset": MessageLookupByLibrary.simpleMessage("连接中断"),
    "loginRouteSelected": m32,
    "loginRouteTls": MessageLookupByLibrary.simpleMessage("TLS 校验失败"),
    "loginRouteUntested": MessageLookupByLibrary.simpleMessage("未检测"),
    "loginRuntimeFailed": MessageLookupByLibrary.simpleMessage(
      "网络内核启动失败。请重试，已保存的登录信息会保留。",
    ),
    "loginSessionExpired": MessageLookupByLibrary.simpleMessage("登录已失效，请重新登录。"),
    "loginTimedOut": MessageLookupByLibrary.simpleMessage("操作超时，请检查网络后重试。"),
    "loginVerificationRequired": MessageLookupByLibrary.simpleMessage(
      "需要完成人机验证后才能登录。",
    ),
    "logs": MessageLookupByLibrary.simpleMessage("日志"),
    "logsDesc": MessageLookupByLibrary.simpleMessage("运行日志"),
    "logsTest": MessageLookupByLibrary.simpleMessage("日志测试"),
    "loopback": MessageLookupByLibrary.simpleMessage("回环解锁工具"),
    "loopbackDesc": MessageLookupByLibrary.simpleMessage("用于UWP回环解锁"),
    "loose": MessageLookupByLibrary.simpleMessage("宽松"),
    "managedSubscriptionUnavailable": MessageLookupByLibrary.simpleMessage(
      "登录成功，但订阅加载失败，请稍后重试。",
    ),
    "matchSourceIp": MessageLookupByLibrary.simpleMessage("匹配来源IP"),
    "maxFailedTimes": MessageLookupByLibrary.simpleMessage("最大失败次数"),
    "memoryInfo": MessageLookupByLibrary.simpleMessage("内存信息"),
    "messageTest": MessageLookupByLibrary.simpleMessage("消息测试"),
    "messageTestTip": MessageLookupByLibrary.simpleMessage("这是一条消息。"),
    "min": MessageLookupByLibrary.simpleMessage("最小"),
    "minimizeOnExit": MessageLookupByLibrary.simpleMessage("退出时最小化"),
    "minimizeOnExitDesc": MessageLookupByLibrary.simpleMessage("修改系统默认退出事件"),
    "minutesAgo": m33,
    "mixedPort": MessageLookupByLibrary.simpleMessage("混合端口"),
    "mode": MessageLookupByLibrary.simpleMessage("模式"),
    "monthsAgo": m34,
    "more": MessageLookupByLibrary.simpleMessage("更多"),
    "name": MessageLookupByLibrary.simpleMessage("名称"),
    "nameserver": MessageLookupByLibrary.simpleMessage("域名服务器"),
    "nameserverDesc": MessageLookupByLibrary.simpleMessage("用于解析域名"),
    "nameserverPolicy": MessageLookupByLibrary.simpleMessage("域名服务器策略"),
    "nameserverPolicyDesc": MessageLookupByLibrary.simpleMessage("指定对应域名服务器策略"),
    "network": MessageLookupByLibrary.simpleMessage("网络"),
    "networkDesc": MessageLookupByLibrary.simpleMessage("修改网络相关设置"),
    "networkDetection": MessageLookupByLibrary.simpleMessage("网络检测"),
    "networkDiagnostics": MessageLookupByLibrary.simpleMessage("网络诊断"),
    "networkDiagnosticsDesc": MessageLookupByLibrary.simpleMessage(
      "检查出口 IP 与服务",
    ),
    "networkException": MessageLookupByLibrary.simpleMessage("网络异常，请检查连接后重试"),
    "networkSpeed": MessageLookupByLibrary.simpleMessage("网络速度"),
    "networkType": MessageLookupByLibrary.simpleMessage("网络类型"),
    "neverExpires": MessageLookupByLibrary.simpleMessage("长期有效"),
    "noActivePlan": MessageLookupByLibrary.simpleMessage("暂无有效套餐"),
    "noData": MessageLookupByLibrary.simpleMessage("暂无数据"),
    "noHotKey": MessageLookupByLibrary.simpleMessage("暂无快捷键"),
    "noInfo": MessageLookupByLibrary.simpleMessage("暂无信息"),
    "noLongerRemind": MessageLookupByLibrary.simpleMessage("不再提示"),
    "noNetwork": MessageLookupByLibrary.simpleMessage("无网络"),
    "noNetworkApp": MessageLookupByLibrary.simpleMessage("无网络应用"),
    "noRecords": MessageLookupByLibrary.simpleMessage("暂无记录"),
    "noResolve": MessageLookupByLibrary.simpleMessage("不解析IP"),
    "noResolveHostname": MessageLookupByLibrary.simpleMessage("不解析主机名"),
    "none": MessageLookupByLibrary.simpleMessage("无"),
    "notSelectedTip": MessageLookupByLibrary.simpleMessage("当前代理组无法选中"),
    "nullProfileDesc": MessageLookupByLibrary.simpleMessage("没有配置文件,请先添加配置文件"),
    "nullTip": m35,
    "numberTip": m36,
    "onDemand": MessageLookupByLibrary.simpleMessage("按需运行"),
    "onDemandDesc": MessageLookupByLibrary.simpleMessage("配置程序特定场景运行状态"),
    "onlyIcon": MessageLookupByLibrary.simpleMessage("仅图标"),
    "onlyStatisticsProxy": MessageLookupByLibrary.simpleMessage("仅统计代理"),
    "onlyStatisticsProxyDesc": MessageLookupByLibrary.simpleMessage(
      "开启后，将只统计代理流量",
    ),
    "openWebsite": MessageLookupByLibrary.simpleMessage("打开官网"),
    "optional": MessageLookupByLibrary.simpleMessage("可选"),
    "options": MessageLookupByLibrary.simpleMessage("选项"),
    "orders": MessageLookupByLibrary.simpleMessage("我的订单"),
    "other": MessageLookupByLibrary.simpleMessage("其他"),
    "otherContributors": MessageLookupByLibrary.simpleMessage("其他贡献者"),
    "outboundIp": MessageLookupByLibrary.simpleMessage("出口 IP"),
    "outboundMode": MessageLookupByLibrary.simpleMessage("出站模式"),
    "override": MessageLookupByLibrary.simpleMessage("覆写"),
    "overrideDns": MessageLookupByLibrary.simpleMessage("覆写DNS"),
    "overrideDnsDesc": MessageLookupByLibrary.simpleMessage("开启后将覆盖配置中的DNS选项"),
    "overrideMode": MessageLookupByLibrary.simpleMessage("覆写模式"),
    "overrideScript": MessageLookupByLibrary.simpleMessage("覆写脚本"),
    "overwriteTypeCustom": MessageLookupByLibrary.simpleMessage("自定义"),
    "overwriteTypeCustomDesc": MessageLookupByLibrary.simpleMessage(
      "自定义模式，支持完全自定义修改代理组以及规则",
    ),
    "password": MessageLookupByLibrary.simpleMessage("密码"),
    "paste": MessageLookupByLibrary.simpleMessage("粘贴"),
    "planTraffic": MessageLookupByLibrary.simpleMessage("套餐流量"),
    "plans": MessageLookupByLibrary.simpleMessage("购买套餐"),
    "pleaseBindWebDAV": MessageLookupByLibrary.simpleMessage("请绑定WebDAV"),
    "pleaseEnterScriptName": MessageLookupByLibrary.simpleMessage("请输入脚本名称"),
    "pleaseInputAdminPassword": MessageLookupByLibrary.simpleMessage(
      "请输入管理员密码",
    ),
    "pleaseUploadValidQrcode": MessageLookupByLibrary.simpleMessage(
      "请上传有效的二维码",
    ),
    "port": MessageLookupByLibrary.simpleMessage("端口"),
    "portConflictTip": MessageLookupByLibrary.simpleMessage("请输入不同的端口"),
    "portTip": m37,
    "preferH3Desc": MessageLookupByLibrary.simpleMessage("优先使用DOH的http/3"),
    "prerequisites": MessageLookupByLibrary.simpleMessage("前置条件"),
    "pressKeyboard": MessageLookupByLibrary.simpleMessage("请按下按键"),
    "preview": MessageLookupByLibrary.simpleMessage("预览"),
    "probeAvailable": MessageLookupByLibrary.simpleMessage("可用"),
    "probeBlocked": MessageLookupByLibrary.simpleMessage("被阻止"),
    "probeComingSoon": MessageLookupByLibrary.simpleMessage("尚未开放"),
    "probeDisallowedIsp": MessageLookupByLibrary.simpleMessage("运营商不受支持"),
    "probeFailed": MessageLookupByLibrary.simpleMessage("检测失败"),
    "probeOriginalsOnly": MessageLookupByLibrary.simpleMessage("仅自制内容"),
    "probeRestricted": MessageLookupByLibrary.simpleMessage("受限制"),
    "probeTimeout": MessageLookupByLibrary.simpleMessage("超时"),
    "probeUnavailable": MessageLookupByLibrary.simpleMessage("不可用"),
    "probeUnsupportedRegion": MessageLookupByLibrary.simpleMessage("地区不受支持"),
    "process": MessageLookupByLibrary.simpleMessage("进程"),
    "profile": MessageLookupByLibrary.simpleMessage("配置"),
    "profileAutoUpdateIntervalInvalidValidationDesc":
        MessageLookupByLibrary.simpleMessage("请输入有效间隔时间格式"),
    "profileAutoUpdateIntervalNullValidationDesc":
        MessageLookupByLibrary.simpleMessage("请输入自动更新间隔时间"),
    "profileAutoUpdateIntervalPositiveValidationDesc":
        MessageLookupByLibrary.simpleMessage("自动更新间隔必须大于 0"),
    "profileHasUpdate": MessageLookupByLibrary.simpleMessage(
      "配置文件已经修改,是否关闭自动更新 ",
    ),
    "profileNameNullValidationDesc": MessageLookupByLibrary.simpleMessage(
      "请输入配置名称",
    ),
    "profileUrlInvalidValidationDesc": MessageLookupByLibrary.simpleMessage(
      "请输入有效配置URL",
    ),
    "profileUrlNullValidationDesc": MessageLookupByLibrary.simpleMessage(
      "请输入配置URL",
    ),
    "profiles": MessageLookupByLibrary.simpleMessage("配置"),
    "profilesSort": MessageLookupByLibrary.simpleMessage("配置排序"),
    "project": MessageLookupByLibrary.simpleMessage("项目"),
    "providers": MessageLookupByLibrary.simpleMessage("提供者"),
    "proxies": MessageLookupByLibrary.simpleMessage("代理"),
    "proxiesEmpty": MessageLookupByLibrary.simpleMessage("代理为空"),
    "proxyChains": MessageLookupByLibrary.simpleMessage("代理链"),
    "proxyDetectedAbnormal": MessageLookupByLibrary.simpleMessage(
      "检测到选中的代理存在异常",
    ),
    "proxyFilter": MessageLookupByLibrary.simpleMessage("节点过滤器"),
    "proxyGroup": MessageLookupByLibrary.simpleMessage("策略组"),
    "proxyGroupDetectedAbnormal": MessageLookupByLibrary.simpleMessage(
      "检测到当前策略组异常",
    ),
    "proxyGroupEmpty": MessageLookupByLibrary.simpleMessage("策略组为空"),
    "proxyGroupNameDuplicate": MessageLookupByLibrary.simpleMessage("策略组名称重复"),
    "proxyGroupNameEmpty": MessageLookupByLibrary.simpleMessage("策略组名称不能为空"),
    "proxyModeSwitchFailed": MessageLookupByLibrary.simpleMessage("代理模式切换失败"),
    "proxyNameserver": MessageLookupByLibrary.simpleMessage("代理域名服务器"),
    "proxyNameserverDesc": MessageLookupByLibrary.simpleMessage("用于解析代理节点的域名"),
    "proxyPort": MessageLookupByLibrary.simpleMessage("代理端口"),
    "proxyProviderDetectedAbnormal": MessageLookupByLibrary.simpleMessage(
      "检测到选中的代理集存在异常",
    ),
    "proxyProviders": MessageLookupByLibrary.simpleMessage("代理集"),
    "proxyProvidersEmpty": MessageLookupByLibrary.simpleMessage("代理集为空"),
    "proxyProvidersNotEmpty": MessageLookupByLibrary.simpleMessage("代理集不能为空"),
    "proxyType": MessageLookupByLibrary.simpleMessage("代理类型"),
    "pruneCache": MessageLookupByLibrary.simpleMessage("修剪缓存"),
    "qrcode": MessageLookupByLibrary.simpleMessage("二维码"),
    "qrcodeDesc": MessageLookupByLibrary.simpleMessage("扫描二维码获取配置文件"),
    "quickFill": MessageLookupByLibrary.simpleMessage("一键填入"),
    "redirPort": MessageLookupByLibrary.simpleMessage("Redir端口"),
    "redo": MessageLookupByLibrary.simpleMessage("重做"),
    "releaseNotes": MessageLookupByLibrary.simpleMessage("升级内容"),
    "releaseNotesUnavailable": MessageLookupByLibrary.simpleMessage("暂无升级说明"),
    "remaining": MessageLookupByLibrary.simpleMessage("剩余"),
    "remote": MessageLookupByLibrary.simpleMessage("远程"),
    "remoteBackupDesc": MessageLookupByLibrary.simpleMessage("备份数据到WebDAV"),
    "remoteDestination": MessageLookupByLibrary.simpleMessage("远程目标"),
    "remove": MessageLookupByLibrary.simpleMessage("移除"),
    "rename": MessageLookupByLibrary.simpleMessage("重命名"),
    "request": MessageLookupByLibrary.simpleMessage("请求"),
    "requests": MessageLookupByLibrary.simpleMessage("请求"),
    "requestsDesc": MessageLookupByLibrary.simpleMessage("查看最近请求记录"),
    "reset": MessageLookupByLibrary.simpleMessage("重置"),
    "resetPageChangesTip": MessageLookupByLibrary.simpleMessage(
      "当前页面存在更改，确定重置吗？",
    ),
    "resetTip": MessageLookupByLibrary.simpleMessage("确定要重置吗?"),
    "resources": MessageLookupByLibrary.simpleMessage("资源"),
    "resourcesDesc": MessageLookupByLibrary.simpleMessage("外部资源信息"),
    "respectRules": MessageLookupByLibrary.simpleMessage("遵守规则"),
    "respectRulesDesc": MessageLookupByLibrary.simpleMessage(
      "DNS连接跟随rules,需配置proxy-server-nameserver",
    ),
    "restart": MessageLookupByLibrary.simpleMessage("重启"),
    "restartCoreTip": MessageLookupByLibrary.simpleMessage("您确定要重启核心吗？"),
    "restore": MessageLookupByLibrary.simpleMessage("恢复"),
    "restoreAllData": MessageLookupByLibrary.simpleMessage("恢复所有数据"),
    "restoreDefaultSettings": MessageLookupByLibrary.simpleMessage("恢复默认配置"),
    "restoreDefaultSettingsDesc": MessageLookupByLibrary.simpleMessage(
      "将所有设置恢复为初始值",
    ),
    "restoreDefaultsConfirm": MessageLookupByLibrary.simpleMessage(
      "确定恢复所有设置到初始值并停止当前加速？登录账号、订阅和节点数据将保留。",
    ),
    "restoreDefaultsFailed": MessageLookupByLibrary.simpleMessage("恢复默认配置失败"),
    "restoreDefaultsSaveFailed": MessageLookupByLibrary.simpleMessage(
      "无法保存默认配置，请重试",
    ),
    "restoreDefaultsSuccess": MessageLookupByLibrary.simpleMessage("已恢复默认配置"),
    "restoreException": MessageLookupByLibrary.simpleMessage("恢复异常"),
    "restoreFromFileDesc": MessageLookupByLibrary.simpleMessage("通过文件恢复数据"),
    "restoreFromWebDAVDesc": MessageLookupByLibrary.simpleMessage(
      "通过WebDAV恢复数据",
    ),
    "restoreOnlyConfig": MessageLookupByLibrary.simpleMessage("仅恢复配置文件"),
    "restoreStrategy": MessageLookupByLibrary.simpleMessage("恢复策略"),
    "restoreStrategy_compatible": MessageLookupByLibrary.simpleMessage("兼容"),
    "restoreStrategy_override": MessageLookupByLibrary.simpleMessage("覆盖"),
    "restoreSuccess": MessageLookupByLibrary.simpleMessage("恢复成功"),
    "retry": MessageLookupByLibrary.simpleMessage("重试"),
    "routeAddress": MessageLookupByLibrary.simpleMessage("路由地址"),
    "routeAddressDesc": MessageLookupByLibrary.simpleMessage("配置监听路由地址"),
    "routeMode": MessageLookupByLibrary.simpleMessage("路由模式"),
    "routeMode_bypassPrivate": MessageLookupByLibrary.simpleMessage("绕过私有路由地址"),
    "routeMode_config": MessageLookupByLibrary.simpleMessage("使用配置"),
    "ru": MessageLookupByLibrary.simpleMessage("俄语"),
    "rule": MessageLookupByLibrary.simpleMessage("规则"),
    "ruleActionAndDesc": MessageLookupByLibrary.simpleMessage("逻辑规则 AND"),
    "ruleActionDomainDesc": MessageLookupByLibrary.simpleMessage("匹配完整域名"),
    "ruleActionDomainKeywordDesc": MessageLookupByLibrary.simpleMessage(
      "匹配域名关键字",
    ),
    "ruleActionDomainRegexDesc": MessageLookupByLibrary.simpleMessage(
      "使用正则表达式匹配域名",
    ),
    "ruleActionDomainSuffixDesc": MessageLookupByLibrary.simpleMessage(
      "匹配域名后缀",
    ),
    "ruleActionDscpDesc": MessageLookupByLibrary.simpleMessage(
      "匹配DSCP标记 (仅限 tproxy udp 入站)",
    ),
    "ruleActionDstPortDesc": MessageLookupByLibrary.simpleMessage("匹配请求目标端口范围"),
    "ruleActionGeoipDesc": MessageLookupByLibrary.simpleMessage("匹配 IP 所属国家代码"),
    "ruleActionGeositeDesc": MessageLookupByLibrary.simpleMessage(
      "匹配 Geosite 内的域名",
    ),
    "ruleActionInNameDesc": MessageLookupByLibrary.simpleMessage("匹配入站名称"),
    "ruleActionInPortDesc": MessageLookupByLibrary.simpleMessage("匹配入站端口"),
    "ruleActionInTypeDesc": MessageLookupByLibrary.simpleMessage("匹配入站类型"),
    "ruleActionInUserDesc": MessageLookupByLibrary.simpleMessage(
      "匹配入站用户名，支持使用 / 分隔多个用户名",
    ),
    "ruleActionIpAsnDesc": MessageLookupByLibrary.simpleMessage("匹配 IP 所属 ASN"),
    "ruleActionIpCidr6Desc": MessageLookupByLibrary.simpleMessage(
      "匹配 IP 地址范围, IP-CIDR6 只是一个别名",
    ),
    "ruleActionIpCidrDesc": MessageLookupByLibrary.simpleMessage("匹配 IP 地址范围"),
    "ruleActionIpSuffixDesc": MessageLookupByLibrary.simpleMessage(
      "匹配 IP 后缀范围",
    ),
    "ruleActionMatchDesc": MessageLookupByLibrary.simpleMessage("匹配所有请求，无需条件"),
    "ruleActionNetworkDesc": MessageLookupByLibrary.simpleMessage("匹配TCP或者UDP"),
    "ruleActionNotDesc": MessageLookupByLibrary.simpleMessage("逻辑规则 NOT"),
    "ruleActionOrDesc": MessageLookupByLibrary.simpleMessage("逻辑规则 OR"),
    "ruleActionProcessNameDesc": MessageLookupByLibrary.simpleMessage(
      "使用进程匹配，在Android平台可以匹配包名",
    ),
    "ruleActionProcessNameRegexDesc": MessageLookupByLibrary.simpleMessage(
      "使用进程名称正则表达式匹配，在Android平台可以匹配包名",
    ),
    "ruleActionProcessPathDesc": MessageLookupByLibrary.simpleMessage(
      "使用完整进程路径匹配",
    ),
    "ruleActionProcessPathRegexDesc": MessageLookupByLibrary.simpleMessage(
      "使用进程路径正则表达式匹配",
    ),
    "ruleActionRuleSetDesc": MessageLookupByLibrary.simpleMessage(
      "引用规则集合，需配置rule-providers",
    ),
    "ruleActionSrcGeoipDesc": MessageLookupByLibrary.simpleMessage(
      "匹配来源 IP 所属国家代码",
    ),
    "ruleActionSrcIpAsnDesc": MessageLookupByLibrary.simpleMessage(
      "匹配来源 IP 所属 ASN",
    ),
    "ruleActionSrcIpCidrDesc": MessageLookupByLibrary.simpleMessage(
      "匹配来源 IP 地址范围",
    ),
    "ruleActionSrcIpSuffixDesc": MessageLookupByLibrary.simpleMessage(
      "匹配来源 IP 后缀范围",
    ),
    "ruleActionSrcPortDesc": MessageLookupByLibrary.simpleMessage("匹配请求来源端口范围"),
    "ruleActionSubRuleDesc": MessageLookupByLibrary.simpleMessage(
      "匹配至子规则,需要注意括号的使用",
    ),
    "ruleActionUidDesc": MessageLookupByLibrary.simpleMessage(
      "匹配 Linux USER ID",
    ),
    "ruleEmpty": MessageLookupByLibrary.simpleMessage("规则为空"),
    "ruleExample": MessageLookupByLibrary.simpleMessage("示例"),
    "ruleProviders": MessageLookupByLibrary.simpleMessage("规则集"),
    "ruleSet": MessageLookupByLibrary.simpleMessage("规则集"),
    "ruleTarget": MessageLookupByLibrary.simpleMessage("规则目标"),
    "ruleTargetDirect": MessageLookupByLibrary.simpleMessage("直连"),
    "ruleTargetProxy": MessageLookupByLibrary.simpleMessage("走代理"),
    "ruleTargetReject": MessageLookupByLibrary.simpleMessage("拦截"),
    "ruleType": MessageLookupByLibrary.simpleMessage("规则类型"),
    "save": MessageLookupByLibrary.simpleMessage("保存"),
    "saveChanges": MessageLookupByLibrary.simpleMessage("是否保存更改？"),
    "script": MessageLookupByLibrary.simpleMessage("脚本"),
    "scriptModeDesc": MessageLookupByLibrary.simpleMessage(
      "脚本模式，使用外部扩展脚本，提供一键覆写配置的能力",
    ),
    "search": MessageLookupByLibrary.simpleMessage("搜索"),
    "seconds": MessageLookupByLibrary.simpleMessage("秒"),
    "secondsCount": m38,
    "selectAll": MessageLookupByLibrary.simpleMessage("全选"),
    "selectProxies": MessageLookupByLibrary.simpleMessage("选择代理"),
    "selectProxyProviders": MessageLookupByLibrary.simpleMessage("选择代理集"),
    "selectRuleSet": MessageLookupByLibrary.simpleMessage("请选择规则集"),
    "selectRules": MessageLookupByLibrary.simpleMessage("选择"),
    "selectSplitStrategy": MessageLookupByLibrary.simpleMessage("请选择分流策略"),
    "selectSubRule": MessageLookupByLibrary.simpleMessage("请选择子规则"),
    "selected": MessageLookupByLibrary.simpleMessage("已选择"),
    "selectedCountTitle": m39,
    "serviceAvailability": MessageLookupByLibrary.simpleMessage("服务可用性"),
    "serviceUnavailable": MessageLookupByLibrary.simpleMessage("暂时无法连接大象网络"),
    "settings": MessageLookupByLibrary.simpleMessage("设置"),
    "show": MessageLookupByLibrary.simpleMessage("显示"),
    "shrink": MessageLookupByLibrary.simpleMessage("紧凑"),
    "signIn": MessageLookupByLibrary.simpleMessage("登录"),
    "signInToContinue": MessageLookupByLibrary.simpleMessage("登录大象网络后继续"),
    "signOut": MessageLookupByLibrary.simpleMessage("退出登录"),
    "silentLaunch": MessageLookupByLibrary.simpleMessage("静默启动"),
    "silentLaunchDesc": MessageLookupByLibrary.simpleMessage("后台启动"),
    "size": MessageLookupByLibrary.simpleMessage("尺寸"),
    "skinCaptain": MessageLookupByLibrary.simpleMessage("小小船长"),
    "skinChangeImage": MessageLookupByLibrary.simpleMessage("更换图片"),
    "skinCrayon": MessageLookupByLibrary.simpleMessage("蜡笔涂鸦"),
    "skinCustom": MessageLookupByLibrary.simpleMessage("我的图片"),
    "skinDetective": MessageLookupByLibrary.simpleMessage("少年侦探"),
    "skinImageFailed": MessageLookupByLibrary.simpleMessage("图片读取失败"),
    "skinKitty": MessageLookupByLibrary.simpleMessage("喵喵午后"),
    "skinLantern": MessageLookupByLibrary.simpleMessage("灯笼夜行"),
    "skinNone": MessageLookupByLibrary.simpleMessage("简约"),
    "skinOcean": MessageLookupByLibrary.simpleMessage("大海冒险"),
    "skinOpacity": MessageLookupByLibrary.simpleMessage("背景浓淡"),
    "skinPickImage": MessageLookupByLibrary.simpleMessage("选择图片"),
    "skinSakura": MessageLookupByLibrary.simpleMessage("樱花物语"),
    "skinStarry": MessageLookupByLibrary.simpleMessage("星空夜行"),
    "socksPort": MessageLookupByLibrary.simpleMessage("Socks端口"),
    "sort": MessageLookupByLibrary.simpleMessage("排序"),
    "source": MessageLookupByLibrary.simpleMessage("来源"),
    "sourceIp": MessageLookupByLibrary.simpleMessage("源IP"),
    "specialProxy": MessageLookupByLibrary.simpleMessage("特殊代理"),
    "specialRules": MessageLookupByLibrary.simpleMessage("特殊规则"),
    "speedStatistics": MessageLookupByLibrary.simpleMessage("网速统计"),
    "splitStrategy": MessageLookupByLibrary.simpleMessage("分流策略"),
    "splitStrategyNotEmpty": MessageLookupByLibrary.simpleMessage("分流策略不能为空"),
    "ssidsEmpty": MessageLookupByLibrary.simpleMessage("SSIDs为空"),
    "stackMode": MessageLookupByLibrary.simpleMessage("栈模式"),
    "standard": MessageLookupByLibrary.simpleMessage("标准"),
    "standardModeDesc": MessageLookupByLibrary.simpleMessage(
      "标准模式，覆写基本配置，提供简单追加规则能力",
    ),
    "start": MessageLookupByLibrary.simpleMessage("启动"),
    "startVpn": MessageLookupByLibrary.simpleMessage("正在启动VPN..."),
    "status": MessageLookupByLibrary.simpleMessage("状态"),
    "statusDesc": MessageLookupByLibrary.simpleMessage("关闭后将使用系统DNS"),
    "stop": MessageLookupByLibrary.simpleMessage("暂停"),
    "stopVpn": MessageLookupByLibrary.simpleMessage("正在停止VPN..."),
    "style": MessageLookupByLibrary.simpleMessage("风格"),
    "subRule": MessageLookupByLibrary.simpleMessage("子规则"),
    "subRuleEmpty": MessageLookupByLibrary.simpleMessage("子规则为空"),
    "subRuleNotEmpty": MessageLookupByLibrary.simpleMessage("子规则不能为空"),
    "submit": MessageLookupByLibrary.simpleMessage("提交"),
    "subscriptionUpdate": MessageLookupByLibrary.simpleMessage("订阅更新"),
    "subscriptionUpdateDesc": MessageLookupByLibrary.simpleMessage("自动更新设置"),
    "subscriptionUpdateFailed": MessageLookupByLibrary.simpleMessage(
      "订阅更新失败，请稍后重试。",
    ),
    "subscriptionUpdated": MessageLookupByLibrary.simpleMessage("订阅已更新"),
    "supportTickets": MessageLookupByLibrary.simpleMessage("我的工单"),
    "suspended": MessageLookupByLibrary.simpleMessage("挂起中..."),
    "sync": MessageLookupByLibrary.simpleMessage("同步"),
    "system": MessageLookupByLibrary.simpleMessage("系统"),
    "systemApp": MessageLookupByLibrary.simpleMessage("系统应用"),
    "systemProxy": MessageLookupByLibrary.simpleMessage("系统代理"),
    "systemProxyDesc": MessageLookupByLibrary.simpleMessage("设置系统代理"),
    "systemProxyUsageScenario": MessageLookupByLibrary.simpleMessage("网页与日常应用"),
    "tab": MessageLookupByLibrary.simpleMessage("标签页"),
    "tabAnimation": MessageLookupByLibrary.simpleMessage("选项卡动画"),
    "tabAnimationDesc": MessageLookupByLibrary.simpleMessage("仅在移动视图中有效"),
    "tapToAuthorize": MessageLookupByLibrary.simpleMessage("点击授权"),
    "tcpConcurrent": MessageLookupByLibrary.simpleMessage("TCP并发"),
    "tcpConcurrentDesc": MessageLookupByLibrary.simpleMessage("开启后允许TCP并发"),
    "testInterval": MessageLookupByLibrary.simpleMessage("测试间隔"),
    "testUrl": MessageLookupByLibrary.simpleMessage("测速链接"),
    "testWhenUsed": MessageLookupByLibrary.simpleMessage("使用时测试"),
    "textScale": MessageLookupByLibrary.simpleMessage("文本缩放"),
    "theme": MessageLookupByLibrary.simpleMessage("主题"),
    "themeColor": MessageLookupByLibrary.simpleMessage("主题色彩"),
    "themeDesc": MessageLookupByLibrary.simpleMessage("深色模式与色彩"),
    "themeMode": MessageLookupByLibrary.simpleMessage("主题模式"),
    "themeSkin": MessageLookupByLibrary.simpleMessage("主题皮肤"),
    "tight": MessageLookupByLibrary.simpleMessage("紧凑"),
    "time": MessageLookupByLibrary.simpleMessage("时间"),
    "timeout": MessageLookupByLibrary.simpleMessage("超时"),
    "tip": MessageLookupByLibrary.simpleMessage("提示"),
    "toggle": MessageLookupByLibrary.simpleMessage("切换"),
    "tools": MessageLookupByLibrary.simpleMessage("工具"),
    "toolsCommon": MessageLookupByLibrary.simpleMessage("常用"),
    "toolsNetworkConfig": MessageLookupByLibrary.simpleMessage("网络与配置"),
    "tproxyPort": MessageLookupByLibrary.simpleMessage("Tproxy端口"),
    "trafficOverview": MessageLookupByLibrary.simpleMessage("流量概览"),
    "trafficPackage": MessageLookupByLibrary.simpleMessage("独立流量包"),
    "trafficUsage": MessageLookupByLibrary.simpleMessage("流量统计"),
    "tun": MessageLookupByLibrary.simpleMessage("虚拟网卡（TUN）"),
    "tunAuthorizationFailed": MessageLookupByLibrary.simpleMessage(
      "TUN 授权已取消或失败",
    ),
    "tunDesc": MessageLookupByLibrary.simpleMessage("仅在管理员模式生效"),
    "tunUsageScenario": MessageLookupByLibrary.simpleMessage(
      "游戏、ChatGPT、Claude等",
    ),
    "tunnelSettings": MessageLookupByLibrary.simpleMessage("隧道设置"),
    "tunnelSettingsDesc": MessageLookupByLibrary.simpleMessage("配置苹果推送连接"),
    "turnOff": MessageLookupByLibrary.simpleMessage("关闭"),
    "turnOn": MessageLookupByLibrary.simpleMessage("开启"),
    "unableToOpenPage": MessageLookupByLibrary.simpleMessage("无法打开此页面"),
    "undo": MessageLookupByLibrary.simpleMessage("撤销"),
    "unifiedDelay": MessageLookupByLibrary.simpleMessage("统一延迟"),
    "unifiedDelayDesc": MessageLookupByLibrary.simpleMessage("去除握手等额外延迟"),
    "unknown": MessageLookupByLibrary.simpleMessage("未知"),
    "unknownNetworkError": MessageLookupByLibrary.simpleMessage("未知网络错误"),
    "unnamed": MessageLookupByLibrary.simpleMessage("未命名"),
    "update": MessageLookupByLibrary.simpleMessage("更新"),
    "updateAuthorizationRequired": MessageLookupByLibrary.simpleMessage(
      "请在系统设置中允许安装，然后点击“立即安装”。",
    ),
    "updateCancelled": MessageLookupByLibrary.simpleMessage("已取消下载，可重新更新。"),
    "updateDownloading": MessageLookupByLibrary.simpleMessage("正在下载更新…"),
    "updateFailed": MessageLookupByLibrary.simpleMessage("更新未完成，请重试。"),
    "updateInstallNow": MessageLookupByLibrary.simpleMessage("立即安装"),
    "updateInstalled": MessageLookupByLibrary.simpleMessage("更新已安装"),
    "updateInstalling": MessageLookupByLibrary.simpleMessage("正在等待系统安装…"),
    "updateLater": MessageLookupByLibrary.simpleMessage("稍后"),
    "updateNow": MessageLookupByLibrary.simpleMessage("立即更新"),
    "updateReady": MessageLookupByLibrary.simpleMessage("安装包已校验，可以安装"),
    "updateSubscription": MessageLookupByLibrary.simpleMessage("更新订阅"),
    "updateVerifying": MessageLookupByLibrary.simpleMessage("正在校验安装包…"),
    "upload": MessageLookupByLibrary.simpleMessage("上传"),
    "url": MessageLookupByLibrary.simpleMessage("URL"),
    "urlDesc": MessageLookupByLibrary.simpleMessage("通过URL获取配置文件"),
    "urlTip": m40,
    "useAnotherAccount": MessageLookupByLibrary.simpleMessage("使用其他账号"),
    "useHosts": MessageLookupByLibrary.simpleMessage("使用Hosts"),
    "useSystemHosts": MessageLookupByLibrary.simpleMessage("使用系统Hosts"),
    "used": MessageLookupByLibrary.simpleMessage("已用"),
    "userAgent": MessageLookupByLibrary.simpleMessage("用户代理"),
    "value": MessageLookupByLibrary.simpleMessage("值"),
    "versionWithBuild": m41,
    "view": MessageLookupByLibrary.simpleMessage("查看"),
    "vpnConfigChangeDetected": MessageLookupByLibrary.simpleMessage(
      "检测到VPN相关配置改动",
    ),
    "vpnEnableDesc": MessageLookupByLibrary.simpleMessage(
      "通过VpnService自动路由系统所有流量",
    ),
    "vpnTip": MessageLookupByLibrary.simpleMessage("重启VPN后改变生效"),
    "webDAVConfiguration": MessageLookupByLibrary.simpleMessage("WebDAV配置"),
    "webviewUnavailable": MessageLookupByLibrary.simpleMessage(
      "内置浏览器不可用，已改用系统浏览器打开。",
    ),
    "whitelistMode": MessageLookupByLibrary.simpleMessage("白名单模式"),
    "yearsAgo": m42,
    "zh_CN": MessageLookupByLibrary.simpleMessage("中文简体"),
  };
}
