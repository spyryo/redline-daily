import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../domain/dates.dart';
import 'db/database.dart';
import 'models.dart';
import 'repositories.dart';

const _uuid = Uuid();

/// Generates a new UUID v4 record id.
String newId() => _uuid.v4();

/// Shared helpers: stamping and soft-delete.
abstract class _Base {
  _Base(this.db, this.clock, this.deviceId);
  final AppDatabase db;
  final Clock clock;
  final String deviceId;

  int get now => clock.nowUtcMs();
}

// ----------------------------------------------------------------- Habits ---

class DriftHabitRepository extends _Base implements HabitRepository {
  DriftHabitRepository(super.db, super.clock, super.deviceId);

  static Habit _toHabit(HabitRow r) => Habit(
    id: r.id,
    name: r.name,
    note: r.note,
    accent: r.accent,
    icon: r.icon,
    repeat: r.repeat,
    goalType: GoalType.values.byName(r.goalType),
    goalTarget: r.goalTarget,
    startDate: LocalDate.parse(r.startDate),
    endDate: r.endDate == null ? null : LocalDate.parse(r.endDate!),
    archived: r.archived,
    reminderMinute: r.reminderMinute,
    extraReminders: decodeMinutes(r.reminderExtra),
    sortOrder: r.sortOrder,
  );

  static HabitEntry _toEntry(HabitEntryRow r) => HabitEntry(
    id: r.id,
    habitId: r.habitId,
    date: LocalDate.parse(r.localDate),
    value: r.value,
    completed: r.completed,
    atUtc: r.atUtc,
  );

  @override
  Stream<List<Habit>> watchHabits({bool archived = false}) =>
      (db.select(db.habits)
            ..where((h) => h.deletedAt.isNull() & h.archived.equals(archived))
            ..orderBy([
              (h) => OrderingTerm(expression: h.sortOrder),
              (h) => OrderingTerm(expression: h.createdAt),
            ]))
          .watch()
          .map((rows) => rows.map(_toHabit).toList());

  @override
  Future<Habit?> getHabit(String id) async {
    final r = await (db.select(
      db.habits,
    )..where((h) => h.id.equals(id) & h.deletedAt.isNull())).getSingleOrNull();
    return r == null ? null : _toHabit(r);
  }

  @override
  Future<String> saveHabit(Habit h) async {
    final id = h.id ?? newId();
    final t = now;
    final existing = h.id == null
        ? null
        : await (db.select(
            db.habits,
          )..where((x) => x.id.equals(id))).getSingleOrNull();
    await db
        .into(db.habits)
        .insertOnConflictUpdate(
          HabitsCompanion.insert(
            id: id,
            createdAt: existing?.createdAt ?? t,
            updatedAt: t,
            deviceId: deviceId,
            name: h.name,
            note: Value(h.note),
            accent: Value(h.accent),
            icon: Value(h.icon),
            repeat: h.repeat,
            goalType: h.goalType.name,
            goalTarget: Value(h.goalTarget),
            startDate: h.startDate.key,
            endDate: Value(h.endDate?.key),
            archived: Value(h.archived),
            reminderMinute: Value(h.reminderMinute),
            reminderExtra: Value(encodeMinutes(h.extraReminders)),
            sortOrder: Value(h.sortOrder),
          ),
        );
    return id;
  }

  @override
  Future<void> setArchived(String id, bool archived) =>
      (db.update(db.habits)..where((h) => h.id.equals(id))).write(
        HabitsCompanion(
          archived: Value(archived),
          updatedAt: Value(now),
          deviceId: Value(deviceId),
        ),
      );

  @override
  Future<void> deleteHabit(String id) => db.transaction(() async {
    final t = now;
    await (db.update(db.habits)..where((h) => h.id.equals(id))).write(
      HabitsCompanion(
        deletedAt: Value(t),
        updatedAt: Value(t),
        deviceId: Value(deviceId),
      ),
    );
    await (db.update(
      db.habitEntries,
    )..where((e) => e.habitId.equals(id) & e.deletedAt.isNull())).write(
      HabitEntriesCompanion(
        deletedAt: Value(t),
        updatedAt: Value(t),
        deviceId: Value(deviceId),
      ),
    );
  });

