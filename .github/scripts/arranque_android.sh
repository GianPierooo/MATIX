#!/usr/bin/env bash
# Prueba de arranque: prende el emulador, instala el APK, lo abre dos veces y
# falla si la app se cierra. Existe porque la 488 pasó todos los tests y no
# abría: R8 había quitado un constructor que solo se usa en release.
#
# Distingue dos fallos: si se cierra MATIX, sale con 1 y no se reintenta; si se
# cuelga el EMULADOR (pasó el 26-dic: 23 minutos sin responder), lo reinicia y
# prueba otra vez, hasta 3 veces. Todo adb lleva límite de tiempo.
#
# Uso: arranque_android.sh <apk>   (necesita un AVD llamado "matix")
set -uo pipefail
APK="$1"; PKG=dev.matix.matix; ACT="$PKG/.MainActivity"; INFRA=75

a() { local t="$1"; shift; timeout -k 5 "$t" adb "$@"; }
colgado() { echo "::warning::Emulador sin respuesta: $1"; tail -25 emulador.log; return $INFRA; }
vivo() { [ "$(a 15 shell echo si 2>/dev/null | tr -d '\r')" = si ]; }

apagar() {
  a 10 emu kill >/dev/null 2>&1
  sleep 3
  pkill -9 -f 'avd matix' 2>/dev/null
  timeout 10 adb kill-server >/dev/null 2>&1
  return 0
}

prender() {
  nohup emulator -avd matix -no-window -no-audio -no-boot-anim -no-snapshot \
    -wipe-data -gpu swiftshader_indirect -memory 3072 > emulador.log 2>&1 &
  local fin=$((SECONDS + 360))
  while [ $SECONDS -lt $fin ]; do
    [ "$(a 5 shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = 1 ] && { sleep 15; return 0; }
    sleep 3
  done
  colgado "no terminó de prender"
}

revisar() { # $1 = paso. 0 abierta, 1 Matix se cerró, 75 emulador colgado.
  local log pid act
  log=$(a 30 logcat -b crash -d) || { colgado "logcat ($1)"; return; }
  if grep -q "$PKG" <<<"$log"; then
    echo "::error::Matix se cerró al abrir ($1)"; head -60 <<<"$log"; return 1
  fi
  pid=$(a 15 shell pidof "$PKG" | tr -d '\r')
  act=$(a 30 shell dumpsys activity activities | grep ResumedActivity)
  if [ -z "$pid" ] || ! grep -q "$PKG" <<<"$act"; then
    vivo || { colgado "al revisar ($1)"; return; }
    echo "::error::Matix no quedó abierta ($1). pid='$pid' $act"; return 1
  fi
  echo "OK: $1"
}

abrir() {
  a 15 logcat -b crash -c >/dev/null 2>&1
  a 90 shell am start -W -n "$ACT" >/dev/null || { vivo || { colgado "am start ($1)"; return; }; }
  sleep 20
  revisar "$1" || return $?
  # La captura es solo para mirar: si falla, no decide nada.
  a 30 exec-out screencap -p > "arranque-$1.png" 2>/dev/null || echo "(sin captura de $1)"
  return 0
}

intento() {
  prender || return $?
  a 180 install -g "$APK" || { vivo && { echo "::error::No se pudo instalar"; return 1; }; colgado "install"; return; }
  abrir primera || return $?
  a 15 shell am force-stop "$PKG"
  abrir segunda
}

for n in 1 2 3; do
  echo "── Intento $n"
  intento; r=$?
  apagar
  [ $r -ne $INFRA ] && exit $r
done
echo "::error::El emulador se colgó 3 veces; no se pudo comprobar que Matix abra"
exit 1
