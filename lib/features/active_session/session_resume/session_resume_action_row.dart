import 'package:material_ui/material_ui.dart';
import 'package:ethan_ui/ethan_ui.dart';

class const SessionResumeActionRow({
  required final bool isPaused,
  required final VoidCallback onTogglePause,
  required final VoidCallback onClockCutRequested,
  required final VoidCallback onAddNote,
}) extends StatelessWidget {
  /// How much time the cut button takes off the session.
  static const clockCut = Duration(minutes: 15);

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: ELayout.spaceSm,
    runSpacing: ELayout.spaceSm,
    children: [_pauseButton(), _cutButton(), _addNoteButton()],
  );

  Widget _pauseButton() => FilledButton.icon(
    onPressed: onTogglePause,
    icon: Icon(isPaused ? Icons.play_arrow : Icons.pause, size: 16),
    label: Text(isPaused ? 'Resume' : 'Pause'),
  );

  Widget _cutButton() => FilledButton.tonalIcon(
    onPressed: onClockCutRequested,
    icon: const Icon(Icons.content_cut, size: 16),
    label: Text('Cut ${clockCut.inMinutes} min'),
  );

  Widget _addNoteButton() => FilledButton.tonalIcon(
    onPressed: onAddNote,
    icon: const Icon(Icons.edit_outlined, size: 16),
    label: const Text('Note'),
  );
}
