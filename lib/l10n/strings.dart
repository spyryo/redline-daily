enum PeriodWord {
  week('WEEK'),
  month('MONTH');

  const PeriodWord(this.word);
  final String word;
}

/// All user-facing text. Kept in one place for later translation.
abstract final class S {
  static const appName = 'REDLINE DAILY';
  static const showcaseCaption = 'SYSTEM // THEME // SHOWCASE';
  static const themeDark = 'DARK';
  static const themeLight = 'LIGHT';
  static const crtLabel = 'CRT GLOW';
  static const crtOff = 'OFF';
  static const crtLow = 'LOW';
  static const crtMed = 'MED';
  static const crtFull = 'FULL';

  static const typeScale = 'TYPE // SCALE';
  static const colours = 'COLOUR // JOBS';
  static const buttons = 'CONTROLS // BUTTONS';
  static const inputs = 'CONTROLS // INPUTS';
  static const progress = 'READOUT // PROGRESS';
  static const panels = 'PANEL // VARIANTS';
  static const glyphs = 'FONT // GLYPHS';

  static const primary = 'EXECUTE';
  static const secondary = 'CANCEL';
  static const danger = 'PURGE';
  static const disabled = 'LOCKED';
  static const holdToDelete = 'HOLD TO DELETE';
  static const openDialog = 'OPEN DIALOG';
  static const showToast = 'SHOW TOAST';

  static const habitName = 'HABIT NAME';
  static const habitNameHint = 'e.g. Drink water';
  static const errorRequired = 'NAME REQUIRED';
  static const toggleSound = 'SOUND';
  static const checkHabit = 'GYM';
  static const countLabel = 'WATER';
  static const sliderLabel = 'VOLUME';
  static const segDay = 'DAY';
  static const segWeek = 'WEEK';
  static const segMonth = 'MONTH';
  static const chipDaily = 'DAILY';
  static const chipMwf = 'MON WED FRI';
  static const chip3w = '3/WEEK';

  static const doneLabel = 'DONE';
  static const attendanceLow = 'ATTENDANCE 68.0% // BELOW TARGET';
  static const loading = 'LOADING...';

  static const panelStandard = 'HABITS // TODAY';
  static const panelHero = 'RANK';
  static const panelAlarm = 'STREAK BROKEN';
  static const panelFlat = 'SUB-BOX // FLAT';
  static const heroScore = 'SCORE 72  //  NEXT: S AT 80';
  static const alarmBody = 'READ 30 MIN MISSED 2 DAYS';
  static const flatBody = 'FLAT PANELS SIT INSIDE OTHER PANELS.';

  static const dialogTitle = 'DELETE HABIT?';
  static const dialogBody = 'GYM WILL BE MOVED TO THE TRASH. HISTORY IS KEPT.';
  static const confirm = 'CONFIRM';
  static const habitLogged = 'HABIT LOGGED';
  static const undo = 'UNDO';
  static const glyphNote =
      'ALL ASCII PRESENT. MISSING: BULLET, BOX-DRAWING, MIDDOT, TIMES, DIVIDE. '
      'THOSE SHAPES ARE DRAWN IN CODE.';

  // ---- Stage 2: shell ----
  static const version = 'v2.1.0';
  static const localOnly = 'LOCAL ONLY';
  static const navDash = 'DASH';
  static const navHabits = 'HABITS';
  static const navPlan = 'PLAN';
  static const navAttend = 'ATTEND';
  static const navTimer = 'TIMER';
  static const navStats = 'STATS';
  static const navConfig = 'CONFIG';
  static const navMore = 'MORE';
  static const collapseRail = 'COLLAPSE RAIL';
  static const expandRail = 'EXPAND RAIL';
  static const pressBackAgain = 'PRESS BACK AGAIN TO EXIT';
  static const tickerIdle =
      'STREAK -- // NEXT -- // TIMER IDLE // RANK -- // SYNC LOCAL ONLY';
  static const channelOffline = 'CHANNEL OFFLINE';
  static String channelArrives(String stage) => 'MODULE ARRIVES IN $stage';
  static const captionDash = 'DASH // TODAY // OVERVIEW';
  static const captionHabits = 'HABITS // TODAY // MODE';
  static const captionPlan = 'PLAN // DAY';
  static const captionAttend = 'ATTEND // MONTH';
  static const captionTimer = 'TIMER // FOCUS';
  static const captionStats = 'STATS // OVERVIEW';
  static const captionConfig = 'CONFIG // DISPLAY';

