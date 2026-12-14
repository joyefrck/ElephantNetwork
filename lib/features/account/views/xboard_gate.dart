import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/features/account/account.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import 'login_verification.dart';
import 'xboard_domain_picker.dart';

class XboardGate extends ConsumerStatefulWidget {
  const XboardGate({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<XboardGate> createState() => _XboardGateState();
}

class _XboardGateState extends ConsumerState<XboardGate> {
  bool _holdingForRouteReveal = false;
  bool _routeBannerSettled = true;
  String? _heldEmail;
  late final ProviderSubscription<XboardSessionState> _subscription;

  @override
  void dispose() {
    _subscription.close();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _subscription = ProviderScope.containerOf(context, listen: false)
        .listen<XboardSessionState>(xboardSessionControllerProvider, (
          previous,
          next,
        ) {
          if (previous?.isAuthenticated == true &&
              previous?.session?.token != next.session?.token) {
            scheduleMicrotask(() {
              if (mounted) {
                Navigator.of(context).popUntil((route) => route.isFirst);
              }
            });
          }
          if (next.status == XboardSessionStatus.loading) {
            final email = next.email?.trim() ?? '';
            if (email.isNotEmpty) {
              _heldEmail = email;
            }
            return;
          }
          if (previous?.status == XboardSessionStatus.loading &&
              next.status == XboardSessionStatus.authenticated) {
            _heldEmail = next.session?.account.email ?? _heldEmail;
            final resolver = ref.read(accountDomainResolverProvider);
            if (!_routeBannerSettled &&
                resolver.state.phase != XboardDomainResolutionPhase.idle) {
              setState(() {
                _holdingForRouteReveal = true;
              });
            }
            return;
          }
          if (_holdingForRouteReveal &&
              next.status != XboardSessionStatus.authenticated) {
            setState(() {
              _holdingForRouteReveal = false;
            });
          }
        }, fireImmediately: true);
  }

  void _handleRouteSettledChanged(bool settled) {
    _routeBannerSettled = settled;
    if (settled && _holdingForRouteReveal && mounted) {
      setState(() {
        _holdingForRouteReveal = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(xboardSessionControllerProvider);
    if (state.status == XboardSessionStatus.authenticated &&
        _holdingForRouteReveal) {
      return XboardSessionWaitView(
        key: const ValueKey('xboard-session-wait'),
        email: _heldEmail ?? state.session?.account.email,
        onRouteSettledChanged: _handleRouteSettledChanged,
      );
    }
    return switch (state.status) {
      XboardSessionStatus.authenticated => widget.child,
      XboardSessionStatus.loading => XboardSessionWaitView(
        key: const ValueKey('xboard-session-wait'),
        email: state.email,
        triggerIdleResolve: state.email?.trim().isNotEmpty ?? false,
        onRouteSettledChanged: _handleRouteSettledChanged,
      ),
      XboardSessionStatus.authenticating => XboardSessionWaitView(
        key: const ValueKey('xboard-session-wait'),
        email: state.email,
      ),
      XboardSessionStatus.unauthenticated ||
      XboardSessionStatus.unavailable => const XboardLoginView(),
    };
  }
}

class XboardSessionWaitView extends ConsumerWidget {
  const XboardSessionWaitView({
    super.key,
    required this.email,
    this.triggerIdleResolve = false,
    this.onRouteSettledChanged,
  });

  final String? email;
  final bool triggerIdleResolve;
  final ValueChanged<bool>? onRouteSettledChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final normalizedEmail = email?.trim() ?? '';
    final domainResolver = ref.watch(accountDomainResolverProvider);
    return XboardEntryShell(
      child: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Image.asset('assets/images/icon.png', width: 84, height: 84),
                  const SizedBox(height: 18),
                  Text(
                    appName,
                    textAlign: TextAlign.center,
                    style: context.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.3,
                    ),
                  ),
                  if (normalizedEmail.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Text(
                      context.appLocalizations.helloUser(normalizedEmail),
                      textAlign: TextAlign.center,
                      style: context.textTheme.bodyLarge,
                    ),
                  ],
                  const SizedBox(height: 18),
                  _XboardLoginRouteBanner(
                    resolver: domainResolver,
                    busy: true,
                    showRefresh: false,
                    triggerIdleResolve: triggerIdleResolve,
                    onSettledChanged: onRouteSettledChanged,
                  ),
                  const SizedBox(height: 24),
                  const SizedBox.square(
                    dimension: 24,
                    child: CircularProgressIndicator(strokeWidth: 2.5),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class XboardLoginView extends ConsumerStatefulWidget {
  const XboardLoginView({super.key});

  @override
  ConsumerState<XboardLoginView> createState() => _XboardLoginViewState();
}

class _XboardLoginViewState extends ConsumerState<XboardLoginView> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _emailController.text =
        ref.read(xboardSessionControllerProvider).email ?? '';
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  bool _submitting = false;

  Future<void> _submit({bool restore = false}) async {
    if (_submitting ||
        !restore && !(_formKey.currentState?.validate() ?? false)) {
      return;
    }
    _submitting = true;
    try {
      final controller = ref.read(xboardSessionControllerProvider.notifier);
      final error = ref.read(xboardSessionControllerProvider).error;
      LoginVerificationResult? verification;
      if (!restore &&
          error is XboardApiException &&
          error.message == 'captcha_required') {
        final origin = ref.read(accountDomainResolverProvider).current;
        if (system.isWindows || system.isLinux) {
          await launchUrl(
            Uri.parse(origin).resolve('/app#/login'),
            mode: LaunchMode.externalApplication,
          );
          return;
        }
        final challenge = await globalState.loadingRun(
          () => ref
              .read(xboardApiProvider)
              .loginChallenge(origin)
              .timeout(const Duration(seconds: 20)),
          tag: null,
          title: context.appLocalizations.signIn,
        );
        if (!mounted || challenge == null) return;
        final value = await Navigator.of(context).push<String>(
          MaterialPageRoute(
            builder: (_) => LoginVerification(challenge: challenge),
          ),
        );
        if (!mounted || value == null) return;
        verification = (field: challenge.field, value: value);
      }
      final authenticated = restore
          ? await controller.restore()
          : await controller.login(
              _emailController.text,
              _passwordController.text,
              verification: verification,
            );
      if (authenticated) await globalState.startAuthenticatedRuntime();
    } finally {
      _submitting = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.appLocalizations;
    final state = ref.watch(xboardSessionControllerProvider);
    final domainResolver = ref.watch(accountDomainResolverProvider);
    final busy = state.status == XboardSessionStatus.authenticating;
    final errorText = _errorText(context, state.error, domainResolver);
    return XboardEntryShell(
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Container(
                padding: const EdgeInsets.fromLTRB(32, 30, 32, 32),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.96),
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: const Color(0xFFE1E9E4)),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x17203F30),
                      blurRadius: 42,
                      offset: Offset(0, 18),
                    ),
                  ],
                ),
                child: Form(
                  key: _formKey,
                  child: AutofillGroup(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Align(
                          child: Image.asset(
                            'assets/images/icon.png',
                            width: 84,
                            height: 84,
                          ),
                        ),
                        const SizedBox(height: 18),
                        Text(
                          appName,
                          textAlign: TextAlign.center,
                          style: context.textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.3,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          l10n.signInToContinue,
                          textAlign: TextAlign.center,
                          style: context.textTheme.bodyMedium?.copyWith(
                            color: context.colorScheme.onSurfaceVariant,
                            fontSize: 14,
                          ),
                        ),
                        const SizedBox(height: 14),
                        _XboardLoginRouteBanner(
                          resolver: domainResolver,
                          busy: busy,
                        ),
                        const SizedBox(height: 22),
                        TextFormField(
                          controller: _emailController,
                          enabled: !busy,
                          keyboardType: TextInputType.emailAddress,
                          autofillHints: const [AutofillHints.username],
                          textInputAction: TextInputAction.next,
                          style: const TextStyle(fontSize: 14),
                          decoration: InputDecoration(
                            labelText: l10n.emailAddress,
                            prefixIcon: const Icon(Icons.alternate_email),
                          ),
                          validator: (value) {
                            final email = value?.trim() ?? '';
                            return email.contains('@')
                                ? null
                                : l10n.emailAddress;
                          },
                        ),
                        const SizedBox(height: 16),
                        TextFormField(
                          controller: _passwordController,
                          enabled: !busy,
                          obscureText: true,
                          autofillHints: const [AutofillHints.password],
                          textInputAction: TextInputAction.done,
                          onFieldSubmitted: (_) => _submit(),
                          style: const TextStyle(fontSize: 14),
                          decoration: InputDecoration(
                            labelText: l10n.password,
                            prefixIcon: const Icon(Icons.lock_outline),
                          ),
                          validator: (value) {
                            return (value?.isNotEmpty ?? false)
                                ? null
                                : l10n.password;
                          },
                        ),
                        if (errorText != null) ...[
                          const SizedBox(height: 14),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                Icons.info_outline,
                                size: 18,
                                color: context.colorScheme.error,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  errorText,
                                  style: TextStyle(
                                    color: context.colorScheme.error,
                                    fontSize: 14,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                        const SizedBox(height: 24),
                        FilledButton(
                          onPressed: busy ? null : _submit,
                          child: busy
                              ? const SizedBox.square(
                                  dimension: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : Text(l10n.signIn),
                        ),
                        if (state.status == XboardSessionStatus.unavailable)
                          TextButton(
                            onPressed: () => _submit(restore: true),
                            child: Text(l10n.retry),
                          ),
                        const SizedBox(height: 14),
                        Text(
                          'v${globalState.packageInfo.version}',
                          key: const Key('xboard-login-version'),
                          textAlign: TextAlign.center,
                          style: context.textTheme.bodySmall?.copyWith(
                            color: context.colorScheme.onSurfaceVariant,
                            fontSize: 12,
                            letterSpacing: 0.2,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  String? _errorText(
    BuildContext context,
    Object? error,
    XboardDomainResolver resolver,
  ) {
    if (error == null) return null;
    final l10n = context.appLocalizations;
    if (error is TimeoutException) return l10n.loginTimedOut;
    if (error is! XboardApiException) {
      return l10n.serviceUnavailable;
    }
    final statusCode = error.statusCode;
    switch (error.message) {
      case 'invalid_credentials':
        return l10n.invalidCredentials;
      case 'account_suspended':
        return l10n.loginAccountSuspended;
      case 'captcha_required':
        return l10n.loginVerificationRequired;
      case 'runtime_failed':
        return l10n.loginRuntimeFailed;
      case 'revoke_failed':
        return l10n.loginRevokeFailed;
      case 'local_cleanup_failed':
        return l10n.loginCleanupFailed;
    }
    if (error.isUnauthorized) return l10n.loginSessionExpired;
    final errorHost = error.host?.trim();
    final resolvedHost =
        resolver.state.host ??
        Uri.tryParse(resolver.current)?.host ??
        XboardConfig.baseUrl;
    final hostLabel = errorHost != null && errorHost.isNotEmpty
        ? errorHost
        : resolvedHost;
    final failureKind = error.failureKind;
    if (failureKind != null) {
      return switch (failureKind) {
        XboardApiFailureKind.noNetwork => l10n.loginErrorNoNetwork,
        XboardApiFailureKind.dnsLookupFailed => l10n.loginErrorDnsFailed(
          hostLabel,
        ),
        XboardApiFailureKind.connectionTimeout =>
          l10n.loginErrorConnectionTimeout(hostLabel),
        XboardApiFailureKind.responseTimeout => l10n.loginErrorResponseTimeout(
          hostLabel,
        ),
        XboardApiFailureKind.localProxyFailed => l10n.loginErrorLocalProxy,
        XboardApiFailureKind.connectionRefused =>
          l10n.loginErrorConnectionRefused(hostLabel),
        XboardApiFailureKind.connectionReset => l10n.loginErrorConnectionReset(
          hostLabel,
        ),
        XboardApiFailureKind.sslHandshakeFailed => l10n.loginErrorSslFailed(
          hostLabel,
        ),
        XboardApiFailureKind.gatewayBadGateway => l10n.loginErrorBadGateway(
          statusCode ?? 502,
        ),
        XboardApiFailureKind.gatewayUnavailable =>
          l10n.loginErrorGatewayUnavailable(statusCode ?? 503),
        XboardApiFailureKind.gatewayTimeout => l10n.loginErrorGatewayTimeout(
          statusCode ?? 504,
        ),
        XboardApiFailureKind.gatewayError => l10n.loginErrorGatewayError(
          statusCode ?? 520,
        ),
        XboardApiFailureKind.serverError => l10n.loginErrorServerError(
          statusCode ?? 500,
        ),
        XboardApiFailureKind.rateLimited => l10n.loginErrorRateLimited,
        XboardApiFailureKind.networkUnavailable => l10n.networkException,
        XboardApiFailureKind.requestFailed => l10n.serviceUnavailable,
      };
    }
    if (statusCode == 429) return l10n.loginErrorRateLimited;
    if (statusCode == 502) return l10n.loginErrorBadGateway(statusCode!);
    if (statusCode == 503) {
      return l10n.loginErrorGatewayUnavailable(statusCode!);
    }
    if (statusCode == 504) return l10n.loginErrorGatewayTimeout(statusCode!);
    if (statusCode != null && statusCode >= 520 && statusCode <= 526) {
      return l10n.loginErrorGatewayError(statusCode);
    }
    if (statusCode != null && statusCode >= 500) {
      return l10n.loginErrorServerError(statusCode);
    }
    if (const {
      'connection_timeout',
      'network_unavailable',
    }.contains(error.message)) {
      return l10n.networkException;
    }
    return l10n.serviceUnavailable;
  }
}

class _XboardLoginRouteBanner extends StatefulWidget {
  const _XboardLoginRouteBanner({
    required this.resolver,
    required this.busy,
    this.showRefresh = true,
    this.triggerIdleResolve = true,
    this.onSettledChanged,
  });

  final XboardDomainResolver resolver;
  final bool busy;
  final bool showRefresh;
  final bool triggerIdleResolve;
  final ValueChanged<bool>? onSettledChanged;

  @override
  State<_XboardLoginRouteBanner> createState() =>
      _XboardLoginRouteBannerState();
}

class _XboardLoginRouteBannerState extends State<_XboardLoginRouteBanner>
    with SingleTickerProviderStateMixin {
  static const _stepDuration = Duration(milliseconds: 650);
  static const _settledHoldDuration = Duration(milliseconds: 500);

  late final AnimationController _pulseController;
  Timer? _pacingTimer;
  Timer? _settleTimer;
  int _displayStage = 2;
  bool _settled = true;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );
    widget.resolver.stateListenable.addListener(_onResolverChanged);
    _syncInitialState(triggerIdleResolve: widget.triggerIdleResolve);
    widget.onSettledChanged?.call(_settled);
  }

  @override
  void didUpdateWidget(covariant _XboardLoginRouteBanner oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.resolver != oldWidget.resolver) {
      oldWidget.resolver.stateListenable.removeListener(_onResolverChanged);
      widget.resolver.stateListenable.addListener(_onResolverChanged);
      _pacingTimer?.cancel();
      _settleTimer?.cancel();
      _syncInitialState(triggerIdleResolve: widget.triggerIdleResolve);
      widget.onSettledChanged?.call(_settled);
      return;
    }
    if (!oldWidget.triggerIdleResolve &&
        widget.triggerIdleResolve &&
        widget.resolver.state.phase == XboardDomainResolutionPhase.idle) {
      unawaited(widget.resolver.resolve());
    }
    if (oldWidget.onSettledChanged == null && widget.onSettledChanged != null) {
      widget.onSettledChanged!(_settled);
      if (!_settled &&
          _displayStage >= 2 &&
          !widget.resolver.state.isResolving &&
          (_settleTimer == null || !_settleTimer!.isActive)) {
        _scheduleSettledIfNeeded();
      }
    }
  }

  @override
  void dispose() {
    _pacingTimer?.cancel();
    _settleTimer?.cancel();
    widget.resolver.stateListenable.removeListener(_onResolverChanged);
    _pulseController.dispose();
    super.dispose();
  }

  void _setSettled(bool value) {
    if (_settled == value) return;
    _settled = value;
    widget.onSettledChanged?.call(value);
  }

  void _scheduleSettledIfNeeded() {
    _settleTimer?.cancel();
    if (widget.onSettledChanged == null) {
      _settled = true;
      return;
    }
    _settleTimer = Timer(_settledHoldDuration, () {
      if (!mounted) return;
      if (_displayStage >= 2 && !widget.resolver.state.isResolving) {
        _setSettled(true);
      }
    });
  }

  void _syncInitialState({required bool triggerIdleResolve}) {
    final phase = widget.resolver.state.phase;
    if (phase == XboardDomainResolutionPhase.idle) {
      _startPacing();
      if (triggerIdleResolve) {
        unawaited(widget.resolver.resolve());
      }
      return;
    }
    if (widget.resolver.state.isResolving) {
      _startPacing();
      return;
    }
    _displayStage = 2;
    _pulseController.stop();
    _setSettled(true);
  }

  void _startPacing() {
    _pacingTimer?.cancel();
    _settleTimer?.cancel();
    _setSettled(false);
    _displayStage = 0;
    if (!_pulseController.isAnimating) {
      _pulseController.repeat(reverse: true);
    }
    _pacingTimer = Timer(_stepDuration, () {
      if (!mounted) return;
      setState(() {
        _displayStage = 1;
      });
      _pacingTimer = Timer(_stepDuration, () {
        if (!mounted) return;
        setState(() {
          _displayStage = 2;
          if (!widget.resolver.state.isResolving) {
            _pulseController.stop();
            _scheduleSettledIfNeeded();
          }
        });
      });
    });
  }

  void _onResolverChanged() {
    if (!mounted) return;
    if (widget.resolver.manualUrl != null) {
      _pacingTimer?.cancel();
      _pulseController.stop();
      setState(() => _displayStage = 2);
      _scheduleSettledIfNeeded();
      return;
    }
    final resolving = widget.resolver.state.isResolving;
    if (resolving) {
      _settleTimer?.cancel();
      _setSettled(false);
      if (_displayStage == 2) {
        setState(() {
          _startPacing();
        });
      } else {
        setState(() {});
      }
      return;
    }
    if (_displayStage >= 2) {
      setState(() {
        _pulseController.stop();
      });
      _scheduleSettledIfNeeded();
    }
  }

  Future<void> _pickRoute() async {
    FocusScope.of(context).unfocus();
    await showDialog<void>(
      context: context,
      builder: (_) => XboardDomainPicker(resolver: widget.resolver),
    );
  }

  void _refreshRoute() {
    unawaited(widget.resolver.refresh());
  }

  bool get _isDisplayingLoading =>
      _displayStage < 2 || widget.resolver.state.isResolving;

  @override
  Widget build(BuildContext context) {
    final l10n = context.appLocalizations;
    final state = widget.resolver.state;
    final Color backgroundColor;
    final Color borderColor;
    final Color dotColor;
    final Color textColor;
    final String label;
    final ValueKey<String> textKey;

    if (_displayStage == 0) {
      backgroundColor = const Color(0xFFF3F7F5);
      borderColor = const Color(0xFFDCE7E1);
      dotColor = const Color(0xFF22B573);
      textColor = context.colorScheme.onSurfaceVariant;
      label = l10n.loginRouteLoadingConfig;
      textKey = const ValueKey('route-loading-config');
    } else if (_displayStage == 1 || state.isResolving) {
      backgroundColor = const Color(0xFFF3F7F5);
      borderColor = const Color(0xFFDCE7E1);
      dotColor = const Color(0xFF22B573);
      textColor = context.colorScheme.onSurfaceVariant;
      label = l10n.loginRouteProbing;
      textKey = const ValueKey('route-probing');
    } else {
      final host =
          state.host ??
          Uri.tryParse(widget.resolver.current)?.host ??
          XboardConfig.baseUrl;
      switch (state.phase) {
        case XboardDomainResolutionPhase.manual:
          backgroundColor = const Color(0xFFEFF6FF);
          borderColor = const Color(0xFFD3E6FA);
          dotColor = const Color(0xFF347BC6);
          textColor = const Color(0xFF20578C);
          label = l10n.loginRouteManual(host);
          textKey = ValueKey('route-manual-$host');
        case XboardDomainResolutionPhase.selected:
          backgroundColor = const Color(0xFFEEF9F3);
          borderColor = const Color(0xFFC8EBD7);
          dotColor = const Color(0xFF22B573);
          textColor = const Color(0xFF195F3F);
          label = l10n.loginRouteSelected(host);
          textKey = ValueKey('route-selected-$host');
        case XboardDomainResolutionPhase.fallback:
          backgroundColor = const Color(0xFFFFF8EB);
          borderColor = const Color(0xFFF3DFAF);
          dotColor = const Color(0xFFD97706);
          textColor = const Color(0xFF8A4B08);
          label = l10n.loginRouteFallback(host);
          textKey = ValueKey('route-fallback-$host');
        case XboardDomainResolutionPhase.offline:
          backgroundColor = const Color(0xFFFEF2F2);
          borderColor = const Color(0xFFFECACA);
          dotColor = context.colorScheme.error;
          textColor = context.colorScheme.error;
          label = l10n.loginRouteOffline;
          textKey = const ValueKey('route-offline');
        case XboardDomainResolutionPhase.idle:
        case XboardDomainResolutionPhase.loadingConfig:
        case XboardDomainResolutionPhase.probing:
          backgroundColor = const Color(0xFFF3F7F5);
          borderColor = const Color(0xFFDCE7E1);
          dotColor = const Color(0xFF22B573);
          textColor = context.colorScheme.onSurfaceVariant;
          label = l10n.loginRouteProbing;
          textKey = const ValueKey('route-probing');
      }
    }

    final status = Row(
      children: [
        _buildIndicator(dotColor),
        const SizedBox(width: 8),
        Expanded(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 420),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            transitionBuilder: (child, animation) {
              return FadeTransition(
                opacity: animation,
                child: SlideTransition(
                  position: Tween<Offset>(
                    begin: const Offset(0, 0.18),
                    end: Offset.zero,
                  ).animate(animation),
                  child: child,
                ),
              );
            },
            child: Align(
              key: textKey,
              alignment: Alignment.centerLeft,
              child: Text(
                label,
                style: context.textTheme.bodySmall?.copyWith(
                  color: textColor,
                  fontSize: 12,
                  height: 1.35,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
        ),
      ],
    );
    return AnimatedContainer(
      key: const Key('xboard-login-route-banner'),
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeInOut,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      child: widget.showRefresh
          ? LayoutBuilder(
              builder: (context, constraints) {
                final actions = _routeActions(textColor);
                if (constraints.maxWidth <
                    MediaQuery.textScalerOf(context).scale(300)) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [status, actions],
                  );
                }
                return Row(
                  children: [
                    Expanded(child: status),
                    const SizedBox(width: 4),
                    actions,
                  ],
                );
              },
            )
          : status,
    );
  }

  Widget _routeActions(Color textColor) {
    final l10n = context.appLocalizations;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextButton(
          key: const Key('xboard-login-route-picker'),
          onPressed: widget.busy ? null : _pickRoute,
          style: TextButton.styleFrom(
            foregroundColor: const Color(0xFF146344),
            padding: const EdgeInsets.symmetric(horizontal: 6),
            minimumSize: const Size(0, 36),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            textStyle: Theme.of(context).textTheme.labelLarge?.copyWith(
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
          child: Text(l10n.loginRouteChoose),
        ),
        ValueListenableBuilder(
          valueListenable: widget.resolver.choices,
          builder: (context, choices, _) {
            final checking =
                widget.resolver.manualUrl != null &&
                choices.any((choice) => choice.checking);
            final disabled = _isDisplayingLoading || widget.busy || checking;
            return IconButton(
              key: const Key('xboard-login-route-refresh'),
              tooltip: l10n.loginRouteRefresh,
              iconSize: 18,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(width: 36, height: 36),
              onPressed: disabled ? null : _refreshRoute,
              icon: checking
                  ? SizedBox.square(
                      dimension: 15,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: textColor,
                      ),
                    )
                  : Icon(
                      Icons.refresh_rounded,
                      color: disabled
                          ? textColor.withValues(alpha: 0.4)
                          : textColor,
                    ),
            );
          },
        ),
      ],
    );
  }

  Widget _buildIndicator(Color color) {
    final dot = Container(
      width: 8,
      height: 8,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
    if (!_isDisplayingLoading) {
      return dot;
    }
    return AnimatedBuilder(
      animation: _pulseController,
      builder: (context, child) {
        final t = Curves.easeInOut.transform(_pulseController.value);
        final opacity = 0.35 + (0.65 * t);
        final scale = 0.85 + (0.3 * t);
        return Opacity(
          opacity: opacity,
          child: Transform.scale(scale: scale, child: child),
        );
      },
      child: dot,
    );
  }
}
