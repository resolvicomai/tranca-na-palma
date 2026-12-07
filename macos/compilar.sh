#!/bin/bash
# Requer as ferramentas de linha de comando da Apple em um Mac.
set -euo pipefail
origem="$(cd "$(dirname "$0")" && pwd -P)"
saida="${1:-Tranca-na-Palma-macOS.zip}"
pasta_saida="$(cd "$(dirname "$saida")" && pwd -P)"
zip_final="$pasta_saida/$(basename "$saida")"
trabalho="$(mktemp -d)"
trap 'rm -rf -- "$trabalho"' EXIT
app="$trabalho/Tranca na Palma.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$trabalho/TrancaNaPalma.iconset"
cd "$origem"

for arch in arm64 x86_64; do
    xcrun swiftc -target "$arch-apple-macos14.0" -O -whole-module-optimization \
        -module-name TrancaNaPalma -file-prefix-map "$origem"=. -file-compilation-dir . \
        main.swift Session.swift Port.swift -o "$trabalho/$arch"
    xcrun strip -x "$trabalho/$arch"
done
xcrun lipo -create "$trabalho/arm64" "$trabalho/x86_64" -output "$app/Contents/MacOS/TrancaNaPalma"
xcrun swift Icone.swift "$trabalho/TrancaNaPalma.iconset"
iconutil -c icns "$trabalho/TrancaNaPalma.iconset" -o "$app/Contents/Resources/TrancaNaPalma.icns"
cat Info.plist > "$app/Contents/Info.plist"
codesign --force --sign - --timestamp=none "$app"
codesign --verify --strict --all-architectures "$app"
cd "$trabalho"
/usr/bin/zip -X -q -r pacote.zip "Tranca na Palma.app"
mv pacote.zip "$zip_final"
printf 'ZIP pronto em %s\n' "$zip_final"
