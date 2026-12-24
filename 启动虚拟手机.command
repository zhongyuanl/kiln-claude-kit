#!/bin/zsh -f
set -eu
INSTANCE_NAME="${1:-ClaudePhone}"
KILN_PLAYER="/Applications/Kiln.app/Contents/Helpers/Kiln Player.app/Contents/MacOS/KilnPlayer"

[[ -x "$KILN_PLAYER" ]] || { print -u2 "未找到 Kiln Player，请先双击「一键部署虚拟手机.command」。"; exit 1; }
print -r -- "正在通过 KilnPlayer 启动「${INSTANCE_NAME}」（这样才能正常连上代理）..."
pkill -x KilnPlayer 2>/dev/null || true
sleep 1
nohup "$KILN_PLAYER" "$INSTANCE_NAME" >/tmp/kilnplayer_stdout.log 2>&1 &
sleep 3
print -r -- "✓ 已启动！窗口很快会弹出来。代理日志在 /tmp/kilnplayer_stdout.log"
