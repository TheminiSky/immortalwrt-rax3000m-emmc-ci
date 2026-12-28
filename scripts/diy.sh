#!/bin/bash

#更改默认地址为192.168.0.1
sed -i 's/192.168.1.1/192.168.0.1/g' package/base-files/files/bin/config_generate

# ===== 关闭 MT7981 看门狗 pretimeout panic（改用 noop governor）=====
# 上游 filogic config-6.12 默认 CONFIG_WATCHDOG_PRETIMEOUT_DEFAULT_GOV_PANIC=y，
# 且 pretimeout 为 timeout/2（31s -> 15s）：Docker 瞬时内存/IO 卡顿 15s 即触发 panic 重启。
# 改为 noop governor 后，pretimeout 事件只写内核日志，31s 硬超时仍由 procd 每 5s 喂狗兜底。
# 直接改 target config（而非 .config 的 CONFIG_KERNEL_*）：Config-kernel.in 未暴露该符号，
# 写进 .config 会在 make defconfig 时被丢弃；target config 会经 LINUX_CONF_CMD 合入内核配置。
WDT_CFG="target/linux/mediatek/filogic/config-6.12"
[ -f "$WDT_CFG" ] || { echo "!! 未找到 $WDT_CFG，无法调整看门狗 pretimeout governor"; exit 1; }
sed -i \
  -e 's/^# CONFIG_WATCHDOG_PRETIMEOUT_GOV_NOOP is not set$/CONFIG_WATCHDOG_PRETIMEOUT_GOV_NOOP=y/' \
  -e 's/^CONFIG_WATCHDOG_PRETIMEOUT_DEFAULT_GOV_PANIC=y$/CONFIG_WATCHDOG_PRETIMEOUT_DEFAULT_GOV_NOOP=y/' \
  "$WDT_CFG"
grep -q '^CONFIG_WATCHDOG_PRETIMEOUT_GOV_NOOP=y$' "$WDT_CFG" || { echo "!! 无法启用 noop pretimeout governor"; exit 1; }
grep -q '^CONFIG_WATCHDOG_PRETIMEOUT_DEFAULT_GOV_NOOP=y$' "$WDT_CFG" || { echo "!! 无法设置默认 noop pretimeout governor"; exit 1; }
! grep -q '^CONFIG_WATCHDOG_PRETIMEOUT_DEFAULT_GOV_PANIC=y$' "$WDT_CFG" || { echo "!! 默认 panic governor 未关闭"; exit 1; }
echo "==> 已将 $WDT_CFG 默认 pretimeout governor 改为 noop"

# ===== 第三方软件源（feeds）=====
# 格式：名称|仓库URL|分支（分支留空则用 master）
# 追加条目后会自动写入 feeds.conf.default、更新并安装该源；
# 要在固件中内置其中的包，再到工作流的 .config 里启用（如 CONFIG_PACKAGE_luci-app-ddnsto=y）。
EXTRA_FEEDS="
ddnsto|https://github.com/linkease/ddnsto-openwrt-package.git|main
lucky|https://github.com/gdy666/luci-app-lucky.git|main
kenzo|https://github.com/kenzok8/openwrt-packages.git|master
small|https://github.com/kenzok8/small.git|master
"

for line in $EXTRA_FEEDS; do
  [ -z "$line" ] && continue
  IFS='|' read -r name url branch <<< "$line"
  [ -z "$branch" ] && branch="master"
  if grep -q "^src-git ${name} " feeds.conf.default; then
    echo "==> 第三方源 $name 已存在，跳过"
    continue
  fi
  echo "==> 添加第三方源：$name ($url;$branch)"
  echo "src-git ${name} ${url};${branch}" >> feeds.conf.default
  ./scripts/feeds update "$name" || { echo "!! 第三方源 $name 更新失败，跳过"; sed -i "/^src-git ${name} /d" feeds.conf.default; continue; }

  # ===== 修复 small 源里已失效的 boost-system 依赖 =====
  # ImmortalWrt 25.12 的 boost 1.90.0 中 Boost.System 已是 header-only，
  # 上游不再提供 boost-system 包；kenzok8/small 的 trojan / trojan-plus 仍写 +boost-system，
  # 会在依赖扫描时报 "has a dependency on 'boost-system', which does not exist"，
  # 且日后在软件包页面安装这两个包时无法解析依赖。Boost 头文件由 +boost 提供，直接删掉即可。
  if [ "$name" = "small" ]; then
    for mf in $(grep -rl 'boost-system' feeds/small --include=Makefile 2>/dev/null); do
      sed -i 's/[[:space:]]*+boost-system//g' "$mf"
      echo "==> 已移除 $mf 中不存在的 boost-system 依赖"
    done
    # 只重建索引（-i），不从远端重新拉取覆盖刚修改的 Makefile
    ./scripts/feeds update -i "$name" || echo "!! small 源索引重建失败"
  fi

  ./scripts/feeds install -a -p "$name" || { echo "!! 第三方源 $name 安装失败，跳过"; continue; }
done

