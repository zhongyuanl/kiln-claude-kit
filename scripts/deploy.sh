#!/bin/zsh -f
# ==============================================================================
# Kiln-Claude-Kit 一键部署脚本（方案 A：纯开源拆解版 · 仅限 Apple Silicon Mac）
# ==============================================================================
# 特点：
#   1. 不使用任何第三方打包的 2 GB 私有母版，全部组件来自各自官方开源仓库；
#   2. 自动修复 macOS 隔离标记与 AppTranslocation 失效路径；
#   3. 自动关闭官方 Kiln 的自动更新提示，防止误更覆盖掉隐身内核；
#   4. 统一通过 KilnPlayer 启动虚拟机，避免无代理与重启连接冲突。
# ==============================================================================
set -euo pipefail

KIT_DIR="${0:A:h:h}"
CACHE_DIR="${HOME}/Library/Caches/Kiln-Claude-Kit"
MANIFEST="${KIT_DIR}/scripts/manifest.json"
KILN_APP="/Applications/Kiln.app"
KILN_CTL="${KILN_APP}/Contents/Helpers/kilnctl"
KILN_PLAYER="${KILN_APP}/Contents/Helpers/Kiln Player.app/Contents/MacOS/KilnPlayer"
KILN_ADB="${KILN_APP}/Contents/Resources/runtime/bin/adb"
KILN_HOME_DIR="${KILN_HOME:-${HOME}/Library/Application Support/kiln}"

INSTANCE_NAME="ClaudePhone"
PROXY_URL=""
CUSTOM_KERNEL=""
DOWNLOAD_ONLY=0
SKIP_GAPPS=0

usage() {
  cat <<'EOF'
用法：
  zsh scripts/deploy.sh [选项]

选项：
  --name <实例名>       新建的虚拟手机名称（默认：ClaudePhone）
  --proxy <代理地址>    例：http://127.0.0.1:7897 或 socks5://127.0.0.1:7897（默认自动检测）
  --kernel <内核路径>   指定开源自编的 Kiln 6.12.81 + SukiSU Nova + SuSFS 内核 Image
  --download-only       只下载并校验所有开源组件，不修改本机配置
  --skip-gapps          跳过恢复模式刷入 Google Play 服务（如已刷过）
  -h, --help            显示帮助
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --name) INSTANCE_NAME="$2"; shift 2 ;;
    --proxy) PROXY_URL="$2"; shift 2 ;;
    --kernel) CUSTOM_KERNEL="$2"; shift 2 ;;
    --download-only) DOWNLOAD_ONLY=1; shift ;;
    --skip-gapps) SKIP_GAPPS=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) print -u2 "未知参数：$1"; usage; exit 1 ;;
  esac
done

say()  { print -r -- ""; print -r -- "【部署】$*"; }
ok()   { print -r -- "  ✓ $*"; }
warn() { print -r -- "  ! $*"; }
die()  { print -u2 -r -- ""; print -u2 -r -- "【已中止】$*"; exit 1; }

# 1. 环境检查：必须是 M 芯片 Mac
say "第 1 步：检查电脑环境"
[[ "$(uname -s)" == "Darwin" ]] || die "本工具仅支持 macOS（苹果电脑）。"
ARCH="$(uname -m)"
[[ "$ARCH" == "arm64" ]] || die "当前不是 Apple Silicon（M1/M2/M3/M4）芯片 Mac（检测到：${ARCH}），Kiln 无法运行。"
ok "芯片检查通过：Apple Silicon (${ARCH})"

AVAIL_GB="$(df -g "$HOME" | awk 'NR==2 {print $4}')"
if [[ "${AVAIL_GB:-0}" -lt 8 ]]; then
  die "硬盘剩余空间不足 8 GB（当前仅约 ${AVAIL_GB} GB），请先腾出空间再重试。"
fi
ok "硬盘剩余空间约 ${AVAIL_GB} GB"

