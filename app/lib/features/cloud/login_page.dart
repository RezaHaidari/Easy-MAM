import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/theme.dart';
import 'widgets/cloud_sign_in_view.dart';

/// The first page until the person is signed in (the app works with an Easy MAM Cloud
/// account, as the web does): full window, nothing else around it.
class LoginPage extends StatelessWidget {
  const LoginPage({super.key});

  static const _window = MethodChannel('easymam/platform');

  static void _call(String method) {
    if (defaultTargetPlatform != TargetPlatform.macOS) return;
    unawaited(_window.invokeMethod<void>(method).catchError((Object _) {}));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.mam.surface0,
    body: Stack(
      children: [
        const SafeArea(child: CloudSignInView()),
        // Macs: the window moves by its top (the title bar is the app's).
        if (defaultTargetPlatform == TargetPlatform.macOS)
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: MamSize.toolbar,
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onPanStart: (_) => _call('startWindowDrag'),
              onDoubleTap: () => _call('zoomWindow'),
            ),
          ),
      ],
    ),
  );
}
