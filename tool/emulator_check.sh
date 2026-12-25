#!/usr/bin/env bash
# Runs on CI inside a booted emulator: the signed APK starts, survives being
# installed over itself with its data, and the widgets draw and tick.
set -euo pipefail
APP=com.redline.daily
mkdir -p shots
adb shell settings put global hide_error_dialogs 1
adb logcat -c
adb install apk/*.apk
adb shell pm grant $APP android.permission.POST_NOTIFICATIONS
adb shell am start -W -n $APP/com.redline.redline_daily.MainActivity
sleep 25
adb exec-out screencap -p > shots/app.png
before=$(adb shell dumpsys package $APP | grep firstInstallTime)

# Update over it: Android must accept it and keep the first install.
adb install -r apk/*.apk
[ "$before" = "$(adb shell dumpsys package $APP | grep firstInstallTime)" ]
# A widget's START FOCUS opens the label question.
adb shell am start -W -n $APP/com.redline.redline_daily.MainActivity --es redline.action focus
sleep 20
adb exec-out screencap -p > shots/focus.png
adb shell dumpsys appwidget | grep -A2 "$APP" | head -40 || true
adb logcat -d > shots/logcat.txt
if grep -E "FATAL EXCEPTION|Unhandled Exception" shots/logcat.txt; then exit 1; fi

# Widgets, in a debug build (other key, so the release has to go first).
adb uninstall $APP
adb install build/app/outputs/apk/debug/app-debug.apk
adb install "$(find build -name '*androidTest*.apk' | head -1)"
adb shell am instrument -w $APP.test/androidx.test.runner.AndroidJUnitRunner | tee shots/widgets.txt
adb pull /sdcard/Android/data/$APP/files shots/widgets || true
grep -q "^OK (3 tests)" shots/widgets.txt