  @override
  Future<void> restoreHabit(String id) => db.transaction(() async {
    final h = await (db.select(
      db.habits,
    )..where((x) => x.id.equals(id))).getSingleOrNull();
    final at = h?.deletedAt;
    if (at == null) return;
    final t = now;
    await (db.update(db.habits)..where((x) => x.id.equals(id))).write(
      HabitsCompanion(
        deletedAt: const Value(null),
        updatedAt: Value(t),
        deviceId: Value(deviceId),
      ),
    );
    await (db.update(
      db.habitEntries,
    )..where((e) => e.habitId.equals(id) & e.deletedAt.equals(at))).write(
      HabitEntriesCompanion(
        deletedAt: const Value(null),
        updatedAt: Value(t),
        deviceId: Value(deviceId),
      ),
    );
  });

  @override
  Stream<List<HabitEntry>> watchEntries(LocalDate from, LocalDate to) =>
      (db.select(db.habitEntries)..where(
            (e) =>
                e.deletedAt.isNull() &
                e.localDate.isBetweenValues(from.key, to.key),
          ))
          .watch()
          .map((rows) => rows.map(_toEntry).toList());

  @override
  Future<List<HabitEntry>> entriesFor(
    String habitId,
    LocalDate from,
    LocalDate to,
  ) async =>
      (await (db.select(db.habitEntries)
                ..where(
                  (e) =>
                      e.habitId.equals(habitId) &
                      e.deletedAt.isNull() &
                      e.localDate.isBetweenValues(from.key, to.key),
                )
                ..orderBy([(e) => OrderingTerm(expression: e.localDate)]))
              .get())
          .map(_toEntry)
          .toList();

  @override
  Future<void> setEntry(
    String habitId,
    LocalDate date, {
    required int value,
    required bool completed,
  }) async {
    final t = now;
    // One entry per habit per day: reuse the row (live or tombstoned) so the
    // unique key holds and the record keeps its identity for sync.
    final existing =
        await (db.select(db.habitEntries)..where(
              (e) => e.habitId.equals(habitId) & e.localDate.equals(date.key),
            ))
            .getSingleOrNull();
    await db
        .into(db.habitEntries)
        .insertOnConflictUpdate(
          HabitEntriesCompanion.insert(
            id: existing?.id ?? newId(),
            createdAt: existing?.createdAt ?? t,
            updatedAt: t,
            deletedAt: const Value(null),
            deviceId: deviceId,
            habitId: habitId,
            localDate: date.key,
            value: Value(value),
            completed: Value(completed),
            atUtc: t,
          ),
        );
  }

  @override
  Future<void> clearEntry(String habitId, LocalDate date) {
    final t = now;
    return (db.update(db.habitEntries)..where(
          (e) =>
              e.habitId.equals(habitId) &
              e.localDate.equals(date.key) &
              e.deletedAt.isNull(),
        ))
        .write(
          HabitEntriesCompanion(
            deletedAt: Value(t),
            updatedAt: Value(t),
            deviceId: Value(deviceId),
          ),
        );
  }
}

// ---------------------------------------------------------------- Planner ---

class DriftPlannerRepository extends _Base implements PlannerRepository {
  DriftPlannerRepository(super.db, super.clock, super.deviceId);

  static PlannerTask _to(TaskRow r) => PlannerTask(
    id: r.id,
    title: r.title,
    note: r.note,
    date: r.localDate == null ? null : LocalDate.parse(r.localDate!),
    startMinute: r.startMinute,
    endMinute: r.endMinute,
    priority: r.priority,
    done: r.done,
    doneAtUtc: r.doneAtUtc,
    skipped: r.skipped,
    subjectId: r.subjectId,
    repeat: r.repeat,
    reminderMinute: r.reminderMinute,
    extraReminders: decodeMinutes(r.reminderExtra),
    sortOrder: r.sortOrder,
  );

