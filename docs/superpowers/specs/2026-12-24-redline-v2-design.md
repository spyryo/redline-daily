# Redline Daily v2 design (approved in chat, 24 Dec 2026)

**Why:** the app feels janky, the timer looks broken, screens show too much, and an update must never cost anyone their progress.

## Approaches considered
- **Android update from v1.0.0:** same app id (Android refuses: v1.0.0's temporary key is gone, so it means uninstall and data loss) vs **new app id that installs alongside** (chosen: nothing is erased; Gmail sync moves the data once).
- **Android widgets:** native `AppWidgetProvider`s fed by a JSON snapshot (chosen: no database access from two processes) vs widgets reading SQLite directly.
- **Desktop widget:** compact always-on-top mode of the same window (chosen: one process owns the database and the timer) vs a second process.
- **Labels:** reuse the existing subjects table (chosen: no schema change, so v1 data and sync stay compatible) vs a new table.

## What it does
1. **Data safety.** Database schema unchanged. A copy of the database is made before a new app version first opens it (last 3 kept). JSON export works on Android. Permanent signing key. New Android id `com.redline.daily`. Windows data folder and installer id unchanged.
2. **Look.** The sky theme is named AZURE and is the default when no theme was ever chosen. Text is truly centred. Transitions 200-300 ms, eased. Floating bottom pill that shrinks on scroll.
3. **Dashboard:** rank, today, focus, week. Nothing else.
4. **Week strip:** seven day boxes; percentage (0 when nothing happened) and an attendance box each, tap to mark today.
5. **Focus:** START from idle always asks for a label (recent ones one tap). Stopwatch works. Weekly focus hours with a 7-day chart. Full-screen success animation on completion, whatever tab is open.
6. **Rank:** level and XP bar, five stat bars, a daily-changing remark.
7. **Stats:** smooth streak curve; REPORT tab with weekly and monthly reports.
8. **Recaps:** weekly on Sunday (7 days ending Sunday), monthly on the 1st (previous month): pop-up plus notification. Skipped when the period has no data. Each shown once.
9. **Story image:** 1080x1920 PNG, saved to gallery / file, share on Android.
10. **Android widgets:** rank, daily target, mini app (tick habits without opening the app, start focus).
11. **Desktop widget:** small always-on-top window with rank, habits and timer.

## Non-goals
Accounts or servers; iOS; changing how the rank score is calculated.

## Limits
Android widget ticks are applied to the database when the app next runs; the widget shows them at once, but the rank on it updates then. Windows notifications need the app running.
