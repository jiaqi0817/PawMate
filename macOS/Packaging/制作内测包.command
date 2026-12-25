#!/bin/zsh
set -eu
cd "${0:A:h}/.."
app="爪印伙伴.app"
v="$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$app/Contents/Info.plist")"
[[ "$v" == '0.18.0' ]] || { echo '请先更新安装窗口中的版本号。'; exit 1; }
codesign --verify --strict --deep "$app"
mkdir -p .build/share 安装包 Preview
venv=.build/share/venv
if [[ ! -x "$venv/bin/python" ]]; then
    /usr/bin/python3 -m venv "$venv"
fi
if ! "$venv/bin/python" -c 'import dmgbuild, ds_store, mac_alias' 2>/dev/null; then
    "$venv/bin/python" -m pip install -r Packaging/requirements.txt
fi
swift Packaging/InstallWindow.swift
name="爪印伙伴-$v-Mac内测版"
tmp="$PWD/.build/share/${name}-$$.dmg"
"$venv/bin/python" -m dmgbuild -s Packaging/settings.py "爪印伙伴 $v" "$tmp"
"$venv/bin/python" Packaging/verify.py "$tmp"
dest="$PWD/安装包/$name.dmg"
if [[ -e "$dest" ]]; then dest="$PWD/安装包/$name-$(date +%Y%m%d-%H%M%S).dmg"; fi
mv -n "$tmp" "$dest"
cmp .build/share/preview.png Preview/安装界面预览.png >/dev/null 2>&1 || cp -n .build/share/preview.png "Preview/安装界面-$(date +%Y%m%d-%H%M%S).png"
echo "内测包已生成，尚未提交 Apple 公证。"
echo "$dest"