  List<OrderingTerm Function($TasksTable)> get _order => [
    (t) => OrderingTerm(expression: t.localDate),
    (t) => OrderingTerm(expression: t.startMinute),
    (t) => OrderingTerm(expression: t.priority),
    (t) => OrderingTerm(expression: t.sortOrder),
  ];

  @override
  Stream<List<PlannerTask>> watchRange(LocalDate from, LocalDate to) =>
      (db.select(db.tasks)
            ..where(
              (t) =>
                  t.deletedAt.isNull() &
                  t.localDate.isBetweenValues(from.key, to.key),
            )
            ..orderBy(_order))
          .watch()
          .map((rows) => rows.map(_to).toList());

  @override
  Stream<List<PlannerTask>> watchCarriedOver(LocalDate day) =>
      (db.select(db.tasks)
            ..where(
              (t) =>
                  t.deletedAt.isNull() &
                  t.done.equals(false) &
                  t.skipped.equals(false) &
                  t.localDate.isSmallerThanValue(day.key),
            )
            ..orderBy(_order))
          .watch()
          .map((rows) => rows.map(_to).toList());

  @override
  Future<String> saveTask(PlannerTask task) async {
    final id = task.id ?? newId();
    final t = now;
    final existing = task.id == null
        ? null
        : await (db.select(
            db.tasks,
          )..where((x) => x.id.equals(id))).getSingleOrNull();
    await db
        .into(db.tasks)
        .insertOnConflictUpdate(
          TasksCompanion.insert(
            id: id,
            createdAt: existing?.createdAt ?? t,
            updatedAt: t,
            deviceId: deviceId,
            title: task.title,
            note: Value(task.note),
            localDate: Value(task.date?.key),
            startMinute: Value(task.startMinute),
            endMinute: Value(task.endMinute),
            priority: Value(task.priority),
            done: Value(task.done),
            doneAtUtc: Value(task.doneAtUtc),
            skipped: Value(task.skipped),
            subjectId: Value(task.subjectId),
            repeat: Value(task.repeat),
            reminderMinute: Value(task.reminderMinute),
            reminderExtra: Value(encodeMinutes(task.extraReminders)),
            sortOrder: Value(task.sortOrder),
          ),
        );
    return id;
  }

  @override
  Future<void> setDone(String id, bool done) {
    final t = now;
    return (db.update(db.tasks)..where((x) => x.id.equals(id))).write(
      TasksCompanion(
        done: Value(done),
        doneAtUtc: Value(done ? t : null),
        skipped: const Value(false),
        updatedAt: Value(t),
        deviceId: Value(deviceId),
      ),
    );
  }

  @override
  Future<void> setSkipped(Iterable<String> ids, bool skipped) =>
      (db.update(db.tasks)..where((x) => x.id.isIn(ids))).write(
        TasksCompanion(
          skipped: Value(skipped),
          done: const Value(false),
          doneAtUtc: const Value(null),
          updatedAt: Value(now),
          deviceId: Value(deviceId),
        ),
      );

  @override
  Future<void> restoreTask(String id) {
    final t = now;
    return (db.update(db.tasks)..where((x) => x.id.equals(id))).write(
      TasksCompanion(
        deletedAt: const Value(null),
        updatedAt: Value(t),
        deviceId: Value(deviceId),
      ),
    );
  }

  @override
  Future<void> deleteTask(String id) {
    final t = now;
    return (db.update(db.tasks)..where((x) => x.id.equals(id))).write(
      TasksCompanion(
        deletedAt: Value(t),
        updatedAt: Value(t),
        deviceId: Value(deviceId),
      ),
    );
  }
}

// ------------------------------------------------------------- Attendance ---

class DriftAttendanceRepository extends _Base implements AttendanceRepository {
  DriftAttendanceRepository(super.db, super.clock, super.deviceId);

