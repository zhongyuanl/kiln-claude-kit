# Kiln-Claude-Kit（方案 A · 纯开源拆解版）

面向 **Apple Silicon（M1/M2/M3/M4）Mac** 的独立轻量脚本包：完全不依赖第三方打包的 2 GB 私有母版，直接从各官方开源仓库拉取组件、校验 SHA-256、自动修复 macOS 隔离标记与失效路径、关闭官方自动更新提示，并提供一键启动与一键刷新验证工具。

> 详细图文版面向普通用户的说明请直接双击打开 [`小白使用说明.html`](小白使用说明.html)。

---

## 目录结构

```text
Kiln-Claude-Kit/
├── 一键部署虚拟手机.command   # 双击完成下载、校验、安装、建机与模块投放
├── 启动虚拟手机.command       # 统一通过 KilnPlayer 启动（确保代理生效）
├── 刷新验证.command           # 引导刷新 Integrity Box 并执行干净冷重启
├── 小白使用说明.html          # 一页纸中文极简说明（零黑话）
├── scripts/
│   ├── manifest.json          # 全部上游官方下载地址、体积与校验信息
│   └── deploy.sh              # 主部署脚本（可传参、可断点续传）
├── kernel/
│   ├── base-android16-6.12.81.config  # 来自官方 Kiln/LineageOS 内核基线配置
│   └── susfs-nova.config              # 仅启用 SukiSU Nova + KPM + SuSFS 的最小增量配置
├── .github/workflows/
│   └── build-kernel.yml       # 在 GitHub Actions 上复现编译开源隐身内核
└── modules/claude-guard/      # 完全透明、零联网、零混淆的 Claude 路径隐藏模块源码
```

---

## 上游开源组件与来源（零私有夹带）

| 组件 | 上游仓库 | 许可证 |
| :--- | :--- | :--- |
| Kiln v0.3.3 | `NKS1608/kiln-android-emulator` | 启动器专有 + QEMU/内核模块 GPL-2.0 |
| 内核源码 (`6.12.81`) | `LineageOS/android_kernel_virt_virtio` | GPL-2.0 |
| SukiSU Nova v3.0.0 | `SukiSU-Nova/SukiSU-Nova` | GPL-3.0 |
| SuSFS 内核补丁 | `simonpunk/susfs4ksu` (`gki-android16-6.12`) | GPL-2.0 |
| SuSFS4KSU 辅助模块 | `sidex15/susfs4ksu-module` | GPL-3.0 |
| Integrity Box v54 | `MeowDump/Integrity-Box` | 开源模块 |
| Vector v2.2 (Xposed) | `JingMatrix/Vector` | GPL-3.0 |
| MindTheGapps Android 16 | `MindTheGapps/16.0.0-arm64` | MindTheGapps / Google apps |
| Claude Guard Open | 本仓库 `modules/claude-guard/` | MIT（源码完全可读） |

---

## 如何编译干净的开源隐身内核？

由于 GitHub Actions 提供免费 Linux 环境，本项目默认通过 `.github/workflows/build-kernel.yml` 按 Kiln 官方 `BUILDING.txt` 相同的编译器（Android clang `r563880c` + Rust `1.88.0`）一键编译：

1. 将本目录推送到你自己的 GitHub 仓库（如 `zhongyuanl/kiln-claude-kit`）；
2. 打开 **Actions → Build Clean Kernel → Run workflow**（勾选 `publish_release`）；
3. 编译完会生成 `Kiln-Android16-SukiSU-Nova-SuSFS.Image` 与 `.sha256`；
4. 把下载链接填进 `scripts/manifest.json` 的 `clean_kernel.release_url`（或运行时加 `--kernel <文件路径>`），小白用户即可真正一键全自动搞定。

---

## 已知注意事项

- **不要点 Kiln 官方更新 / Update Android**：上游官方包不包含 SuSFS 隐身内核。
- **自动重启后易出现 `kiln.proxy` 连接编号冲突**：所以「刷新验证」脚本统一走干净冷重启，而不是在虚拟机内直接重启。
- **不要用机房 IP 登录重要 Claude 账号**。
