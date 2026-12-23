import 'package:ethan_ui/ethan_ui.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Asks what should change about the plan. Closes with true once the words in
/// [controller] are to be sent, else with null; the words stay in [controller]
/// either way.
class const DraftChangeSheet({
  required final TextEditingController controller,

  /// One line on why these words did not work the last time.
  final String? failureMessage,
}) extends StatelessWidget {
  static Future<bool?> show(
    BuildContext context, {
    required TextEditingController controller,
    String? failureMessage,
  }) => showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useRootNavigator: true,
    useSafeArea: true,
    builder: (_) => DraftChangeSheet(
      controller: controller,
      failureMessage: failureMessage,
    ),
  );

  @override
  Widget build(BuildContext context) {
    return _sheetPanel(
      context,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: ELayout.spaceMd,
        children: [
          _heading(context),
          _textBox(context),
          if (failureMessage case final message?) DraftFailureLine(message),
          _sendButton(context),
        ],
      ),
    );
  }

  Widget _sheetPanel(BuildContext context, {required Widget child}) =>
      Container(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        // The theme leaves sheets transparent, so each draws its own surface.
        decoration: const BoxDecoration(
          color: EColors.backgroundLift,
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(ELayout.radiusXl),
          ),
        ),
        child: EPageScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          child: child,
        ),
      );

  Widget _heading(BuildContext context) => Row(
    children: [
      Expanded(child: Text('Change this plan', style: EText.sectionTitle)),
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Close'),
      ),
    ],
  );

  /// Return sends; Shift+Return breaks the line.
  Widget _textBox(BuildContext context) => CallbackShortcuts(
    bindings: {
      const SingleActivator(LogicalKeyboardKey.enter): () => _send(context),
    },
    child: TextField(
      controller: controller,
      // After a failure the message and Try again matter more than typing.
      autofocus: failureMessage == null,
      minLines: 2,
      maxLines: 5,
      // The multiline keyboard is the default here and is meant for line
      // breaks; the plain one still wraps and has a Send key.
      keyboardType: TextInputType.text,
      textCapitalization: TextCapitalization.sentences,
      textInputAction: TextInputAction.send,
      // Keeps the focus when there is nothing to send yet.
      onEditingComplete: () => _send(context),
      style: EText.body.medium,
      decoration: InputDecoration(
        hintText: 'What should change?',
        hintStyle: EText.body.medium.muted,
      ),
    ),
  );

  Widget _sendButton(BuildContext context) => ValueListenableBuilder(
    valueListenable: controller,
    builder: (context, value, _) => FilledButton(
      onPressed: value.text.trim().isEmpty ? null : () => _send(context),
      child: Text(failureMessage == null ? 'Update plan' : 'Try again'),
    ),
  );

  void _send(BuildContext context) {
    if (controller.text.trim().isEmpty) return;
    Navigator.of(context).pop(true);
  }
}

/// Why a change in words was not made.
class const DraftFailureLine(final String message) extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      // Centered on the first line of text.
      const Padding(
        padding: EdgeInsets.only(top: 3),
        child: Icon(Icons.error_outline, size: 18, color: EColors.warning),
      ),
      ELayout.hSpace.sm,
      Expanded(child: Text(message, style: EText.body.small)),
    ],
  );
}