  static const display = 'DISPLAY';
  static const themeLabel = 'THEME';
  static const themeSystem = 'SYSTEM';
  static const themeGlass = 'AZURE';
  static const themeSlate = 'SLATE';
  static const cleanFont = 'READABLE BODY';
  static const cleanFontHint =
      'USE CLEAN SYSTEM FONT FOR HABIT NAMES AND NOTES.';
  static const crtIntensity = 'CRT INTENSITY';
  static const reducedMotion = 'REDUCED MOTION';
  static const reducedMotionHint =
      'STOPS GRAIN, SWEEP, FLICKER, DRIFT AND GLITCH.';
  static const sync = 'SYNC';
  static const frameRate = 'FRAME RATE';
  static String degraded(String level) =>
      'CRT STEPPED DOWN TO $level: FRAMES DROPPED';
  static const showcaseTitle = 'WIDGET // SHOWCASE';

  // ---- Stage 3: data ----
  static const data = 'DATA';
  static const exportData = 'EXPORT JSON';
  static const importData = 'IMPORT JSON';
  static const dataHint =
      'FULL BACKUP INCLUDING DELETED RECORDS. IMPORT MERGES: NEWER WINS.';
  static const exportDone = 'EXPORT SAVED';
  static const exportFailed = 'EXPORT FAILED';
  static String importDone(int ins, int upd, int skip) =>
      'IMPORT OK: $ins NEW / $upd UPDATED / $skip KEPT';
  static const importFailed = 'IMPORT FAILED';
  static const jsonFiles = 'JSON';
  static const syncDisabled = 'SIGN IN WITH GOOGLE';
  static const comingSoon = 'COMING SOON';
  static const dbError = 'DATABASE FAILED TO OPEN';

  // ---- Stage 4: habits ----
  static const tabToday = 'TODAY';
  static const tabAll = 'ALL';
  static const tabArchive = 'ARCHIVE';
  static const newHabit = '+ NEW HABIT';
  static const editHabit = 'EDIT HABIT';
  static const habitsToday = 'HABITS // TODAY';
  static const habitsAll = 'HABITS // ALL';
  static const habitsArchive = 'HABITS // ARCHIVE';
  static const done = 'DONE';
  static const noHabits = 'NO HABITS LOADED';
  static const noneDue = 'NOTHING DUE TODAY';
  static const archiveEmpty = 'ARCHIVE EMPTY';
  static const habitLoggedToast = 'HABIT LOGGED';
  static const habitDeleted = 'HABIT DELETED';
  static const habitArchived = 'HABIT ARCHIVED';
  static const habitRestored = 'HABIT RESTORED';
  static const habitSaved = 'HABIT SAVED';
  static const flame = 'FLAME';
  static const fieldName = 'NAME';
  static const fieldIcon = 'ICON';
  static const fieldAccent = 'ACCENT';
  static const fieldRepeat = 'REPEAT';
  static const fieldGoal = 'GOAL';
  static const fieldTarget = 'TARGET';
  static const fieldMinutes = 'MINUTES PER DAY';
  static const fieldPerDay = 'PER DAY';
  static const fieldReminder = 'REMINDERS';
  static const fieldReminderHint = 'HH:MM, EMPTY = OFF';
  static const fieldStart = 'START DATE';
  static const fieldNote = 'NOTE';
  static const repDaily = 'DAILY';
  static const repDays = 'DAYS';
  static const repWeekly = 'X/WEEK';
  static const repDates = 'DATES';
  static const repMonthly = 'X/MONTH';
  static const timesPerWeek = 'TIMES PER WEEK';
  static const timesPerMonth = 'TIMES PER MONTH';
  static const goalCheck = 'CHECK';
  static const goalCount = 'COUNT';
  static const goalTimed = 'TIMED';
  static const save = 'SAVE';
  static const cancel = 'CANCEL';
  static const edit = 'EDIT';
  static const archive = 'ARCHIVE';
  static const restore = 'RESTORE';
  static const delete = 'DELETE';
  static const back = 'BACK';
  static const errName = 'NAME REQUIRED';
  static const errDays = 'PICK AT LEAST ONE';
  static const errTime = 'USE HH:MM (00:00 TO 23:59)';
  static const discardTitle = 'DISCARD CHANGES?';
  static const discardBody = 'UNSAVED EDITS WILL BE LOST.';
  static const discard = 'DISCARD';
  static const keepEditing = 'KEEP EDITING';
  static const deleteTitle = 'DELETE HABIT?';
  static String deleteBody(String name) =>
      '$name AND ITS HISTORY WILL BE REMOVED. UNDO IS AVAILABLE FOR A MOMENT.';
  static const streak = 'STREAK';
  static const current = 'CURRENT';
  static const best = 'BEST';
  static const rate = 'COMPLETION';
  static const history = 'HISTORY';
  static const heatmap = 'LAST 12 WEEKS';
  static const backfillHint = 'TAP A DAY TO MARK OR UNMARK IT.';
  static String backfillLimit(int d) => 'EDITABLE: LAST $d DAYS';
  static const startTimer = 'START';
  static const stopTimer = 'STOP';
  static const plus5 = '+5M';
  static const selectHabit = 'SELECT A HABIT';
  static String minutesShort(int m) => '${m}M';
  static const unitD = 'D';

