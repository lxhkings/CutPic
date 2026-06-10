#!/bin/bash
set -e
cd "$(dirname "$0")"

swift build

BIN=".build/debug/CutPic"
APP=".build/debug/CutPic.app"

mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

cp "$BIN" "$APP/Contents/MacOS/"
cp "$BIN-entitlement.plist" "$APP/Contents/" 2>/dev/null || true

# Info.plist
cat > "$APP/Contents/Info.plist" << 'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key>
    <string>CutPic</string>
    <key>CFBundleIdentifier</key>
    <string>com.cutpic.app</string>
    <key>CFBundleName</key>
    <string>CutPic</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleIconFile</key>
    <string>CutPic</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>LSApplicationCategoryType</key>
    <string>public.app-category.graphics-design</string>
    <key>NSHighResolutionCapable</key>
    <true/>
</dict>
</plist>
PLIST

# Generate icon if missing
if [ ! -f "$APP/Contents/Resources/CutPic.icns" ]; then
    python3 << 'PYEOF' 2>/dev/null
from PIL import Image, ImageDraw
import os, subprocess, shutil, tempfile

SIZES = [16, 32, 64, 128, 256, 512, 1024]

def draw_icon(size):
    img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    m = int(size * 0.08)
    r = int(size * 0.18)
    d.rounded_rectangle([m, m, size-m, size-m], radius=r, fill=(45, 55, 70, 255))
    inner_m = int(size * 0.42)
    d.rounded_rectangle([inner_m, inner_m, size-inner_m, size-inner_m],
                        radius=max(1, int(r*0.5)), fill=(70, 85, 105, 255))
    lw = max(1, int(size * 0.025))
    gap = (size - 2*inner_m) / 3
    for i in range(1, 3):
        x = int(inner_m + i * gap)
        d.line([(x, inner_m), (x, size-inner_m)], fill=(180, 195, 215, 255), width=lw)
        y = int(inner_m + i * gap)
        d.line([(inner_m, y), (size-inner_m, y)], fill=(180, 195, 215, 255), width=lw)
    g = int(gap)
    if g > 2:
        d.rectangle([inner_m+1, inner_m+1, inner_m+g-1, inner_m+g-1], fill=(255,220,80,90))
    cm = max(4, int(size * 0.1))
    cl = max(1, int(size * 0.015))
    d.rectangle([m+2, m+2, m+cm, m+2+cl], fill=(255,255,255,200))
    d.rectangle([m+2, m+2, m+2+cl, m+cm], fill=(255,255,255,200))
    d.rectangle([size-m-cm, size-m-2-cl, size-m-2, size-m-2], fill=(255,255,255,200))
    d.rectangle([size-m-2-cl, size-m-cm, size-m-2, size-m-2], fill=(255,255,255,200))
    return img

with tempfile.TemporaryDirectory() as tmp:
    iconset = os.path.join(tmp, "CutPic.iconset")
    os.makedirs(iconset)
    for sz in SIZES:
        draw_icon(sz).save(f"{iconset}/icon_{sz}x{sz}.png")
        if sz < 1024:
            draw_icon(sz*2).save(f"{iconset}/icon_{sz}x{sz}@2x.png")
    subprocess.run(["iconutil", "-c", "icns", iconset, "-o",
                    f"{tmp}/CutPic.icns"], check=True)
    shutil.copy(f"{tmp}/CutPic.icns", ".build/debug/CutPic.app/Contents/Resources/CutPic.icns")
PYEOF
fi

touch "$APP"
echo "✓ App: $APP"
open "$APP"
