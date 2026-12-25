# REDLINE DAILY

Offline-first habit tracker, daily/weekly planner, attendance tracker, and study timer across **Windows Desktop**, **Android**, and **Web (GitHub Pages)** — with optional **Gmail login + private Google Drive sync**.

---

## Features
- **Habits (`02 HABITS`):** HabitNow-style Today hero ring, interactive 7-day strip, quick templates, check/count/timed goals, streaks, swipe-to-complete, 12-week backfill heatmap.
- **Planner (`03 PLAN`):** Day list/hour-block grid, Week overview, visual date/time pickers, one-tap jump to Focus Timer.
- **Attendance (`04 ATTEND`):** Present/Absent/Excused/Holiday tracking, target % projection, calendar & weekly/monthly reports.
- **Study Timer (`05 TIMER`):** Pomodoro with quick duration presets, Stopwatch with laps, Exam Countdowns, subject tracking.
- **Themes (`07 CONFIG -> GENERAL`):** `DARK` (AMOLED CRT HUD), `SLATE` (calm modern dark with rounded cards + clean body font), `LIGHT`, and `GLASS`.
- **Compact Offline Storage:** Runs 100% offline by default (SQLite with `auto_vacuum = INCREMENTAL` + WAL limits on Desktop/Android; WASM SQLite + IndexedDB on Web). All progress is saved automatically to local SQLite and persists across restarts and updates.
- **Optional Gmail Sync:** Sign in with your Gmail account in **`07 CONFIG -> GENERAL -> SYNC`** to privately sync across Windows PC, Android, and Web via your own Google Drive hidden `appDataFolder` using last-write-wins + tombstone conflict resolution.
- **Zero Tracking & Zero Hardcoded Keys:** No analytics, no telemetry, no crash reporters, no third-party tracking servers, and no embedded API keys or secrets.

---

## Downloads

Grab the latest builds from the **GitHub Releases** page:
- **Windows PC Installer:** `RedlineDaily-Setup-2.0.1.exe` (per-user installer, preserves local progress on upgrade)
- **Android APK:** `RedlineDaily-2.0.1-android.apk` (direct sideload install)

---

## Deploying the Website to GitHub Pages

1. Push this folder to a GitHub repository (`main` or `master` branch).
2. In your GitHub repo, go to **Settings → Pages → Build and deployment → Source** and select **GitHub Actions**.
3. The included workflow [`.github/workflows/deploy-web.yml`](.github/workflows/deploy-web.yml) automatically builds `build/web` with the right `--base-href` and publishes it to `https://<username>.github.io/<repo-name>/`.
4. *(Optional)* Add `GOOGLE_WEB_CLIENT_ID` under **Settings → Secrets and variables → Actions** to pre-configure Gmail Sign-In for all web visitors.

To build the website locally:
```powershell
flutter build web --release
```

---

## Setting Up Gmail Login & Cross-Device Sync

All sync data is stored privately inside each user's own hidden Google Drive `appDataFolder` (`redline_daily_sync.json`) — no external backend server is needed.

1. Open [Google Cloud Console](https://console.cloud.google.com/) and create (or pick) a project.
2. Go to **APIs & Services → Library** and enable **Google Drive API**.
3. Go to **APIs & Services → OAuth consent screen**:
   - Choose **External**, fill in app name (`REDLINE DAILY`), add scope `https://www.googleapis.com/auth/drive.appdata`, and add your Gmail address under **Test users** (or publish).
4. Create OAuth 2.0 Client IDs under **APIs & Services → Credentials**:
   - **For Web (GitHub Pages & localhost):** Create a **Web application** client ID and add your origins under *Authorized JavaScript origins*:
     - `http://localhost:8080` (for local testing)
     - `https://<your-github-username>.github.io` (for GitHub Pages)
   - **For Windows Desktop & Android:** Create a **Desktop app** client ID (loopback redirect `http://127.0.0.1` is supported automatically).
5. In the app, open **`07 CONFIG -> GENERAL -> SYNC -> SETUP`**, paste your Client ID (or the entire downloaded Google OAuth JSON file), and tap **`SAVE & SIGN IN`**.
   - Alternatively, bake them in at build time:
     ```powershell
     flutter build web --release --dart-define=GOOGLE_WEB_CLIENT_ID=<web-client-id>
     flutter build windows --release --dart-define=GOOGLE_DESKTOP_CLIENT_ID=<desktop-id> --dart-define=GOOGLE_DESKTOP_CLIENT_SECRET=<desktop-secret>
     ```

---

## License

Licensed under the [MIT License](LICENSE).

---

## Development & Tests
```powershell
dart analyze
flutter test --exclude-tags snapshot
```

---

## Credits

- Font: VCR OSD Mono by Riciery Leal (MrManet), listed as "100% Free" on [DaFont](https://www.dafont.com/vcr-osd-mono.font).
- The sea behind the Azure theme is drawn by `tool/draw_sea.py`.