  // ---- Stage 4: attendance ----
  static const attendToday = 'ATTEND // TODAY';
  static const attendOverall = 'ATTEND // OVERALL';
  static const attendMonth = 'ATTEND // MONTH';
  static const attendReport = 'ATTEND // REPORT';
  static const present = 'PRESENT';
  static const absent = 'ABSENT';
  static const excused = 'EXCUSED';
  static const holiday = 'HOLIDAY';
  static const clearDay = 'CLEAR';
  static const offDay = 'OFF-DAY';
  static const formula = 'PRESENT / (PRESENT + ABSENT)';
  static String target(int p) => 'TARGET $p%';
  static String canMiss(int n) => 'CAN MISS $n MORE ${n == 1 ? 'DAY' : 'DAYS'}';
  static String needInARow(int n) => 'NEED $n PRESENT IN A ROW';
  static const targetUnreachable = 'TARGET UNREACHABLE';
  static const noAttendance = 'NO DAYS COUNTED YET';
  static const weekly = 'WEEKLY';
  static const monthly = 'MONTHLY';
  static String countsLine(int p, int a, int e, int h) =>
      'P $p  A $a  E $e  H $h';
  static const todayIsOff = 'TODAY IS AN OFF-DAY';

  // ---- Stage 4: settings ----
  static const shake = 'SCREEN SHAKE';
  static const shakeOff = 'OFF';
  static const shakeLow = 'LOW';
  static const shakeHigh = 'HIGH';
  static const audio = 'AUDIO';
  static const soundFx = 'SOUND EFFECTS';
  static const volume = 'VOLUME';
  static const habitsCat = 'HABITS';
  static const weekStart = 'WEEK STARTS';
  static const backfillDays = 'BACKFILL LIMIT (DAYS)';
  static const attendanceCat = 'ATTENDANCE';
  static const offDays = 'OFF-DAYS';
  static const targetPercent = 'TARGET %';

  // ---- Stage 5: planner ----
  static const planToday = 'TODAY';
  static const viewDay = 'DAY';
  static const viewWeek = 'WEEK';
  static const viewGrid = 'GRID';
  static const viewList = 'LIST';
  static const quickAddHint = 'TYPE A TASK, PRESS ENTER';
  static const quickAddLabel = 'QUICK ADD';
  static const carriedOver = 'CARRIED OVER';
  static const groupToday = 'TODAY';
  static const groupDay = 'TASKS';
  static const groupDone = 'DONE';
  static const unscheduled = 'UNSCHEDULED';
  static const unscheduledHint = 'DRAG ONTO THE GRID TO SCHEDULE';
  static const noTasks = 'NO TASKS LOADED';
  static const dayClear = 'DAY CLEAR';
  static const newTask = '+ NEW TASK';
  static const editTask = 'EDIT TASK';
  static const taskDone = 'TASK DONE';
  static const taskSaved = 'TASK SAVED';
  static const taskDeleted = 'TASK DELETED';
  static const taskMoved = 'TASK MOVED';
  static const fieldTitle = 'TITLE';
  static const fieldDate = 'DATE';
  static const fieldStartTime = 'START';
  static const fieldEndTime = 'END';
  static const fieldTimeHint = 'HH:MM, EMPTY = UNSCHEDULED';
  static const fieldPriority = 'PRIORITY';
  static const fieldSubject = 'SUBJECT';
  static const noSubject = 'NONE';
  static const errTitle = 'TITLE REQUIRED';
  static const errEnd = 'END MUST BE AFTER START';
  static const errNeedsStart = 'SET A START TIME FIRST';
  static const moveToDay = 'MOVE TO DAY';
  static const deleteTaskTitle = 'DELETE TASK?';
  static String deleteTaskBody(String t) =>
      '$t WILL BE REMOVED. UNDO IS AVAILABLE FOR A MOMENT.';
  static const planDay = 'PLAN // DAY';
  static const planWeek = 'PLAN // WEEK';
  static const now = 'NOW';

