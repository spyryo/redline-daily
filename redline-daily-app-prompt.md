# PROJECT PROMPT: REDLINE DAILY

A desktop + phone productivity app: habit tracker, daily/weekly planner, daily attendance tracker, and study timer. Visual identity: ULTRAKILL-style industrial HUD crossed with an amber CRT terminal. Local-first now, Google sync later.

Read this whole file before writing any code. **Part A (sections 1 to 14)** is the project spec. **Part B (sections 15 to 21, at the end)** is the detailed design bible: exact style numbers, component specs, screen layouts, assets list and navigation. If Part A and Part B ever disagree, Part B wins. Work in the stages in section 12. Do not skip ahead, and stop after each stage so I can review.

---

## 1. Locked decisions

| Item | Decision |
|---|---|
| Framework | Flutter (stable channel), Dart 3, null-safety, `flutter_lints` on |
| Platforms (v1) | Windows desktop + Android. Keep the code free of platform assumptions so iOS/Linux/macOS can be added later |
| Modules (all in v1) | Habits, Planner, Attendance, Study Timer |
| Data | **Local only in v1.** Architecture must be sync-ready (section 9) |
| Local database | Drift (SQLite). Use `drift` + `sqlite3_flutter_libs`, with migrations |
| State management | Riverpod (`flutter_riverpod`, with `riverpod_generator` if it stays simple) |
| Navigation | `go_router`. Left numbered rail on desktop, bottom bar on phone |
| Notifications | Local notifications on Android and Windows (`flutter_local_notifications`) |
| Audio | Sound effects only (UI clicks, rank-up stinger, timer alarm). No haptics requirement, but a settings toggle for sound is required |
| Font | **VCR OSD Mono only**, for everything (see section 3) |
| Themes | AMOLED dark (default) and Light |

---

## 2. Visual identity

### 2.1 Mood
ULTRAKILL-type: aggressive, industrial, high-contrast HUD. Chamfered (angled-corner) panels, no rounded corners anywhere. Everything is uppercase for headers and labels. Numbers are big and punchy. Low-poly faceted shapes. Overlaid on all of that is an amber CRT screen layer.

### 2.2 Colour tokens
Define all colours as theme tokens in one file (`lib/theme/tokens.dart`). Never hard-code a colour in a widget.

