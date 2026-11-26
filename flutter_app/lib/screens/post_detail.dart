import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../app/navigation.dart';
import '../core/date_utils.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import 'full_screen_image_screen.dart';

/// Shared layout for announcement and event details: cover image, badges, title, byline and
/// labelled fields, with Edit/Delete for the author or an admin.
class PostDetailBody extends StatelessWidget {
  const PostDetailBody({
    super.key,
    required this.title,
    required this.badges,
    required this.author,
    required this.createdAt,
    required this.fields,
    this.imageUrl,
    this.footer,
    this.canManage = false,
    this.onEdit,
    this.onDelete,
  });

  final String title;
  final List<Widget> badges;
  final String? author;
  final int createdAt;
  final String? imageUrl;

  /// (label, icon, value); empty values are skipped.
  final List<(String, IconData, String?)> fields;
  final Widget? footer;
  final bool canManage;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 32), children: [
        ContentWidth(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if ((imageUrl ?? '').isNotEmpty)
              GestureDetector(
                onTap: () => AppNav.push(context, FullScreenImageScreen(url: imageUrl!)),
                // The whole image at its own aspect ratio (posters were cropped at a fixed
                // height), capped so a tall poster doesn't push the details off screen.
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(AppDimens.cornerLg),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 480),
                    child: Container(
                      color: AppColors.surfaceVariant,
                      child: CachedNetworkImage(
                        imageUrl: imageUrl!,
                        width: double.infinity,
                        fit: BoxFit.contain,
                        placeholder: (_, _) => const SizedBox(height: 220),
                        errorWidget: (_, _, _) => const SizedBox(
                            height: 120, child: Icon(Icons.broken_image_outlined, color: AppColors.textHint)),
                      ),
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 16),
            Wrap(spacing: 6, runSpacing: 6, children: badges),
            const SizedBox(height: 12),
            SelectableText(title, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, height: 1.25)),
            const SizedBox(height: 8),
            Text('${author ?? ''}  •  ${DateUtil.formatDateTime(createdAt)}',
                style: const TextStyle(color: AppColors.textSecondary)),
            const SizedBox(height: 16),
            PaperCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                for (final (label, icon, value) in fields)
                  if ((value ?? '').trim().isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Icon(icon, size: 20, color: AppColors.primary),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(label,
                                style: const TextStyle(
                                    fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.textSecondary)),
                            const SizedBox(height: 2),
                            SelectableText(value!, style: const TextStyle(fontSize: 15, height: 1.45)),
                          ]),
                        ),
                      ]),
                    ),
              ]),
            ),
            if (footer != null) ...[const SizedBox(height: 16), footer!],
            if (canManage) ...[
              const SizedBox(height: 20),
              Row(children: [
                Expanded(
                    child: OutlinedButton.icon(
                        onPressed: onEdit, icon: const Icon(Icons.edit_outlined), label: const Text('Edit'))),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.danger, side: const BorderSide(color: AppColors.dangerLight)),
                    onPressed: onDelete,
                    icon: const Icon(Icons.delete_outline),
                    label: const Text('Delete'),
                  ),
                ),
              ]),
            ],
          ]),
        ),
      ]);
}

/// Picks a date then a time, starting from [initialMs] (0 = today at 9:00). Returns epoch ms.
Future<int?> pickDateTime(BuildContext context, {required int initialMs, required String help}) async {
  final initial = initialMs > 0 ? DateTime.fromMillisecondsSinceEpoch(initialMs) : null;
  final date = await showDatePicker(
    context: context,
    helpText: help,
    initialDate: initial ?? DateTime.now(),
    firstDate: DateTime(2020),
    lastDate: DateTime(2100),
  );
  if (date == null || !context.mounted) return null;
  final time = await showTimePicker(
    context: context,
    helpText: help,
    initialTime: initial != null ? TimeOfDay.fromDateTime(initial) : const TimeOfDay(hour: 9, minute: 0),
  );
  if (time == null) return null;
  return DateTime(date.year, date.month, date.day, time.hour, time.minute).millisecondsSinceEpoch;
}

/// Read-only field that opens [onTap] (date pickers).
class TapField extends StatelessWidget {
  const TapField({super.key, required this.label, required this.value, required this.onTap, this.icon = Icons.schedule, this.onClear});

  final String label;
  final String value;
  final VoidCallback onTap;
  final IconData icon;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppDimens.cornerMd),
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: label,
            prefixIcon: Icon(icon),
            suffixIcon: value.isNotEmpty && onClear != null
                ? IconButton(tooltip: 'Clear', icon: const Icon(Icons.close, size: 18), onPressed: onClear)
                : const Icon(Icons.edit_calendar_outlined),
          ),
          isEmpty: value.isEmpty,
          child: Text(value),
        ),
      );
}

/// Image picker area for post forms: preview of the picked or existing image.
class ImagePickField extends StatelessWidget {
  const ImagePickField({super.key, required this.picked, required this.existingUrl, required this.onPicked});

  final XFile? picked;
  final String? existingUrl;
  final ValueChanged<XFile> onPicked;

  Future<void> _pick(BuildContext context) async {
    try {
      final file = await ImagePicker().pickImage(source: ImageSource.gallery);
      if (file != null) onPicked(file);
    } catch (_) {
      if (context.mounted) showSnack(context, 'Could not open the photo picker', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasImage = picked != null || (existingUrl ?? '').isNotEmpty;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (picked != null)
        FutureBuilder(
          future: picked!.readAsBytes(),
          builder: (_, snap) => snap.hasData
              ? ClipRRect(
                  borderRadius: BorderRadius.circular(AppDimens.cornerMd),
                  child: Image.memory(snap.data!, height: 180, fit: BoxFit.cover))
              : const SizedBox(height: 180),
        )
      else if ((existingUrl ?? '').isNotEmpty)
        NetImage(existingUrl!, height: 180, width: double.infinity),
      if (hasImage) const SizedBox(height: 8),
      OutlinedButton.icon(
        onPressed: () => _pick(context),
        icon: const Icon(Icons.image_outlined),
        label: Text(hasImage ? 'Change Image' : 'Add Image'),
      ),
    ]);
  }
}
