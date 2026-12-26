#!/usr/bin/env bash
# Prueba de arranque: instala un APK en el emulador ya prendido, lo abre dos
# veces y falla si la app se cierra. Existe porque la 488 pasó todos los tests
# y no abría: R8 había quitado un constructor que solo se usa en release.
#
# Uso: arranque_android.sh <apk nuevo> [apk viejo para probar la actualización]
set -euo pipefail
NUEVO="$1"; VIEJO="${2:-}"; PKG=dev.matix.matix; ACT="$PKG/.MainActivity"

falla() {
  echo "::error::$1"
  adb logcat -b crash -d | grep -vE '^-+ beginning' | head -60 || true
  exit 1
}

abrir() { # $1 = nombre del paso
  adb logcat -b crash -c || true
  adb shell am start -W -n "$ACT" >/dev/null
  sleep 25
  adb exec-out screencap -p > "arranque-$1.png" || true
  if adb logcat -b crash -d | grep -q "$PKG"; then falla "Matix se cerró al abrir ($1)"; fi
  adb shell pidof "$PKG" >/dev/null || falla "Matix no quedó abierta ($1)"
  adb shell dumpsys activity activities | grep -E 'ResumedActivity' | grep -q "$PKG" \
    || falla "Matix no quedó al frente ($1)"
  echo "OK: $1"
}

if [ -n "$VIEJO" ]; then
  adb install -g "$VIEJO"
  adb shell am start -W -n "$ACT" >/dev/null || true
  sleep 20
  adb install -r -g "$NUEVO"
  sleep 5
else
  adb install -g "$NUEVO"
fi
abrir primera
adb shell am force-stop "$PKG"
abrir segunda
