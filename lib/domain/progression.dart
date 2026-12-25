/// Game-style progression on top of the style rank: lifetime XP and levels
/// (they only go up) and the short remark shown under the rank.
library;

import 'dates.dart';
import 'rank.dart';

const kXpPerHabit = 10, kXpPerFocusMinute = 1, kXpPerPresentDay = 5;

int xpFor({
  required int habitsDone,
  required int focusMinutes,
  required int presentDays,
}) =>
    habitsDone * kXpPerHabit +
    focusMinutes * kXpPerFocusMinute +
    presentDays * kXpPerPresentDay;

class LevelInfo {
  const LevelInfo(this.level, this.into, this.need);

  /// 1-based.
  final int level;

  /// XP earned inside this level, and XP the level takes.
  final int into, need;

  double get progress => into / need;
  int get left => need - into;
}

/// Level 1 takes 100 XP and every level takes 50 more than the one before.
LevelInfo levelFor(int xp) {
  var level = 1, rest = xp < 0 ? 0 : xp, need = 100;
  while (rest >= need) {
    rest -= need;
    need += 50;
    level++;
  }
  return LevelInfo(level, rest, need);
}

const _remarks = <Rank, List<String>>{
  Rank.d: [
    'EVERY LEGEND STARTS AT D.',
    'ONE HABIT. THAT IS THE WHOLE QUEST.',
    'TUTORIAL ISLAND. TIME TO LEAVE.',
    'SMALL WIN TODAY. BIGGER ONE TOMORROW.',
  ],
  Rank.c: [
    'WARMED UP. KEEP MOVING.',
    'THE ENGINE IS TURNING OVER.',
    'YOU SHOWED UP. DO IT AGAIN.',
    'MOMENTUM DETECTED.',
  ],
  Rank.b: [
    'SOLID. NOW MAKE IT BORING.',
    'GOOD PACE. HOLD IT THERE.',
    'THIS IS WHERE MOST PEOPLE STOP.',
    'STEADY HANDS. NEXT STOP: A.',
  ],
  Rank.a: [
    'LOCKED IN.',
    'DISCIPLINE LOOKS GOOD ON YOU.',
    'S RANK CAN HEAR YOU COMING.',
    'NO EXCUSES FOUND.',
  ],
  Rank.s: [
    'ELITE. DO NOT BLINK.',
    'RUNNING AT REDLINE.',
    'THEY WILL CALL IT LUCK.',
    'ONE STEP FROM THE TOP.',
  ],
  Rank.sss: [
    'FINAL BOSS ENERGY.',
    'NOTHING LEFT TO PROVE. KEEP GOING.',
    'YOU ARE THE BENCHMARK.',
    'MAXED OUT. STAY THERE.',
  ],
};

/// One remark per day for a rank, the same all day long.
String rankRemark(Rank rank, LocalDate day) {
  final list = _remarks[rank]!;
  return list[day.daysSince(const LocalDate(2026, 1, 1)) % list.length];
}