  static AttendanceDay _to(AttendanceDayRow r) => AttendanceDay(
    date: LocalDate.parse(r.localDate),
    status: AttendanceStatus.values.byName(r.status),
  );

  @override
  Stream<List<AttendanceDay>> watchRange(LocalDate from, LocalDate to) =>
      (db.select(db.attendanceDays)
            ..where(
              (a) =>
                  a.deletedAt.isNull() &
                  a.localDate.isBetweenValues(from.key, to.key),
            )
            ..orderBy([(a) => OrderingTerm(expression: a.localDate)]))
          .watch()
          .map((rows) => rows.map(_to).toList());

  @override
  Future<List<AttendanceDay>> all() async =>
      (await (db.select(db.attendanceDays)
                ..where((a) => a.deletedAt.isNull())
                ..orderBy([(a) => OrderingTerm(expression: a.localDate)]))
              .get())
          .map(_to)
          .toList();

  @override
  Future<void> setStatus(LocalDate date, AttendanceStatus status) async {
    final t = now;
    final existing = await (db.select(
      db.attendanceDays,
    )..where((a) => a.localDate.equals(date.key))).getSingleOrNull();
    await db
        .into(db.attendanceDays)
        .insertOnConflictUpdate(
          AttendanceDaysCompanion.insert(
            id: existing?.id ?? newId(),
            createdAt: existing?.createdAt ?? t,
            updatedAt: t,
            deletedAt: const Value(null),
            deviceId: deviceId,
            localDate: date.key,
            status: status.name,
          ),
        );
  }

  @override
  Future<void> clear(LocalDate date) {
    final t = now;
    return (db.update(
      db.attendanceDays,
    )..where((a) => a.localDate.equals(date.key) & a.deletedAt.isNull())).write(
      AttendanceDaysCompanion(
        deletedAt: Value(t),
        updatedAt: Value(t),
        deviceId: Value(deviceId),
      ),
    );
  }
}

// ------------------------------------------------------------------ Study ---

class DriftStudyRepository extends _Base implements StudyRepository {
  DriftStudyRepository(super.db, super.clock, super.deviceId);

  @override
  Stream<List<Subject>> watchSubjects() =>
      (db.select(db.subjects)
            ..where((s) => s.deletedAt.isNull())
            ..orderBy([(s) => OrderingTerm(expression: s.name)]))
          .watch()
          .map(
            (rows) => rows
                .map(
                  (r) => Subject(
                    id: r.id,
                    name: r.name,
                    accent: r.accent,
                    archived: r.archived,
                  ),
                )
                .toList(),
          );

  Future<int?> _created<T extends Table, D>(
    TableInfo<T, D> table,
    String? id,
  ) async {
    if (id == null) return null;
    final r = await customCreatedAt(table.actualTableName, id);
    return r;
  }

  Future<int?> customCreatedAt(String table, String id) async {
    final r = await db
        .customSelect(
          'SELECT created_at FROM $table WHERE id = ?',
          variables: [Variable.withString(id)],
        )
        .getSingleOrNull();
    return r?.read<int>('created_at');
  }

  @override
  Future<String> saveSubject(Subject s) async {
    final id = s.id ?? newId();
    final t = now;
    await db
        .into(db.subjects)
        .insertOnConflictUpdate(
          SubjectsCompanion.insert(
            id: id,
            createdAt: await _created(db.subjects, s.id) ?? t,
            updatedAt: t,
            deviceId: deviceId,
            name: s.name,
            accent: Value(s.accent),
            archived: Value(s.archived),
          ),
        );
    return id;
  }

  Future<void> _tombstone(String table, String id) => db.customUpdate(
    'UPDATE $table SET deleted_at = ?, updated_at = ?, device_id = ? '
    'WHERE id = ?',
    variables: [
      Variable.withInt(now),
      Variable.withInt(now),
      Variable.withString(deviceId),
      Variable.withString(id),
    ],
    updates: {db.allTables.firstWhere((x) => x.actualTableName == table)},
  );

