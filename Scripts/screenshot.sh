#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
root="$PWD"
for tool in magick pngquant; do
    command -v "$tool" >/dev/null || { echo "Run brew install imagemagick pngquant" >&2; exit 1; }
done

# Leave the ordinary debug bundle, installed app and repobar: URL handler alone.
pnpm build -c debug --product RepoBar
work="$(mktemp -d "$root/.build/screenshot.XXXXXX")"
trap 'rm -rf "$work"' EXIT
app="$work/RepoBar Screenshot.app"
contents="$app/Contents"
mkdir -p "$contents"/{MacOS,Frameworks,Resources}
cp .build/debug/RepoBar "$contents/MacOS/"
cp Sources/RepoBar/Resources/Info.plist "$contents/"
plutil -replace CFBundleIdentifier -string com.steipete.repobar.screenshot "$contents/Info.plist"
ditto Sources/RepoBar/Resources/Localizations/en.lproj "$contents/Resources/en.lproj"
ditto .build/debug/Sparkle.framework "$contents/Frameworks/Sparkle.framework"
ln -s ../Frameworks/Sparkle.framework "$contents/MacOS/Sparkle.framework"
REPOBAR_SKIP_KEYCHAIN_GROUPS=1 Scripts/mac-release codesign-run -- Scripts/codesign_app.sh "$app"
codesign --verify --deep --strict "$app"

(cd "$work" && "$contents/MacOS/RepoBar" --screenshot)
for name in repobar repobar-light; do
    cp "$work/$name.png" ".build/$name@2x.png"
    magick "$work/$name.png" -filter Lanczos -resize 1600x -unsharp 0x0.5+0.45+0.02 -alpha off "$work/$name-small.png"
    pngquant --speed 3 --strip --nofs --output "$work/$name-web.png" 192 -- "$work/$name-small.png"
done
mv "$work/repobar-light-web.png" .build/repobar-light.png
mv "$work/repobar-web.png" docs/assets/repobar.png
