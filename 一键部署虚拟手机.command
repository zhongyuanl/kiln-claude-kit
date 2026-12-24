#!/bin/zsh -f
set -eu
DIR="${0:A:h}"
print -r -- "================================================"
print -r -- "   Kiln-Claude-Kit · 虚拟手机一键部署（Mac 版）"
print -r -- "================================================"
/bin/zsh -f "${DIR}/scripts/deploy.sh" "$@"
print -r -- ""
read -r "?按回车键关闭窗口..."