  // ---- Stage 6: timer ----
  static const modePomodoro = 'FOCUS';
  static const modeStopwatch = 'STOPWATCH';
  static const modeCountdown = 'COUNTDOWN';
  static const stopwatch = 'STOPWATCH';
  static const focus = 'FOCUS';
  static const shortBreak = 'SHORT BREAK';
  static const longBreak = 'LONG BREAK';
  static const start = 'START';
  static const pause = 'PAUSE';
  static const resume = 'RESUME';
  static const reset = 'RESET';
  static const skip = 'SKIP';
  static const lap = 'LAP';
  static const stopSave = 'STOP & SAVE';
  static const pickSubject = 'PICK A SUBJECT TO START';
  static const addSubject = '+ SUBJECT';
  static const newSubject = 'NEW SUBJECT';
  static const subjectName = 'SUBJECT NAME';
  static const subjectNameHint = 'e.g. Maths';
  static const subjectSaved = 'SUBJECT ADDED';
  static const focusComplete = 'FOCUS COMPLETE';
  static const focusCompleteBody = 'SESSION LOGGED. TAKE A BREAK.';
  static const breakOver = 'BREAK OVER';
  static const breakOverBody = 'BACK TO FOCUS.';
  static const sessionSaved = 'SESSION SAVED';
  static const sessionTooShort = 'UNDER 10 SECONDS: NOT SAVED';
  static const timerToday = 'TIMER // TODAY';
  static const timerLog = 'SESSION // LOG';
  static const timerSettings = 'POMODORO // SETUP';
  static const focusMin = 'FOCUS MIN';
  static const shortMin = 'SHORT BREAK MIN';
  static const longMin = 'LONG BREAK MIN';
  static const cycles = 'ROUNDS BEFORE LONG';
  static const autoAdvance = 'AUTO-START NEXT';
  static const weeklyTarget = 'WEEKLY FOCUS TARGET (MIN)';
  static const totalFocus = 'FOCUSED';
  static const sessions = 'SESSIONS';
  static const noSessions = 'NO SESSIONS YET. PRESS START.';
  static const rangeDay = 'DAY';
  static const rangeWeek = 'WEEK';
  static const rangeMonth = 'MONTH';
  static const resetHint = 'RESET DISCARDS THE CURRENT ROUND';
  static const switchModeTitle = 'STOP THE TIMER?';
  static const switchModeBody = 'SWITCHING MODE DISCARDS THE RUNNING ROUND.';
  static const switchMode = 'SWITCH';
  static String laps(int n) => 'LAPS $n';
  static const deleteSession = 'DELETE SESSION';
  static const setup = 'SETUP';
  static String tickerTimer(String phase, String clock) =>
      'TIMER $phase $clock';

  static const labelTitle = 'WHAT ARE YOU WORKING ON?';
  static const labelField = 'LABEL';
  static const labelHint = 'e.g. Maths, gym plan, reading';
  static const labelRecent = 'RECENT // TAP TO START';
  static const labelNeeded = 'GIVE IT A LABEL FIRST';
  static const startFocusLong = 'START FOCUS';
  static const focusWeek = 'FOCUS // THIS WEEK';
  static const focusLog = 'FOCUS // LOG';
  static const noFocusYet = 'NOTHING YET THIS WEEK. PRESS START.';
  static const showAll = 'SHOW ALL';
  static const showLess = 'SHOW LESS';
  static String ofTarget(String t) => 'OF $t TARGET';
  static String plusXp(int xp) => '+$xp XP';

