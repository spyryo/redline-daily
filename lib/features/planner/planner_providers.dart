import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models.dart';
import '../../data/providers.dart';
import '../../domain/dates.dart';

/// Tasks dated in `[from, to]`, keyed by `from|to`.
final tasksInRangeProvider =
    StreamProvider.family<List<PlannerTask>, (LocalDate, LocalDate)>(
      (ref, r) => ref.watch(plannerRepositoryProvider).watchRange(r.$1, r.$2),
    );

/// Unfinished tasks from before [day].
final carriedOverProvider = StreamProvider.family<List<PlannerTask>, LocalDate>(
  (ref, day) => ref.watch(plannerRepositoryProvider).watchCarriedOver(day),
);

final subjectsProvider = StreamProvider<List<Subject>>(
  (ref) => ref.watch(studyRepositoryProvider).watchSubjects(),
);