**AMOLED dark (default)**
| Token | Hex | Use |
|---|---|---|
| `bg` | `#000000` | True black, always (AMOLED) |
| `surface` | `#0A0703` | Panel fill (barely above black) |
| `primary` | `#FFB000` | Amber: structure, primary lines, main text |
| `primaryHot` | `#FF6A00` | Hot orange: emphasis, active states, CTA |
| `title` | `#FFD54A` | Yellow: panel titles |
| `live` | `#39FF88` | Green: live values (running timer, today's completion) |
| `info` | `#00E5C8` | Teal: secondary axes, info, secondary accent |
| `alarm` | `#E5262B` | Red: **alarms only** (missed habit, broken streak, low attendance) |
| `dim` | `#7A5A12` | Disabled / inactive text and lines |

**Light mode**
| Token | Hex | Use |
|---|---|---|
| `bg` | `#FFF3DC` | Warm paper |
| `surface` | `#FFE9C2` | Panels |
| `text` | `#2A1600` | Dark brown text |
| `primary` | `#E58A00` | Amber (darkened for contrast on light) |
| `primaryHot` | `#D14F00` | Orange |
| `info` | `#007F70` | Teal (darkened) |
| `alarm` | `#C8161C` | Red |
| `live` | `#0E8F4A` | Green |

Colour jobs are strict: amber/orange = structure, yellow = titles, green = live values, teal = secondary info, red = alarms only. Check text contrast (WCAG AA) in both themes and adjust the light tokens if needed.

### 2.3 Panels and shapes
- A custom `ChamferedBorder` (`ShapeBorder`) with clipped corners (about 10 px), used for every card, button, dialog and input.
- Thin vector-line frames (1 to 2 px) in `primary`, over a faint dot-grid texture on `surface`.
- Orange corner brackets and small registration ticks on major panels.
- Each panel header has a boxed title caption in `title` colour with a glow, and a small green status lamp.
- Dividers are thin amber lines with ruler-style tick marks.
- Main screens get ruler lines along the top and left edges, and a header caption such as `HABITS // TODAY // MODE`.
- A scrolling ticker at the top (desktop only) showing current streak, next planner item, and the active timer.

### 2.4 Low-poly
- Backgrounds: faceted triangle meshes (static in light mode, slowly animated in dark mode), generated procedurally with a seeded triangulation so they are stable between launches.
- Icons and badges: flat-shaded low-poly style, drawn with `CustomPainter` or SVG.
- **Real 3D low-poly models** (rotating skull, trophy, rank emblems, etc.):
  - Default approach: a small custom renderer. Parse a simple `.obj`, project with a perspective matrix, flat-shade triangles with a single directional light, and draw via `Canvas.drawVertices`. This works identically on Windows and Android and has no engine dependency.
  - Keep models under about 600 triangles each and in `assets/models/`.
  - Only use `flutter_scene` or another GPU renderer if the custom approach proves too slow, and say so before switching.
  - In CRT mode, 3D models render as neon orange line art over black fill (outline edges only, no shading), glowing through the bloom pass. In light mode, render flat-shaded.

---

## 3. Typography

- Font file: `VCR_OSD_MONO_1.001.ttf` (provided). Copy to `assets/fonts/` and register as the only family in `pubspec.yaml`. Set it as `fontFamily` in `ThemeData` and in every `TextStyle`.
- The font has **a single weight**. Never use `FontWeight.bold` (it causes faux-bold smearing). Build hierarchy from size, UPPERCASE, letter-spacing, colour and glow.
- Define a type scale in `lib/theme/typography.dart`: `display`, `h1`, `h2`, `label`, `body`, `caption`, `mono-number`.
- Check glyph coverage at the start of Stage 1: lowercase, digits, `% / : . , - + # @ ( ) [ ] < > _`, and any symbols used in the UI. If any are missing, tell me, and use drawn icons or a clearly marked fallback glyph instead of a second font.
- Text must scale with the user's system text size within sensible limits (clamp at 1.3x so layouts do not break).

---

## 4. CRT layer (dark mode: FULL by default)

A single `CrtOverlay` widget wraps the app (above all content, ignoring pointer events). Effects:

1. **Scanlines**: thin horizontal lines, low opacity.
2. **Film grain**: animated noise at about 5% opacity.
3. **Sweep band**: a faint bright horizontal band travelling down the screen slowly.
4. **Vignette**: darkened edges and corners.
5. **Flicker**: very subtle brightness wobble (barely perceptible).
6. **Bloom/glow**: a blurred copy of bright amber elements drawn beneath them. Implement as a reusable `Glow` wrapper for text, lines and 3D line art. Do not blur the entire screen every frame.

Implementation notes:
- Prefer a GLSL fragment shader (`FragmentProgram`) for scanlines + grain + vignette + sweep in one pass.
- Ship a **CRT intensity setting**: Off / Low / Medium / Full. Default: **Full on Windows, Low on Android** (battery). The user can override it.
- In **light mode**: only a faint scanline and a faint paper texture. No grain, bloom, flicker or sweep.
- Respect `MediaQuery.disableAnimations` (reduced motion): stop grain animation, sweep, flicker and shake.
- Target 60 fps on a mid-range phone. If the full layer drops below that, degrade automatically one step and show a note in settings.

---

## 5. Animations and sound

**Animations (all must be skippable via reduced motion)**
- **Glitch flash on transitions**: on screen change, a 120 to 200 ms RGB-split plus horizontal slice-jitter effect on the outgoing and incoming screen.
- **Number tick-up counters**: stats, streaks, scores and percentages count up from the previous value with an ease-out curve.
- **Rank-up slam**: when the style rank increases, the new rank letter slams in large (scale from 3x to 1x with a hard impact, short screen shake, glitch flash, chromatic edge), with the stinger sound. A smaller version plays for rank-down.
- **Screen shake on completion**: completing a habit, task or Pomodoro triggers a short, small-amplitude shake of the main content (not the CRT overlay). Amplitude is a setting (Off / Low / High).
- Panels chamfer/slide in when opened, and buttons have a quick press-in state.

**Sound** (`audioplayers` or `just_audio`, whichever works reliably on Windows + Android)
- UI click, toggle, complete-habit confirm, rank-up stinger, rank-down sting, timer-end alarm, Pomodoro phase change.
- Master volume and a mute toggle in settings. Preload short sounds. Provide placeholder generated sounds (simple synthesized beeps/clicks) so the app runs before I supply final audio. Put them in `assets/audio/` with a README listing the file names to replace.

---

## 6. Modules

### 6.1 Habits
- Habit fields: name, optional note, colour accent (from the token palette only), icon, repeat rule, goal type, goal target, start date, archived flag.
- **Repeat rules**: daily, weekly (a count per week or specific weekdays), monthly (specific dates or a count per month).
- **Goal types**:
  - *Check*: done / not done.
  - *Count*: target N per day (e.g. 3 glasses of water), with +/- controls and a progress bar.
  - *Timed*: target duration per day (e.g. 30 min), logged manually or via a timer started from the habit.
- Daily check-in screen: list of today's due habits, big tap targets, instant feedback (completion animation, sound, shake).
- Edit/archive/delete, with confirmation dialogs in the app's style.
- Per-habit streak, best streak, completion rate.
- Backfill: allow marking or unmarking past days (up to a configurable limit) from the history view.

### 6.2 Planner
- **Day view**: a time-blocked hour grid plus a task list. Toggle between hour grid and list.
- **Week overview**: 7-column view of tasks/blocks, with drag to move between days on desktop and tap-to-move on phone.
- Task fields: title, note, date, optional start/end time, priority (P1 to P3), done flag, optional link to a subject (section 6.4) and optional repeat.
- Quick-add bar (keyboard `N` on desktop). Tasks can be dragged between time slots on desktop.
- Overdue and unfinished tasks from yesterday appear in a clearly marked "carried over" group.

### 6.3 Attendance (habit-style, daily present/absent)
- A simple daily record: **PRESENT / ABSENT / EXCUSED / HOLIDAY** per day, one tap to set.
- Attendance percentage = PRESENT / (PRESENT + ABSENT), with EXCUSED and HOLIDAY excluded. Show the formula in the UI.
- Configurable weekly off-days (e.g. Sunday) that do not count.
- A target percentage setting (default 75%). Show a "can still miss N days" or "need N more days" projection. Below target is an **alarm (red)** state.
- Month calendar view with colour-coded days, and a percentage report by week and by month.

### 6.4 Study timer
- Three modes, selectable on the timer screen:
  1. **Pomodoro**: configurable focus length, short break, long break, and cycles before the long break (defaults 25/5/15/4). Auto-advance toggle.
  2. **Free stopwatch**: start, pause, resume, stop and save.
  3. **Countdown to exam/deadline**: create named targets with a date/time; show days, hours, minutes, seconds remaining, and a status (calm / warning / critical, with red only when critical).
- **Subjects**: user-defined subjects/tags. Every saved session is attributed to a subject. Show totals per subject per day, week and month.
- The timer must be **timestamp-based** (store start time and accumulated time), not tick-counting, so it stays correct when the app is backgrounded, the phone sleeps, or the window is minimised.
- On Android, keep a running timer alive with an ongoing notification (and a foreground service if required by the OS). On Windows, show a notification when a phase ends.
- Timer-end alarm sound plus a notification. A completed focus session triggers the completion animation.

### 6.5 Dashboard (home)
- Today at a glance: due habits with progress, today's attendance, next planner items, active timer, current **style rank** and score.
- A weekly summary strip and the streak display.

---

## 7. Style rank system (ULTRAKILL-style)

Ranks: **D, C, B, A, S, SSS** (six ranks, as requested).

A **style score** from 0 to 100, recomputed daily and on every change, drives the rank:

```
score = 0.50 * consistency7    // % of due habit-goals completed over the last 7 days
      + 0.20 * consistency30   // same over the last 30 days
      + 0.15 * streakBonus     // min(1, currentOverallStreak / 30)
      + 0.10 * studyBonus      // min(1, weeklyStudyMinutes / weeklyStudyTarget)
      + 0.05 * attendanceBonus // 1 if attendance >= target, else attendance / target
score *= 100
```

| Rank | Score |
|---|---|
| D | 0 to 19 |
| C | 20 to 39 |
| B | 40 to 59 |
| A | 60 to 79 |
| S | 80 to 94 |
| SSS | 95 to 100 |

- Put all weights and thresholds in one constants file and unit-test them.
- "Overall streak" = consecutive days where at least one due habit exists and all due habits are complete.
- Display: a large rank letter, a segmented meter that fills toward the next rank, and a rank history chart. Rank-up and rank-down fire the animations in section 5.
- Colours: D in `dim`, C in `info`, B in `primary`, A in `primaryHot`, S in `title`, SSS in `live` with extra glow.

---

## 8. Stats and history

- **Heatmap calendar** (GitHub-style): per habit and overall, with the month/year range selectable.
- **Weekly and monthly charts**: habit completion %, study minutes per subject, planner tasks completed, attendance %. Draw charts with `CustomPainter` in the scope style: crosshair `+` graticule, orange axis with ruler ticks, boxed title, glow on traces. A comparison mode draws this week against last week as a family of curves.
- **Streaks**: current, best, and a streak history list.
- **Attendance report**: percentage by week and month, plus the projection from section 6.3.
- Every chart must be computed directly from the database records, not from cached or approximate values.

---

## 9. Data model and sync-readiness

Even though v1 is local only, build the data layer so that Google sync can be added without rewriting it.

- Every table uses a **UUID v4 primary key** (string), plus `createdAt`, `updatedAt` (UTC ms), `deletedAt` (nullable, soft delete / tombstone) and `deviceId`.
- Never hard-delete synced entities. Use tombstones.
- All database access goes through **repository interfaces** (`HabitRepository`, `PlannerRepository`, `AttendanceRepository`, `StudyRepository`, `SettingsRepository`). The UI never touches Drift directly.
- Add a `SyncService` interface with a `NoopSyncService` implementation, and a sync-status indicator in the UI that shows `LOCAL ONLY`.
- Conflict policy to design for later: last-write-wins per record by `updatedAt`, with tombstones winning over older updates.
- Tables (at minimum): `habits`, `habit_entries` (date, value, completed), `tasks`, `subjects`, `study_sessions`, `exam_targets`, `attendance_days`, `settings`, `rank_snapshots`.
- All dates are stored as UTC timestamps plus a local-date string (`yyyy-MM-dd`) for day bucketing, so changing the time zone does not corrupt history.
- Provide JSON export and import of the whole database in settings (also useful as a manual backup before sync exists).
- **Future (not now):** Google sign-in and sync. Note that Google sign-in on Windows desktop needs a separate OAuth flow (loopback redirect) compared to Android. Do not implement it in v1, but do not make decisions that block it.

---

## 10. Layout and responsiveness

- One codebase with two layouts, switched by width (breakpoint about 840 px):
  - **Desktop/wide**: left rail with numbered channels (`01 DASH`, `02 HABITS`, `03 PLAN`, `04 ATTEND`, `05 TIMER`, `06 STATS`, `07 CONFIG`), content area, and the optional ticker.
  - **Phone/narrow**: bottom bar with icons (labels in the font), a swipeable content area, and the ticker hidden.
- Windows: resizable window with a minimum size, keyboard shortcuts (`N` new item, `Space` start/pause timer, `1`-`7` jump to screen, `Esc` close dialogs), mouse hover states, a custom title bar if it can be done reliably (otherwise use the default one).
- Android: safe-area aware, edge-to-edge, 48 dp minimum touch targets, back button handling.
- All layouts must work from 360 px wide up to 4K without overflow.

---

## 11. Settings screen

Theme (Dark/Light/System), CRT intensity (Off/Low/Medium/Full), shake amplitude, sound on/off + volume, reduced motion override, week start day, off-days for attendance, attendance target %, Pomodoro defaults, weekly study target, notification toggles (habit reminders, planner reminders, timer alerts), data export/import, sync status (`LOCAL ONLY`), about.

**Reminders**: a per-habit optional reminder time (daily/weekly), a per-task reminder, and an optional daily summary notification. Request notification permission properly on Android 13+, and handle exact-alarm permission limits gracefully.

---

## 12. Build stages (stop after each and wait for my review)

**Stage 1: Foundation**
- Project setup, folder structure, `pubspec.yaml`, font registered, lints.
- Theme tokens (dark + light), typography, `ChamferedBorder`, base panel/button/input/dialog widgets.
- Glyph coverage check on the font.
- A theme showcase screen demonstrating every widget in both themes.

**Stage 2: CRT layer + shell**
- `CrtOverlay` (shader), intensity setting, reduced-motion handling.
- App shell with responsive navigation (rail / bottom bar), glitch transition, header caption, ruler lines, low-poly background.
- Frame-rate check on a phone-sized window.

**Stage 3: Data layer**
- Drift schema, migrations, repositories, Riverpod providers, `NoopSyncService`, JSON export/import.
- Unit tests for repositories and date bucketing (time zone changes, midnight rollover).

**Stage 4: Habits + Attendance**
- Full habit flows (check, count, timed), streaks, attendance daily record and percentage logic, completion animation, shake, sound.

**Stage 5: Planner**
- Day (grid + list) and week views, quick-add, drag/move, carry-over.

**Stage 6: Study timer**
- Pomodoro, stopwatch, countdown targets, subjects, timestamp-based timing, notifications, Android background behaviour.

**Stage 7: Stats + rank**
- Style score and rank (with unit tests), rank meter, rank-up slam, heatmap, charts, streak history, attendance report.

**Stage 8: 3D low-poly models**
- OBJ loader and flat-shaded renderer, CRT line-art mode, 2 to 3 sample models (skull, trophy, rank emblem), used on the dashboard and rank screen.

**Stage 9: Notifications, settings, polish**
- Reminders on both platforms, settings screen, empty states, error states, accessibility pass, performance pass.
- **Stage 9 changes (agreed 2026-12-08):**
  - UI and animation: richer glitch/CRT screen transitions (tabs and detail pushes); micro-interactions on buttons, toggles, checkboxes, and staggered list entry; dashboard polish (number tick-ups, graphs drawing on, a more dramatic rank card); a layout and spacing pass on every screen. All of it respects reduced motion.
  - Reminders: SNOOZE 10M and DONE actions on the notification, several reminder times per habit or task, a morning plan summary and an evening STREAK AT RISK nudge.
  - Settings: live preview of CRT intensity and theme while adjusting, a search filter at the top, RESET SETTINGS and WIPE DATA, each behind a confirmation dialog.
  - Empty and error states: an animated low-poly illustration plus a call-to-action button on each screen's empty state, and error panels with RETRY and a DETAILS toggle.

**Stage 10: Packaging**
- Windows build (`flutter build windows`) and an installer note, Android release APK/AAB build notes, app icon in the low-poly style.

---

## 13. Quality rules

- No placeholder lorem text. Use real UI copy in the app's terse HUD voice (e.g. `HABIT LOGGED`, `STREAK BROKEN`, `RANK UP: A`).
- No emojis in the UI. Use drawn icons only.
- All user-facing text in one place (`lib/l10n/strings.dart`) for later translation.
- Unit tests for: streak logic, attendance percentage, rank score, date bucketing, repeat rules, timer accumulation.
- Run `flutter analyze` and `flutter test` at the end of every stage; both must pass.
- At the end of each stage, give me: what was built, how to run it, what to check, and known issues.
- If something in this spec is ambiguous or risky (for example font glyphs, shader support on a platform, background timers on Android), tell me and propose options. Do not silently pick a different approach.
- Do not add dependencies beyond what is needed. List each added package and why.

---

## 14. Reference notes (CRT styling source)

The CRT look is adapted from a console-style interface spec: scanlines, film grain, sweep band, vignette, flicker, bloom, vector-line window frames on a dot texture, a numbered channel rail, scope-style graphs with a crosshair graticule and ruler-tick axis, and strict colour jobs (orange structure, yellow titles, green live values, teal secondary, red alarms only). Only those UI ideas are used. The 3D engineering content, LaTeX and drawing features from that spec are **not** part of this project, and its fonts are **replaced** by VCR OSD Mono.

---
---

# PART B: DESIGN BIBLE

Everything below is exact. Use these numbers as defaults in `lib/theme/` and adjust only if something looks or performs wrong, and then tell me what you changed.

---

## 15. Style system in detail

### 15.1 Design principles
1. **Hard edges, no softness.** No rounded corners, no soft drop shadows, no gradients except glow and the CRT layer. Depth comes from outlines, glow and layering, not shadows.
2. **Information first.** It is a HUD. Numbers and states are big, labels are small and capitalised, and nothing is decorative without also carrying meaning.
3. **One accent at a time.** Amber is the default. Orange means "active or hot". Yellow means "title". Green means "live". Teal means "info". Red means "alarm" and is never used decoratively.
4. **Everything reacts.** Every tap, hover, completion and state change has a visible and audible response, within the reduced-motion and sound settings.
5. **Dense but breathable.** Use the spacing scale strictly, and leave empty black space around important numbers. The black is part of the look.

### 15.2 Spacing, sizing and stroke scale
- Base unit **4 px**. Allowed spacing values: `4, 8, 12, 16, 24, 32, 48, 64`. Name them `s1`..`s8`.
- Panel inner padding: 16 (phone) / 24 (desktop). Gap between panels: 12 (phone) / 16 (desktop).
- Minimum touch target: 48 x 48 dp on phone, 36 x 36 on desktop (hover enabled).
- **Stroke widths**: hairline 1 px (ticks, dividers, grid), normal 1.5 px (panel frames, input borders), heavy 2.5 px (active/selected frames, focus ring, primary button frame).
- **Chamfer sizes** (the length of the diagonal cut along each edge): `chamferS = 6`, `chamferM = 10`, `chamferL = 16`.
  - Buttons, inputs, chips, list rows: S.
  - Panels and cards: M.
  - Dialogs, sheets, hero panels (dashboard rank panel): L.
- **Chamfer pattern**: the default panel has cut corners at **top-left and bottom-right** only (the other two corners are square). This asymmetric cut is the signature shape. Dialogs cut all four corners. Small chips and tags cut only the top-left.

### 15.3 Panel anatomy (the `HudPanel` widget)
Build one reusable `HudPanel` that every screen section uses.

```
 ┌─ [●] TITLE CAPTION ─────────────────────── [ACTION] ┐   <- header strip (height 32)
 ╱                                                     │
 │  ·  ·  ·  ·  ·  ·  ·  ·  ·  ·  ·  ·  ·  ·  ·  ·    │   <- body on dot texture
 │  ·  ·            CONTENT              ·  ·  ·  ·    │
 │  ·  ·  ·  ·  ·  ·  ·  ·  ·  ·  ·  ·  ·  ·  ·  ·    │
 └──╴╴╴╴╴╴╴╴╴╴╴╴╴╴╴╴╴╴╴╴╴╴╴╴╴╴╴╴╴╴╴╴╴╴╴╴╴╴╴╴╴╴╴╴╴╴╴╴╴╴╴╴╱
```

- **Frame**: chamfered outline, `normal` stroke, colour `primary` at 100% (active) or 55% (inactive/unfocused panel).
- **Fill**: `surface` colour. Over it, a **dot texture**: 1 px dots on an 8 px grid, `primary` at 6% opacity (dark mode) or 5% (light mode). Generate it with a `CustomPainter` or a tiled shader. Never use an image file.
- **Corner brackets**: on the two square corners (top-right, bottom-left) draw an L-shaped orange bracket, 12 px arm length, `heavy` stroke, `primaryHot`.
- **Registration ticks**: three 1 px, 6 px long ticks centred on the top edge and on the bottom edge, spaced 24 px apart, colour `primary` at 50%.
- **Header strip**: 32 px tall, separated from the body by a hairline. Contains, left to right: a **status lamp** (8 px square, rotated 45 degrees into a diamond, `live` green when the panel has live data, `dim` when static, `alarm` red when it contains an alarm), the **title caption** (see below) and an optional right-aligned action (icon button or text button).
- **Title caption**: uppercase, `label` style, `title` yellow, with `glow2`, inside a thin yellow box that has a 4 px chamfer on the top-left. A caption reads like `HABITS // TODAY`.
- **Open animation**: the frame draws itself, with the outline stroke animating around the perimeter in 240 ms (use `PathMetric.extractPath`), then the content fades in over 120 ms with a 1-frame glitch jitter. Panels staggered in a list animate with 40 ms delay between each.
- **Variants**: `HudPanel.standard`, `HudPanel.hero` (L chamfer, heavy frame, larger header), `HudPanel.alarm` (red frame, lamp flashes at 1 Hz, header caption turns red), `HudPanel.flat` (no header, used inside other panels as a sub-box).

### 15.4 Glow specification (the `Glow` wrapper)
Glow is a blurred copy of the child drawn behind it in the same colour. Use only these three levels:

| Level | Blur sigma | Alpha | Use |
|---|---|---|---|
| `glow1` | 3 | 0.35 | Body text, hairlines, inactive icons |
| `glow2` | 6 | 0.50 | Titles, active frames, buttons, numbers |
| `glow3` | 12 | 0.70 | Rank letter, big timer digits, completion flash |

Rules:
- The glow colour equals the element's colour.
- Do not nest glows. A `Glow` inside a `Glow` is a bug.
- Glow is turned **off** when CRT intensity is Off, reduced to `glow1` only at Low, and uses the specified levels at Medium and Full.
- Glow is turned off completely in light mode, where it is replaced by a 1 px darker outline offset (so text stays crisp on paper).
- Cache static glow layers with `RepaintBoundary`. Re-blur only when the content changes.

### 15.5 Typography scale (VCR OSD Mono, single weight)
All text is uppercase unless it is user-entered content (habit names, notes), which is shown as typed but within the font's glyph support.

| Style | Desktop | Phone | Letter spacing | Colour | Glow |
|---|---|---|---|---|---|
| `display` | 64 | 44 | 2 | `primaryHot` | glow3 |
| `numberBig` | 48 | 36 | 1 | `live` or `primary` | glow2 |
| `h1` | 32 | 24 | 2 | `title` | glow2 |
| `h2` | 22 | 18 | 1.5 | `primary` | glow1 |
| `label` | 14 | 13 | 1.5 | `primary` | glow1 |
| `body` | 16 | 15 | 0.5 | `primary` at 90% | none |
| `caption` | 12 | 11 | 1 | `dim` | none |

Line height 1.2 for display, 1.3 for everything else. Cap text scaling at 1.3x. Because the font is monospaced, numbers align automatically, so use that in tables and counters (digits never jump width).

### 15.6 Component specifications

For every component, define five states: **default, hover (desktop), pressed, focused (keyboard), disabled**.

**Button**
- Shapes: chamfer S on the top-left and bottom-right.
- *Primary*: filled `primaryHot` background, black text, heavy frame. Hover: background brightens 10% and a glow2 appears. Pressed: scale 0.97, background `primary`, 60 ms. Disabled: `dim` fill, no glow.
- *Secondary*: transparent fill, normal `primary` frame, `primary` text. Hover: frame turns `primaryHot`, 10% fill. Pressed: fill 25%.
- *Danger*: same as secondary but `alarm` red, only for destructive actions.
- *Icon button*: 40 px square (48 on phone), icon centred, frame only on hover/pressed.
- Height: 40 desktop, 48 phone. Horizontal padding 16. Label is uppercase `label` style. Include a sound on press (`ui_click`).
- Hold-to-confirm variant for destructive actions: the frame fills with red over 700 ms while held.

**Toggle switch**: a chamfered rectangle track (44 x 22) with a square thumb. Off: `dim` frame, thumb at left. On: `primary` frame and 20% fill, thumb at right with glow2. Slides in 150 ms with a 1-frame glitch jitter and a `toggle_on`/`toggle_off` sound.

**Checkbox / habit check box**: 28 px chamfered square. Done state draws a heavy check mark as a polyline that animates in over 120 ms, with a glow3 flash and the completion effects (section 5).

**Count stepper** (for count goals): `[ - ]  03 / 05  [ + ]` with the value in `numberBig`, a segmented progress bar beneath, and a tick-up animation on change.

**Slider**: 2 px track, square 14 px thumb, filled portion in `primary`, tick marks every 10%. The value shows in a boxed readout above the thumb while dragging.

**Text field**: chamfered S frame (`normal` stroke, `dim`). Focus: `primary` frame, `glow1`, and a blinking block cursor (500 ms). The label sits above in `label` style, error text below in `alarm` red with a `[!]` marker. Placeholder in `dim`.

**Dropdown / select**: looks like a text field with a trailing `v` chevron. The menu is a `HudPanel.flat` with 36 px rows, the hovered row highlighted with a left 3 px `primaryHot` bar.

**Chips / tags**: 28 px tall, top-left chamfer only, uppercase `caption` text. Selected: filled `primary`, black text.

**Tabs / segmented control**: a row of chamfered segments sharing borders. The selected segment is filled `primary` with black text. The selection indicator slides between segments in 150 ms.

**Progress bar**: always **segmented**. Segments are 10 px wide, 12 px tall, 3 px gap. Filled segments `primary` with glow1, the leading segment flickers. Alarm state turns the bar red. Use the same segmented style for the rank meter and the timer ring alternative.

**List row**: 56 px (phone) / 48 px (desktop), a hairline divider, left status marker (3 px bar in the row's accent colour), hover highlight at 8% `primary`. Swipe actions on phone (swipe left = delete with a red reveal, swipe right = complete).

**Dialog**: `HudPanel.hero` style, all four corners chamfered L, centred, maximum width 520, a dimmed black scrim at 80% with scanlines still visible. Open animation: frame draws, then content. Buttons at the bottom-right, primary on the right.

**Bottom sheet (phone)**: slides up from the bottom, top corners chamfered L, a small notch handle drawn as three short lines. Used for the quick-add, filters and the MORE menu.

**Toast / snackbar**: a small panel at the bottom-center (desktop) or above the bottom bar (phone), 3 s lifetime, a lamp showing the type (green OK, red error). Text in HUD voice, for example `HABIT LOGGED` or `SAVE FAILED`. An undo action is included for deletions.

**Tooltip (desktop)**: small `HudPanel.flat` after 400 ms hover, with an arrow-less pointer.

**Scrollbar**: 4 px wide, a square thumb in `primary` at 60%, always visible on desktop and fading on phone.

**Loading state**: a segmented bar sweeping left to right plus the text `LOADING...` with a blinking cursor. Never use a circular spinner.

**Empty state**: a centred low-poly line-art illustration (from the assets in section 18), a one-line HUD message (for example `NO HABITS LOADED`) and one primary button.

**Focus ring (keyboard)**: a 2.5 px `title` yellow chamfered outline offset by 3 px. It is required on every interactive element on desktop.

### 15.7 Motion specification

| Token | Duration | Curve | Use |
|---|---|---|---|
| `motionMicro` | 90 ms | `easeOut` | Press, hover feedback |
| `motionFast` | 150 ms | `easeOutCubic` | Toggles, tabs, indicators |
| `motionNormal` | 240 ms | `easeOutExpo` | Panel open, list item enter |
| `motionSlow` | 400 ms | `easeInOutCubic` | Page layout shifts, chart draw |
| `motionSlam` | 600 ms | custom: overshoot then hard settle | Rank letter |
| `glitchShort` | 120 ms | stepped (every 30 ms) | Small state changes |
| `glitchTransition` | 180 ms | stepped | Screen change |

- **Glitch effect** (a `GlitchBox` widget and `glitch.frag` shader): split the RGB channels by 2 to 6 px horizontally, displace 2 to 4 horizontal slices by up to 12 px, and add one frame of brightness spike. It is applied on the screen transition (outgoing and incoming), on rank changes, and when an alarm first appears. It is never looped.
- **Screen shake**: translate the content by random offsets up to `amp` px for 180 ms, decaying linearly. `amp` = 2 (Low) or 5 (High). Triggered by habit/task/session completion.
- **Number tick-up**: animate from the old value to the new one over 500 ms with `easeOutExpo`, formatting every frame to the same width (zero-padded where it fits).
- **Rank slam**: the letter starts at scale 3.0 and opacity 0, snaps to scale 0.9 at 60% of the duration, then settles to 1.0. At impact: shake amp 5 for 240 ms, a full-screen white-amber flash (30 ms, 15% opacity), a glitch flash, and the stinger. A rank-down uses a faster, redder, smaller version (scale 1.6 to 1.0, no flash).
- **Idle motion** (dark mode only, subtle): the low-poly background drifts (about 1 px per second), the status lamps pulse, and the active timer digits have a tiny flicker. All idle motion stops when reduced motion is on or when the app is in the background.
- **List staggering**: items enter with 40 ms offsets, a maximum of 8 staggered, the rest appear together.
- No animation may block input. Animations must be interruptible, and navigating away mid-animation must never leave a screen half-drawn.

---

## 16. Screen-by-screen layout

Layouts below are shown for **desktop (wide)** first, then the phone adaptation. `[ ]` = panel, `{ }` = control. The persistent chrome (rail, header, ticker) is described in section 19.

### 16.1 Boot / splash (every cold start, skippable by any key or tap)
- Black screen. Terminal lines type out at 30 ms per character in `primary`, for example:
  ```
  REDLINE DAILY OS v1.0
  LOADING FONT ........ OK
  MOUNTING DATABASE ... OK
  CALIBRATING CRT ..... OK
  SYNC: LOCAL ONLY
  ```
- A low-poly skull outline rotates slowly in the centre (line art, glow3). After about 1.4 s (or a tap), a glitch transition goes to the dashboard. The boot lines are skipped entirely if reduced motion is on, and the skull just fades in.
- On first launch ever, this continues into onboarding (section 19.7).

### 16.2 Dashboard (`01 DASH`)
```
┌ RANK ───────────────┐ ┌ TODAY // HABITS ─────────────┐ ┌ ATTENDANCE ──────┐
│   [ 3D skull/emblem ]│ │ [x] DRINK WATER      03/05   │ │ MARK TODAY:       │
│        A             │ │ [ ] READ 30 MIN      12/30m  │ │ {PRES}{ABS}{EXC}  │
│  SCORE 72  ▮▮▮▮▮▮▮▯▯▯│ │ [x] GYM                      │ │ OVERALL 88.4%     │
│  NEXT: S AT 80       │ │ ... (scrolls)                │ │ TARGET 75%  OK    │
└──────────────────────┘ └──────────────────────────────┘ └───────────────────┘
┌ NEXT UP // PLANNER ───────────────┐ ┌ TIMER ───────────────┐ ┌ STREAK ────────┐
│ 09:00 MATHS ASSIGNMENT      P1    │ │ FOCUS  24:13         │ │ CURRENT 12     │
│ 11:30 LAB REPORT            P2    │ │ {PAUSE} {STOP}       │ │ BEST    31     │
└───────────────────────────────────┘ └──────────────────────┘ └────────────────┘
┌ WEEK STRIP // MON TUE WED THU FRI SAT SUN (completion segments per day) ──────┐
```
- Desktop uses a 12-column grid. The rank panel is the hero (4 columns), habits is 5 columns, attendance 3.
- The rank panel shows the rotating low-poly emblem for the current rank, the large rank letter with glow3, the score as a `numberBig` tick-up, and a segmented meter to the next rank.
- Tapping a panel header or the panel's action opens its full screen. The habit rows can be checked directly from the dashboard.
- **Phone**: a single column, ordered Rank, Habits, Attendance, Next up, Timer, Streak, Week strip. The rank panel is shorter (emblem on the left, letter and meter on the right).

### 16.3 Habits (`02 HABITS`)
- **Today tab (default)**: a list of due habits, each row showing the status marker bar (accent colour), icon, name, the control (check box, count stepper or timed start button) and a streak badge (`FLAME 12`). Completed habits sink to the bottom with a dimmed look. A header shows `DONE 4/6` with a segmented bar.
- **All habits tab**: every habit including those not due today, with the repeat rule shown as a chip (`DAILY`, `MON WED FRI`, `3/WEEK`, `15TH`).
- **Archive tab**: archived habits, with restore.
- **Detail view** (desktop: a right-hand panel; phone: a full screen pushed on top): the habit's heatmap calendar, current and best streak, completion rate (7/30/90 days), a history list with backfill editing, and edit/archive buttons.
- **Create/edit habit**: a dialog on desktop and a full-screen sheet on phone, with fields in this order: name, icon, accent colour, repeat rule, goal type, target, reminder, start date, note.
- Floating add button: bottom-right on phone (square, chamfered, `primaryHot`, `+`), a `{ + NEW HABIT }` button in the header on desktop, plus the `N` key.

### 16.4 Planner (`03 PLAN`)
- Header controls: `{<} {TODAY} {>}`, a date caption, and a segmented switch `DAY | WEEK`, plus a `GRID | LIST` switch inside Day.
- **Day / grid**: an hour grid from 05:00 to 24:00 (scrollable, auto-scrolled to now). A current-time line in `live` green with a glowing dot. Blocks are chamfered rectangles coloured by priority (P1 `primaryHot`, P2 `primary`, P3 `info`), resizable by dragging the bottom edge (desktop) or long-press then drag (phone). Unscheduled tasks sit in a side panel (desktop) or above the grid (phone).
- **Day / list**: tasks grouped as `CARRIED OVER`, `TODAY`, `DONE`.
- **Week**: seven columns (phone: horizontally paged, 3 days visible at once, or a compact list per day), each with that day's blocks and a completion bar. Drag blocks between days (desktop). On phone, long-press and pick a day from a sheet.
- **Task editor**: dialog/sheet with title, date, start/end, priority, subject link, repeat, reminder, note.
- Quick-add bar fixed at the top of the planner: type a title and press Enter to create an unscheduled task for the selected day.

### 16.5 Attendance (`04 ATTEND`)
- **Top panel**: today's status with four large chamfered buttons `{PRESENT} {ABSENT} {EXCUSED} {HOLIDAY}`. The selected one is filled. Changing it triggers the tick-up of the percentage.
- **Percentage panel**: overall percentage as `display` text, the formula line (`PRESENT / (PRESENT + ABSENT)`), target and a projection (`CAN MISS 3 MORE DAYS` or `NEED 4 PRESENT IN A ROW`), with a segmented bar and a marker at the target. Red when below target.
- **Month calendar**: a 7-column grid, each day a small chamfered cell coloured by status (present `live` green, absent `alarm` red, excused `info` teal, holiday `dim`, off-day hatched, future empty). Tap a day to edit it. Month navigation with `{<} {>}`.
- **Report panel**: a weekly bar chart and monthly percentage list in the scope style.

### 16.6 Study timer (`05 TIMER`)
- **Mode switch** (segmented): `POMODORO | STOPWATCH | COUNTDOWN`.
- **Main display**: huge digits in `numberBig` scaled up (about 96 desktop / 64 phone) in `live` green with glow3, a flicker, and a segmented ring made of 60 segments around the digits (a circular progress built from short radial ticks). The phase caption sits above: `FOCUS 2/4`, `SHORT BREAK`, `LONG BREAK`.
- **Controls**: `{START}` `{PAUSE}` `{RESET}` `{SKIP}` (Pomodoro), `{START}` `{PAUSE}` `{LAP}` `{STOP & SAVE}` (Stopwatch).
- **Subject selector**: a dropdown above the display. Required before saving a session (default: the last used).
- **Countdown mode**: a list of targets as panels, each showing name, date and large `D:H:M:S` digits, with a status lamp (green calm, yellow under 7 days, red under 48 hours). A `{ + NEW TARGET }` button. Tapping a target opens a detail with a notes field.
- **Session log panel**: today's sessions with subject, start time and duration, plus totals per subject as segmented bars.
- **Phone**: the display on top, controls below, the log in a collapsible sheet. Keep the screen awake while a timer is running (optional setting).

### 16.7 Stats (`06 STATS`)
- A tab row: `OVERVIEW | HABITS | STUDY | ATTENDANCE | RANK`.
- **Overview**: the heatmap (52 weeks), a week-versus-last-week comparison chart, current and best streak, and totals.
- **Habits**: pick a habit from a dropdown for its heatmap and completion chart, plus a ranked list of habits by completion rate.
- **Study**: minutes per day (bar chart), per subject (segmented bars), and a Pomodoro count.
- **Attendance**: the weekly and monthly percentage report.
- **Rank**: the score history line chart with horizontal bands at each rank threshold, and a log of rank changes with dates.
- Charts use the scope style: crosshair `+` graticule in `live` green at 20% opacity, an orange axis with ruler ticks, a boxed title caption, glowing traces. Hover (desktop) or touch-drag (phone) shows a readout box and a vertical hairline cursor.

### 16.8 Settings (`07 CONFIG`)
- A two-column layout on desktop (a category list on the left, the options on the right) and a single list of categories pushing detail screens on phone.
- Categories: `DISPLAY` (theme, CRT intensity, shake, reduced motion), `AUDIO`, `HABITS`, `PLANNER`, `ATTENDANCE` (off-days, target), `TIMER` (Pomodoro defaults, keep awake), `NOTIFICATIONS`, `DATA` (export, import, wipe with hold-to-confirm), `SYNC` (shows `LOCAL ONLY`, with a disabled `{ SIGN IN WITH GOOGLE }` button marked `COMING SOON`), `ABOUT`.
- Changes apply live, with the preview visible (for example, the CRT intensity changes the screen while the slider is dragged).

---

## 17. Low-poly visual language

### 17.1 What "low-poly" means here
- Shapes are built from flat triangles (and quads split into two triangles). Each triangle has a single flat colour. No smooth shading and no textures.
- Colours come from the palette only, using 3 to 5 tones of the same hue per object, with the light direction from the top-left.
- Silhouettes are angular and slightly aggressive. Avoid round shapes. A circle is a 6 to 8 sided polygon.

### 17.2 Backgrounds
- **Generator** (`LowPolyBackground`): jittered-grid Delaunay triangulation with a fixed seed per screen (so each screen has a stable, recognisable pattern), vertex density about 1 per 120 x 120 px.
- **Dark mode**: pure black base with triangles drawn as **hairline amber outlines at 6 to 10% opacity**, and a random 8% of triangles filled at 4% amber. Very slow vertex drift (maximum 6 px, 40 s cycle). A soft radial lightening toward a corner at 4%.
- **Light mode**: triangles filled with 3 to 4 tones of warm paper (`#FFF3DC` to `#FFE0A8`), no outlines, static.
- Content panels always sit on top and are opaque enough that text contrast is never reduced.
- A different seed per tab gives each screen its own identity (dashboard, habits, planner, attendance, timer, stats, settings).

### 17.3 Icon set (drawn in code or SVG, 24 / 32 / 48 px grid, 2 px stroke, angular)
Required icons: `dash`, `habits`, `plan`, `attend`, `timer`, `stats`, `config`, `more`, `add`, `check`, `close`, `edit`, `delete`, `archive`, `restore`, `calendar`, `clock`, `flame` (streak), `target`, `book` (subject), `bell`, `bell-off`, `play`, `pause`, `stop`, `skip`, `reset`, `lap`, `chevron-left`, `chevron-right`, `chevron-up`, `chevron-down`, `drag-handle`, `sound-on`, `sound-off`, `export`, `import`, `lock`, `warning`, `info`, `rank-up`, `rank-down`, `google` (disabled placeholder, drawn as a plain angular `G`).
- Style: outlined polylines with angular joins (miter), the same chamfered look as panels, no curves. Active icons are `primaryHot` with glow2, inactive `primary` at 70% with glow1.
- Habit icon picker: provide 24 additional angular glyphs (water drop as a diamond, dumbbell, book, moon, sun, heart as a faceted shape, brain, pencil, music note, leaf as a faceted shape, coffee, bed, code brackets, apple, run, meditation, money, phone, camera, star, bolt, shield, key, skull).

### 17.4 3D low-poly models (`assets/models/*.obj`)
All under 600 triangles. Pivot at the centre, units normalised to a 1 x 1 x 1 bounding box, the up axis Y. Render per section 2.4.

| File | Description | Triangles (max) | Where used |
|---|---|---|---|
| `skull.obj` | Angular aggressive skull, hollow eye sockets, faceted jaw | 500 | Boot splash, empty states, about |
| `rank_d.obj` | Small cracked shard | 120 | Rank D emblem |
| `rank_c.obj` | Single pointed triangular pyramid | 120 | Rank C emblem |
| `rank_b.obj` | Faceted gem (octahedron-like) | 160 | Rank B emblem |
| `rank_a.obj` | Double-gem, with a floating smaller one | 260 | Rank A emblem |
| `rank_s.obj` | Winged shield | 400 | Rank S emblem |
| `rank_sss.obj` | Crown over a spiked halo ring | 580 | Rank SSS emblem |
| `trophy.obj` | Faceted trophy cup | 300 | Streak milestones, stats |
| `flame.obj` | Stylised faceted flame | 200 | Streak panel |
| `hourglass.obj` | Angular hourglass | 180 | Timer empty state, countdown targets |
| `calendar_block.obj` | A block with an angled corner and page marks | 160 | Attendance and planner empty states |

- Provide **procedurally generated placeholder meshes** (basic polyhedra) in the same files so the app runs before real models exist, and put a README in `assets/models/` explaining the format and limits for replacing them.
- Rendering modes: `CRT line art` (black fill, orange outline edges with glow, optional 30% ring contours) in dark mode, `flat shaded` in light mode. Slow Y rotation at 20 degrees per second, plus a subtle mouse-parallax tilt (desktop) or gyro-free touch-drag spin (phone). Pause rotation when the model is off-screen or the app is in the background.

### 17.4b Rank emblems
Each rank has a colour as given in section 7. The emblem's outline takes that colour. SSS adds an extra rotating ring and slightly stronger glow.

---

## 18. Asset inventory and folder structure

```
assets/
  fonts/
    VCR_OSD_MONO_1.001.ttf
  shaders/
    crt_overlay.frag        # scanlines, grain, vignette, sweep band, flicker
    glitch.frag             # RGB split + slice displacement
  models/
    *.obj                   # see section 17.4
    README.md
  audio/
    *.wav                   # see below
    README.md
  icons/
    (icons are drawn in code; this folder only holds the app icon sources)
  app_icon/
    icon_1024.png           # low-poly amber skull on black
    icon_foreground.png     # Android adaptive foreground
    icon_background.png     # black
    icon.ico                # Windows
```

### 18.1 Audio assets (all 44.1 kHz mono WAV, normalised to -6 dBFS, no clipping)
| File | Length | Character |
|---|---|---|
| `ui_click.wav` | 40 ms | Short dry digital tick |
| `ui_hover.wav` | 20 ms | Very quiet blip (desktop only, optional) |
| `toggle_on.wav` / `toggle_off.wav` | 60 ms | Rising / falling two-tone blip |
| `habit_complete.wav` | 220 ms | Punchy rising double blip with a low thud |
| `count_inc.wav` | 50 ms | Light tick, pitch rises with the count |
| `task_complete.wav` | 200 ms | Mechanical latch plus a blip |
| `session_start.wav` | 300 ms | Power-up sweep |
| `phase_change.wav` | 400 ms | Two-note chime, digital |
| `timer_end.wav` | 2 s | Urgent alarm, loopable, fades out |
| `rank_up.wav` | 1.2 s | Heavy impact, rising synth stinger |
| `rank_down.wav` | 700 ms | Low descending buzz |
| `error.wav` | 150 ms | Dull rejected buzz |
| `glitch.wav` | 120 ms | Short noise burst |
| `boot.wav` | 1.4 s | Soft CRT power-on hum and chirp (optional) |

Until real files exist, generate placeholders with a small script (`tool/generate_placeholder_audio.dart` or Python) so every sound plays something distinct. Sound-effect volume is a separate setting from the alarm volume.

### 18.2 Code-generated assets (no files needed)
Dot texture, scanline pattern, low-poly backgrounds, all icons, chart graphics, frames, brackets, ticks, and the segmented bars are drawn in code, so they are resolution independent and need no image assets.

### 18.3 Source folder structure (guide, adjust if needed)
```
lib/
  main.dart
  app/            # router, app shell, boot screen
  theme/          # tokens, typography, chamfer shape, glow, motion
  widgets/        # HudPanel, Glow, GlitchBox, buttons, inputs, segmented bar, charts, icons
  effects/        # CrtOverlay, shake controller, glitch controller, rank slam
  render3d/       # OBJ loader, flat/line renderer, model viewer widget
  audio/          # sound service
  data/           # drift database, tables, daos, repositories, sync interface
  features/
    dashboard/ habits/ planner/ attendance/ timer/ stats/ settings/ onboarding/
  domain/         # streaks, rank score, attendance maths, repeat rules, timer logic
  notifications/
  l10n/           # strings.dart
test/
```

---

## 19. Navigation: how the app works

### 19.1 Destinations
| # | Label | Route | Contents |
|---|---|---|---|
| 01 | DASH | `/` | Dashboard |
| 02 | HABITS | `/habits` (`/habits/:id`, `/habits/new`) | Habit lists and detail |
| 03 | PLAN | `/plan` (`/plan/day/:date`, `/plan/week/:date`) | Planner |
| 04 | ATTEND | `/attendance` | Attendance |
| 05 | TIMER | `/timer` (`/timer/countdown/:id`) | Study timer |
| 06 | STATS | `/stats` (`/stats/:tab`) | Charts and history |
| 07 | CONFIG | `/settings` (`/settings/:category`) | Settings |

Use `go_router` with a `StatefulShellRoute` so that **each destination keeps its own navigation stack and scroll position** when the user switches away and back.

### 19.2 Desktop (width >= 840): left numbered rail
- Fixed 200 px wide (collapsible to a 64 px icon-only rail with a `{<<}` toggle, remembered in settings). Black background, a right-hand frame line in `primary`.
- Each item: `01` in `caption` style, the icon, then the uppercase label. Item height 48.
- **Selected item**: a 4 px `primaryHot` bar on the left, a 12% `primary` fill, the label in `title` with glow2, and the number in `primaryHot`.
- **Hover**: 8% fill and an `ui_hover` sound (optional).
- The rail top shows the app mark (a small low-poly skull glyph) and the name. The rail bottom shows the sync status lamp and text (`LOCAL ONLY`), and the version.
- Keyboard: `1` to `7` jump to a destination (when no text field is focused). `Tab` moves through content, `Ctrl+B` toggles the rail.
- Above the content: a 40 px **header bar** containing the boxed caption (`PLAN // DAY // 06 DEC`), the date and clock in `live` green, and the **ticker** (a slow marquee of `STREAK 12 // NEXT 09:00 MATHS // TIMER 24:13 // RANK A`).

### 19.3 Phone (width < 840): bottom bar
Seven destinations do not fit, so the phone has **5 slots**:
`DASH | HABITS | PLAN | TIMER | MORE`
- **MORE** opens a bottom sheet listing `ATTEND`, `STATS`, `CONFIG` (each with its number and icon). Selecting one navigates to it, and the MORE slot then shows that destination's icon and label while it is active, so the user knows where they are.
- Bar height 64 plus the safe area. Each slot: an icon above a `caption` label. Selected: `primaryHot` icon with glow2, a 3 px top bar, a quick 150 ms slide of the indicator between slots.
- The header on phone is a slim 40 px bar with the boxed caption and a rank mini-badge. The ticker and clock are hidden.
- Swiping horizontally between the main tabs is **not** enabled (it conflicts with swipe actions and the planner), so navigation is by the bar only.

### 19.4 Transitions
- Switching destinations uses the **glitch transition** (180 ms): the outgoing screen slices and RGB-splits out, the incoming one slices in. With reduced motion, a 100 ms cross-fade instead.
- Pushing a detail screen (phone): slides in from the right over 240 ms, with the frame draw effect. Desktop detail views open in place in a side panel with the panel open animation.
- Dialogs and sheets use their own animations (section 15.6). The scrim is never fully opaque.

### 19.5 Back behaviour
- **Android back**: closes the topmost dialog or sheet, else pops the detail screen, else (on a non-DASH top-level tab) goes to DASH, else (on DASH) shows a `PRESS BACK AGAIN TO EXIT` toast for 2 s and exits on a second press.
- **Windows**: `Esc` closes a dialog or detail panel. `Alt+Left` goes back in the current stack.
- Unsaved edits in a dialog prompt a confirmation (`DISCARD CHANGES?`).

### 19.6 Persistent actions and cross-links
- **Global quick-add**: `N` on desktop opens a small chooser dialog (`HABIT / TASK / TARGET`) depending on the current screen (on `HABITS` it goes straight to a new habit, on `PLAN` straight to a new task). On phone the floating add button appears only on `HABITS` and `PLAN`.
- **Timer mini-bar**: while a timer runs and the user is on another screen, a 36 px `live` green mini-bar shows `FOCUS 24:13 {PAUSE}` pinned above the bottom bar (phone) or at the bottom of the rail (desktop). Tapping it opens `/timer`.
- Dashboard panel headers link to their full screens. Habit detail links to its heatmap in `STATS`. Planner tasks link to their subject in `TIMER`.
- Notification taps deep-link: a habit reminder opens `/habits` (Today tab), a task reminder opens that task's editor, a timer alert opens `/timer`.

### 19.7 First-run onboarding (once)
Five skippable steps in a full-screen flow, each a single `HudPanel.hero` with a step counter `STEP 2/5`:
1. `WELCOME`: the skull model, a one-line pitch, `{START}`.
2. `LOOK`: choose the theme (Dark/Light/System) and CRT intensity with a live preview.
3. `HABITS`: optionally pick starter habits from a short chip list (editable later).
4. `ATTENDANCE`: set off-days and the target percentage.
5. `NOTIFICATIONS`: explain, then request permission (Android 13+), with `{SKIP}`.
Finish with a rank-slam style `READY` flash that lands on the dashboard. The flow can be replayed from `CONFIG > ABOUT`.

### 19.8 Navigation map
```
BOOT ──> (first run) ONBOARDING ──> DASH
                                     │
  Desktop rail                       │   Phone bottom bar
  01 DASH ─────────────────────────────  DASH
  02 HABITS ── list / detail / new ────  HABITS
  03 PLAN ──── day / week / editor ────  PLAN
  04 ATTEND ── month / report ─────────  MORE ─┐
  05 TIMER ─── pomodoro / stopwatch ───  TIMER  ├─ ATTEND
                / countdown                      ├─ STATS
  06 STATS ─── overview / habits / ...           └─ CONFIG
  07 CONFIG ── categories ─────────────
```

### 19.9 Responsive rules between the two layouts
- Switch at width 840. When the window is resized across the breakpoint on desktop, keep the current route and scroll position and animate the shell change with a 240 ms cross-fade.
- Dashboard grid: 12 columns >= 1200, 8 columns 840 to 1199, 1 column below 840. Detail side panels become full-screen pushes below 840.
- Orientation on phone: landscape uses the same bottom bar, but the timer screen switches to a side-by-side layout (display left, controls right).
- Large text: if the system text scale is above 1.3, panels grow vertically rather than truncating, and no label is ever ellipsised without a tooltip or detail view.

---

## 20. Light mode specifics (so it looks designed, not inverted)

- Same chamfered shapes, brackets, ticks and dot texture (at 5% in dark brown `#2A1600`).
- Frames and text use the darkened light-mode tokens (section 2.2). Titles use dark orange `#B35F00`. Glow is replaced by a crisp 1 px offset outline.
- Background: the static low-poly paper pattern from 17.2.
- CRT layer: faint scanlines only (3% opacity, dark brown). No grain, sweep, flicker, vignette or bloom.
- 3D models render flat-shaded in 3 to 5 warm tones, no line-art mode.
- Charts: dark brown graticule at 15%, orange traces, no glow.
- Make sure every state (hover, focus, disabled, alarm) is visibly distinct in light mode too, and check contrast.

---

## 21. Acceptance checklist for the design (check at the end of Stage 2 and again at Stage 9)

- [ ] Every text element uses VCR OSD Mono, with no fallback font visible anywhere.
- [ ] No rounded corners and no soft drop shadows anywhere in the app.
- [ ] Every panel uses `HudPanel`, with the correct chamfer, dot texture, brackets, ticks and header.
- [ ] Only the colour jobs in section 2.2 are used, and red appears only for alarms.
- [ ] Dark mode background is pure `#000000` on all screens, including dialogs and sheets.
- [ ] CRT intensity Off / Low / Medium / Full all work, and light mode has only faint scanlines.
- [ ] Reduced motion disables grain, sweep, flicker, shake, idle motion and glitch (replaced by fades).
- [ ] The rank slam, glitch transition, number tick-up and completion shake all work and are interruptible.
- [ ] Navigation: the rail works on Windows, the bottom bar with MORE works on Android, the stacks and scroll positions are preserved between tabs, and the Android back behaviour matches section 19.5.
- [ ] The timer mini-bar appears on other screens while a timer is running.
- [ ] The layout is clean from 360 px to 4K with no overflow, and at 1.3x text scale.
- [ ] 60 fps in dark mode with the CRT layer on a mid-range phone, or an automatic one-step degrade.
- [ ] Both themes pass a contrast check for body text and key numbers.