  // ---- Stage 6: countdown ----
  static const targetsTitle = 'COUNTDOWN // TARGETS';
  static const newTarget = '+ NEW TARGET';
  static const editTarget = 'EDIT TARGET';
  static const targetName = 'TARGET NAME';
  static const targetNameHint = 'e.g. Physics exam';
  static const targetTime = 'TIME (HH:MM)';
  static const noTargets = 'NO TARGETS SET';
  static const targetDone = 'PASSED';
  static const statusCalm = 'CALM';
  static const statusWarning = 'UNDER 7 DAYS';
  static const statusCritical = 'UNDER 48 HOURS';
  static const deleteTarget = 'DELETE TARGET';
  static const daysShort = 'D';

  // ---- Stage 7: stats, rank, dashboard ----
  static const tabOverview = 'OVERVIEW';
  static const tabHabits = 'HABITS';
  static const tabStudy = 'FOCUS';
  static const tabAttendance = 'ATTENDANCE';
  static const tabRank = 'RANK';
  static const rank = 'RANK';
  static const score = 'SCORE';
  static String nextRank(String r, int at) => 'NEXT: $r AT $at';
  static const maxRank = 'MAX RANK';
  static String rankUp(String r) => 'RANK UP: $r';
  static String rankDown(String r) => 'RANK DOWN: $r';
  static const heatmapYear = 'HEATMAP // 52 WEEKS';
  static const thisVsLast = 'THIS WEEK VS LAST // COMPLETION %';
  static const thisWeek = 'THIS WEEK';
  static const lastWeek = 'LAST WEEK';
  static const streaks = 'STREAKS';
  static const streakHistory = 'STREAK // HISTORY';
  static const noStreaks =
      'NO STREAKS YET. COMPLETE EVERY DUE HABIT FOR 2+ DAYS.';
  static const totals = 'TOTALS';
  static const habitsDone = 'HABITS DONE';
  static const tasksDone = 'TASKS DONE';
  static const studyHours = 'STUDY HOURS';
  static const pickHabit = 'HABIT';
  static const habitCompletion = 'WEEKLY COMPLETION %';
  static const habitRanking = 'HABITS // BY COMPLETION 30D';
  static const minutesPerDay = 'FOCUS // LAST 14 DAYS';
  static const perSubject30 = 'FOCUS // BY LABEL 30D';
  static const pomodoros = 'POMODOROS 30D';
  static const attendWeekly = 'ATTEND // WEEKLY %';
  static const attendMonthly = 'ATTEND // MONTHLY %';
  static const scoreHistory = 'SCORE // HISTORY';
  static const rankLog = 'RANK // CHANGES';
  static const noRankHistory = 'HISTORY BUILDS UP ONE SNAPSHOT PER DAY.';
  static const scoreParts = 'SCORE // PARTS';
  static const dashHabits = 'TODAY // HABITS';
  static const dashAttendance = 'ATTENDANCE';
  static const dashNextUp = 'NEXT UP // PLANNER';
  static const dashTimer = 'TIMER';
  static const dashStreak = 'STREAK';
  static const dashWeek = 'WEEK STRIP';
  static const markToday = 'MARK TODAY:';
  static const allClear = 'ALL CLEAR';
  static const nothingPlanned = 'NOTHING PLANNED';
  static const timerIdle = 'IDLE';
  static const openTimer = 'OPEN TIMER';
  static const overall = 'OVERALL';
  static const needLabel = 'NEED IN A ROW';
  static const canMissLabel = 'CAN STILL MISS';

