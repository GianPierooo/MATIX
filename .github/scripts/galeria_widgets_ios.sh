#!/usr/bin/env bash
# Pinta las vistas de los widgets del iPhone en el simulador (Galeria.swift) y
# deja los PNG en ./galeria-ios. Sin Flutter, sin firma, sin tocar el proyecto.
set -euo pipefail
W=app/ios/MatixWidgets; A="$RUNNER_TEMP/Galeria.app"; ID=dev.matix.galeria
mkdir -p "$A" galeria-ios
xcrun -sdk iphonesimulator swiftc -parse-as-library -swift-version 5 -O \
  -target arm64-apple-ios17.0-simulator -D GALERIA -D MATIX_EXTENSION -module-name Galeria \
  "$W"/MatixWidgets.swift "$W"/MatixWidgetsDinamicos.swift "$W"/MatixWidgetsMas.swift \
  "$W"/SuenoExtras.swift "$W"/SuenoActividad.swift "$W"/Galeria/Galeria.swift -o "$A/Galeria"
xcrun actool "$W/Assets.xcassets" --compile "$A" --platform iphonesimulator \
  --minimum-deployment-target 17.0 --output-format human-readable-text >/dev/null
cat > "$A/Info.plist" <<P
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>$ID</string>
<key>CFBundleExecutable</key><string>Galeria</string>
<key>CFBundleName</key><string>Galeria</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>1</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>MinimumOSVersion</key><string>17.0</string>
<key>UILaunchScreen</key><dict/>
</dict></plist>
P
codesign -s - --force "$A"
UDID=$(xcrun simctl list devices available -j | python3 -c '
import json,sys
for r,l in reversed(sorted(json.load(sys.stdin)["devices"].items())):
    if "iOS" in r:
        for d in l:
            if d["name"].startswith("iPhone"): print(d["udid"]); sys.exit()')
xcrun simctl boot "$UDID"; xcrun simctl bootstatus "$UDID" -b >/dev/null
xcrun simctl install "$UDID" "$A"
# macOS no trae timeout: perl corta a los 3 minutos.
perl -e 'alarm 180; exec @ARGV' xcrun simctl launch --console-pty "$UDID" "$ID" || true
cp "$(xcrun simctl get_app_container "$UDID" "$ID" data)"/Documents/*.png galeria-ios/
ls galeria-ios | wc -l
