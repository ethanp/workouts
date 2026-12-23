import 'package:ethan_ui/ethan_ui.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/models/training_location.dart';

/// Where the request box appears, which decides how much it asks.
enum RequestPrompt({
  final String? question,
  required final String hint,
  required final String submitLabel,
}) {
  firstOfTheDay(
    question: 'What are you looking for today?',
    hint: 'Anything, in your own words',
    submitLabel: 'Build session',
  ),
  somethingElse(
    hint: 'Want something else? Say what.',
    submitLabel: 'Build session',
  ),
  startOver(
    question: 'What are you looking for today?',
    hint: 'Anything, in your own words',
    submitLabel: 'Build session',
  ),
}

/// The words a session is built from. Return submits; Shift+Return breaks the
/// line. Blank text cannot be submitted.
class const RequestField({
  required final RequestPrompt prompt,
  required final TextEditingController controller,
  required final List<TrainingLocation> locations,
  required final String? selectedLocationId,
  required final ValueChanged<String?> onLocationSelected,
  required final VoidCallback onSubmitted,

  /// One line on why the last build failed; the words stay in the box.
  final String? failureMessage,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (prompt.question case final question?) ...[
          Text(question, style: EText.title),
          ELayout.vSpace.md,
        ],
        if (failureMessage case final message?) ...[
          _failure(message),
          ELayout.vSpace.sm,
        ],
        _textBox(),
        if (locations.isNotEmpty) ...[ELayout.vSpace.sm, _places()],
        ELayout.vSpace.sm,
        _submitButton(),
      ],
    );
  }

  Widget _failure(String message) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Icon(Icons.error_outline, size: 18, color: EColors.warning),
      ELayout.hSpace.sm,
      Expanded(child: Text(message, style: EText.body.small)),
    ],
  );

  Widget _textBox() => CallbackShortcuts(
    bindings: {const SingleActivator(LogicalKeyboardKey.enter): _submit},
    child: TextField(
      controller: controller,
      minLines: prompt == RequestPrompt.somethingElse ? 1 : 3,
      maxLines: 6,
      // The plain keyboard still wraps, and has a Send key.
      keyboardType: TextInputType.text,
      textCapitalization: TextCapitalization.sentences,
      textInputAction: TextInputAction.send,
      onSubmitted: (_) => _submit(),
      style: EText.body.medium,
      decoration: InputDecoration(
        hintText: prompt.hint,
        hintStyle: EText.body.medium.muted,
      ),
    ),
  );

  Widget _places() => Wrap(
    spacing: ELayout.spaceSm,
    runSpacing: ELayout.spaceXs,
    children: [
      for (final location in locations)
        ChoiceChip(
          label: Text(location.name),
          labelStyle: EText.label.small,
          visualDensity: VisualDensity.compact,
          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          // The default check is near-black on the selected fill.
          showCheckmark: false,
          selectedColor: EColors.accent,
          selected: location.id == selectedLocationId,
          onSelected: (selected) =>
              onLocationSelected(selected ? location.id : null),
        ),
    ],
  );

  Widget _submitButton() => ValueListenableBuilder(
    valueListenable: controller,
    builder: (context, value, _) {
      final VoidCallback? onPressed = value.text.trim().isEmpty
          ? null
          : _submit;
      final label = Text(
        failureMessage == null ? prompt.submitLabel : 'Try again',
      );
      // After a finished session, asking again is not the main thing.
      return prompt == RequestPrompt.somethingElse
          ? OutlinedButton(onPressed: onPressed, child: label)
          : FilledButton(onPressed: onPressed, child: label);
    },
  );

  void _submit() {
    if (controller.text.trim().isEmpty) return;
    onSubmitted();
  }
}
