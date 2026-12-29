import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models.dart';
import '../../data/providers.dart';
import '../../domain/dates.dart';
import '../../domain/metrics.dart';
import '../habits/habit_providers.dart' show todayProvider;

/// Every number logged in the last year, oldest first.
final measurementsProvider = StreamProvider<List<Measurement>>((ref) {
  final today = ref.watch(todayProvider).value;
  if (today == null) return const Stream.empty();
  return ref
      .watch(measurementRepositoryProvider)
      .watchRange(today.addDays(-365), today.addDays(1));
});

/// One metric's numbers by day.
final metricProvider = Provider.family<Map<LocalDate, double>, Metric>(
  (ref, m) => {
    for (final x in ref.watch(measurementsProvider).value ?? const [])
      if (x.metric == m.name) x.date: x.value,
  },
);

/// The newest number of a metric, or null.
final latestMetricProvider = Provider.family<Measurement?, Metric>(
  (ref, m) => (ref.watch(measurementsProvider).value ?? const [])
      .where((x) => x.metric == m.name)
      .lastOrNull,
);
