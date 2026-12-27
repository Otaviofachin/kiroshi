#!/usr/bin/env bash
# Compila o Kiroshi e monta build/Kiroshi.app.
# Uso: ./build.sh              arquitetura desta maquina
#      ./build.sh --universal  arm64 + x86_64
#      ./build.sh --dmg        universal, dentro de build/Kiroshi.dmg para arrastar para Aplicativos
set -euo pipefail

PACKAGE_DIR="$(cd "$(dirname "$0")" && pwd)"
APP_DIR="$PACKAGE_DIR/build/Kiroshi.app"
INSTALLER="$PACKAGE_DIR/build/Kiroshi.dmg"
EXECUTABLE_NAME="Kiroshi"
BUNDLE_ID="io.github.otaviofachin.kiroshi"
VERSION="0.1.0"
MINIMUM_MACOS="14.0"

build_binary() {
    local destination="$1" folder
    shift
    swift build --package-path "$PACKAGE_DIR" -c release --product "$EXECUTABLE_NAME" "$@"
    folder="$(swift build --package-path "$PACKAGE_DIR" -c release "$@" --show-bin-path)"
    cp "$folder/$EXECUTABLE_NAME" "$destination"
}

# Uma arquitetura por vez: as duas numa chamada só falham com o Swift 6.2. Cada uma é copiada antes da
# próxima porque, no Swift 6.4, as duas saem no mesmo lugar.
build_universal_binary() {
    local destination="$1" parts
    parts="$(mktemp -d)"
    build_binary "$parts/arm64" --arch arm64
    build_binary "$parts/x86_64" --arch x86_64
    lipo -create "$parts/arm64" "$parts/x86_64" -output "$destination"
    rm -rf "$parts"
}

write_info_plist() {
    cat > "$APP_DIR/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleIdentifier</key><string>$BUNDLE_ID</string>
    <key>CFBundleName</key><string>Kiroshi</string>
    <key>CFBundleExecutable</key><string>$EXECUTABLE_NAME</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>$VERSION</string>
    <key>CFBundleVersion</key><string>$VERSION</string>
    <key>CFBundleDevelopmentRegion</key><string>pt_BR</string>
    <key>LSApplicationCategoryType</key><string>public.app-category.developer-tools</string>
    <key>LSMinimumSystemVersion</key><string>$MINIMUM_MACOS</string>
    <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST
}

make_installer() {
    local contents
    contents="$(mktemp -d)"
    cp -R "$APP_DIR" "$contents/"
    ln -s /Applications "$contents/Aplicativos"
    hdiutil create -quiet -ov -volname Kiroshi -srcfolder "$contents" -format UDZO "$INSTALLER"
    rm -rf "$contents"
    echo "Instalador em $INSTALLER"
}

OPTION="${1:-}"
case "$OPTION" in
    "" | --universal | --dmg) ;;
    *) echo "Opção desconhecida: $OPTION" >&2; exit 2 ;;
esac

rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"

if [[ -n "$OPTION" ]]; then
    build_universal_binary "$APP_DIR/Contents/MacOS/$EXECUTABLE_NAME"
else
    build_binary "$APP_DIR/Contents/MacOS/$EXECUTABLE_NAME"
fi
# Os símbolos de depuração levam os caminhos das pastas de quem compilou.
strip -Sx "$APP_DIR/Contents/MacOS/$EXECUTABLE_NAME"

cp "$PACKAGE_DIR/Resources/AppIcon.icns" "$APP_DIR/Contents/Resources/"
cp "$PACKAGE_DIR/LICENSE" "$APP_DIR/Contents/Resources/LICENSE-Kiroshi.txt"
cp "$PACKAGE_DIR/.build/checkouts/SwiftTerm/LICENSE" "$APP_DIR/Contents/Resources/LICENSE-SwiftTerm.txt"
write_info_plist
codesign --force --sign - "$APP_DIR" >/dev/null
echo "Montado em $APP_DIR ($(lipo -archs "$APP_DIR/Contents/MacOS/$EXECUTABLE_NAME"))"
if [[ "$OPTION" == "--dmg" ]]; then make_installer; fi