  // v2: levels, week, reports, recaps, widgets.
  static String level(int n) => 'LEVEL $n';
  static String xpOf(int a, int b) => '$a / $b XP';
  static const statConsistency7 = 'THIS WEEK';
  static const statConsistency30 = 'THIS MONTH';
  static const statStreak = 'STREAK';
  static const statFocus = 'FOCUS';
  static const statAttend = 'ATTENDANCE';
  static const statBars = 'RANK // STATS';
  static const levelTitle = 'LEVEL // XP';
  static const xpRules = 'HABIT +10  //  FOCUS MINUTE +1  //  PRESENT DAY +5';
  static const dashToday = 'TODAY';
  static const dashFocus = 'FOCUS';
  static const dashWeekTitle = 'WEEK // DONE % + ATTENDANCE';
  static const focusToday = 'TODAY';
  static const attendanceFor = 'ATTENDANCE';
  static const streakCurve = 'STREAK // DAYS IN A ROW';
  static const tabReport = 'REPORT';
  static const reportTitle = 'REPORT';
  static const recapWeek = 'WEEKLY RECAP';
  static const recapMonth = 'MONTHLY RECAP';
  static const saveStory = 'SAVE FOR STORIES';
  static const shareStory = 'SHARE';
  static const storySaved = 'STORY IMAGE SAVED';
  static const storyFailed = 'COULD NOT SAVE THE IMAGE';
  static const close = 'CLOSE';
  static const previous = 'PREVIOUS';
  static const next = 'NEXT';
  static const goalsHit = 'GOALS HIT';
  static const focused = 'FOCUSED';
  static const bestStreak = 'BEST STREAK';
  static const topFocus = 'TOP FOCUS';
  static const attended = 'ATTENDED';
  static const emptyPeriod = 'NOTHING LOGGED IN THIS PERIOD.';
  static String vsLast(PeriodWord p) => 'VS LAST ${p.word}';
  static const recapWeekReady = 'WEEKLY RECAP IS READY';
  static const recapMonthReady = 'MONTHLY RECAP IS READY';
  static const recapBody = 'SEE HOW YOU DID AND SAVE IT FOR STORIES.';
  static const notifyRecaps = 'RECAPS';
  static const notifyRecapsHint = 'SUNDAY EVENING AND THE 1ST OF THE MONTH';
  static const widgetMode = 'DESKTOP WIDGET';
  static const widgetExit = 'OPEN FULL APP';

  // Stage 9: reminders, notifications, errors.
  static const fieldRemindersHint = 'HH:MM, COMMA FOR MORE. EMPTY = OFF';
  static const errTimes = 'USE HH:MM, SEPARATE TIMES WITH COMMAS';
  static const reminderHabit = 'HABIT DUE';
  static const reminderTask = 'TASK DUE';
  static const reminderSummary = 'TODAY // PLAN';
  static String reminderSummaryBody(int habits, int tasks) =>
      '$habits HABITS, $tasks TASKS ON DECK';
  static const reminderNudge = 'STREAK AT RISK';
  static String reminderNudgeBody(List<String> names) => names.length <= 2
      ? '${names.join(', ')} NOT DONE YET'
      : '${names.take(2).join(', ')} +${names.length - 2} NOT DONE YET';
  static const actionSnooze = 'SNOOZE 10M';
  static const actionDone = 'DONE';
  static const notifications = 'NOTIFICATIONS';
  static const notifyHabits = 'HABIT REMINDERS';
  static const notifyHint = 'TIMES ARE SET PER HABIT IN ITS EDITOR';
  static const notifyTasks = 'TASK REMINDERS';
  static const notifyTimer = 'TIMER ALERTS';
  static const notifySummary = 'MORNING PLAN';
  static const notifySummaryHint = 'WHAT IS DUE TODAY, ONCE A DAY';
  static const notifyNudge = 'STREAK AT RISK';
  static const notifyNudgeHint = 'EVENING WARNING IF A STREAK IS UNDONE';
  static const notifyAndroidNote =
      'ANDROID MAY DELAY REMINDERS A FEW MINUTES IN BATTERY SAVER.';
  static const notifyWindowsNote =
      'WINDOWS SHOWS REMINDERS WHILE REDLINE IS RUNNING OR MINIMISED.';
  static const about = 'ABOUT';
  static const aboutBody =
      'OFFLINE HABIT, PLANNER AND STUDY TRACKER. NO ACCOUNT, NO CLOUD.';
  static const todayProgress = 'TODAY // PROGRESS';
  static const leftToday = 'LEFT TODAY';
  static const errLoadTitle = 'LOAD FAILED';
  static const errLoadBody = 'THE DATA COULD NOT BE READ. TRY AGAIN.';
  static const retry = 'RETRY';

