#!/bin/zsh
# Builds CamHUD.app into build/.
set -e
cd ${0:h}/..
VERSION=${VERSION:-1.0}
swift build -c release --product CamHUDApp
swift build -c release --product camhud
BIN=$(swift build -c release --show-bin-path)
APP=build/CamHUD.app
rm -rf $APP && mkdir -p $APP/Contents/MacOS $APP/Contents/Resources
cp $BIN/CamHUDApp $APP/Contents/MacOS/CamHUD
cp $BIN/camhud $APP/Contents/Resources/camhud-cli
scripts/docs.sh >/dev/null; cp docs/Guide.html $APP/Contents/Resources/ && cp -R docs/images $APP/Contents/Resources/
swift scripts/icon.swift build/icon.iconset && iconutil -c icns build/icon.iconset -o $APP/Contents/Resources/CamHUD.icns && rm -rf build/icon.iconset
cat > $APP/Contents/Info.plist <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>app.camhud.mac</string>
<key>CFBundleName</key><string>CamHUD</string>
<key>CFBundleExecutable</key><string>CamHUD</string>
<key>CFBundleIconFile</key><string>CamHUD</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>$VERSION</string>
<key>CFBundleVersion</key><string>$VERSION</string>
<key>LSMinimumSystemVersion</key><string>15.0</string>
<key>LSApplicationCategoryType</key><string>public.app-category.video</string>
<key>NSHighResolutionCapable</key><true/>
<key>NSHumanReadableCopyright</key><string>MIT licence</string>
<key>UTExportedTypeDeclarations</key><array><dict>
<key>UTTypeIdentifier</key><string>app.camhud.project</string><key>UTTypeDescription</key><string>CamHUD project</string>
<key>UTTypeConformsTo</key><array><string>public.json</string></array>
<key>UTTypeTagSpecification</key><dict><key>public.filename-extension</key><array><string>camhud</string></array></dict></dict></array>
<key>CFBundleDocumentTypes</key><array>
<dict><key>CFBundleTypeName</key><string>CamHUD project</string><key>CFBundleTypeRole</key><string>Editor</string><key>LSHandlerRank</key><string>Owner</string><key>LSItemContentTypes</key><array><string>app.camhud.project</string></array></dict>
<dict><key>CFBundleTypeName</key><string>Video or ride data</string><key>CFBundleTypeRole</key><string>Viewer</string><key>LSHandlerRank</key><string>Alternate</string><key>CFBundleTypeExtensions</key><array><string>mp4</string><string>mov</string><string>360</string><string>insv</string><string>lrv</string><string>gpx</string><string>fit</string><string>tcx</string></array></dict>
</array></dict></plist>
P
# Leave out symbols, which hold the folder it was built in.
strip -S -x $APP/Contents/MacOS/CamHUD $APP/Contents/Resources/camhud-cli 2>/dev/null
codesign --force --sign - $APP/Contents/Resources/camhud-cli && codesign --force --sign - $APP
echo "Built $PWD/$APP"
