#!/bin/zsh
# Builds RideGauge.app into build/.
set -e
cd ${0:h}/..
VERSION=${VERSION:-1.0}
swift build -c release --product RideGaugeApp
swift build -c release --product ridegauge
BIN=$(swift build -c release --show-bin-path)
APP=build/RideGauge.app
rm -rf $APP && mkdir -p $APP/Contents/MacOS $APP/Contents/Resources
cp $BIN/RideGaugeApp $APP/Contents/MacOS/RideGauge
cp $BIN/ridegauge $APP/Contents/Resources/ridegauge-cli
scripts/docs.sh >/dev/null; cp docs/Guide.html $APP/Contents/Resources/ && cp -R docs/images $APP/Contents/Resources/
swift scripts/icon.swift build/icon.iconset && iconutil -c icns build/icon.iconset -o $APP/Contents/Resources/RideGauge.icns && rm -rf build/icon.iconset
cat > $APP/Contents/Info.plist <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>app.ridegauge.mac</string>
<key>CFBundleName</key><string>RideGauge</string>
<key>CFBundleExecutable</key><string>RideGauge</string>
<key>CFBundleIconFile</key><string>RideGauge</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>$VERSION</string>
<key>CFBundleVersion</key><string>$VERSION</string>
<key>LSMinimumSystemVersion</key><string>15.0</string>
<key>LSApplicationCategoryType</key><string>public.app-category.video</string>
<key>NSHighResolutionCapable</key><true/>
<key>NSHumanReadableCopyright</key><string>MIT licence</string>
<key>UTExportedTypeDeclarations</key><array><dict>
<key>UTTypeIdentifier</key><string>app.ridegauge.project</string><key>UTTypeDescription</key><string>RideGauge project</string>
<key>UTTypeConformsTo</key><array><string>public.json</string></array>
<key>UTTypeTagSpecification</key><dict><key>public.filename-extension</key><array><string>ridegauge</string></array></dict></dict></array>
<key>CFBundleDocumentTypes</key><array>
<dict><key>CFBundleTypeName</key><string>RideGauge project</string><key>CFBundleTypeRole</key><string>Editor</string><key>LSHandlerRank</key><string>Owner</string><key>LSItemContentTypes</key><array><string>app.ridegauge.project</string></array></dict>
<dict><key>CFBundleTypeName</key><string>Video or ride data</string><key>CFBundleTypeRole</key><string>Viewer</string><key>LSHandlerRank</key><string>Alternate</string><key>CFBundleTypeExtensions</key><array><string>mp4</string><string>mov</string><string>360</string><string>insv</string><string>lrv</string><string>gpx</string><string>fit</string><string>tcx</string></array></dict>
</array></dict></plist>
P
codesign --force --sign - $APP/Contents/Resources/ridegauge-cli && codesign --force --sign - $APP
echo "Built $PWD/$APP"
