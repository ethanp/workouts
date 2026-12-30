import 'dart:async';

import 'package:ethan_ui/ethan_ui.dart';
import 'package:material_ui/material_ui.dart';

/// One number of a set, such as `5 reps`, with a button for one less and one
/// for one more. Tapping the number types another.
class const SetValueLine({
  super.key,
  required final String number,

  /// What the number counts, read right after it.
  required final String unit,

  /// Said by screen readers after "Less" and "More".
  required final String subject,
  required final TextInputType keyboardType,
  required final ValueChanged<String> onTyped,
  required final VoidCallback onLess,
  required final VoidCallback onMore,
}) extends StatefulWidget {
  @override
  State<SetValueLine> createState() => _SetValueLineState();
}

class _SetValueLineState() extends State<SetValueLine> {
  static const _height = 58.0;

  late final _numberController = TextEditingController(text: widget.number);
  final _numberFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    _numberFocus.addListener(_selectOrTidyNumber);
  }

  @override
  void didUpdateWidget(SetValueLine oldWidget) {
    super.didUpdateWidget(oldWidget);
    // While typing, "7" on the way to "75" must not be rewritten.
    if (!_numberFocus.hasFocus) _numberController.text = widget.number;
  }

  @override
  void dispose() {
    _numberFocus.dispose();
    _numberController.dispose();
    super.dispose();
  }

  void _selectOrTidyNumber() {
    if (!_numberFocus.hasFocus) {
      _numberController.text = widget.number;
      return;
    }
    _numberController.selection = TextSelection(
      baseOffset: 0,
      extentOffset: _numberController.text.length,
    );
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    height: _height,
    child: Row(
      children: [
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              _typedNumber(),
              ELayout.hSpace.sm,
              Flexible(
                child: Text(
                  widget.unit,
                  style: EText.body.medium.secondary,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
        _StepButton(
          icon: Icons.remove,
          label: 'Less ${widget.subject}',
          onStepped: widget.onLess,
        ),
        ELayout.hSpace.md,
        _StepButton(
          icon: Icons.add,
          label: 'More ${widget.subject}',
          onStepped: widget.onMore,
        ),
      ],
    ),
  );

  Widget _typedNumber() {
    final TextStyle numberStyle = EText.headline.large.copyWith(
      fontSize: ELayout.typeSize(32),
      fontWeight: FontWeight.w600,
      height: 1.1,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return IntrinsicWidth(
      child: TextField(
        controller: _numberController,
        focusNode: _numberFocus,
        onChanged: widget.onTyped,
        onSubmitted: (_) => _numberFocus.unfocus(),
        onTapOutside: (_) => _numberFocus.unfocus(),
        keyboardType: widget.keyboardType,
        textInputAction: TextInputAction.done,
        style: numberStyle,
        decoration: InputDecoration(
          hintText: '0',
          hintStyle: numberStyle.muted,
          isDense: true,
          filled: false,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: const UnderlineInputBorder(
            borderSide: BorderSide(color: EColors.accent, width: 2),
          ),
          contentPadding: EdgeInsets.zero,
        ),
      ),
    );
  }
}

/// Steps once when tapped, and keeps stepping while held.
class const _StepButton({
  required final IconData icon,
  required final String label,
  required final VoidCallback onStepped,
}) extends StatefulWidget {
  @override
  State<_StepButton> createState() => _StepButtonState();
}

class _StepButtonState() extends State<_StepButton> {
  static const _diameter = 46.0;
  static const _heldStepInterval = Duration(milliseconds: 140);

  Timer? _heldSteps;

  @override
  void dispose() {
    _heldSteps?.cancel();
    super.dispose();
  }

  void _stepWhileHeld() {
    widget.onStepped();
    _heldSteps = Timer.periodic(_heldStepInterval, (_) => widget.onStepped());
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    onLongPressStart: (_) => _stepWhileHeld(),
    onLongPressEnd: (_) => _heldSteps?.cancel(),
    child: IconButton(
      style: IconButton.styleFrom(
        fixedSize: const Size.square(_diameter),
        foregroundColor: EColors.textPrimary,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        backgroundColor: EColors.surfaceRaised,
      ),
      onPressed: widget.onStepped,
      // Not a tooltip, which would take the long press.
      icon: Icon(widget.icon, size: 22, semanticLabel: widget.label),
    ),
  );
}