# 清理第三方综合源与 ddnsto/lucky 官方专用源之间的重复包链接，
# 避免 OpenWrt 扫描到同名 Makefile 时采用 kenzok8 源里的旧版插件而非官方源版本。
for dup in ddnsto luci-app-ddnsto lucky luci-app-lucky; do
  for feed in kenzo small; do
    if [ -e "package/feeds/$feed/$dup" ] || [ -L "package/feeds/$feed/$dup" ]; then
      rm -f "package/feeds/$feed/$dup" && echo "==> 已移除重复包链接 package/feeds/$feed/$dup（保留官方专用源版本）"
    fi
  done
done

# ===== 非官方 AdGuardHome LuCI 插件（单包扁平仓库，不能作为 src-git feed）=====
# w9315273/luci-app-adguardhome 根目录直接就是 Makefile（无子目录包结构），
# 当作 feed 会导致 feeds update 生成空索引、index missing、插件无法被识别。
# 直接克隆到 package/ 下由 OpenWrt 构建系统当作内置包识别。
if [ ! -f package/luci-app-adguardhome-tk/Makefile ]; then
  echo "==> 导入 luci-app-adguardhome-tk（单包仓库 → package/）"
  git clone --depth=1 -b main https://github.com/w9315273/luci-app-adguardhome.git \
    package/luci-app-adguardhome-tk || echo "!! 导入失败，后续 defconfig 强校验会终止编译"
fi

# ===== 调大 rpcd / LuCI RPC 超时（软件包页面等重操作不易超时）=====
sed -i 's/option timeout 30/option timeout 60/g' package/system/rpcd/files/rpcd.config 2>/dev/null || true
sed -i 's/20) \* 1000/60) \* 1000/g' feeds/luci/modules/luci-base/htdocs/luci-static/resources/rpc.js 2>/dev/null || true

# ===== golang 保持官方多版本目录不变 =====
# ImmortalWrt 25.12 官方 feeds/packages/lang/golang 已自带 golang1.27（Go 1.27.5），
#  kenzo/small 中 Go 类插件的 PKG_BUILD_DEPENDS:=golang1.27/host 由官方包直接满足。
#  不要用 kenzok8/golang 覆盖整个目录：那会删掉 golang1.27 子包导致依赖报错。

# ===== 预置 AdGuardHome 核心二进制（ARM64，免首次联网下载）=====
# 放到 luci-app-adguardhome-tk 的默认 binpath：/usr/bin/AdGuardHome/AdGuardHome
# 版本可通过 AGH_VERSION 覆盖；下载或校验失败将终止编译，确保固件内置核心完整。
# 注意：直接下载 GitHub 公开 Release 文件（不走 api.github.com，避免 Actions 共享 IP 匿名 API 403 限流）。
# 已在固件内置核心，编译时不要再在 extra_packages 里添加 adguardhome 核心包（路径会冲突）。
AGH_VERSION="${AGH_VERSION:-v1.0.3}"
AGH_ARCH="${AGH_ARCH:-arm64}"
AGH_ASSET="AdGuardHome_linux_${AGH_ARCH}.tar.gz"
AGH_BIN="files/usr/bin/AdGuardHome/AdGuardHome"
AGH_DL="https://github.com/AdguardTeam/AdGuardHome/releases/download/${AGH_VERSION}"
echo "==> 预置 AdGuardHome 核心：$AGH_VERSION ($AGH_ARCH)"
(
  set -e
  tmp="$(mktemp -d)"
  trap 'rm -rf "$tmp"' EXIT
  curl -fL --max-time 300 --retry 4 --retry-all-errors "$AGH_DL/${AGH_ASSET}" -o "$tmp/${AGH_ASSET}"
  curl -fL --max-time 60 --retry 4 --retry-all-errors "$AGH_DL/checksums.txt" -o "$tmp/checksums.txt"
  grep "  \./${AGH_ASSET}\$" "$tmp/checksums.txt" | sed 's|\./||' > "$tmp/expect.sha256"
  [ -s "$tmp/expect.sha256" ] || { echo "!! checksums.txt 中未找到 $AGH_ASSET 条目"; exit 1; }
  (cd "$tmp" && sha256sum -c expect.sha256) || { echo "!! AdGuardHome 核心 SHA256 校验失败"; exit 1; }
  mkdir -p "$(dirname "$AGH_BIN")"
  tar -xzOf "$tmp/${AGH_ASSET}" "./AdGuardHome/AdGuardHome" > "$tmp/AdGuardHome" 2>/dev/null || \
    tar -xzOf "$tmp/${AGH_ASSET}" "AdGuardHome/AdGuardHome" > "$tmp/AdGuardHome"
  [ -s "$tmp/AdGuardHome" ]
  install -m 0755 "$tmp/AdGuardHome" "$AGH_BIN"
  echo "==> 核心已预置：$AGH_BIN ($(du -h "$AGH_BIN" | cut -f1))"
) || { echo "!! AdGuardHome 核心预置失败，终止编译（请检查网络、AGH_VERSION 或 checksums.txt）"; exit 1; }
