#!/bin/bash
# Runs on the CI emulator: install the APK, open it, tap where told, save screenshots and crash logs.
PKG=com.saviorfitlogger.saviorfit_native
mkdir -p out
adb install -r app-release.apk
adb logcat -c
adb shell am start -n $PKG/.MainActivity
sleep 20
adb exec-out screencap -p > out/s0.png
n=1
IFS=';' read -ra T <<< "$TAPS"
for t in "${T[@]}"; do
  [ -z "$t" ] && continue
  if [[ "$t" == text:* ]]; then
    timeout 20 adb shell input text "${t#text:}"
  elif [[ "$t" == key:* ]]; then
    timeout 20 adb shell input keyevent "${t#key:}"
  elif [[ "$t" == long:* ]]; then
    c=${t#long:}; x=${c%,*}; y=${c#*,}
    timeout 20 adb shell input swipe $x $y $x $y 1500
  elif [[ "$t" == swipe:* ]]; then
    timeout 20 adb shell input swipe ${t#swipe:} 
  elif [[ "$t" == wait:* ]]; then
    sleep "${t#wait:}"
  else
    x=${t%,*}; y=${t#*,}
    timeout 20 adb shell input tap $x $y
  fi
  sleep 4
  adb exec-out screencap -p > out/s$n.png
  n=$((n+1))
done
adb logcat -d -s AndroidRuntime:E DEBUG:F libc:F flutter:E > out/crash.txt
adb shell pidof $PKG > out/pid.txt || echo "APP NOT RUNNING" > out/pid.txt
adb logcat -d > out/full.txt
