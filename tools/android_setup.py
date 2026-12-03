"""Finish the Android project that `flutter create --platforms=android .` makes:
internet permission (release builds have none by default), the app name and our icon.

    python tools/android_setup.py
"""
import re
import shutil
from pathlib import Path

manifest = Path("android/app/src/main/AndroidManifest.xml")
xml = manifest.read_text(encoding="utf-8")
if "android.permission.INTERNET" not in xml:
    xml = xml.replace(
        "<application",
        '<uses-permission android:name="android.permission.INTERNET"/>\n    <application', 1)
xml = re.sub(r'android:label="[^"]*"', 'android:label="Soap Opera Studio"', xml, count=1)
manifest.write_text(xml, encoding="utf-8")

icons = Path("needed_files/android_icons")
for dens in ["mdpi", "hdpi", "xhdpi", "xxhdpi", "xxxhdpi"]:
    dst = Path(f"android/app/src/main/res/mipmap-{dens}/ic_launcher.png")
    dst.parent.mkdir(parents=True, exist_ok=True)
    shutil.copy(icons / f"ic_launcher_{dens}.png", dst)
print("android: internet permission, label and icon set")
