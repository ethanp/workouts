import 'package:ethan_ui/ethan_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/features/goals/goals_provider.dart';
import 'package:workouts/features/library/hr_zones_reference_tile.dart';
import 'package:workouts/features/program/program_mix_card.dart';
import 'package:workouts/features/program/program_section.dart';
import 'package:workouts/features/program/program_section_screen.dart';
import 'package:workouts/features/settings/settings_gear.dart';
import 'package:workouts/models/fitness_goal.dart';

/// How does the plan work? Why, the mix, and what it is built from. Nothing
/// here makes or starts a workout; that is Today's.
class const ProgramScreen() extends ConsumerWidget {
  static const _twoColumnBreakpoint = 840.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: const EAppHeader(
        title: 'Program',
        automaticallyImplyLeading: false,
        actions: [SettingsGear()],
      ),
      body: SafeArea(
        bottom: false,
        child: LayoutBuilder(
          builder: (context, constraints) => ListView(
            padding: ELayout.pagePadding.plusBottomInset(context),
            children: [
              _programColumns(
                context,
                ref,
                sideBySide: constraints.maxWidth >= _twoColumnBreakpoint,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _programColumns(
    BuildContext context,
    WidgetRef ref, {
    required bool sideBySide,
  }) {
    const Widget mix = ProgramMixCard();
    final List<Widget> parts = [
      _sections(context, ref, 'Goals and workouts', const [
        ProgramSection.goals,
        ProgramSection.templates,
        ProgramSection.exercises,
      ]),
      _sections(context, ref, 'Coaching context', const [
        ProgramSection.background,
        ProgramSection.influences,
        ProgramSection.locations,
      ]),
      const HrZonesReferenceTile(),
    ];
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: sideBySide
              ? ELayout.contentMaxWidth
              : ELayout.feedContentMaxWidth,
        ),
        child: _column([
          _why(),
          if (sideBySide)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: ELayout.spaceLg,
              children: [
                const Expanded(child: mix),
                Expanded(child: _column(parts)),
              ],
            )
          else ...[
            mix,
            ...parts,
          ],
        ]),
      ),
    );
  }

  Widget _column(List<Widget> sections) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: ELayout.spaceXl,
    children: sections,
  );

  Widget _why() => Padding(
    padding: const EdgeInsets.symmetric(horizontal: ELayout.spaceSm),
    child: Text(
      'Live long in a body that stays comfortable and capable.',
      style: EText.title,
    ),
  );

  Widget _sections(
    BuildContext context,
    WidgetRef ref,
    String title,
    List<ProgramSection> sections,
  ) {
    return ESettingsSection(
      title: title,
      children: [
        ESettingsRowGroup(
          children: [
            for (final section in sections) _sectionRow(context, ref, section),
          ],
        ),
      ],
    );
  }

  Widget _sectionRow(
    BuildContext context,
    WidgetRef ref,
    ProgramSection section,
  ) {
    return ListTile(
      dense: true,
      leading: Icon(section.icon, size: 20, color: EColors.accent),
      title: Text(section.label, style: EText.label.medium),
      subtitle: Text(
        section == ProgramSection.goals
            ? _goalTitles(ref) ?? section.subtitle
            : section.subtitle,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: EText.caption,
      ),
      trailing: const Icon(Icons.chevron_right, color: EColors.textMuted),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ProgramSectionScreen(section: section),
        ),
      ),
    );
  }

  /// The active goals by priority, or null when there are none.
  String? _goalTitles(WidgetRef ref) {
    final List<FitnessGoal> goals =
        ref.watch(activeGoalsStreamProvider).value ?? const [];
    if (goals.isEmpty) return null;
    return ([...goals]
          ..sort((first, second) => first.priority.compareTo(second.priority)))
        .map((goal) => goal.title)
        .join(' · ');
  }
}
