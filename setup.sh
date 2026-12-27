#!/usr/bin/env bash
# Membuat folder android/ dan ios/ lalu menerapkan syarat minimum & izin. Jalankan sekali.
set -euo pipefail
cd "$(dirname "$0")"

flutter create --platforms=android,ios --org id.warungku --project-name warungku_kasir .
rm -f test/widget_test.dart

python3 - <<'PY'
import pathlib, re

def edit(path, old, new, count=1):
    p = pathlib.Path(path)
    s = p.read_text()
    if new in s:
        return
    s, n = re.subn(old, lambda m: new, s, count=count)
    if not n:
        raise SystemExit(f'Tidak bisa mengubah {path}: pola "{old}" tidak ada. Ubah manual.')
    p.write_text(s)

# Android 7.0 = API 24
gradle = next(p for p in ('android/app/build.gradle.kts', 'android/app/build.gradle') if pathlib.Path(p).exists())
edit(gradle, r'minSdk(Version)?\s*=?\s*flutter\.minSdkVersion', 'minSdk = 24')

perms = '''
    <uses-permission android:name="android.permission.INTERNET"/>
    <uses-permission android:name="android.permission.CAMERA"/>
    <uses-permission android:name="android.permission.BLUETOOTH" android:maxSdkVersion="30"/>
    <uses-permission android:name="android.permission.BLUETOOTH_ADMIN" android:maxSdkVersion="30"/>
    <uses-permission android:name="android.permission.BLUETOOTH_CONNECT"/>
    <uses-permission android:name="android.permission.BLUETOOTH_SCAN" android:usesPermissionFlags="neverForLocation"/>
    <application'''
edit('android/app/src/main/AndroidManifest.xml', r'\n\s*<application', perms)

# iOS 15.5
edit('ios/Runner.xcodeproj/project.pbxproj', r'IPHONEOS_DEPLOYMENT_TARGET = [\d.]+;', 'IPHONEOS_DEPLOYMENT_TARGET = 15.5;', count=0)
podfile = pathlib.Path('ios/Podfile')
if podfile.exists():
    edit('ios/Podfile', r"#?\s*platform :ios, '[\d.]+'", "platform :ios, '15.5'")
edit('ios/Runner/Info.plist', r'<dict>', '''<dict>
	<key>NSCameraUsageDescription</key>
	<string>Kamera dipakai untuk memindai barcode produk.</string>
	<key>NSBluetoothAlwaysUsageDescription</key>
	<string>Bluetooth dipakai untuk mencetak struk.</string>''')
PY

flutter pub get
echo "Selesai. Jalankan: flutter run --dart-define=API_URL=https://domain-anda"
echo "Jika ios/Podfile baru muncul setelah build pertama, set: platform :ios, '15.5'"
