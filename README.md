# ImmortalWrt CMCC RAX3000M eMMC 云端固件（双版本）

基于 **ImmortalWrt `openwrt-25.12`**（APK 包管理器）为 **中国移动 RAX3000M eMMC 版**（MediaTek MT7981 / Filogic 820，ARM64）定制的 GitHub Actions 云端编译仓库。一次构建同时产出 **无 Docker 精简版** 与 **含 Docker 版** 两套固件，并**合并发布到同一个 GitHub Release**（每次构建只创建 1 个 Release，tag 形如 `rax3000m-emmc-YYYYMMDD-HHMM`，采用北京时间 UTC+8）。

## ✨ 版本对比

| 对比项 | 无 Docker 精简版 (`-lite.itb`) | 含 Docker 版 (`-docker.itb`) |
|---|---|---|
| 打包方式 | ImageBuilder 基于本次编译产物重新组装 | 主编译直接产出 |
| Release 中的系统文件名 | `...-squashfs-sysupgrade-lite.itb` | `...-squashfs-sysupgrade-docker.itb` |
| Docker 组件 | **完全不含**（`docker` / `dockerd` / `docker-compose` / `containerd` / `runc` / `luci-app-dockerman` 及其翻译均已剔除） | **内置完整 Docker 栈**（`docker` / `dockerd` / `luci-app-dockerman` 及中文包） |
| 防火墙与网络 | `firewall4` + `nftables-json`、`dnsmasq-full`、`wpad-openssl`、PPPoE、IPv6 | 与精简版一致 |
| 预装插件 | 与含 Docker 版完全一致（AGH、DDNSTO、Lucky、HomeProxy、DiskMan、Ttyd 等全部保留） | 与精简版完全一致 |
| 自定义文件与 AGH 核心 | 显式传入 `FILES` 与 `ROOTFS_PARTSIZE`，完整保留 `99-custom`、`/etc/custom.conf` 与预置 AGH 核心 | 完整保留 |
| 适用人群 | 不玩容器、追求干净轻量与更大可用空间的用户 | 需要 Docker 跑容器的用户 |

> **关于合并 Release 与文件名的小说明**：每次构建只发布 **1 个 Release**，里面包含上述两个带 `-lite` / `-docker` 后缀的系统本体（重命名仅为避免同名覆盖，不影响 LuCI / `sysupgrade` 识别升级，刷机时二选一即可）；Actions Artifacts 中仍保留两份原始命名的独立压缩包。而 `*-initramfs-recovery.itb`（内存引导恢复镜像）和 `emmc-gpt.bin` / `emmc-preloader.bin` / `bl31-uboot.fip` 取自同一次主编译产物、两版共用，因此在合并后的 Release 中只保留一份——它们仅用于临时引导、首次刷机或救砖，不影响刷入后的系统是否含 Docker。

## 📦 预装软件与功能

### 网络与硬件加速
- **默认 LAN 地址**：`192.168.0.1`（非官方默认的 192.168.1.1）。
- **中文化与时区**：`default-settings-chn`、LuCI 简体中文、防火墙/软件包管理器等核心界面中文包齐全。
- **MT7981 硬件加速**：首次启动默认开启 `flow_offloading` + `flow_offloading_hw`（HFO）以及 5GHz Wi-Fi WED（`options mt7915e wed_enable=Y`）。首次启动同时无条件将 Wi-Fi 国家码设为 `CN`，并默认启用内置 Argon 主题（均可在后台再改）。
- **实用基础组件**：`dnsmasq-full`（替代默认 dnsmasq）、`wpad-openssl`（完整 WPA3/企业级加密）、`automount` + `block-mount` + `kmod-usb3` + `mkf2fs` + `f2fsck` + `kmod-fs-f2fs`（USB 存储自动挂载与 F2FS 格式化/检查/挂载）、`zram-swap`、`autocore`、`luci` 主题 Argon（已内置，可在「系统 → 语言和界面」手动切换）。
- **下载/获取命令**：内置 `curl`（OpenSSL 后端，支持 HTTPS）与 GNU `wget-ssl`（替代优先级 400，自动接管 `/usr/bin/wget`），并保留轻量 `uclient-fetch`（`/bin/uclient-fetch`）；配合 `ca-bundle` 可直接跑 `curl`、`wget` 下载脚本或文件。
- **网络与可靠性增强**：内置 `kmod-tcp-bbr`（BBR + 内核内置 `fq_codel` 队列）、首启开启双核 `packet_steering`、`sysctl` 轻调优（含 PMTU 黑洞探测，`files/etc/sysctl.d/99-rax3000m.conf`）、zram 改用 `zstd` 压缩（内核已编入 zstd 后端并保留 lzo-rle 回退）；并启用 **MT7981 硬件看门狗**（由 PID 1 `procd` 原生喂狗，不额外起进程：超时设为硬件上限 31s、保持 5s 高频喂狗；编译期将内核默认 pretimeout governor 由 `panic` 改为 `noop`，并开启 noop governor 模块，使 15s pretimeout 事件只记日志不 panic，避免 Docker 瞬时内存/IO 抖动误触发重启；`touch /etc/watchdog.disabled` 后重启可一键关闭）。

