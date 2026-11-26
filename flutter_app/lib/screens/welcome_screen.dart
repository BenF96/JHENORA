import 'package:flutter/material.dart';

import '../app/navigation.dart';
import '../core/theme.dart';
import 'login_screen.dart';
import 'register_screen.dart';

/// Campus hero image, logo and the Get Started / Login choice (port of `WelcomeActivity`).
class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Stack(fit: StackFit.expand, children: [
          Image.asset('assets/images/welcome_campus.jpg', fit: BoxFit.cover),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0x6600237A), Color(0xCC00237A), AppColors.brandDeep],
              ),
            ),
          ),
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: Column(children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(28),
                      child: Image.asset('assets/images/ic_logo_full.png', width: 112, height: 112),
                    ),
                    const SizedBox(height: 16),
                    const Text('JHENORA',
                        style: TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w700, letterSpacing: 2)),
                    const SizedBox(height: 4),
                    const Text('Romblon State University · Cajidiocan Campus',
                        textAlign: TextAlign.center, style: TextStyle(color: Colors.white70, fontSize: 14)),
                    const SizedBox(height: 2),
                    const Text('Your campus, connected.', style: TextStyle(color: Colors.white60, fontSize: 12)),
                    const SizedBox(height: 32),
                    Container(
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                          color: Colors.white, borderRadius: BorderRadius.circular(24), boxShadow: kSoftShadow),
                      child: Column(children: [
                        const Text('Welcome to JHENORA',
                            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
                        const SizedBox(height: 8),
                        const Text(
                          'Stay connected with your campus community. Get announcements, events, and updates all in one place.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: AppColors.textSecondary, height: 1.4),
                        ),
                        const SizedBox(height: 24),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            onPressed: () => AppNav.push(context, const RegisterScreen()),
                            child: const Text('Get Started'),
                          ),
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton(
                            onPressed: () => AppNav.push(context, const LoginScreen()),
                            child: const Text('Login'),
                          ),
                        ),
                      ]),
                    ),
                  ]),
                ),
              ),
            ),
          ),
        ]),
      );
}
