import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Wraps form dialogs with desktop keyboard ergonomics:
/// - `Ctrl + S` / `Cmd + S` (or `Ctrl + Enter`) triggers [onSubmit].
/// - `Escape` triggers [onCancel] (when not currently submitting).
/// - Ordered RTL [FocusTraversalGroup] for predictable `Tab` navigation.
class KeyboardDialogScope extends StatelessWidget {
  const KeyboardDialogScope({
    super.key,
    required this.child,
    this.onSubmit,
    this.onCancel,
    this.isSubmitting = false,
  });

  final Widget child;
  final VoidCallback? onSubmit;
  final VoidCallback? onCancel;
  final bool isSubmitting;

  @override
  Widget build(BuildContext context) {
    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        if (onSubmit != null) ...{
          const SingleActivator(LogicalKeyboardKey.keyS, control: true): () {
            if (!isSubmitting) onSubmit!();
          },
          const SingleActivator(LogicalKeyboardKey.keyS, meta: true): () {
            if (!isSubmitting) onSubmit!();
          },
          const SingleActivator(LogicalKeyboardKey.enter, control: true): () {
            if (!isSubmitting) onSubmit!();
          },
        },
        if (onCancel != null)
          const SingleActivator(LogicalKeyboardKey.escape): () {
            if (!isSubmitting) onCancel!();
          },
      },
      child: FocusTraversalGroup(
        policy: WidgetOrderTraversalPolicy(),
        child: Focus(
          autofocus: false,
          child: child,
        ),
      ),
    );
  }
}