### 插件与扩展（按需开启）
| 插件 | 包名 / 来源 | 说明 |
|---|---|---|
| AdGuardHome（社区 TK 版插件） | `luci-app-adguardhome-tk` + `luci-i18n-adguardhome-tk-zh-cn`（来自 [w9315273/luci-app-adguardhome](https://github.com/w9315273/luci-app-adguardhome)） | **已预置官方核心 `v1.0.3`**（linux/arm64，编译时经 SHA256 校验），路径 `/usr/bin/AdGuardHome/AdGuardHome`，与插件默认 `binpath` 一致，首启免下载核心 |
| DDNSTO | `ddnsto` + `luci-app-ddnsto` + 中文包（官方专用源 `linkease/ddnsto-openwrt-package`） | 内网穿透 / 远程访问 |
| Lucky | `lucky` + `luci-app-lucky` + 中文包（插件来自 `gdy666/luci-app-lucky`，核心编译期自动同步官网最新 `v3.x` 稳定版 **万吉 wanji 构建**并经 SHA256 校验） | 动态域名 / 端口转发 / 反向代理等；可用仓库变量 `LUCKY_VERSION` / `LUCKY_VARIANT` 覆盖版本与构建 |
| HomeProxy | `luci-app-homeproxy` + `luci-i18n-homeproxy-zh-cn`（官方 LuCI 源，内置 `sing-box` 与 `kmod-nft-tproxy`） | 透明代理客户端 |

### 内置的常用 LuCI 应用（均含简体中文包）
- `luci-theme-argon`：Argon 主题（官方包已内置配置页 `PROVIDES:=luci-app-argon-config`，搭配 `luci-i18n-argon-config-zh-cn`）。
- `luci-app-attendedsysupgrade`：LuCI 在线升级。
- `luci-app-autoreboot`：定时重启。
- `luci-app-diskman`：磁盘分区 / 格式化 / SMART 管理（含 ntfs3、exfat、btrfs、lsblk、smartmontools 等依赖）。
- `luci-app-filemanager`：网页文件管理器。
- `luci-app-ttyd`：网页终端（浏览器直接登录到本机）。
- `luci-app-upnp`：UPnP / NAT-PMP 端口自动映射（自动匹配 nftables 版 `miniupnpd`）。
- 含 Docker 版额外带 `luci-app-dockerman`（Docker 管理界面）及中文包。

### LuCI 界面补丁（`patch/luci/`）
- 状态页内存占用扣除系统缓存（cached），显示真实已用内存，避免「内存爆满」假象。
- 为 `zram` 配置补充 LuCI ucitrack 关联。
- 软件包管理页支持直接上传并安装未签名的本地 `.apk` 包（便于安装第三方离线包）。
- `rpcd` 与 LuCI RPC 超时上调至 60 秒，降低「软件包」页面刷新超时概率。

## 🔐 Secrets 首启配置（可选，源码不落明文）

在 GitHub 仓库 **Settings → Secrets and variables → Actions → Repository secrets** 中添加以下 Secret，编译时会自动写入固件 `/etc/custom.conf`（权限 `0600`），不会出现在公开源码里：

| Secret 名称 | 作用 |
|---|---|
| `WIFI_SSID` | 2.4G Wi-Fi 名称（5G 自动命名为 `<WIFI_SSID>_5G`），WPA2-PSK，国家码 CN |
| `WIFI_PASSWD` | Wi-Fi 密码 |
| `ROOT_PASSWD` | 路由器后台 / SSH 的 `root` 密码 |
| `PPPOE_USER` | 宽带 PPPoE 账号（同时把 WAN 协议设为 `pppoe`） |
| `PPPOE_PASSWD` | 宽带 PPPoE 密码 |

未设置的 Secret 会自动跳过，不写入任何占位符。`ROOT_PASSWD` 在首启通过固件默认内置的 busybox `passwd` 从 stdin 设置（不使用默认未编入的 `chpasswd`）。Secrets 仅注入生成 `/etc/custom.conf` 的单个编译步骤，不暴露给第三方软件源/包编译脚本。

> **⚠️ 公开固件安全提醒**：`/etc/custom.conf` 会以明文形式打包进固件 rootfs，并随 Release / Artifacts 公开发布。文件权限 `0600` 只能限制路由器内普通用户读取，**任何下载固件的人都能解包 squashfs 提取其中的密码**。本仓库为公开仓库，请务必只填专用/随机密码（不要复用重要账号密码），或留空 Secrets 并在刷机后自行在后台设置；如需真正私有，请使用私有仓库或本地编译。

### 首启脚本与每次开机服务
- **仅全新首次启动执行一次**（`files/etc/uci-defaults/99-custom`，由标记文件 `/etc/custom-init.done` 控制）：应用上述 Wi-Fi / root 密码 / PPPoE 配置，开启 HFO + WED 硬件加速，无条件设 CN 国家码与 Argon 默认主题，并启用 `custom-boot` 服务。完成后你在后台修改的密码和开关不会再被覆盖。
- **每次开机均幂等执行**（`files/etc/init.d/custom-boot`，`START=99`，由 `99-custom` 启用；`/tmp/custom-boot.bg` 防止首启时被重复拉起后台任务，重启自动清零）：
  - 将 `/etc/custom-init.done`、`/etc/custom.conf`、`/etc/watchdog.disabled` 加入 `/etc/sysupgrade.conf` 保留列表；
  - 修正 AdGuardHome 核心路径兼容逻辑（防止额外安装独立核心包导致两套 init 抢占端口）；
  - 调优 procd 原生硬件看门狗（超时 31s、5s 喂狗、优先切到 noop pretimeout governor；内核默认已改为 noop，`/etc/watchdog.disabled` 可一键关闭）；
  - 兜底把官方 apk 源替换为国内镜像 `https://mirrors.vsean.net/openwrt`（`default-settings-chn` 首启已按 `apk_mirror` 设置，保留配置升级或 overlay 重置后可能还原为上游地址，故每次开机幂等替换；官方完整同步 `25.12-SNAPSHOT`，避免 USTC 等仅同步正式版的镜像 404），并在开机 30 秒后后台预热 `apk update`；
  - 顺带**剪掉必然 404 的第三方 feed 索引**：`distfeeds.list` 由 OpenWrt 的 `FeedSourcesAppendAPK`（`include/feeds.mk`）按构建时的 feed 列表自动生成，会把本仓库自建的 `ddnsto`/`kenzo`/`lucky`/`small` 以及 ImmortalWrt 自带但官方快照不发布的 `video` 一并写进去。这些 feed 的 `packages.adb` 只存在于我们自己的构建产物里，从未发布到任何公共服务器（直连官方 `downloads.immortalwrt.org` 同样是 404，**与镜像切换无关**）。留着它们会让每次 `apk update` 刷 5 条 ERROR，并让内置的 `luci-app-lucky`/`luci-app-ddnsto` 永远查不到可用版本、无法在线升级。剪掉后 `apk update` 输出干净、可用包数量不变（约 10605 个）；
  - 等待 `nf_conntrack` 模块加载后补设 `nf_conntrack_max` 等 sysctl 参数（`/etc/init.d/sysctl` 启动过早，早期无法设置）。

## 💾 刷机与升级指南

### 1. 文件校验
下载后建议在同目录校验文件完整性：
```bash
sha256sum -c SHA256SUMS.txt
```

### 2. 已是 OpenWrt / ImmortalWrt 系统 → 升级到本固件
1. 在 LuCI「系统 → 备份/升级」上传对应版本的 `*-squashfs-sysupgrade-*.itb`（精简版选 `-lite.itb`，含 Docker 版选 `-docker.itb`，二选一），或 SSH 执行：
   ```bash
   # 精简版示例（含 Docker 版请换成 -squashfs-sysupgrade-docker.itb）：
   sysupgrade -v /tmp/immortalwrt-mediatek-filogic-cmcc_rax3000m-squashfs-sysupgrade-lite.itb
   ```
2. **从旧固件（尚未包含本仓库的保留配置保护）首次升级过来，请务必先做这一步**：否则首启脚本检测不到标记，会用 Secrets 覆盖你现有的 Wi-Fi 密码、root 密码和 PPPoE 账号。升级前 SSH 执行：
   ```bash
   touch /etc/custom-init.done
   grep -qxF '/etc/custom-init.done' /etc/sysupgrade.conf || echo '/etc/custom-init.done' >> /etc/sysupgrade.conf
   grep -qxF '/etc/custom.conf' /etc/sysupgrade.conf || echo '/etc/custom.conf' >> /etc/sysupgrade.conf
   ```
3. 之后 LuCI 勾选「保留配置」或运行 `sysupgrade`（**不要加 `-n`**，`-n` 表示不保留配置）。从本固件再升级到后续版本时，固件会自动维护上述文件，直接保留配置升级即可。

> **注意**：保留配置升级只会保留配置文件，**不会带走你刷机后手动用 apk 在线安装的新软件包**。需要长期固定的软件包，请写入工作流包清单或构建时填入 `extra_packages` 参数。

### 3. 救砖 / eMMC 首次写入相关文件
- `*-initramfs-recovery.itb`：通过 TFTP / U-Boot 加载到内存运行的恢复系统（不写入闪存即可启动）。
- `*-emmc-gpt.bin` / `*-emmc-preloader.bin` / `*-emmc-bl31-uboot.fip`：eMMC 分区表与引导链文件。
- 不同底包（原厂 eMMC / 第三方刷机包）分区布局可能不同，首次刷入或重写分区表前请先确认对应机型的救砖教程并备份原厂分区信息，切勿盲目刷写 `gpt`。

## ⚠️ 使用注意事项（避坑）
1. **HomeProxy 与 AdGuardHome 的 DNS 共存**：两者都可能涉及 53 端口/DNS 重定向与透明代理规则。不要同时开启全局 DNS 劫持 + 透明代理 DNS 重定向，避免 DNS 死循环导致断网。推荐只让一处接管 DNS，另一处把上游 DNS 指向对方端口。
2. **不要重复安装独立 `adguardhome` 核心包**：本固件核心已预置在 `/usr/bin/AdGuardHome/AdGuardHome`（目录结构）。官方独立 `adguardhome` 核心包会写入 `/usr/bin/AdGuardHome`（文件路径），与预置目录冲突，apk 安装通常会直接失败；`custom-boot` 中保留了核心路径双向兼容兜底，但请直接使用预置核心并在插件内升级即可。
3. **Docker 空间与网桥冲突（含 Docker 版）**：默认 `rootfs` 为 `10240 MB`（10 GB，适配 64 GB eMMC，剩余空间未分配可用于自建分区或调整 `rootfs_size` 重新编译）。容器镜像较多时建议挂载外置硬盘到 `/opt` 等目录；Docker 默认网桥与 HomeProxy 透明代理同时运行时注意路由/转发规则。
4. **分支选择说明**：工作流输入里虽然列了 `openwrt-24.10` / `openwrt-23.05` 选项，但当前包清单（如 `apk-openssl`、`luci-i18n-package-manager-zh-cn`）与精简版索引过滤逻辑均针对 **25.12 的 APK 包管理**调校，切换旧分支需自行同步修改包名与过滤逻辑。

## 🛠 构建与自动化说明

### 手动触发编译
进入 **Actions → `编译 ImmortalWrt CMCC RAX3000M eMMC（双版本）` → Run workflow**：

| 参数 | 默认值 | 说明 |
|---|---|---|
| `branch` | `openwrt-25.12` | ImmortalWrt 源码分支（推荐保持默认） |
| `rootfs_size` | `10240` | rootfs 分区大小（MB），写入 `ROOTFS_PARTSIZE` |
| `extra_packages` | 空 | 额外追加的软件包（空格分隔，**同时加入两版**；如不需要精简版带 Docker，请勿在此填 docker） |

### 上游自动更新（`check-updates.yml`）
- 每周一 **02:00（北京时间，UTC 周日 18:00）** 自动检查 `immortalwrt/immortalwrt` 的 `openwrt-25.12` HEAD。
- 与 `state/immortalwrt-head.txt` 记录的上次成功构建 HEAD 比对，有更新则自动触发双版本编译。
- 主编译成功后通过 GitHub **Contents API** 直接回写状态文件（带最新 `sha` 校验与重试），避免本地 `git push` 因 main 有新提交产生 non-fast-forward 冲突。

### 编译可靠性与缓存设计
- **包清单强校验**：`make defconfig` 后逐一检查所有显式请求的 `CONFIG_PACKAGE_<pkg>=y` 是否仍在 `.config` 中，被静默丢弃立即报错退出并打印 Kconfig 块，绝不闷头编译几小时后才缺包；同时强校验 `CONFIG_KERNEL_ZRAM_BACKEND_LZO=y` 与 `CONFIG_KERNEL_ZRAM_BACKEND_ZSTD=y`，保证 zram zstd 后端编入且内核默认压缩器 `ZRAM_DEF_COMP` 有效，不会静默回退或失效。
- **ccache 正确启用**：同时启用 `CONFIG_DEVEL=y` 与 `CONFIG_CCACHE=y`（缺 `DEVEL` 会导致 ccache 选项被 Kconfig 静默隐藏丢弃），同样做强校验；编译结束打印 `ccache -s` 命中率统计。 另设 `CCACHE_COMPILERCHECK=content`，按编译器二进制内容而非 mtime 校验，避免刷新 `staging_dir` 时间戳时误判编译器变化导致缓存大面积失效。
- **内核时间戳固定**：以 `SOURCE_DATE_EPOCH` 把 `KBUILD_BUILD_TIMESTAMP` 固定为上游 HEAD 的提交时间，避免每次编译内核 `UTS_VERSION` 变化导致内核/kmod 对象无法命中 ccache；因此 `uname -v` / `/proc/version` 显示的是**上游源码提交日期**而非固件实际编译日期（实际编译时间以 Release 备注中的北京时间为准），不影响 `vermagic` 与模块兼容性。
- **缓存及时落盘与自动清理**：工具链 `staging_dir`（按前缀恢复最新缓存、以 `run_id` 新 key 滚动保存）与 `openwrt/.ccache`（上限 6GB）在主编译完成后**立即用 `actions/cache/save` 保存**，即使后续精简版打包或发布失败也不会丢失数小时的编译缓存；两类新缓存都确认落盘后，自动删除同分支更早的 `ccache-*` / `toolchain-*` 缓存条目，把仓库缓存总量控制在安全范围内（若本轮缓存未保存成功则跳过清理，避免误删最后的可用缓存）。
- **精简版安全过滤**：ImageBuilder 包列表只取与真实编译产物索引 `Packages.manifest`（兼容 `Packages`）的交集，避免把 Kconfig 内部开关当包名传入导致 `Error 47: no such package`；自动排除与 `dnsmasq-full` / `wpad-openssl` 冲突的默认包，保留 `firewall4` 依赖的 `nftables-json`；同时剔除 Docker 专属依赖（`tini`、`kmod-veth`、`iptables-nft` 等）以减小精简版体积，若确被其它包依赖仍由 apk 自动补装。
- **开机服务与保留配置一致性**：需每次开机生效的逻辑统一放在 `files/etc/init.d/custom-boot`，避免因 `uci-defaults` 只执行一次而在普通重启后失效。
- **第三方源治理（`scripts/diy.sh`）**：
  - 引入 `ddnsto`、`lucky`、`kenzo`、`small` 四个源；清理 `kenzo`/`small` 中与官方源重复的 ddnsto/lucky 包链接，保证使用官方新版插件。
  - 自动清理 `small` 源中残留的 `+boost-system` 依赖（Boost 1.90 起 Boost.System 已改为 header-only，原包被移除）。
  - 官方源自带 Go 1.27（`golang1.27`），不覆盖官方 golang 目录，确保 `sing-box` 等 Go 包正常编译。
  - 预置 AGH 核心使用 GitHub Release 直链下载并核对 `checksums.txt`，避开 API 匿名限流。
- **第三方源的「编译期内置」与「运行时在线」是两件事**：
  - 这四个 `src-git` 源是**源码包**，在编译期被编进固件本体：装好后 `luci-app-lucky`、`luci-app-ddnsto`、`luci-app-adguardhome-tk` 等直接可用（见「软件包」页的已安装列表），不需要运行时联网。
  - 但源码包**没有**对应的 `packages.adb` 二进制索引发布到任何公共服务器，所以运行时 `apk` 查不到它们的新版本 → 这些内置的第三方包**无法在线升级**，只能改包清单重新编译（官方 `luci`/`packages` 源里的包则可正常在线升级）。
  - 若要在线安装/升级第三方插件，用的是 apk 官方的自定义源入口 `/etc/apk/repositories.d/customfeeds.list`（默认内容全部注释）。实测可用的第三方二进制源：
    ```sh
    # /etc/apk/repositories.d/customfeeds.list（取消注释或自行追加）
    https://down.dllkids.xyz/openwrt-feed/25.12/aarch64_cortex-a53/packages.adb
    ```
    该源约 894 个包，含 `luci-app-lucky`/`luci-app-ddnsto`/`luci-app-nikki`/`mihomo`/`luci-app-passwall2` 等第三方插件（`https://github.com/Zerogiven-OpenWRT-Packages/package-feed/raw/main/25.12/packages/aarch64_cortex-a53/packages.adb` 也可用，但只有 9 个包，基本无用）。
    > 注意：第三方源里的同名包是重新打包的版本，`apk upgrade` 时可能覆盖官方包。升级前建议先 `apk policy <包名>` 看清来源与版本，必要时用 `/etc/sysupgrade.conf` 保留或重装对应包。

## 📂 仓库目录结构

```text
├── .github/workflows/
│   ├── build-immortalwrt-rax3000m-emmc.yml  # 双版本主编译 + ImageBuilder 精简版 + 单 Release 合并发布
│   └── check-updates.yml                    # 定时检查上游更新并触发编译
├── files/etc/init.d/custom-boot             # 每次开机幂等优化（看门狗调优、apk 源、AGH 兼容、conntrack sysctl）
├── files/etc/sysctl.d/99-rax3000m.conf      # 网络与连接跟踪 sysctl 轻调优
├── files/etc/uci-defaults/99-custom         # 首启初始化、配置保留保护、启用 custom-boot
├── patch/luci/                              # 内存显示、zram 关联、本地 APK 上传安装补丁
├── scripts/diy.sh                           # 第三方源、包冲突修复、预置 AGH 核心
├── scripts/gen-custom-conf.py               # POSIX sh 兼容的 /etc/custom.conf 生成脚本
└── state/immortalwrt-head.txt               # 上次成功编译的上游 HEAD 记录
```

## 第三方项目致谢
- [ImmortalWrt](https://github.com/immortalwrt/immortalwrt) · [OpenWrt](https://github.com/openwrt/openwrt)
- [AdGuardHome](https://github.com/AdguardTeam/AdGuardHome) · [luci-app-adguardhome (w9315273)](https://github.com/w9315273/luci-app-adguardhome)
- [ddnsto-openwrt-package](https://github.com/linkease/ddnsto-openwrt-package) · [luci-app-lucky](https://github.com/gdy666/luci-app-lucky) · [openwrt-packages (kenzok8)](https://github.com/kenzok8/openwrt-packages) · [small](https://github.com/kenzok8/small)
- LuCI 补丁参考自 sbwml 的 LuCI 补丁集