  @override
  Future<void> deleteSubject(String id) => _tombstone('subjects', id);

  @override
  Stream<List<StudySession>> watchSessions(LocalDate from, LocalDate to) =>
      (db.select(db.studySessions)
            ..where(
              (s) =>
                  s.deletedAt.isNull() &
                  s.localDate.isBetweenValues(from.key, to.key),
            )
            ..orderBy([(s) => OrderingTerm(expression: s.startUtc)]))
          .watch()
          .map(
            (rows) => rows
                .map(
                  (r) => StudySession(
                    id: r.id,
                    subjectId: r.subjectId,
                    mode: StudyMode.values.byName(r.mode),
                    startUtc: r.startUtc,
                    endUtc: r.endUtc,
                    accumulatedMs: r.accumulatedMs,
                    date: LocalDate.parse(r.localDate),
                  ),
                )
                .toList(),
          );

  @override
  Future<String> saveSession(StudySession s) async {
    final id = s.id ?? newId();
    final t = now;
    await db
        .into(db.studySessions)
        .insertOnConflictUpdate(
          StudySessionsCompanion.insert(
            id: id,
            createdAt: await _created(db.studySessions, s.id) ?? t,
            updatedAt: t,
            deviceId: deviceId,
            subjectId: s.subjectId,
            mode: s.mode.name,
            startUtc: s.startUtc,
            endUtc: Value(s.endUtc),
            accumulatedMs: Value(s.accumulatedMs),
            localDate: s.date.key,
          ),
        );
    return id;
  }

  @override
  Future<void> deleteSession(String id) => _tombstone('study_sessions', id);

  @override
  Stream<List<ExamTarget>> watchTargets() =>
      (db.select(db.examTargets)
            ..where((x) => x.deletedAt.isNull())
            ..orderBy([(x) => OrderingTerm(expression: x.targetUtc)]))
          .watch()
          .map(
            (rows) => rows
                .map(
                  (r) => ExamTarget(
                    id: r.id,
                    name: r.name,
                    targetUtc: r.targetUtc,
                    note: r.note,
                  ),
                )
                .toList(),
          );

  @override
  Future<String> saveTarget(ExamTarget x) async {
    final id = x.id ?? newId();
    final t = now;
    await db
        .into(db.examTargets)
        .insertOnConflictUpdate(
          ExamTargetsCompanion.insert(
            id: id,
            createdAt: await _created(db.examTargets, x.id) ?? t,
            updatedAt: t,
            deviceId: deviceId,
            name: x.name,
            targetUtc: x.targetUtc,
            note: Value(x.note),
          ),
        );
    return id;
  }

  @override
  Future<void> deleteTarget(String id) => _tombstone('exam_targets', id);
}

// ------------------------------------------------------------------- Rank ---

class DriftRankRepository extends _Base implements RankRepository {
  DriftRankRepository(super.db, super.clock, super.deviceId);

  @override
  Stream<List<RankSnapshot>> watchSnapshots(LocalDate from, LocalDate to) =>
      (db.select(db.rankSnapshots)
            ..where(
              (r) =>
                  r.deletedAt.isNull() &
                  r.localDate.isBetweenValues(from.key, to.key),
            )
            ..orderBy([(r) => OrderingTerm(expression: r.localDate)]))
          .watch()
          .map(
            (rows) => rows
                .map(
                  (r) => RankSnapshot(
                    date: LocalDate.parse(r.localDate),
                    score: r.score,
                    rank: r.rank,
                  ),
                )
                .toList(),
          );

  @override
  Future<void> putSnapshot(RankSnapshot s) async {
    final t = now;
    final existing = await (db.select(
      db.rankSnapshots,
    )..where((r) => r.localDate.equals(s.date.key))).getSingleOrNull();
    await db
        .into(db.rankSnapshots)
        .insertOnConflictUpdate(
          RankSnapshotsCompanion.insert(
            id: existing?.id ?? newId(),
            createdAt: existing?.createdAt ?? t,
            updatedAt: t,
            deletedAt: const Value(null),
            deviceId: deviceId,
            localDate: s.date.key,
            score: s.score,
            rank: s.rank,
          ),
        );
  }
}