# 2. 自动检测本机代理端口（不依赖小帆船，也不启动小帆船）
say "第 2 步：检测可用代理"
detect_proxy() {
  local p
  for p in 7897 7890 10808 10809 17898; do
    if lsof -nP -iTCP:"$p" -sTCP:LISTEN >/dev/null 2>&1; then
      if [[ "$p" == "10808" ]]; then
        print -r -- "socks5://127.0.0.1:${p}"
      else
        print -r -- "http://127.0.0.1:${p}"
      fi
      return 0
    fi
  done
  return 1
}

if [[ -z "$PROXY_URL" ]]; then
  if PROXY_URL="$(detect_proxy)"; then
    ok "已自动找到本机代理：${PROXY_URL}"
  else
    warn "没自动检测到常见代理端口（7897/7890/10808）。"
    read -r "PROXY_URL?请输入你的本机代理地址（如 http://127.0.0.1:7897，直接回车跳过）： "
  fi
else
  ok "使用指定代理：${PROXY_URL}"
fi

# 3. 下载并校验官方开源组件
say "第 3 步：下载官方开源组件（有缓存会自动跳过）"
mkdir -p "$CACHE_DIR"

python3 - "$MANIFEST" "$CACHE_DIR" "$PROXY_URL" <<'PY'
import hashlib, json, os, pathlib, subprocess, sys

manifest_path, cache_dir, proxy_url = sys.argv[1], pathlib.Path(sys.argv[2]), sys.argv[3].strip()
manifest = json.loads(pathlib.Path(manifest_path).read_text(encoding="utf-8"))

