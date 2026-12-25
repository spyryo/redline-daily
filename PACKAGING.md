# Packaging REDLINE DAILY

Version lives in `pubspec.yaml` (`version: 2.0.1+4`, name + build number) and
the HUD label in `lib/l10n/strings.dart` (`S.version`). Bump both together;
the build number must go up for every Play Store upload.

Before any release build: `flutter analyze` and `flutter test` must pass.

---

## App icon

A flat rising graph on azure, drawn by a script (small sizes are drawn on
their own, not scaled down). `lib/widgets/brand_mark.dart` is the same mark
inside the app: change both together.

```powershell
python tool/generate_app_icon.py
```

Needs Pillow on the dev machine only (not an app dependency). It
rewrites:

- `assets/app_icon/icon_1024.png`, `icon_foreground.png`, `icon_background.png`, `icon.ico`
- `windows/runner/resources/app_icon.ico` (16 to 256 px)
- `android/app/src/main/res/mipmap-*/ic_launcher.png` (legacy, 48 to 192 px)
- `android/app/src/main/res/mipmap-*/ic_launcher_foreground.png` + `mipmap-anydpi-v26/ic_launcher.xml` (adaptive and Android 13 themed icon)

---

## Windows

```powershell
flutter build windows --release
```

Output: `build\windows\x64\runner\Release\`. The whole folder is the app
(`redline_daily.exe` + `flutter_windows.dll` + plugin DLLs + `data\`). Copy
the folder, never the exe alone.

### Installer (Inno Setup 6)

1. Install Inno Setup 6 (https://jrsoftware.org/isinfo.php).
2. Build the app (above), then:

```powershell
& "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe" windows\installer\redline_daily.iss
```

Output: `build\installer\RedlineDaily-Setup-2.0.1.exe`. Per-user install
(no admin prompt), Start-menu shortcut, optional desktop shortcut, uninstaller.
Update `AppVersion` in the `.iss` when you bump the version. Keep `AppId`
unchanged forever, or upgrades install side by side.

### Portable zip (no installer)

```powershell
Compress-Archive build\windows\x64\runner\Release\* build\RedlineDaily-2.0.1-win64.zip -Force
```

### Windows notes

- Needs the Visual C++ 2015-2022 x64 redistributable. Most PCs have it; if
  the exe fails to start with a missing `MSVCP140.dll`/`VCRUNTIME140.dll`,
  install it from Microsoft.
- Unsigned builds trigger SmartScreen ("Windows protected your PC" > More
  info > Run anyway). A code-signing certificate removes this; sign both the
  exe and the setup with `signtool`.
- Reminders on Windows fire only while the app is running (toasts from the
  live process, next 24 h). Data is stored in the user's app-data folder and
  survives reinstall; the uninstaller does not delete it. The first launch
  of a new version copies the database into `backups\` beside it (last 3 kept).

---

## Android

### The release key

The permanent key lives in GitHub Actions secrets of this repository
(`ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`), with a backup on the
owner's PC. **Android only updates an app in place when the new APK has the
same application id (`com.redline.daily`) and the same key.** Lose the key and
every user has to start over in a new app. Never replace either.

v1.0.0 (`com.redline.redline_daily`) was signed with a throwaway key, so v2
installs beside it. Move data across with Gmail sync, then remove the old app.

### Build on GitHub

Actions > "Android APK" > Run workflow, on any branch: builds and signs the
APK, runs it on an emulator, and keeps it as a downloadable artifact. Pushing
a `v*` tag does the same and then attaches the APK to that release.

### Build locally (needs the Android SDK)

Create `android/key.properties` (git-ignored, never share it):

```
storePassword=<password>
keyPassword=<password>
keyAlias=redline
storeFile=<full path to redline-release.p12>
```

Without it the build is signed with your debug key: fine for trying things
out, but it cannot update an installed release.

```powershell
flutter build apk --release
flutter build appbundle --release
```

- APK (sideload / direct install): `build\app\outputs\flutter-apk\app-release.apk`
- AAB (Play Store upload): `build\app\outputs\bundle\release\app-release.aab`
- Smaller per-device APKs: `flutter build apk --release --split-per-abi`

Install on a connected phone: `flutter install --release` or
`adb install -r build\app\outputs\flutter-apk\app-release.apk`.

### Android notes

- Notifications: Android 13+ asks for permission at first launch. Reminders
  use inexact alarms, so no exact-alarm permission is needed; they may arrive
  a few minutes late in deep sleep.
- `RECEIVE_BOOT_COMPLETED` keeps scheduled reminders after a reboot.
- Play Store listing: data safety = no data collected or shared (the app is
  local-only); category Productivity.
- If the Play Console flags `VIBRATE`/`POST_NOTIFICATIONS`, they are used
  for timer alerts and reminders.

---

## Release checklist

- [ ] `flutter analyze` and `flutter test` pass
- [ ] Version bumped in `pubspec.yaml`, `S.version` and the `.iss`
- [ ] Icon regenerated if the mark changed
- [ ] Windows: release build launches, installer installs, uninstalls, upgrades over the old version
- [ ] Android: built by the workflow (release key), installs over the previous version with data kept
