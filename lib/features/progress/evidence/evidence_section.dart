import 'package:ethan_ui/ethan_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/features/progress/progress_panel.dart';

/// One titled piece of evidence, with a line under the title saying how to
/// read it.
class const EvidenceSection({
  required final String title,
  final String? explanation,
  final Widget? trailing,
  required final Widget child,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return ProgressPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(title, style: EText.cardTitle)),
              ?trailing,
            ],
          ),
          if (explanation != null)
            Text(
              explanation!,
              style: EText.caption.copyWith(color: EColors.textMuted),
            ),
          ELayout.vSpace.sm,
          child,
        ],
      ),
    );
  }
}
