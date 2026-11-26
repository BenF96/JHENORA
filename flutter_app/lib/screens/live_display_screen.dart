import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'package:window_manager/window_manager.dart';

import '../app/navigation.dart';
import '../core/constants.dart';
import '../core/date_utils.dart';
import '../core/theme.dart';
import '../security/session_manager.dart';
import '../viewmodels/auth_view_model.dart';
import '../viewmodels/live_display_view_model.dart';
import '../widgets/common.dart';
import 'login_screen.dart';

/// What one slide shows.
class _Slide {
  final bool isEvent;
  final String title;
  final String content;
  final String author;
  final String? department;
  final bool general;
  final String date;
  final String? imageUrl;
  const _Slide(this.isEvent, this.title, this.content, this.author, this.department, this.general, this.date, this.imageUrl);
}

/// Full-screen campus signage that rotates approved announcements and events, auto-scrolls long
/// descriptions, keeps the screen on and refreshes every minute (port of `LiveDisplayActivity`).
///
/// Long-press the logo for kiosk options (exit full screen, sign out); admins previewing it can
/// also just go back.
class LiveDisplayScreen extends StatefulWidget {
  const LiveDisplayScreen({super.key});

  @override
  State<LiveDisplayScreen> createState() => _LiveDisplayScreenState();
}

class _LiveDisplayScreenState extends State<LiveDisplayScreen> with SingleTickerProviderStateMixin {
  final _vm = LiveDisplayViewModel();
  final _scroll = ScrollController();
  late final _progress = AnimationController(vsync: this);
  Timer? _clock, _refresh, _next;
  DateTime _now = DateTime.now();
  _Slide? _slide;
  int _announcementIndex = 0, _eventIndex = 0, _tick = 0;
  bool _visible = true;

  @override
  void initState() {
    super.initState();
    WakelockPlus.enable();
    _enterFullScreen();
    _clock = Timer.periodic(const Duration(seconds: 1), (_) => setState(() => _now = DateTime.now()));
    _vm.load();
    _refresh = Timer.periodic(kLiveDisplayRefreshInterval, (_) => _vm.load());
    _next = Timer(const Duration(seconds: 2), _advance);
  }