// --------------------------------------------------------------- Settings ---

/// Settings keys starting with this prefix are device-local: never exported
/// and never synced.
const kLocalSettingPrefix = 'local.';

class DriftSettingsRepository implements SettingsRepository {
  DriftSettingsRepository(this.db, this.clock);
  final AppDatabase db;
  final Clock clock;
  String? _deviceId;

  @override
  Future<String> deviceId() async {
    if (_deviceId != null) return _deviceId!;
    const key = '${kLocalSettingPrefix}device_id';
    final row = await (db.select(
      db.settings,
    )..where((s) => s.id.equals(key))).getSingleOrNull();
    if (row != null) return _deviceId = row.value;
    final id = newId();
    final t = clock.nowUtcMs();
    await db
        .into(db.settings)
        .insert(
          SettingsCompanion.insert(
            id: key,
            createdAt: t,
            updatedAt: t,
            deviceId: id,
            value: id,
          ),
        );
    return _deviceId = id;
  }

  @override
  Future<String?> get(String key) async =>
      (await (db.select(db.settings)
                ..where((s) => s.id.equals(key) & s.deletedAt.isNull()))
              .getSingleOrNull())
          ?.value;

  @override
  Stream<String?> watch(String key) =>
      (db.select(db.settings)
            ..where((s) => s.id.equals(key) & s.deletedAt.isNull()))
          .watchSingleOrNull()
          .map((r) => r?.value);

  @override
  Future<void> set(String key, String value) async {
    final t = clock.nowUtcMs();
    final dev = await deviceId();
    final existing = await (db.select(
      db.settings,
    )..where((s) => s.id.equals(key))).getSingleOrNull();
    await db
        .into(db.settings)
        .insertOnConflictUpdate(
          SettingsCompanion.insert(
            id: key,
            createdAt: existing?.createdAt ?? t,
            updatedAt: t,
            deletedAt: const Value(null),
            deviceId: dev,
            value: value,
          ),
        );
  }
}

/// `[420, 1170]` <-> `'420,1170'`; empty is stored as null.
String? encodeMinutes(List<int> m) => m.isEmpty ? null : m.join(',');

List<int> decodeMinutes(String? s) => s == null || s.isEmpty
    ? const []
    : [for (final p in s.split(',')) ?int.tryParse(p.trim())];

// ---------------------------------------------------------------- Numbers ---

class DriftMeasurementRepository extends _Base
    implements MeasurementRepository {
  DriftMeasurementRepository(super.db, super.clock, super.deviceId);

  @override
  Stream<List<Measurement>> watchRange(LocalDate from, LocalDate to) =>
      (db.select(db.measurements)
            ..where(
              (m) =>
                  m.deletedAt.isNull() &
                  m.localDate.isBetweenValues(from.key, to.key),
            )
            ..orderBy([(m) => OrderingTerm(expression: m.localDate)]))
          .watch()
          .map(
            (rows) => [
              for (final r in rows)
                Measurement(
                  metric: r.metric,
                  date: LocalDate.parse(r.localDate),
                  value: r.value,
                ),
            ],
          );

  @override
  Future<void> put(String metric, LocalDate date, double? value) async {
    final t = now;
    final existing =
        await (db.select(db.measurements)..where(
              (m) => m.metric.equals(metric) & m.localDate.equals(date.key),
            ))
            .getSingleOrNull();
    if (existing == null && value == null) return;
    await db
        .into(db.measurements)
        .insertOnConflictUpdate(
          MeasurementsCompanion.insert(
            id: existing?.id ?? newId(),
            createdAt: existing?.createdAt ?? t,
            updatedAt: t,
            deletedAt: Value(value == null ? t : null),
            deviceId: deviceId,
            metric: metric,
            localDate: date.key,
            value: value ?? existing!.value,
          ),
        );
  }
}
