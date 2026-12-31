#!/usr/bin/env bash
# Corre GaleriaWidgetsActivity (solo debug) en el emulador y se trae las fotos
# y las medidas a ./galeria. El emulador del CI es inestable: 3 intentos.
# Uso: galeria_widgets.sh <apk>   (necesita un AVD llamado "matix")
set -uo pipefail
APK="$1"; PKG=dev.matix.matix
a() { local t="$1"; shift; timeout -k 5 "$t" adb "$@"; }

intento() {
  nohup emulator -avd matix -no-window -no-audio -no-boot-anim -no-snapshot \
    -wipe-data -gpu swiftshader_indirect -feature -Vulkan -memory 3072 > emulador.log 2>&1 &
  local fin=$((SECONDS + 300))
  until [ "$(a 5 shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = 1 ]; do
    [ $SECONDS -gt $fin ] && { echo "no prendió"; return 1; }
    sleep 3
  done
  sleep 15
  a 120 install -r -g "$APK" || return 1
  # Una fecha fija y linda para las vistas previas: viernes 12 de marzo, 15:06 en Lima.
  a 30 root; sleep 3; a 30 wait-for-device
  a 10 shell settings put global auto_time 0
  a 10 shell date 031220062027.00
  a 10 shell appwidget grantbind --package $PKG --user 0
  a 10 logcat -c
  a 30 shell am start -n $PKG/.GaleriaWidgetsActivity || return 1
  fin=$((SECONDS + 150))
  until a 10 logcat -d -s GALERIA 2>/dev/null | grep -q "GALERIA LISTA"; do
    [ $SECONDS -gt $fin ] && { echo "la galería no terminó"; break; }
    sleep 3
  done
  mkdir -p galeria
  a 10 logcat -d -s WidgetsMatix GALERIA AndroidRuntime > galeria/log.txt
  a 60 exec-out run-as $PKG tar c -C files galeria > galeria.tar && tar xf galeria.tar
  # El selector real del launcher de Android, para ver las vistas previas.
  a 10 shell dumpsys appwidget | grep -A12 "$PKG" | head -80 > galeria/dumpsys.txt
  [ -s galeria/medidas.txt ]
}

for n in 1 2 3; do
  echo "== intento $n"
  if intento; then cat galeria/medidas.txt; exit 0; fi
  tail -5 emulador.log
  a 10 emu kill >/dev/null 2>&1; sleep 3; pkill -9 -f 'avd matix'; timeout 10 adb kill-server
done
cat galeria/log.txt 2>/dev/null | tail -60
exit 1