  // Stage 9: settings search, preview, reset.
  static const searchSettings = 'SEARCH SETTINGS';
  static const searchSettingsHint = 'TYPE TO FILTER, e.g. CRT, SOUND, TIMER';
  static const noSettingsMatch = 'NO SETTING MATCHES';
  static const clearSearch = 'CLEAR';
  static const preview = 'PREVIEW';
  static const previewHint = 'TAP A SCREEN TO USE THAT THEME';
  static const previewSample = 'HABITS DONE';
  static const previewLive = 'LIVE';
  static const previewAlarm = 'ALARM';
  static const resetSettings = 'RESET SETTINGS';
  static const resetSettingsHint =
      'DISPLAY, SOUND, TIMER, REMINDERS BACK TO DEFAULTS. DATA STAYS.';
  static const resetSettingsBody =
      'EVERY SETTING GOES BACK TO ITS DEFAULT. HABITS, TASKS AND HISTORY ARE KEPT.';
  static const resetDone = 'SETTINGS RESET';
  static const wipeData = 'WIPE DATA';
  static const wipeDataHint =
      'DELETES ALL HABITS, TASKS, STUDY AND ATTENDANCE. CANNOT BE UNDONE.';
  static const wipeDataBody =
      'ALL HABITS, ENTRIES, TASKS, STUDY SESSIONS, TARGETS, ATTENDANCE AND RANK HISTORY ON THIS DEVICE WILL BE DELETED. THIS CANNOT BE UNDONE. EXPORT A BACKUP FIRST IF YOU MAY WANT IT BACK.';
  static const wipeDone = 'DATA WIPED';
  static const wipeFailed = 'WIPE FAILED';
  static const holdToConfirm = 'HOLD TO CONFIRM';

  // Stage 9: empty and error states.
  static const showDetails = 'DETAILS';
  static const hideDetails = 'HIDE DETAILS';
  static const noHabitsHint = 'ADD ONE HABIT. SMALL BEATS NOTHING.';
  static const archiveEmptyHint = 'ARCHIVED HABITS KEEP THEIR HISTORY HERE.';
  static const noTasksHint = 'TYPE A TASK ABOVE AND PRESS ENTER, OR:';
  static const noTargetsHint = 'SET AN EXAM DATE TO START THE COUNTDOWN.';
  static const noStatsHint = 'STATS FILL IN AS YOU LOG HABITS.';
  static const openHabits = 'OPEN HABITS';

  // Phase 1: HabitNow + Regain UX upgrades
  static const templates = 'QUICK TEMPLATES';
  static const quickPresets = 'QUICK PRESETS';
  static const pickTime = 'PICK TIME';
  static const pickDate = 'PICK DATE';
  static const clearTime = 'CLEAR';
  static const addReminder = '+ REMINDER';
  static const startFocus = 'FOCUS';
  static const jumpToday = 'JUMP TO TODAY';
  static const quickSubjects = 'QUICK START SUBJECT';
  static const swipeDoneHint = 'SWIPE RIGHT TO COMPLETE';

  // Phase 2: Web, Gmail Sync, and Compact Offline Storage
  static const signInGmail = 'GMAIL SIGN IN';
  static const saveAndSignIn = 'SAVE & SIGN IN';
  static const signOutSync = 'SIGN OUT';
  static const syncNow = 'SYNC NOW';
  static const syncAuto = 'AUTO-SYNC';
  static const syncAutoHint = 'SYNC AUTOMATICALLY ACROSS PC, PHONE & WEB.';
  static const syncSynced = 'CONNECTED';
  static const syncSyncing = 'SYNCING...';
  static const syncError = 'SYNC ISSUE';
  static const syncOfflineHint =
      'SIGN IN WITH GMAIL TO SYNC PROGRESS ACROSS PC AND PHONE. OFFLINE BY DEFAULT.';
  static const syncConnectedHint =
      'SYNCED PRIVATELY IN YOUR GOOGLE DRIVE APP DATA.';
  static const syncConfigToggle = 'SETUP';
  static const syncClientId = 'CLIENT ID OR CREDENTIALS JSON';
  static const syncClientIdHint = 'Paste Client ID or downloaded Google JSON';
  static const syncClientSecret = 'CLIENT SECRET (OPTIONAL)';
  static const syncClientSecretHint = 'Auto-filled if you paste JSON above';
  static const syncConfigSaved = 'SYNC SETUP SAVED';
  static const syncSetupGuide =
      '1. GOOGLE CLOUD CONSOLE -> ENABLE GOOGLE DRIVE API\n'
      '2. CREDENTIALS -> CREATE OAUTH CLIENT ID (DESKTOP APP)\n'
      '3. PASTE THE CLIENT ID OR DOWNLOADED JSON BELOW.';
  static const settingsTabGeneral = 'GENERAL';
  static const settingsTabTracking = 'TRACKING';
  static const settingsTabAlerts = 'ALERTS';
  static const settingsTabMore = 'MORE';
  static const settingsEffects = 'EFFECTS';
  static const optimizeStorage = 'OPTIMIZE STORAGE';
  static String storageCompactDone(int removed, String freed) =>
      'COMPACTED: $removed OLD RECORDS PURGED ($freed FREED)';
  static String storageSummary(String size, int active, int deleted) =>
      'LOCAL STORAGE: $size  //  $active ACTIVE  //  $deleted TRASH';

