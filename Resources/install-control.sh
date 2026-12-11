#!/bin/bash
set -euo pipefail
export PATH=/usr/bin:/bin:/usr/sbin:/sbin

# This script is copied into KeFan.app/Contents/Resources by the build.
resources="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
app="$(cd "$resources/../.." && pwd -P)"
helper_dir=/Library/PrivilegedHelperTools
plist_dir=/Library/LaunchDaemons
label=com.xianfan.kefan.control
state="/private/var/db/$label"
helper="$helper_dir/$label"
plist="$plist_dir/$label.plist"
legacy_label=com.xianfan.kefan.daemon
legacy_plist="$plist_dir/$legacy_label.plist"
legacy_helper="$helper_dir/com.xianfan.kefan"

fail() { printf '%s\n' "$*" >&2; exit 1; }

[[ $# -eq 0 || ( $# -eq 1 && "$1" == --replace-legacy ) ]] || fail "用法：install-control.sh [--replace-legacy]"
[[ "$(sysctl -n hw.model)" == MacBookPro18,3 ]] || fail "这个版本只在 MacBookPro18,3 上启用手动控速。"
[[ -x "$app/Contents/Helpers/KeFanService" ]] || fail "请从打包后的 KeFan.app 运行安装脚本。"
if [[ $EUID -ne 0 ]]; then
    "$app/Contents/MacOS/KeFan" --check-automatic
    exec sudo /bin/bash "$resources/install-control.sh" "$@"
fi
[[ "${SUDO_UID:-}" =~ ^[0-9]+$ && "$SUDO_UID" -ge 501 ]] || fail "请以当前登录用户身份运行此脚本。"

secure_directory() {
    [[ -d "$1" && ! -L "$1" ]] || fail "目录状态异常：$1"
    case "$(stat -f '%u:%Lp' "$1")" in
        0:755|0:700) ;;
        *) fail "目录权限异常：$1" ;;
    esac
}
secure_directory /Library
secure_directory /private/var/db
if [[ ! -e "$helper_dir" ]]; then install -d -o root -g wheel -m 755 "$helper_dir"; fi
secure_directory "$helper_dir"
secure_directory "$plist_dir"
if [[ ! -e "$state" ]]; then install -d -o root -g wheel -m 700 "$state"; fi
secure_directory "$state"

[[ ! -L "$helper" && ! -L "$plist" && ! -L "$legacy_plist" ]] || fail "服务文件路径不能是符号链接。"
[[ ! -e "$state/manual" ]] || fail "请先在当前 KeFan 中选 Default，等风扇恢复自动后再安装。"
legacy=0
if [[ -e "$legacy_plist" ]] || launchctl print "system/$legacy_label" >/dev/null 2>&1; then
    [[ "${1:-}" == --replace-legacy ]] || fail "检测到旧版服务。请在旧版选 Default 并退出，再加 --replace-legacy 运行。"
    program=$(/usr/libexec/PlistBuddy -c 'Print :ProgramArguments:0' "$legacy_plist")
    [[ "$program" == "$legacy_helper" ]] || fail "旧服务的配置与 KeFan 不符。"
    legacy=1
fi
"$app/Contents/MacOS/KeFan" --check-automatic

stage="$(mktemp -d "$helper_dir/.kefan.XXXXXX")"
trap 'rm -rf "$stage"' EXIT
install -o root -g wheel -m 755 "$app/Contents/Helpers/KeFanService" "$stage/service"
codesign --verify --strict "$stage/service"
cat > "$stage/plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key><string>$label</string>
    <key>ProgramArguments</key><array><string>$helper</string><string>$SUDO_UID</string></array>
    <key>MachServices</key><dict><key>$label</key><true/></dict>
    <key>KeepAlive</key><dict><key>PathState</key><dict><key>$state/manual</key><true/></dict></dict>
</dict>
</plist>
EOF
plutil -lint "$stage/plist"
chmod 644 "$stage/plist"
chown root:wheel "$stage/plist"
launchctl enable "system/$label"

if [[ -e "$plist" ]]; then cp -p "$plist" "$stage/previous.plist"; fi
if [[ -e "$helper" ]]; then cp -p "$helper" "$stage/previous.service"; fi
if launchctl print "system/$label" >/dev/null 2>&1; then launchctl bootout "system/$label"; fi
if [[ "$legacy" == 1 ]] && launchctl print "system/$legacy_label" >/dev/null 2>&1; then
    launchctl bootout "system/$legacy_label"
fi

if mv -f "$stage/service" "$helper" && mv -f "$stage/plist" "$plist" && launchctl bootstrap system "$plist"; then
    if [[ "$legacy" == 1 ]]; then rm -f "$legacy_plist" "$legacy_helper"; fi
    printf 'KeFan 控制服务已安装。重新打开菜单即可切换档位。\n'
else
    rm -f "$plist" "$helper"
    if [[ -e "$stage/previous.service" ]]; then mv "$stage/previous.service" "$helper"; fi
    if [[ -e "$stage/previous.plist" ]]; then
        mv "$stage/previous.plist" "$plist"
        launchctl bootstrap system "$plist"
    fi
    if [[ "$legacy" == 1 ]]; then launchctl bootstrap system "$legacy_plist"; fi
    fail "安装失败，已还原旧服务文件。"
fi
