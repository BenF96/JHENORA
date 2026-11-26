import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../core/constants.dart';
import '../core/theme.dart';
import '../repositories/repository_provider.dart';
import '../viewmodels/base_view_model.dart';

/// Centers [child] and caps its width on wide (desktop) windows.
class ContentWidth extends StatelessWidget {
  const ContentWidth({super.key, required this.child, this.maxWidth = AppDimens.maxContentWidth});

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(constraints: BoxConstraints(maxWidth: maxWidth), child: child),
      );
}

/// Shows a floating snackbar.
void showSnack(BuildContext context, String message, {bool error = false}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  messenger?.hideCurrentSnackBar();
  messenger?.showSnackBar(SnackBar(
    content: Text(message),
    backgroundColor: error ? AppColors.danger : AppColors.textPrimary,
  ));
}

/// Shows a viewmodel's one-time errors and messages as snackbars while [child] is mounted.
class MessageListener extends StatefulWidget {
  const MessageListener({super.key, required this.viewModels, required this.child, this.showSuccess = true});

  final List<BaseViewModel> viewModels;
  final Widget child;
  final bool showSuccess;

  @override
  State<MessageListener> createState() => _MessageListenerState();
}

class _MessageListenerState extends State<MessageListener> {
  final _subs = <StreamSubscription>[];

  @override
  void initState() {
    super.initState();
    for (final vm in widget.viewModels) {
      _subs.add(vm.errors.stream.listen((m) {
        if (mounted) showSnack(context, m, error: true);
      }));
      if (widget.showSuccess) {
        _subs.add(vm.messages.stream.listen((m) {
          if (mounted) showSnack(context, m);
        }));
      }
    }
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Asks to confirm a destructive or important action. Returns true on confirm.
Future<bool> confirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  bool destructive = false,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
        TextButton(
          onPressed: () => Navigator.pop(c, true),
          style: destructive ? TextButton.styleFrom(foregroundColor: AppColors.danger) : null,
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return result ?? false;
}

/// Picks one of [options]. Returns its index, or null when dismissed.
Future<int?> chooseDialog(BuildContext context, String title, List<String> options) => showDialog<int>(
      context: context,
      builder: (c) => SimpleDialog(
        title: Text(title),
        children: [
          for (var i = 0; i < options.length; i++)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(c, i),
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
              child: Text(options[i], style: const TextStyle(fontSize: 15)),
            ),
        ],
      ),
    );

/// A small rounded label with tinted background.
class Pill extends StatelessWidget {
  const Pill(this.text, {super.key, required this.color, required this.background, this.leading});

  final String text;
  final Color color;
  final Color background;
  final Widget? leading;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(100)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (leading != null) ...[leading!, const SizedBox(width: 4)],
          Text(text, style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w700)),
        ]),
      );
}

/// Approved / Rejected / Pending badge.
class StatusBadge extends StatelessWidget {
  const StatusBadge(this.status, {super.key});

  final String? status;

  @override
  Widget build(BuildContext context) => switch (status) {
        Status.approved => const Pill('Approved', color: AppColors.success, background: AppColors.successLight),
        Status.rejected => const Pill('Rejected', color: AppColors.danger, background: AppColors.dangerLight),
        _ => const Pill('Pending', color: AppColors.warning, background: AppColors.warningLight),
      };
}

/// URGENT / HIGH badge; nothing for normal priority.
class PriorityBadge extends StatelessWidget {
  const PriorityBadge(this.priority, {super.key});

  final String? priority;

  @override
  Widget build(BuildContext context) => switch (priority) {
        Priority.urgent => const Pill('URGENT', color: AppColors.danger, background: AppColors.dangerLight),
        Priority.high => const Pill('HIGH', color: AppColors.warning, background: AppColors.warningLight),
        _ => const SizedBox.shrink(),
      };
}

/// A department label with its uploaded logo (if any) as a small circular icon. Rebuilds when
/// the logo lookup changes. General posts pass [Departments.general].
class DepartmentTag extends StatelessWidget {
  const DepartmentTag({super.key, required this.label, this.department, this.large = false});

  /// Text shown, e.g. "General" or "BSIT".
  final String label;

  /// Department whose logo to show; defaults to [label].
  final String? department;
  final bool large;

