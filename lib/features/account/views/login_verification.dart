import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../xboard_api.dart';

class LoginVerification extends StatefulWidget {
  const LoginVerification({super.key, required this.challenge});

  final LoginChallenge challenge;

  @override
  State<LoginVerification> createState() => _LoginVerificationState();
}

class _LoginVerificationState extends State<LoginVerification> {
  WebViewController? _controller;
  bool _failed = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final challenge = widget.challenge;
    final site = challenge.siteKey;
    final script = switch (challenge.field) {
      'turnstile_token' =>
        'https://challenges.cloudflare.com/turnstile/v0/api.js',
      'recaptcha_v3_token' =>
        'https://www.google.com/recaptcha/api.js?render=$site',
      _ => 'https://www.google.com/recaptcha/api.js',
    };
    final element = challenge.field == 'turnstile_token'
        ? 'cf-turnstile'
        : 'g-recaptcha';
    final widgetHtml = challenge.field == 'recaptcha_v3_token'
        ? '''<script>grecaptcha.ready(()=>grecaptcha.execute('$site',{action:'login'}).then(verified));</script>'''
        : '''<div class="$element" data-sitekey="$site" data-callback="verified"></div>''';
    final html =
        '''<!doctype html><meta name="viewport" content="width=device-width, initial-scale=1">
<script>function verified(value){Verification.postMessage(value)}</script>
<script src="$script"></script><body>$widgetHtml</body>''';
    try {
      final controller = WebViewController();
      await controller.setJavaScriptMode(JavaScriptMode.unrestricted);
      await controller.addJavaScriptChannel(
        'Verification',
        onMessageReceived: (message) {
          if (!mounted ||
              ModalRoute.of(context)?.isCurrent != true ||
              message.message.isEmpty) {
            return;
          }
          Navigator.pop(context, message.message);
        },
      );
      await controller.setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (request) =>
              request.isMainFrame &&
                  !request.url.startsWith('data:') &&
                  request.url != challenge.origin
              ? NavigationDecision.prevent
              : NavigationDecision.navigate,
        ),
      );
      if (!mounted) return;
      setState(() => _controller = controller);
      _timer = Timer(const Duration(minutes: 2), _fail);
      await controller.loadHtmlString(html, baseUrl: challenge.origin);
    } catch (_) {
      _fail();
    }
  }

  void _fail() {
    if (mounted) setState(() => _failed = true);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.appLocalizations;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.signIn)),
      body: _failed
          ? Center(
              child: TextButton(
                onPressed: () => launchUrl(
                  Uri.parse(widget.challenge.origin).resolve('/app#/login'),
                  mode: LaunchMode.externalApplication,
                ),
                child: Text(l10n.openWebsite),
              ),
            )
          : _controller == null
          ? const Center(child: CircularProgressIndicator())
          : WebViewWidget(controller: _controller!),
    );
  }
}
