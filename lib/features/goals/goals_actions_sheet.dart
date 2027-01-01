import 'package:ethan_ui/ethan_ui.dart';
import 'package:material_ui/material_ui.dart';

class const GoalsSheetAction({
  required final String label,
  required final IconData icon,
  required final VoidCallback onSelected,
  final bool isDestructive = false,
});

/// The bottom sheet for a tapped goal or background note: all of its text,
/// which scrolls when long, above what can be done with it.
class const GoalsActionsSheet({
  required final Widget fullText,
  required final List<GoalsSheetAction> actions,
}) extends StatelessWidget {
  /// Choosing an action closes the sheet before running it.
  static Future<void> show(
    BuildContext context, {
    required Widget fullText,
    required List<GoalsSheetAction> actions,
  }) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => GoalsActionsSheet(fullText: fullText, actions: actions),
  );

  @override
  Widget build(BuildContext context) => ESheetPanel.compact(
    child: Material(
      type: MaterialType.transparency,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(ELayout.spaceLg),
              child: ESelectionArea(child: fullText),
            ),
          ),
          const Divider(height: 1),
          for (final action in actions) _actionRow(context, action),
          ELayout.vSpace.sm,
        ],
      ),
    ),
  );

  Widget _actionRow(BuildContext context, GoalsSheetAction action) {
    final Color? destructiveColor = action.isDestructive
        ? EColors.danger
        : null;
    return ListTile(
      leading: Icon(action.icon, size: 20, color: destructiveColor),
      title: Text(action.label, style: TextStyle(color: destructiveColor)),
      onTap: () {
        Navigator.of(context).pop();
        action.onSelected();
      },
    );
  }
}