  Future<void> _enterFullScreen() async {
    if (Platform.isAndroid) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    } else if (Platform.isWindows) {
      await windowManager.setFullScreen(true);
    }
  }

  Future<void> _exitFullScreen() async {
    if (Platform.isAndroid) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    } else if (Platform.isWindows) {
      await windowManager.setFullScreen(false);
    }
  }

  /// Alternates announcements and events, falling back to whichever has content.
  Future<void> _advance() async {
    if (!mounted) return;
    final announcements = _vm.liveAnnouncements, events = _vm.liveEvents;
    if (announcements.isEmpty && events.isEmpty) {
      _progress.stop();
      setState(() => _slide = null);
      _next = Timer(kLiveDisplaySlideInterval, _advance);
      return;
    }
    _tick++;
    final useAnnouncement = _tick.isEven ? announcements.isNotEmpty : events.isEmpty;
    _Slide slide;
    if (useAnnouncement) {
      final a = announcements[_announcementIndex++ % announcements.length];
      slide = _Slide(false, a.title, a.what ?? '', a.authorName ?? 'Unknown', a.department,
          a.visibility == PostVisibility.general, DateUtil.formatDate(a.createdAt), a.imageUrl);
    } else {
      final e = events[_eventIndex++ % events.length];
      slide = _Slide(true, e.title, e.what ?? '', e.authorName ?? 'Unknown', e.department,
          e.visibility == PostVisibility.general, e.startDate > 0 ? DateUtil.formatDate(e.startDate) : '', e.imageUrl);
    }

    // Fade out, swap, fade in, then time the dwell from the content's real height.
    setState(() => _visible = false);
    await Future.delayed(const Duration(milliseconds: 300));
    if (!mounted) return;
    setState(() {
      _slide = slide;
      _visible = true;
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
    WidgetsBinding.instance.addPostFrameCallback((_) => _schedule());
  }

  void _schedule() {
    if (!mounted) return;
    var dwell = kLiveDisplaySlideInterval;
    final overflow = _scroll.hasClients ? _scroll.position.maxScrollExtent : 0.0;
    if (overflow > 0) {
      final scrollMs = (overflow / kLiveDisplayScrollDpPerSec * 1000).round();
      final needed = kLiveDisplayScrollHoldTop.inMilliseconds + scrollMs + kLiveDisplayScrollHoldBottom.inMilliseconds;
      dwell = Duration(milliseconds: max(dwell.inMilliseconds, needed));
      Future.delayed(kLiveDisplayScrollHoldTop, () {
        if (mounted && _scroll.hasClients) {
          _scroll.animateTo(overflow, duration: Duration(milliseconds: scrollMs), curve: Curves.linear);
        }
      });
    }
    _progress
      ..duration = dwell
      ..forward(from: 0);
    _next?.cancel();
    _next = Timer(dwell, _advance);
  }

  /// True when a Live Display account is signed in; false when an admin is previewing.
  bool get _isKiosk => SessionManager.instance.isLiveDisplay;

  Future<void> _kioskMenu() async {
    final options = ['Exit full screen', if (_isKiosk) 'Log out' else 'Close preview'];
    final choice = await chooseDialog(context, 'Live Display', options);
    if (choice == null || !mounted) return;
    switch (options[choice]) {
      case 'Exit full screen':
        await _exitFullScreen();
      case 'Log out':
        await _logout();
      default:
        _closePreview();
    }
  }

  /// Signs the display account out (after confirming) and returns to the login screen.
  Future<void> _logout() async {
    final ok = await confirmDialog(context,
        title: 'Log out', message: 'Log this display out?', confirmLabel: 'Log out', destructive: true);
    if (!ok || !mounted) return;
    await _exitFullScreen();
    await AuthViewModel().logout();
    if (mounted) AppNav.resetTo(context, const LoginScreen());
  }

  /// Leaves an admin's preview and goes back to the dashboard.
  void _closePreview() => Navigator.maybePop(context);

  /// A round, translucent header button that stays readable on the brand gradient.
  Widget _headerButton(IconData icon, String tooltip, VoidCallback onPressed) => IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        style: IconButton.styleFrom(backgroundColor: Colors.white.withValues(alpha: 0.18), foregroundColor: Colors.white),
        icon: Icon(icon),
      );

  @override
  void dispose() {
    for (final t in [_clock, _refresh, _next]) {
      t?.cancel();
    }
    _progress.dispose();
    _scroll.dispose();
    _vm.dispose();
    WakelockPlus.disable();
    _exitFullScreen();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final slide = _slide;
    // Esc closes an admin's preview (handy on Windows, where it runs full screen).
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () {
          if (!_isKiosk) _closePreview();
        },
      },
      child: Focus(autofocus: true, child: _buildDisplay(slide)),
    );
  }

  Widget _buildDisplay(_Slide? slide) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: Stack(fit: StackFit.expand, children: [
        Image.asset('assets/images/ld_campus_background.jpg', fit: BoxFit.cover),
        Container(color: const Color(0xCCF3F6FC)),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                decoration: BoxDecoration(gradient: AppColors.brandGradient, borderRadius: BorderRadius.circular(20)),
                child: Row(children: [
                  if (!_isKiosk) ...[
                    _headerButton(Icons.arrow_back, 'Back to dashboard (Esc)', _closePreview),
                    const SizedBox(width: 12),
                  ],
                  GestureDetector(
                    onLongPress: _kioskMenu,
                    onSecondaryTap: _kioskMenu,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Image.asset('assets/images/ic_logo_full.png', width: 44, height: 44),
                    ),
                  ),
                  const SizedBox(width: 12),
                  // Shrinks to one line on narrow phones instead of wrapping.
                  const Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text('Romblon State University',
                            maxLines: 1,
                            style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700)),
                      ),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text('JHENORA Digital Signage',
                            maxLines: 1, style: TextStyle(color: Colors.white70, fontSize: 12)),
                      ),
                    ]),
                  ),
                  const SizedBox(width: 12),
                  Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Text(DateUtil.formatTime(_now.millisecondsSinceEpoch),
                        style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w700)),
                    Text(DateUtil.formatDate(_now.millisecondsSinceEpoch),
                        style: const TextStyle(color: Colors.white70, fontSize: 13)),
                  ]),
                  if (_isKiosk) ...[
                    const SizedBox(width: 16),
                    _headerButton(Icons.logout, 'Log out', _logout),
                  ],
                ]),
              ),
              const SizedBox(height: 20),
              Expanded(
                child: AnimatedOpacity(
                  opacity: _visible ? 1 : 0,
                  duration: const Duration(milliseconds: 300),
                  child: slide == null ? _empty() : _card(slide),
                ),
              ),
            ]),
          ),
        ),
      ]),
    );
  }

  Widget _empty() => Center(
        child: Container(
          padding: const EdgeInsets.all(40),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(28), boxShadow: kSoftShadow),
          child: const Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.campaign_outlined, size: 56, color: AppColors.textHint),
            SizedBox(height: 12),
            Text('No announcements or events yet', style: TextStyle(fontSize: 18, color: AppColors.textSecondary)),
          ]),
        ),
      );

  Widget _card(_Slide s) => LayoutBuilder(builder: (context, c) {
        final landscape = c.maxWidth > c.maxHeight * 1.1;
        final hasImage = (s.imageUrl ?? '').isNotEmpty;
        final image = hasImage
            ? ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  color: AppColors.surfaceVariant,
                  child: CachedNetworkImage(imageUrl: s.imageUrl!, fit: BoxFit.contain, fadeInDuration: const Duration(milliseconds: 300)),
                ),
              )
            : null;
        final text = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Wrap(spacing: 8, runSpacing: 8, children: [
            Pill(s.isEvent ? 'EVENT' : 'ANNOUNCEMENT', color: Colors.white, background: AppColors.primary),
            if ((s.department ?? '').isNotEmpty) DepartmentTag(label: s.department!, large: true),
            if (s.general) const Pill('Campus-wide', color: Color(0xFF78350F), background: AppColors.warningLight),
          ]),
          const SizedBox(height: 16),
          Text(s.title, style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w700, height: 1.15)),
          const SizedBox(height: 16),
          Expanded(
            child: SingleChildScrollView(
              controller: _scroll,
              physics: const NeverScrollableScrollPhysics(),
              child: Text(s.content, style: const TextStyle(fontSize: 22, height: 1.45, color: AppColors.textPrimary)),
            ),
          ),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
                child: Text('By ${s.author}',
                    style: const TextStyle(fontSize: 16, color: AppColors.textSecondary, fontWeight: FontWeight.w600))),
            Text(s.date, style: const TextStyle(fontSize: 16, color: AppColors.textSecondary)),
          ]),
          const SizedBox(height: 12),
          AnimatedBuilder(
            animation: _progress,
            builder: (_, _) => LinearProgressIndicator(
              value: _progress.value,
              minHeight: 4,
              borderRadius: BorderRadius.circular(4),
              backgroundColor: AppColors.divider,
            ),
          ),
        ]);
        return Container(
          padding: const EdgeInsets.all(28),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(28), boxShadow: kSoftShadow),
          child: image == null
              ? text
              : landscape
                  ? Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Expanded(flex: 5, child: image),
                      const SizedBox(width: 28),
                      Expanded(flex: 6, child: text),
                    ])
                  : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Expanded(flex: 4, child: image),
                      const SizedBox(height: 20),
                      Expanded(flex: 6, child: text),
                    ]),
        );
      });
}
