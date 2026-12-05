#!/bin/bash
# Compila Faro como app universal (Apple silicon + Intel) en build/Faro.app
#
# Uso:  ./compilar.sh          compila la app
#       ./compilar.sh --zip    además crea build/Faro.zip (para publicar en Releases)
#
# Solo necesita las herramientas de línea de comandos de Xcode:  xcode-select --install
set -euo pipefail
cd "$(dirname "$0")"

rm -rf build/Faro.app build/obj
mkdir -p build/Faro.app/Contents/MacOS build/Faro.app/Contents/Resources build/Faro.app/Contents/PlugIns/FaroWidget.appex/Contents/MacOS build/obj

for ARQ in arm64 x86_64; do
  echo "Compilando Faro para ${ARQ}…"
  swiftc -O -parse-as-library -swift-version 5 \
    -target "$ARQ-apple-macos26.0" \
    -file-prefix-map "$PWD=." -debug-prefix-map "$PWD=." \
    Sources/*.swift -o "build/obj/Faro-$ARQ"

  echo "Compilando FaroWidget para ${ARQ}…"
  swiftc -O -parse-as-library -swift-version 5 \
    -module-name FaroWidget \
    -target "$ARQ-apple-macos26.0" \
    -application-extension \
    -Xlinker -e -Xlinker _NSExtensionMain \
    -file-prefix-map "$PWD=." -debug-prefix-map "$PWD=." \
    Widget/*.swift -o "build/obj/FaroWidget-$ARQ"
done
lipo -create build/obj/Faro-arm64 build/obj/Faro-x86_64 -output build/Faro.app/Contents/MacOS/Faro
lipo -create build/obj/FaroWidget-arm64 build/obj/FaroWidget-x86_64 -output build/Faro.app/Contents/PlugIns/FaroWidget.appex/Contents/MacOS/FaroWidget

cp Info.plist build/Faro.app/Contents/
cp Widget/Info.plist build/Faro.app/Contents/PlugIns/FaroWidget.appex/Contents/

if [ ! -f build/AppIcon.icns ] || [ icono.conf -nt build/AppIcon.icns ]; then
  rm -rf build/AppIcon.iconset
  mkdir -p build/AppIcon.iconset
  # shellcheck disable=SC2046
  swift Recursos/generar_icono.swift build/AppIcon.iconset $(cat icono.conf)
  iconutil -c icns build/AppIcon.iconset -o build/AppIcon.icns
fi
cp build/AppIcon.icns build/Faro.app/Contents/Resources/
[ -f Recursos/desarrollador.png ] && cp Recursos/desarrollador.png build/Faro.app/Contents/Resources/

# Requisito fijo: macOS reconoce la app y su extensión por su identificador y conserva los permisos al actualizar.
codesign --force --sign - --entitlements Widget/Widget.entitlements -r='designated => identifier "io.github.caraya05.faro.widget"' build/Faro.app/Contents/PlugIns/FaroWidget.appex
codesign --force --sign - -r='designated => identifier "io.github.caraya05.faro"' build/Faro.app

if [ "${1:-}" = "--zip" ]; then
  rm -f build/Faro.zip
  ditto -c -k --norsrc --keepParent build/Faro.app build/Faro.zip
  echo "Zip: build/Faro.zip"
fi
echo "Listo: build/Faro.app"
