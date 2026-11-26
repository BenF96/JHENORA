import 'package:flutter/material.dart';

import '../core/theme.dart';

/// One navigation destination.
class ShellDestination {
  final IconData icon;
  final IconData selectedIcon;
  final String label;
  const ShellDestination(this.icon, this.selectedIcon, this.label);
}

/// Top-level scaffold with a header and navigation that adapts to the window: a floating pill
/// bar at the bottom on phones, a side rail on wide (desktop) windows.
class AdaptiveShell extends StatelessWidget {
  const AdaptiveShell({
    super.key,
    required this.title,
    required this.destinations,
    required this.selectedIndex,
    required this.onSelected,
    required this.body,
    this.actions,
    this.floatingActionButton,
  });

  final String title;
  final List<ShellDestination> destinations;

  /// Null when the current page has no destination (e.g. an admin module opened from the grid).
  final int? selectedIndex;
  final ValueChanged<int> onSelected;
  final Widget body;
  final List<Widget>? actions;
  final Widget? floatingActionButton;

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= AppDimens.railBreakpoint;
    final header = AppBar(
      titleSpacing: 20,
      title: Row(children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: Image.asset('assets/images/ic_logo_full.png', width: 30, height: 30),
        ),
        const SizedBox(width: 10),
        Flexible(child: Text(title, overflow: TextOverflow.ellipsis)),
      ]),
      actions: actions,
    );

    if (wide) {
      return Scaffold(
        floatingActionButton: floatingActionButton,
        body: Row(children: [
          NavigationRail(
            backgroundColor: AppColors.surface,
            selectedIndex: selectedIndex,
            onDestinationSelected: onSelected,
            labelType: NavigationRailLabelType.all,
            indicatorColor: AppColors.primaryLight,
            selectedIconTheme: const IconThemeData(color: AppColors.primary),
            selectedLabelTextStyle: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.w700, fontFamily: 'GoogleSans'),
            destinations: [
              for (final d in destinations)
                NavigationRailDestination(icon: Icon(d.icon), selectedIcon: Icon(d.selectedIcon), label: Text(d.label)),
            ],
          ),
          const VerticalDivider(width: 1),
          Expanded(child: Scaffold(appBar: header, body: body)),
        ]),
      );
    }

    return Scaffold(
      appBar: header,
      extendBody: true,
      body: body,
      floatingActionButton: floatingActionButton,
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: Container(
          height: 64,
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(32),
            boxShadow: const [BoxShadow(color: Color(0x1F0F1B33), blurRadius: 24, offset: Offset(0, 8))],
          ),
          child: Row(children: [
            for (var i = 0; i < destinations.length; i++)
              Expanded(child: _NavButton(destinations[i], selected: i == selectedIndex, onTap: () => onSelected(i))),
          ]),
        ),
      ),
    );
  }
}

class _NavButton extends StatelessWidget {
  const _NavButton(this.destination, {required this.selected, required this.onTap});

  final ShellDestination destination;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        selected: selected,
        button: true,
        label: destination.label,
        child: Tooltip(
          message: destination.label,
          child: InkResponse(
            onTap: onTap,
            radius: 28,
            child: Center(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOut,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: selected ? AppColors.primaryLight : Colors.transparent,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Icon(selected ? destination.selectedIcon : destination.icon,
                    color: selected ? AppColors.primary : AppColors.textSecondary.withValues(alpha: 0.75)),
              ),
            ),
          ),
        ),
      );
}

/// Bottom padding so list content clears the floating pill bar on phones.
double shellBottomInset(BuildContext context) =>
    MediaQuery.sizeOf(context).width >= AppDimens.railBreakpoint ? 24 : 100;
