// lib/src/shared/widgets/confirm_removal_dialog.dart

import 'package:flutter/material.dart';

import '../../core/i18n/app_strings.dart';
import '../../design/tokens/app_colors.dart';

/// Asks before taking [name] out of the record. True only when confirmed.
Future<bool> confirmRemoval(
  BuildContext context, {
  required String name,
  required String message,
}) async {
  final s = AppStrings.of(context);
  final bool? remove = await showDialog<bool>(
    context: context,
    builder: (BuildContext dialogContext) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      title: Text(
        s.removeItemTitle(name),
        style: const TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w700,
          color: AppColors.textPrimary,
        ),
      ),
      content: Text(
        message,
        style: const TextStyle(fontSize: 14, color: AppColors.textSecondary),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: Text(s.cancel),
        ),
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: Text(
            s.removeAction,
            style: const TextStyle(color: AppColors.error),
          ),
        ),
      ],
    ),
  );
  return remove ?? false;
}

/// The trash icon of a clinical list: it names what it removes and asks first.
class RemoveItemButton extends StatelessWidget {
  const RemoveItemButton({
    super.key,
    required this.name,
    required this.onRemove,
    this.message,
  });

  final String name;
  final VoidCallback onRemove;

  /// Defaults to the general text; the allergies say what they stop doing.
  final String? message;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return IconButton(
      tooltip: s.removeItemTooltip(name),
      constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
      icon: const Icon(Icons.delete_outline, size: 22, color: AppColors.error),
      onPressed: () async {
        final bool confirmed = await confirmRemoval(
          context,
          name: name,
          message: message ?? s.removeItemMsg,
        );
        if (confirmed && context.mounted) onRemove();
      },
    );
  }
}
