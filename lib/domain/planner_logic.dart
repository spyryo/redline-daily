import '../data/models.dart';
import 'dates.dart';

/// Hour grid range (spec 16.4): 05:00 to 24:00.
const kGridStartMinute = 5 * 60;
const kGridEndMinute = 24 * 60;

/// Drag and resize snap to quarter hours.
const kSnapMinutes = 15;

/// Default length of a block dropped onto the grid.
const kDefaultBlockMinutes = 60;

/// Shortest block a resize can make.
const kMinBlockMinutes = 15;

int snapMinute(num minute, {int snap = kSnapMinutes}) =>
    ((minute / snap).round() * snap).clamp(0, 24 * 60).toInt();

/// `HH:MM` for a minute of the day.
String hhmm(int minute) =>
    '${(minute ~/ 60).toString().padLeft(2, '0')}:${(minute % 60).toString().padLeft(2, '0')}';

/// Moves a block so it starts at [newStart] (snapped and kept inside the
/// grid), keeping its length. Returns (start, end).
(int, int) moveBlock(int start, int end, int newStart) {
  final len = (end - start).clamp(kMinBlockMinutes, kGridEndMinute);
  final s = snapMinute(newStart).clamp(kGridStartMinute, kGridEndMinute - len);
  return (s, s + len);
}

/// New end for a resize from the bottom edge, snapped, at least
/// [kMinBlockMinutes] long and not past midnight.
int resizeEnd(int start, int newEnd) =>
    snapMinute(newEnd).clamp(start + kMinBlockMinutes, kGridEndMinute);

/// A scheduled task placed in a lane, for side-by-side display of overlaps.
class PlacedBlock {
  const PlacedBlock(this.task, this.start, this.end, this.lane, this.lanes);
  final PlannerTask task;
  final int start, end;

  /// 0-based lane and the number of lanes in its overlap cluster.
  final int lane, lanes;
}

/// Lays out timed tasks: overlapping blocks share the width in lanes.
/// Tasks without a start time are ignored; a missing end means one hour.
List<PlacedBlock> layoutBlocks(Iterable<PlannerTask> tasks) {
  final timed = [
    for (final t in tasks)
      if (t.startMinute != null)
        (
          t,
          t.startMinute!,
          (t.endMinute != null && t.endMinute! > t.startMinute!)
              ? t.endMinute!
              : t.startMinute! + kDefaultBlockMinutes,
        ),
  ]..sort((a, b) => a.$2 != b.$2 ? a.$2 - b.$2 : b.$3 - a.$3);

  final out = <PlacedBlock>[];
  var cluster = <(PlannerTask, int, int, int)>[];
  var clusterEnd = -1;
  void flush() {
    final lanes = cluster.fold<int>(0, (m, c) => c.$4 + 1 > m ? c.$4 + 1 : m);
    for (final c in cluster) {
      out.add(PlacedBlock(c.$1, c.$2, c.$3, c.$4, lanes));
    }
    cluster = [];
  }

  for (final (t, s, e) in timed) {
    if (s >= clusterEnd && cluster.isNotEmpty) flush();
    // First lane whose last block ended by s.
    var lane = 0;
    while (cluster.any((c) => c.$4 == lane && c.$3 > s)) {
      lane++;
    }
    cluster.add((t, s, e, lane));
    if (e > clusterEnd || cluster.length == 1) {
      clusterEnd = e > clusterEnd ? e : clusterEnd;
    }
  }
  if (cluster.isNotEmpty) flush();
  return out;
}

/// The groups of the day list (spec 16.4).
class DayGroups {
  const DayGroups(this.carried, this.open, this.done, this.skipped);

  /// Unfinished tasks from earlier days; only shown when viewing today.
  final List<PlannerTask> carried;
  final List<PlannerTask> open;
  final List<PlannerTask> done;

  /// Kept in sight so a skip can be taken back, but counted nowhere.
  final List<PlannerTask> skipped;
}

int _byTimeThenPriority(PlannerTask a, PlannerTask b) {
  final sa = a.startMinute ?? 1 << 20, sb = b.startMinute ?? 1 << 20;
  if (sa != sb) return sa - sb;
  if (a.priority != b.priority) return a.priority - b.priority;
  return a.sortOrder - b.sortOrder;
}

DayGroups groupDay({
  required List<PlannerTask> dayTasks,
  required List<PlannerTask> carriedOver,
  required LocalDate day,
  required LocalDate today,
}) {
  final open = dayTasks.where((t) => t.open).toList()
    ..sort(_byTimeThenPriority);
  final done = dayTasks.where((t) => t.done).toList()
    ..sort((a, b) => (a.doneAtUtc ?? 0) - (b.doneAtUtc ?? 0));
  final carried = day == today
      ? (carriedOver.toList()..sort((a, b) {
          final c = a.date!.compareTo(b.date!);
          return c != 0 ? c : a.priority - b.priority;
        }))
      : <PlannerTask>[];
  final skipped = dayTasks.where((t) => t.skipped).toList()
    ..sort(_byTimeThenPriority);
  return DayGroups(carried, open, done, skipped);
}

/// Completion of a day's tasks, 0..1, or null when there are none. Skipped
/// tasks do not count either way.
double? dayCompletion(Iterable<PlannerTask> tasks) {
  final l = tasks.where((t) => !t.skipped).toList();
  if (l.isEmpty) return null;
  return l.where((t) => t.done).length / l.length;
}