  // ------------------------------------------------- plans and training ---
  static const skipAll = 'SKIP ALL';
  static const unskip = 'BRING BACK';
  static const groupSkipped = 'SKIPPED';
  static String tasksSkipped(int n) => n == 1 ? 'TASK SKIPPED' : '$n SKIPPED';
  static const undoDone = 'NOT DONE';
  static const fieldEnd = 'LAST DAY';
  static const noEnd = 'NO END';
  static const clearEnd = 'CLEAR';
  static const errHabitEnd = 'LAST DAY IS BEFORE THE START';
  static String endedOn(String d) => 'ENDED $d';
  static String endsOn(String d) => 'UNTIL $d';

  static const plansTitle = 'IMPORTED PLANS';
  static String planCounts(int habits, int tasks, int done) =>
      '$habits HABITS  //  $tasks TASKS, $done DONE';
  static const removePlan = 'REMOVE PLAN';
  static const removePlanTitle = 'REMOVE THIS PLAN?';
  static String removePlanBody(String name) =>
      '$name goes away with its habits, tasks and dates, and everything '
      'ticked in them. The rest of your data stays.';
  static const planRemoved = 'PLAN REMOVED';
  static const setLastDay = 'SET LAST DAY';
  static const planEndTitle = 'STOP ITS HABITS TOO?';
  static String planEndBody(String day) =>
      'The last task of this plan is on $day. Its habits have no last day, '
      'so they would keep going and count against your rank.';
  static String planEndYes(String day) => 'STOP ON $day';
  static const planEndNo = 'KEEP GOING';
  static const planEndSet = 'LAST DAY SET';

  static const startWorkout = 'START WORKOUT';
  static const resumeWorkout = 'BACK TO WORKOUT';
  static const workoutNext = 'NEXT';
  static const workoutLast = 'LAST STEP';
  static const workoutLeft = 'LEFT';
  static const nextStep = 'NEXT STEP';
  static const stepBack = 'STEP BACK';
  static const endWorkout = 'END';
  static const endWorkoutTitle = 'END THIS WORKOUT?';
  static const endWorkoutBody = 'Finish it and log the time so far, or throw it away.';
  static const keepRiding = 'KEEP GOING';
  static const finishWorkout = 'FINISH';
  static const discardWorkout = 'THROW AWAY';
  static const workoutDone = 'WORKOUT DONE';
  static const howHard = 'HOW HARD WAS IT?';
  static const howHardHint = '1 = NOTHING   10 = EVERYTHING';
  static const moreNumbers = 'HEART RATE, SPEED...';
  static const saveWorkout = 'SAVE';
  static String workoutSteps(int n, int min) => '$min MIN  //  $n STEPS';

  static const tabBody = 'BODY';
  static const checkIn = 'CHECK-IN';
  static const checkInAsk = 'SLEEP, SORENESS, WEIGHT...';
  static const logNumbers = 'LOG';
  static const lessNumbers = 'LESS';
  static const allNumbers = 'MORE';
  static const numbersSaved = 'NUMBERS SAVED';
  static const thresholdHint =
      'THRESHOLD HR: 95% OF YOUR AVERAGE IN A 20 MIN TEST. '
      'SETS THE HEART-RATE RANGES IN WORKOUTS.';
  static String numberRange(String a, String b) => '$a TO $b';
  static const noNumbers = 'NO NUMBERS YET';
  static const noNumbersHint = 'LOG SLEEP, SORENESS OR WEIGHT TO SEE THEM HERE.';
  static String since(String change, String day) => '$change SINCE $day';
}
