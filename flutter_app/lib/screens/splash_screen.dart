import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app/navigation.dart';
import '../core/theme.dart';
import '../notifications/notification_helper.dart';
import '../security/session_manager.dart';
import 'welcome_screen.dart';

/// Plays the animated logo once, then routes by session (port of `SplashActivity.java`).
/// Falls back to the static logo for 2.5s if animations are off or the animation can't load.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  static const _staticDelay = Duration(milliseconds: 2500);
  static const _animationTimeout = Duration(seconds: 8);

  ui.Image? _frame;
  ui.Codec? _codec;
  Timer? _fallback;
  bool _routed = false;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    NotificationHelper.requestPermission();
    if (MediaQuery.of(context).disableAnimations) {
      _fallback = Timer(_staticDelay, _route);
    } else {
      _fallback = Timer(_animationTimeout, _route);
      _playOnce();
    }
  }

  Future<void> _playOnce() async {
    try {
      final data = await rootBundle.load('assets/images/splash_logo_anim.webp');
      final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
      _codec = codec;
      for (var i = 0; i < codec.frameCount; i++) {
        final info = await codec.getNextFrame();
        if (!mounted || _routed) return;
        setState(() => _frame = info.image);
        await Future.delayed(info.duration);
      }
      _route();
    } catch (_) {
      // Static logo; route after the shorter delay.
      _fallback?.cancel();
      _fallback = Timer(_staticDelay, _route);
    }
  }

  void _route() {
    if (_routed || !mounted) return;
    _routed = true;
    _fallback?.cancel();
    final session = SessionManager.instance;
    AppNav.resetTo(context, session.isLoggedIn ? AppNav.homeFor(session.userRole) : const WelcomeScreen());
  }

  @override
  void dispose() {
    _fallback?.cancel();
    _codec?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.white,
        body: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            SizedBox(
              width: 240,
              height: 240,
              child: _frame != null
                  ? RawImage(image: _frame, fit: BoxFit.contain)
                  : Image.asset('assets/images/splash_icon_start.png', fit: BoxFit.contain),
            ),
            const SizedBox(height: 24),
            const SizedBox(
                width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: AppColors.primary)),
          ]),
        ),
      );
}