  /// Tag for a post: "General" for general visibility, otherwise its department.
  factory DepartmentTag.forPost({Key? key, required String visibility, String? department, bool large = false}) {
    final general = visibility == PostVisibility.general;
    return DepartmentTag(
      key: key,
      label: general ? 'General' : (department ?? ''),
      department: general ? Departments.general : department,
      large: large,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (label.isEmpty) return const SizedBox.shrink();
    final size = large ? 20.0 : 15.0;
    return ValueListenableBuilder(
      valueListenable: Repositories.departments.logos,
      builder: (context, _, _) {
        final url = Repositories.departments.logoUrl(department ?? label);
        return Container(
          padding: EdgeInsets.symmetric(horizontal: large ? 10 : 8, vertical: large ? 5 : 3),
          decoration: BoxDecoration(color: AppColors.primaryLight, borderRadius: BorderRadius.circular(100)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (url != null) ...[
              ClipOval(
                child: CachedNetworkImage(
                  imageUrl: url,
                  width: size,
                  height: size,
                  fit: BoxFit.cover,
                  errorWidget: (_, _, _) => const SizedBox.shrink(),
                ),
              ),
              const SizedBox(width: 4),
            ],
            Text(label,
                style: TextStyle(
                    color: AppColors.primary, fontSize: large ? 13 : 11, fontWeight: FontWeight.w700)),
          ]),
        );
      },
    );
  }
}

/// Initials from a name ("Juan Dela Cruz" → "JD"), or the email's first letter.
String initialsOf(String? name, [String? email]) {
  final parts = (name ?? '').trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
  if (parts.length >= 2) return (parts.first[0] + parts.last[0]).toUpperCase();
  if (parts.length == 1) return parts.first[0].toUpperCase();
  if (email != null && email.isNotEmpty) return email[0].toUpperCase();
  return '?';
}

/// Circular avatar: the profile photo over an initials fallback (shown while loading, when
/// there is no photo, or when it fails to load).
class UserAvatar extends StatelessWidget {
  const UserAvatar({super.key, this.name, this.email, this.photoUrl, this.size = 44});

  final String? name;
  final String? email;
  final String? photoUrl;
  final double size;

  @override
  Widget build(BuildContext context) {
    final initials = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: const BoxDecoration(color: AppColors.primaryLight, shape: BoxShape.circle),
      child: Text(initialsOf(name, email),
          style: TextStyle(color: AppColors.primary, fontWeight: FontWeight.w700, fontSize: size * 0.36)),
    );
    if (photoUrl == null || photoUrl!.isEmpty) return initials;
    return ClipOval(
      child: CachedNetworkImage(
        imageUrl: photoUrl!,
        width: size,
        height: size,
        fit: BoxFit.cover,
        placeholder: (_, _) => initials,
        errorWidget: (_, _, _) => initials,
      ),
    );
  }
}

/// A network image with rounded corners and a soft placeholder.
class NetImage extends StatelessWidget {
  const NetImage(this.url, {super.key, this.width, this.height, this.radius = AppDimens.cornerMd, this.fit = BoxFit.cover});

  final String url;
  final double? width;
  final double? height;
  final double radius;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: CachedNetworkImage(
          imageUrl: url,
          width: width,
          height: height,
          fit: fit,
          placeholder: (_, _) => Container(width: width, height: height, color: AppColors.surfaceVariant),
          errorWidget: (_, _, _) => Container(
            width: width,
            height: height,
            color: AppColors.surfaceVariant,
            child: const Icon(Icons.broken_image_outlined, color: AppColors.textHint),
          ),
        ),
      );
}

/// A selectable filter chip in the White Paper style (non-checkable, selected = filled).
class AppChip extends StatelessWidget {
  const AppChip({super.key, required this.label, required this.selected, required this.onTap, this.icon});

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Semantics(
        selected: selected,
        button: true,
        child: Material(
          color: selected ? AppColors.primary : AppColors.surface,
          shape: StadiumBorder(side: BorderSide(color: selected ? AppColors.primary : AppColors.divider)),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                if (icon != null) ...[
                  Icon(icon, size: 16, color: selected ? Colors.white : AppColors.textSecondary),
                  const SizedBox(width: 4),
                ],
                Text(label,
                    style: TextStyle(
                      color: selected ? Colors.white : AppColors.textSecondary,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      fontSize: 13,
                    )),
              ]),
            ),
          ),
        ),
      );
}

/// A horizontally scrolling row of [AppChip]s.
class ChipRow extends StatelessWidget {
  const ChipRow({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(children: [
          for (var i = 0; i < children.length; i++) ...[if (i > 0) const SizedBox(width: 8), children[i]],
        ]),
      );
}

/// A pill-shaped search box. With [debounce], [onChanged] fires after a pause in typing.
class SearchField extends StatefulWidget {
  const SearchField({super.key, required this.hint, required this.onChanged, this.initial = '', this.debounce});

  final String hint;
  final String initial;
  final ValueChanged<String> onChanged;
  final Duration? debounce;

  @override
  State<SearchField> createState() => _SearchFieldState();
}

class _SearchFieldState extends State<SearchField> {
  late final _controller = TextEditingController(text: widget.initial);
  Timer? _timer;