def sha256_file(path: pathlib.Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest()

def fetch(url: str, dest: pathlib.Path):
    part = dest.with_suffix(dest.suffix + ".part")
    cmd = ["curl", "-fL", "--retry", "3", "--retry-delay", "2", "-C", "-", "-o", str(part), url]
    if proxy_url:
        cmd.extend(["--proxy", proxy_url])
    subprocess.run(cmd, check=True)
    part.rename(dest)

for key, item in manifest["components"].items():
    dest = cache_dir / item["filename"]
    want_size = int(item.get("size") or 0)
    want_sha = (item.get("sha256") or "").strip().lower()
    if not want_sha and item.get("sha256_url"):
        try:
            cmd = ["curl", "-fsSL", item["sha256_url"]]
            if proxy_url:
                cmd.extend(["--proxy", proxy_url])
            out = subprocess.check_output(cmd, text=True).strip()
            want_sha = out.split()[0].lower()
        except Exception:
            pass
    if dest.exists() and (want_size == 0 or dest.stat().st_size == want_size):
        print(f"  ✓ 已缓存：{item['label']}")
    else:
        print(f"  ↓ 正在下载：{item['label']} ...")
        fetch(item["url"], dest)
        if want_size and dest.stat().st_size != want_size:
            raise SystemExit(f"文件大小不匹配：{dest} ({dest.stat().st_size} != {want_size})")
    if want_sha:
        got = sha256_file(dest)
        if got != want_sha:
            raise SystemExit(f"校验失败（SHA-256 不一致）：{dest}\n  预期：{want_sha}\n  实际：{got}")
        print(f"    校验通过：{got[:12]}...")
PY

if [[ "$DOWNLOAD_ONLY" -eq 1 ]]; then
  say "全部组件已下载并校验到：${CACHE_DIR}"
  exit 0
fi

# 4. 安装官方原版 Kiln.app，修复隔离标记和失效路径，并关闭自动更新提示
say "第 4 步：安装并配置官方原版 Kiln"
KILN_DMG="${CACHE_DIR}/Kiln-0.3.3.dmg"
if [[ ! -d "$KILN_APP" ]]; then
  MNT="$(mktemp -d /tmp/kiln-mnt.XXXXXX)"
  hdiutil attach "$KILN_DMG" -nobrowse -readonly -mountpoint "$MNT" >/dev/null
  trap 'hdiutil detach "$MNT" >/dev/null 2>&1 || true; rmdir "$MNT" >/dev/null 2>&1 || true' EXIT
  [[ -d "${MNT}/Kiln.app" ]] || die "镜像里未找到 Kiln.app"
  cp -R "${MNT}/Kiln.app" "$KILN_APP"
  hdiutil detach "$MNT" >/dev/null 2>&1 || true
  rmdir "$MNT" >/dev/null 2>&1 || true
  trap - EXIT
  ok "已安装 ${KILN_APP}"
else
  ok "已检测到现有 ${KILN_APP}（跳过重复拷贝）"
fi

xattr -dr com.apple.quarantine "$KILN_APP" 2>/dev/null || true
ok "已清除 macOS 隔离标记（避免被系统移到临时目录）"

mkdir -p "$KILN_HOME_DIR"
python3 - "$KILN_HOME_DIR/settings.json" <<'PY'
import json, pathlib, sys
p = pathlib.Path(sys.argv[1])
data = {}
if p.exists():
    try:
        data = json.loads(p.read_text(encoding="utf-8"))
    except Exception:
        data = {}
    p.with_suffix(".json.bak").write_text(p.read_text(encoding="utf-8"), encoding="utf-8")
base = "/Applications/Kiln.app/Contents/Resources/runtime"
data.update({
    "adbBinary": f"{base}/bin/adb",
    "dyldDirs": [f"{base}/lib"],
    "fastbootBinary": f"{base}/bin/fastboot",
    "gfxLibrary": f"{base}/lib/libkiln_gfx.dylib",
    "qemuBinary": f"{base}/bin/qemu-system-aarch64",
})
p.write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
PY
ok "已修正 Kiln 运行路径（settings.json）"

defaults write dev.kiln.launcher updateChecks -bool false
ok "已关闭 Kiln 官方自动更新提示（防止误更覆盖隐身内核）"

# 5. 创建干净虚拟手机实例
say "第 5 步：准备虚拟手机实例「${INSTANCE_NAME}」"
INSTANCE_DIR="${KILN_HOME_DIR}/instances/${INSTANCE_NAME}.kilnvm"
if [[ -d "$INSTANCE_DIR" ]]; then
  ok "实例已存在，沿用现有数据：${INSTANCE_DIR}"
else
  ARGS=("create" "$INSTANCE_NAME" "--image" "Android 16" "cpu=4" "memory=4096" "adb=on")
  [[ -n "$PROXY_URL" ]] && ARGS+=("proxy=${PROXY_URL}")
  "$KILN_CTL" "${ARGS[@]}"
  ok "已创建实例：${INSTANCE_NAME}"
fi

# 6. 替换开源自编的 Kiln 6.12.81 + SukiSU Nova + SuSFS 内核（如有）
say "第 6 步：配置隐身内核"
KERNEL_URL="$(python3 -c "import json,sys; print(json.load(open(sys.argv[1])).get('clean_kernel',{}).get('release_url',''))" "$MANIFEST")"
if [[ -n "$CUSTOM_KERNEL" ]]; then
  [[ -f "$CUSTOM_KERNEL" ]] || die "找不到指定的内核文件：${CUSTOM_KERNEL}"
  cp "$CUSTOM_KERNEL" "${INSTANCE_DIR}/kit/kernel"
  ok "已安装指定内核：${CUSTOM_KERNEL}"
elif [[ -n "$KERNEL_URL" ]]; then
  K_DEST="${CACHE_DIR}/Kiln-Android16-SukiSU-Nova-SuSFS.Image"
  if [[ ! -f "$K_DEST" ]]; then
    CURL_ARGS=(-fL --retry 3 -o "${K_DEST}.part" "$KERNEL_URL")
    [[ -n "$PROXY_URL" ]] && CURL_ARGS+=(--proxy "$PROXY_URL")
    curl "${CURL_ARGS[@]}"
    mv "${K_DEST}.part" "$K_DEST"
  fi
  cp "$K_DEST" "${INSTANCE_DIR}/kit/kernel"
  ok "已自动下载并安装开源隐身内核"
else
  warn "尚未发布自编内核 release_url（也没有传 --kernel）。"
  warn "请先用仓库内的 .github/workflows/build-kernel.yml 编译一次，再用 --kernel <Image> 重跑本步。"
  warn "当前保留官方默认内核，继续帮你把其余步骤说明白。"
fi

# 7. 刷入 Google Play 服务（MindTheGapps）
if [[ "$SKIP_GAPPS" -eq 0 ]]; then
  say "第 7 步：刷入 Google Play 服务（MindTheGapps）"
  print -r -- "  接下来会弹出一个恢复窗口（Recovery）。"
  print -r -- "  只需在窗口里点一下「确认安装」，完成后回到这里按回车即可。"
  read -r "?准备好后按回车开始（输入 s 回车可跳过）： " ANS
  if [[ "$ANS" != "s" && "$ANS" != "S" ]]; then
    "$KILN_CTL" sideload "$INSTANCE_NAME" "${CACHE_DIR}/MindTheGapps-16.0.0-arm64-20261023_034858.zip" || warn "如已在窗口内完成可忽略，也可稍后手动重跑。"
  else
    ok "已按你的选择跳过 MindTheGapps 刷入"
  fi
fi

# 8. 通过 KilnPlayer 干净启动，安装管理器与推送开源模块安装包
say "第 8 步：启动虚拟手机并放入模块安装包"
nohup "$KILN_PLAYER" "$INSTANCE_NAME" >/tmp/kilnplayer_stdout.log 2>&1 &
sleep 5
print -r -- "  正在等待 Android 16 启动完成（最多等待 90 秒）..."
READY=0
for _ in {1..30}; do
  if [[ "$("$KILN_CTL" exec "$INSTANCE_NAME" 'getprop sys.boot_completed' 2>/dev/null | tr -d '\r\n')" == "1" ]]; then
    READY=1
    break
  fi
  sleep 3
done
[[ "$READY" -eq 1 ]] || warn "等待启动超时，请在弹出的虚拟手机窗口里查看是否还在加载。"

if [[ "$READY" -eq 1 ]]; then
  "$KILN_CTL" install "$INSTANCE_NAME" "${CACHE_DIR}/SukiSU_Nova_v3.0.0_35000-arm64-v8a-release.apk" || warn "SukiSU Nova APK 安装失败，请手动安装。"
  "$KILN_CTL" exec "$INSTANCE_NAME" 'mkdir -p /sdcard/Download/KilnClaudeKit' >/dev/null 2>&1 || true
  for f in ksu_module_susfs_1.5.2+.zip v54-Integrity-Box-18-12-2026.zip Vector-v2.2-3080-Release.zip; do
    "$KILN_CTL" push "$INSTANCE_NAME" "${CACHE_DIR}/${f}" "/sdcard/Download/KilnClaudeKit/${f}" >/dev/null 2>&1 && ok "已放进手机下载目录：${f}"
  done
  ok "全部开源模块已放到手机的 Download/KilnClaudeKit 文件夹里！"
fi

say "完成！接下来只需在手机里做 3 件小事："
print -r -- "  1. 打开「SukiSU Nova」→「模块」→ 点右下角「安装」，依次选 Download/KilnClaudeKit 里的 3 个 zip 包。"
print -r -- "  2. 关闭手机后，双击「启动虚拟手机.command」冷重启一次（避免自动重启后代理冲突）。"
print -r -- "  3. 登录 Google Play 商店并下载官方 Claude；如果将来验证变红，双击「刷新验证.command」即可。"
print -r -- ""
print -r -- "  ⚠️ 重要提醒："
print -r -- "    · 千万不要点 Kiln 的官方更新按钮（会把隐身内核覆盖掉）。"
print -r -- "    · 登正式 Claude 账号前，务必把本机代理切到干净的住宅/家宽节点。"
print -r -- "    · 详细图文说明请双击打开同目录下的「小白使用说明.html」。"
