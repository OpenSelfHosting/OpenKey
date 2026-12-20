import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:openkey/dependency_injection.dart';
import 'package:openkey/src/src.dart';

/// Restores a trash item and leaves the details page.
Future<void> restoreTrashItem(BuildContext context, TrashItem item) async {
  await sl<TrashService>().restore(item);
  if (!context.mounted) return;
  showMEToast(
    context,
    message: context.s.trashRestored,
    kind: METoastKind.success,
  );
  context.pop();
}

/// Permanently deletes a trash item after confirmation and leaves details.
Future<void> purgeTrashItem(BuildContext context, TrashItem item) async {
  final s = context.s;
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(s.deleteForever),
      content: Text(s.deleteForeverConfirm),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(s.cancel),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(s.deleteForever),
        ),
      ],
    ),
  );
  if (ok != true || !context.mounted) return;
  await sl<TrashService>().purge(item);
  if (!context.mounted) return;
  showMEToast(
    context,
    message: context.s.trashDeletedForever,
    kind: METoastKind.success,
  );
  context.pop();
}

List<Widget> trashRestoreAppBarActions({
  required BuildContext context,
  required VoidCallback? onRestore,
  required VoidCallback? onDelete,
}) {
  final scheme = Theme.of(context).colorScheme;
  return [
    MEIconButton(
      tooltip: context.s.restore,
      variant: MEButtonVariant.tonal,
      size: MEButtonSize.small,
      onPressed: onRestore,
      icon: const Icon(Icons.restore_rounded),
    ),
    const SizedBox(width: 4),
    MEIconButton(
      tooltip: context.s.deleteForever,
      variant: MEButtonVariant.text,
      size: MEButtonSize.small,
      onPressed: onDelete,
      icon: Icon(Icons.delete_forever_rounded, color: scheme.error),
    ),
  ];
}
