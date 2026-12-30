import 'package:workouts/providers/current_time_provider.dart';
import 'package:collection/collection.dart';
import 'package:ethan_utils/ethan_utils.dart';
import 'package:ethan_ui/ethan_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:workouts/models/activity_calendar_day.dart';
import 'package:workouts/models/cardio_best_effort.dart';
import 'package:workouts/models/cardio_type.dart';
import 'package:workouts/models/cardio_workout.dart';
import 'package:workouts/features/history/activity_provider.dart';
import 'package:workouts/features/cardio/cardio_browse_providers.dart';
import 'package:workouts/theme/goal_priority_palette.dart';
import 'package:workouts/theme/hr_zone_palette.dart';
import 'package:workouts/models/distance_bucket.dart';
import 'package:workouts/widgets/metric_trend.dart';
import 'package:workouts/widgets/metric_trend_chart.dart';
import 'package:workouts/widgets/metric_trend_painter.dart';
import 'package:workouts/features/history/charts/history_chart_range_scrubber.dart';
import 'package:workouts/balance/cardio_points_week.dart';
import 'package:workouts/features/history/days_missing_heart_rate.dart';
import 'package:workouts/features/history/charts/outdoor_run_trends.dart';
import 'package:workouts/widgets/scope_chip.dart';
import 'package:workouts/features/history/charts/polarization_chart.dart';
import 'package:workouts/features/history/charts/polarization_minute_axis.dart';
import 'package:workouts/features/history/charts/rolling_daily_chart.dart';
import 'package:workouts/features/history/charts/rolling_daily_painter.dart';
import 'package:workouts/features/history/charts/rolling_daily_point.dart';
import 'package:workouts/features/history/charts/trailing_seven_day_totals.dart';
import 'package:workouts/features/history/charts/week_zone_data.dart';
import 'package:workouts/features/history/charts/weekly_activity_aggregator.dart';
import 'package:workouts/features/history/charts/weekly_bar_chart.dart';
import 'package:workouts/widgets/zoomable_chart_area.dart';

/// The history charts Progress pages through. Each is one card. The running
/// ones come last and exist only once there is an outdoor run.
enum HistoryChartPage({final bool needsOutdoorRun = false}) {
  cardio,
  zoneDistribution,
  activity,
  runDistance(needsOutdoorRun: true),
  runTrends(needsOutdoorRun: true);

  String get label => nameAsCapitalizedWords;
}

/// The History charts as a carousel of cards, one per [HistoryChartPage].
/// Swipe the cards or tap a chip to change chart; every chart reads the same
/// zoomed date range, so the window carries across pages.
class const HistoryChartCarousel() extends ConsumerStatefulWidget {
  @override
  ConsumerState<HistoryChartCarousel> createState() =>
      _HistoryChartCarouselState();
}

class _HistoryChartCarouselState() extends ConsumerState<HistoryChartCarousel> {
  /// Stands in for a card's height until that card has been laid out once.
  static const _unmeasuredCardHeight = 340.0;

  final PageController _pageController = PageController();
  final List<GlobalKey> _chipKeys = HistoryChartPage.values.mapL(
    (_) => GlobalKey(),
  );
  HistoryChartPage _selectedPage = HistoryChartPage.cardio;

  /// Natural height of each card, by page. The carousel is as tall as the
  /// selected card, so a card that grows (Zone distribution's "Inspect") is never
  /// clipped and a short card leaves no gap above what follows.
  final List<double?> _cardHeights = List.filled(
    HistoryChartPage.values.length,
    null,
  );

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<List<ActivityCalendarDay>> calendarAsync = ref.watch(
      activityCalendarDaysProvider,
    );
    final List<CardioWorkout> workouts =
        ref.watch(cardioWorkoutsProvider).value ?? [];
    final List<CardioBestEffort> bestEfforts =
        ref.watch(cardioBestEffortsProvider).value ?? [];
    final DateTimeRange? fullRange = ref.watch(chartDateRangeProvider);
    final DateTimeRange? zoomRange = ref.watch(chartZoomProvider);
    final DateTimeRange? visibleRange =
        zoomRange ??
        (fullRange != null
            ? ChartZoomNotifier.defaultVisibleRange(fullRange)
            : null);

    final bool hasOutdoorRun = workouts.any(
      (workout) => workout.activityType == CardioType.outdoorRun,
    );
    final List<HistoryChartPage> shownPages = HistoryChartPage.values.whereL(
      (page) => hasOutdoorRun || !page.needsOutdoorRun,
    );
    if (!shownPages.contains(_selectedPage)) _selectedPage = shownPages.last;

