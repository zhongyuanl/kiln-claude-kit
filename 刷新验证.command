#!/bin/zsh -f
set -eu
INSTANCE_NAME="${1:-ClaudePhone}"
KILN_APP="/Applications/Kiln.app"
KILN_CTL="${KILN_APP}/Contents/Helpers/kilnctl"
KILN_PLAYER="${KILN_APP}/Contents/Helpers/Kiln Player.app/Contents/MacOS/KilnPlayer"

print -r -- "================================================"
print -r -- "   一键刷新验证（冷重启避开代理冲突）"
print -r -- "================================================"
print -r -- "步骤 1：请在手机里打开「SukiSU Nova」→「模块」→ 找到 Integrity Box → 点一下左侧 ▶ 播放按钮。"
read -r "?看到「ACTION COMPLETED SUCCESSFULLY」后，回到这里按回车开始干净冷重启... "

print -r -- "步骤 2：正在干净关闭「${INSTANCE_NAME}」..."
"$KILN_CTL" stop "$INSTANCE_NAME" 2>/dev/null || true
sleep 2
pkill -x KilnPlayer 2>/dev/null || true
sleep 1
pkill -f "kiln-keymint.*${INSTANCE_NAME}" 2>/dev/null || true
sleep 2

print -r -- "步骤 3：正在重新冷启动「${INSTANCE_NAME}」..."
rm -f /tmp/kilnplayer_stdout.log
nohup "$KILN_PLAYER" "$INSTANCE_NAME" >/tmp/kilnplayer_stdout.log 2>&1 &
sleep 3
print -r -- "✓ 已冷启动完成！等桌面出来后，直接打开 Play Integrity Checker 或 Claude 测试即可。"
read -r "?按回车键关闭窗口..."