  void _changed(String value) {
    setState(() {});
    if (widget.debounce == null) return widget.onChanged(value);
    _timer?.cancel();
    _timer = Timer(widget.debounce!, () => widget.onChanged(value));
  }

  void _submit(String value) {
    _timer?.cancel();
    widget.onChanged(value);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: TextField(
          controller: _controller,
          onChanged: _changed,
          onSubmitted: _submit,
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            hintText: widget.hint,
            prefixIcon: const Icon(Icons.search, color: AppColors.textSecondary),
            suffixIcon: _controller.text.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Clear',
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: () {
                      _controller.clear();
                      _submit('');
                      setState(() {});
                    },
                  ),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(100), borderSide: BorderSide.none),
            enabledBorder:
                OutlineInputBorder(borderRadius: BorderRadius.circular(100), borderSide: BorderSide.none),
            focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(100), borderSide: const BorderSide(color: AppColors.primary)),
            contentPadding: const EdgeInsets.symmetric(vertical: 12),
          ),
        ),
      );
}

/// Centered message for empty lists.
class EmptyState extends StatelessWidget {
  const EmptyState(this.message, {super.key, this.icon = Icons.inbox_outlined});

  final String message;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 44, color: AppColors.textHint),
          const SizedBox(height: 12),
          Text(message, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.textSecondary)),
        ]),
      );
}

/// "You're offline. Showing saved posts."
class OfflineBanner extends StatelessWidget {
  const OfflineBanner({super.key});

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(color: AppColors.warningLight, borderRadius: BorderRadius.circular(12)),
        child: const Row(children: [
          Icon(Icons.cloud_off_outlined, size: 18, color: Color(0xFF78350F)),
          SizedBox(width: 8),
          Expanded(
              child: Text("You're offline. Showing saved posts.",
                  style: TextStyle(color: Color(0xFF78350F), fontWeight: FontWeight.w500))),
        ]),
      );
}

/// Title with an optional "See all" action.
class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key, this.onSeeAll});

  final String title;
  final VoidCallback? onSeeAll;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 12, 8),
        child: Row(children: [
          Expanded(
              child: Text(title,
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: AppColors.textPrimary))),
          if (onSeeAll != null) TextButton(onPressed: onSeeAll, child: const Text('See all')),
        ]),
      );
}

/// White rounded card with the soft shadow.
class PaperCard extends StatelessWidget {
  const PaperCard({super.key, required this.child, this.onTap, this.onLongPress, this.padding = const EdgeInsets.all(16), this.color});

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final EdgeInsetsGeometry padding;
  final Color? color;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          color: color ?? AppColors.surface,
          borderRadius: BorderRadius.circular(AppDimens.cornerLg),
          boxShadow: kSoftShadow,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(AppDimens.cornerLg),
            onTap: onTap,
            onLongPress: onLongPress,
            child: Padding(padding: padding, child: child),
          ),
        ),
      );
}

/// Password field with a show/hide toggle.
class PasswordField extends StatefulWidget {
  const PasswordField({super.key, required this.controller, required this.label, this.textInputAction, this.onSubmitted});

  final TextEditingController controller;
  final String label;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onSubmitted;

  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  bool _visible = false;

  @override
  Widget build(BuildContext context) => TextField(
        controller: widget.controller,
        obscureText: !_visible,
        textInputAction: widget.textInputAction,
        onSubmitted: widget.onSubmitted,
        autofillHints: const [AutofillHints.password],
        decoration: InputDecoration(
          labelText: widget.label,
          prefixIcon: const Icon(Icons.lock_outline),
          suffixIcon: IconButton(
            tooltip: 'Show or hide password',
            icon: Icon(_visible ? Icons.visibility_off_outlined : Icons.visibility_outlined),
            onPressed: () => setState(() => _visible = !_visible),
          ),
        ),
      );
}

/// A labelled dropdown over plain string options.
class StringDropdown extends StatelessWidget {
  const StringDropdown({super.key, required this.label, required this.value, required this.options, required this.onChanged, this.icon});

  final String label;
  final String? value;
  final List<String> options;
  final ValueChanged<String?> onChanged;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => DropdownButtonFormField<String>(
        initialValue: options.contains(value) ? value : null,
        isExpanded: true,
        decoration: InputDecoration(labelText: label, prefixIcon: icon != null ? Icon(icon) : null),
        items: [for (final o in options) DropdownMenuItem(value: o, child: Text(o))],
        onChanged: onChanged,
      );
}

/// Full-width primary button that shows a spinner while [busy].
class PrimaryButton extends StatelessWidget {
  const PrimaryButton({super.key, required this.label, required this.onPressed, this.busy = false});

  final String label;
  final VoidCallback? onPressed;
  final bool busy;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: double.infinity,
        child: FilledButton(
          onPressed: busy ? null : onPressed,
          child: busy
              ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
              : Text(label),
        ),
      );
}