    return calendarAsync.when(
      data: (days) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _pageChips(shownPages, isZoomed: zoomRange != null),
          ELayout.vSpace.sm,
          _cards(
            _pages(
              days,
              workouts,
              bestEfforts,
              visibleRange,
              fullRange,
            ).take(shownPages.length).toList(),
            fullRange,
          ),
        ],
      ),
      loading: () => const SizedBox(
        height: _unmeasuredCardHeight,
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (error, _) => SizedBox(
        height: _unmeasuredCardHeight,
        child: Center(
          child: Text(
            'Unable to load data: $error',
            style: EText.body.medium.copyWith(color: EColors.danger),
          ),
        ),
      ),
    );
  }

  Widget _pageChips(
    List<HistoryChartPage> shownPages, {
    required bool isZoomed,
  }) {
    return Row(
      children: [
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final page in shownPages)
                  ScopeChip(
                    key: _chipKeys[page.index],
                    label: page.label,
                    isSelected: page == _selectedPage,
                    onActivated: () => _pageController.animateToPage(
                      page.index,
                      duration: const Duration(milliseconds: 250),
                      curve: Curves.easeOutCubic,
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (isZoomed) _zoomResetButton(),
      ],
    );
  }

  Widget _zoomResetButton() {
    return GestureDetector(
      onTap: ref.read(chartZoomProvider.notifier).reset,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.only(left: ELayout.spaceSm),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.compare_arrows, size: 12, color: EColors.accent),
            const SizedBox(width: 4),
            Text(
              'Reset zoom',
              style: EText.label.small.copyWith(color: EColors.accent),
            ),
          ],
        ),
      ),
    );
  }

  Widget _cards(List<Widget> pages, DateTimeRange? fullRange) {
    final Widget cardPager = AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOutCubic,
      height: _cardHeights[_selectedPage.index] ?? _unmeasuredCardHeight,
      child: PageView(
        controller: _pageController,
        onPageChanged: _selectPage,
        children: [
          for (var pageIndex = 0; pageIndex < pages.length; pageIndex++)
            _cardPage(pageIndex, pages[pageIndex]),
        ],
      ),
    );
    if (fullRange == null) return cardPager;
    return ZoomableChartArea(fullRange: fullRange, child: cardPager);
  }

  /// The page never scrolls on its own: the carousel is resized to the
  /// card's reported height instead. Chart text is not selectable: a word
  /// selection inside a clipped, paged chart crashes Flutter's selection
  /// delegate (null selection point), and there is nothing worth copying.
  Widget _cardPage(int pageIndex, Widget card) {
    return SingleChildScrollView(
      physics: const NeverScrollableScrollPhysics(),
      child: _ReportsHeight(
        onHeightChanged: (height) {
          if (_cardHeights[pageIndex] == height) return;
          setState(() => _cardHeights[pageIndex] = height);
        },
        child: SelectionContainer.disabled(child: card),
      ),
    );
  }

  void _selectPage(int pageIndex) {
    setState(() => _selectedPage = HistoryChartPage.values[pageIndex]);
    final BuildContext? chipContext = _chipKeys[pageIndex].currentContext;
    if (chipContext == null) return;
    Scrollable.ensureVisible(
      chipContext,
      duration: const Duration(milliseconds: 200),
    );
  }

  /// One card per [HistoryChartPage], in enum order.
  List<Widget> _pages(
    List<ActivityCalendarDay> days,
    List<CardioWorkout> workouts,
    List<CardioBestEffort> bestEfforts,
    DateTimeRange? visibleRange,
    DateTimeRange? fullRange,
  ) {
    final DateTime now = ref.watch(currentTimeProvider)();
    final List<WeekAggregate> weeklyAggregates = WeeklyActivityAggregator()
        .aggregate(days, workouts, now: now);
    final List<WeekAggregate> visibleWeeks = visibleRange != null
        ? _filterWeeksToRange(weeklyAggregates, visibleRange)
        : weeklyAggregates;
    final List<RollingDailyPoint> cardioPointsPastSevenDaysByDay =
        const TrailingSevenDayTotals().build(
          days: days,
          endDate: now,
          dailyValue: (day) => day.cardioZoneTime.weightedCardioSeconds / 60,
          likelyUnrecordedByDay: workouts.likelyUnrecordedPointsByDay,
          smallestShortfallThatMisleads: CardioPointsWeek.goalPoints / 10,
        );
    final List<RollingDailyPoint> rollingActiveDaysPoints =
        const TrailingSevenDayTotals().build(
          days: days,
          endDate: now,
          dailyValue: (day) => day.hasActivity ? 1.0 : 0.0,
        );
    final List<MetricTrend> outdoorRunTrends = const OutdoorRunTrends().build(
      workouts: workouts,
      bestEfforts: bestEfforts,
    );

    final Set<DateTime> weeksMissingHeartRate = {
      for (final day in workouts.daysMissingHeartRate)
        WeeklyActivityAggregator.mondayOf(day),
    };

    return [
      _cardioPointsCard(
        cardioPointsPastSevenDaysByDay,
        visibleRange,
        fullRange,
      ),
      PolarizationChart(
        weeks: _weekZoneDataList(visibleWeeks, weeksMissingHeartRate),
        rangeScrubber: _polarizationRangeScrubber(
          fullRange,
          weeks: _weekZoneDataList(weeklyAggregates, weeksMissingHeartRate),
        ),
      ),
      _activityCard(rollingActiveDaysPoints, visibleRange, fullRange),
      WeeklyBarChart(
        title: 'Weekly run distance',
        weeks: _weekDataList(
          visibleWeeks,
          valueFor: (week) => week.outdoorRunMeters.asMiles,
        ),
        barColor: EColors.accent,
        goalLine: const ChartGoalLine(
          target: 0.5,
          label: '0.5mi/wk goal',
          color: EColors.accent,
        ),
        formatValue: (value) => '${value.toStringAsFixed(1)}mi',
        rangeScrubber: _weeklyDistanceScrubber(
          fullRange,
          _weekDataList(
            weeklyAggregates,
            valueFor: (week) => week.outdoorRunMeters.asMiles,
          ),
        ),
      ),
      MetricTrendChart(
        title: 'Outdoor run trends',
        trends: outdoorRunTrends,
        displayStart: visibleRange?.start,
        displayEnd: visibleRange?.end,
        rangeScrubber: _trendScrubber(fullRange, outdoorRunTrends),
      ),
    ];
  }

  Widget _cardioPointsCard(
    List<RollingDailyPoint> points,
    DateTimeRange? visibleRange,
    DateTimeRange? fullRange,
  ) {
    return RollingDailyChart(
      title: 'Cardio points',
      points: points,
      lineColor: HrZonePalette.zone2,
      formatValue: (value) => '${value.round()}p',
      valueScaleCoveringPeak: EChartValueScale.minuteTotals,
      explanation: 'All cardio, higher heart rates counting for more.',
      emptySummaryLabel: 'No cardio points yet',
      goals: const [
        RollingDailyGoal(
          value: 90,
          label: '90p first goal',
          color: HrZonePalette.zone2,
        ),
        RollingDailyGoal(
          value: 150,
          label: '150p full goal',
          color: GoalPriorityPalette.priority2,
        ),
      ],
      displayStart: visibleRange?.start,
      displayEnd: visibleRange?.end,
      rangeScrubber: _rollingRangeScrubber(
        fullRange,
        points: points,
        lineColor: HrZonePalette.zone2,
      ),
    );
  }

  Widget _activityCard(
    List<RollingDailyPoint> points,
    DateTimeRange? visibleRange,
    DateTimeRange? fullRange,
  ) {
    return RollingDailyChart(
      title: 'Activity (7-day)',
      points: points,
      lineColor: const Color(0xFF64D2FF),
      formatValue: (days) {
        final oneDecimal = days.toStringAsFixed(1);
        final label = oneDecimal.endsWith('.0')
            ? oneDecimal.substring(0, oneDecimal.length - 2)
            : oneDecimal;
        return '${label}d';
      },
      valueScaleCoveringPeak: EChartValueScale.nice,
      emptySummaryLabel: 'No activity yet',
      goals: const [
        RollingDailyGoal(
          value: 4,
          label: '4d/wk goal',
          color: Color(0xFF64D2FF),
        ),
      ],
      displayStart: visibleRange?.start,
      displayEnd: visibleRange?.end,
      rangeScrubber: _rollingRangeScrubber(
        fullRange,
        points: points,
        lineColor: const Color(0xFF64D2FF),
      ),
    );
  }

  Widget? _rollingRangeScrubber(
    DateTimeRange? fullRange, {
    required List<RollingDailyPoint> points,
    required Color lineColor,
  }) {
    if (fullRange == null) return null;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: RollingDailyPainter.valueAxisWidth,
      ),
      child: HistoryChartRangeScrubber(
        fullRange: fullRange,
        windowColor: lineColor,
        // One line per measured stretch, so unmeasured ones are gaps.
        lines: [
          for (final stretch in points.splitBetween(
            (before, after) =>
                before.trendReadsTooLow != after.trendReadsTooLow,
          ))
            if (!stretch.first.trendReadsTooLow)
              EChartAllTimeRangeLine(
                color: lineColor,
                samples: stretch.mapL(
                  (point) => EChartAllTimeRangeSample(
                    date: point.date,
                    value: point.smoothedValue,
                  ),
                ),
              ),
        ],
      ),
    );
  }

  Widget? _polarizationRangeScrubber(
    DateTimeRange? fullRange, {
    required List<WeekZoneData> weeks,
  }) {
    if (fullRange == null) return null;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: PolarizationMinuteAxis.width,
      ),
      child: HistoryChartRangeScrubber(
        fullRange: fullRange,
        windowColor: EColors.accent,
        bars: [
          for (final week in weeks)
            if (week.zoneTime.total > 0 && !week.lacksHeartRate)
              EChartAllTimeRangeBar(
                start: week.weekStart,
                end: week.weekStart.shiftedByDays(7),
                segments: [
                  for (
                    var zoneIndex = 0;
                    zoneIndex < week.zoneTime.asList.length;
                    zoneIndex++
                  )
                    EChartAllTimeRangeBarSegment(
                      value: week.zoneTime.asList[zoneIndex].toDouble(),
                      color: HrZonePalette.zoneColors[zoneIndex],
                    ),
                ],
              ),
        ],
      ),
    );
  }

  List<WeekAggregate> _filterWeeksToRange(
    List<WeekAggregate> aggregates,
    DateTimeRange range,
  ) {
    final rangeEnd = range.end.shiftedByDays(7);
    return aggregates.whereL(
      (week) =>
          !week.weekStart.isBefore(range.start) &&
          week.weekStart.isBefore(rangeEnd),
    );
  }

  List<WeekData> _weekDataList(
    List<WeekAggregate> aggregates, {
    required double Function(WeekAggregate) valueFor,
  }) {
    return aggregates.mapL(
      (aggregate) => WeekData(
        label: aggregate.label,
        value: valueFor(aggregate),
        weekStart: aggregate.weekStart,
        isCurrent: aggregate.isCurrent,
        includeInAverage: !aggregate.beforeData,
      ),
    );
  }

  List<WeekZoneData> _weekZoneDataList(
    List<WeekAggregate> aggregates,
    Set<DateTime> weeksMissingHeartRate,
  ) {
    return aggregates.mapL(
      (aggregate) => WeekZoneData(
        label: aggregate.label,
        weekStart: aggregate.weekStart,
        zoneTime: aggregate.zoneTime,
        isCurrent: aggregate.isCurrent,
        includeInAverage: !aggregate.beforeData,
        lacksHeartRate: weeksMissingHeartRate.contains(aggregate.weekStart),
      ),
    );
  }

  Widget? _weeklyDistanceScrubber(
    DateTimeRange? fullRange,
    List<WeekData> allWeeks,
  ) {
    if (fullRange == null) return null;
    return HistoryChartRangeScrubber(
      fullRange: fullRange,
      windowColor: EColors.accent,
      bars: [
        for (final week in allWeeks)
          if (week.value > 0)
            EChartAllTimeRangeBar(
              start: week.weekStart,
              end: week.weekStart.shiftedByDays(7),
              segments: [
                EChartAllTimeRangeBarSegment(
                  value: week.value,
                  color: EColors.accent,
                ),
              ],
            ),
      ],
    );
  }

  Widget? _trendScrubber(DateTimeRange? fullRange, List<MetricTrend> trends) {
    if (fullRange == null) return null;
    return Padding(
      padding: const EdgeInsets.only(
        left: MetricTrendPainter.plotLeftPadding,
        right: MetricTrendPainter.plotRightPadding,
      ),
      child: HistoryChartRangeScrubber(
        fullRange: fullRange,
        windowColor: EColors.accent,
        lines: [
          for (final trend in trends)
            if (trend.points.length >= 2)
              EChartAllTimeRangeLine(
                color: trend.color,
                samples: _normalizedTrendSamples(trend),
              ),
        ],
      ),
    );
  }

  List<EChartAllTimeRangeSample> _normalizedTrendSamples(MetricTrend trend) {
    final scale = PaddedMetricScale(
      trend.points,
      lowerIsBetter: trend.lowerIsBetter,
    );
    return trend.points.mapL(
      (point) => EChartAllTimeRangeSample(
        date: point.date,
        value: scale.normalize(point.value),
      ),
    );
  }
}

/// Tells [onHeightChanged] the height [child] lays out to, once it first does
/// and again whenever it changes.
class const _ReportsHeight({
  required final ValueChanged<double> onHeightChanged,
  required final Widget child,
}) extends StatefulWidget {
  @override
  State<_ReportsHeight> createState() => _ReportsHeightState();
}

class _ReportsHeightState() extends State<_ReportsHeight> {
  @override
  void initState() {
    super.initState();
    _reportHeightAfterLayout();
  }

  @override
  Widget build(BuildContext context) {
    return NotificationListener<SizeChangedLayoutNotification>(
      onNotification: (_) {
        _reportHeightAfterLayout();
        return true;
      },
      child: SizeChangedLayoutNotifier(child: widget.child),
    );
  }

  void _reportHeightAfterLayout() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      widget.onHeightChanged(context.size!.height);
    });
  }
}
