#!/usr/bin/env bash
# Prueba de arranque: prende el emulador, instala el APK, lo abre dos veces y
# falla si la app se cierra. Existe porque la 488 pasó todos los tests y no
# abría: R8 había quitado un constructor que solo se usa en release.
#
# El emulador de los servidores de GitHub se cae solo a los 20-30 s de dibujar
# la app (26-dic: 9 configuraciones y 45 arranques, ninguna estable; Matix no
# falló en ninguno). Por eso se mira a Matix CADA SEGUNDO y cada apertura se da
# por buena con VISTAS vistas seguidas: mismo proceso, en primer plano y sin
# errores. Lo de la 488 se cerraba en el primer segundo.
#
# Si se cierra MATIX sale con 1 y no se reintenta. Si se cae el EMULADOR antes
# de completar las dos aperturas, se reinicia y se prueba otra vez (5 veces).
# Si nunca se completan, falla: sin comprobar no se publica.
#
# Uso: arranque_android.sh <apk>   (necesita un AVD llamado "matix")
set -uo pipefail
APK="$1"; PKG=dev.matix.matix; ACT="$PKG/.MainActivity"; INFRA=75; VISTAS=8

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
    -wipe-data -gpu swiftshader_indirect -feature -Vulkan -memory 3072 > emulador.log 2>&1 &
  local fin=$((SECONDS + 360))
  while [ $SECONDS -lt $fin ]; do
    [ "$(a 5 shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = 1 ] && { sleep 15; return 0; }
    sleep 3
  done
  colgado "no terminó de prender"
}

cerrada() { # $1 = paso, $2 = motivo
  echo "::error::Matix se cerró al abrir ($1): $2"
  a 30 logcat -b crash -d | head -60
  return 1
}

# 0 abierta, 1 Matix se cerró, 75 emulador caído.
abrir() {
  local paso="$1" vistas=0 pid='' fin e p errores frente
  a 15 logcat -b crash -c >/dev/null 2>&1
  a 30 shell am start -n "$ACT" >/dev/null || { colgado "am start ($paso)"; return; }
  fin=$((SECONDS + 60))
  while [ $SECONDS -lt $fin ]; do
    # Una sola llamada por vuelta: "si|pid|errores|en primer plano|fin".
    e=$(a 8 shell "echo \"si|\$(pidof $PKG)|\$(logcat -b crash -d | grep -c $PKG)|\$(dumpsys activity activities | grep ResumedActivity | grep -c $PKG)|fin\"" 2>/dev/null | tr -d '\r')
    case "$e" in
      "si|"*"|fin") ;;
      *) vivo && continue; colgado "$paso, con Matix abierta $vistas vistas"; return;;
    esac
    IFS='|' read -r _ p errores frente _ <<<"$e"
    [ "$errores" != 0 ] && { cerrada "$paso" "$errores líneas de error"; return; }
    if [ -n "$pid" ] && [ "$p" != "$pid" ]; then
      cerrada "$paso" "el proceso $pid desapareció (ahora '$p')"; return
    fi
    pid="$p"
    if [ -n "$p" ] && [ "$frente" != 0 ]; then vistas=$((vistas + 1)); else vistas=0; fi
    if [ $vistas -ge $VISTAS ]; then
      echo "OK: $paso ($vistas vistas seguidas, proceso $p)"
      # La captura es solo para mirar: si falla, no decide nada.
      a 10 exec-out screencap -p > "arranque-$paso.png" 2>/dev/null || echo "(sin captura de $paso)"
      return 0
    fi
    sleep 1
  done
  echo "::error::Matix no quedó abierta en 60 s ($paso). Último estado: $e"
  return 1
}

intento() {
  prender || return $?
  a 180 install -g "$APK" || { vivo && { echo "::error::No se pudo instalar"; return 1; }; colgado "install"; return; }
  abrir primera || return $?
  a 15 shell am force-stop "$PKG"
  abrir segunda
}

for n in 1 2 3 4 5; do
  echo "── Intento $n"
  intento; r=$?
  apagar
  [ $r -ne $INFRA ] && exit $r
done
echo "::error::El emulador se cayó 5 veces; no se pudo comprobar que Matix abra"
exit 1
