import 'package:ethan_ui/ethan_ui.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// A change to the draft, said in words. Return sends it.
class const DraftChangeField({
  required final TextEditingController controller,
  required final bool isUpdating,
  required final VoidCallback onSubmitted,
  required final VoidCallback onCancelled,

  /// One line on why the last update failed; the words stay in the box.
  final String? failureMessage,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: ELayout.spaceSm,
      children: [
        if (failureMessage case final message?)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.error_outline, size: 18, color: EColors.warning),
              ELayout.hSpace.sm,
              Expanded(child: Text(message, style: EText.body.small)),
            ],
          ),
        CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.enter): onSubmitted,
          },
          child: TextField(
            controller: controller,
            enabled: !isUpdating,
            minLines: 1,
            maxLines: 4,
            textCapitalization: TextCapitalization.sentences,
            textInputAction: TextInputAction.send,
            onSubmitted: (_) => onSubmitted(),
            style: EText.body.medium,
            decoration: InputDecoration(
              hintText: 'What should change?',
              hintStyle: EText.body.medium.muted,
            ),
          ),
        ),
        if (isUpdating) _updating() else _submitButton(),
      ],
    );
  }

  Widget _updating() => Row(
    children: [
      const SizedBox.square(
        dimension: 16,
        child: CircularProgressIndicator(strokeWidth: 2),
      ),
      ELayout.hSpace.sm,
      Expanded(child: Text('Updating draft…', style: EText.body.small)),
      TextButton(onPressed: onCancelled, child: const Text('Cancel')),
    ],
  );

  Widget _submitButton() => ValueListenableBuilder(
    valueListenable: controller,
    builder: (context, value, _) => OutlinedButton(
      onPressed: value.text.trim().isEmpty ? null : onSubmitted,
      child: Text(failureMessage == null ? 'Update draft' : 'Try again'),
    ),
  );
}
