#!/bin/bash

#更改默认地址为192.168.0.1
sed -i 's/192.168.1.1/192.168.0.1/g' package/base-files/files/bin/config_generate

# ===== 第三方软件源（feeds）=====
# 格式：名称|仓库URL|分支（分支留空则用 master）
# 追加条目后会自动写入 feeds.conf.default、更新并安装该源；
# 要在固件中内置其中的包，再到工作流的 .config 里启用（如 CONFIG_PACKAGE_luci-app-ddnsto=y）。
EXTRA_FEEDS="
adguardhome|https://github.com/w9315273/luci-app-adguardhome.git|main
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
  ./scripts/feeds update "$name" || { echo "!! 第三方源 $name 更新失败，跳过"; continue; }
  ./scripts/feeds install -a -p "$name" || { echo "!! 第三方源 $name 安装失败，跳过"; continue; }
done

# ===== 调大 rpcd / LuCI RPC 超时（软件包页面等重操作不易超时）=====
sed -i 's/option timeout 30/option timeout 60/g' package/system/rpcd/files/rpcd.config 2>/dev/null || true
sed -i 's/20) \* 1000/60) \* 1000/g' feeds/luci/modules/luci-base/htdocs/luci-static/resources/rpc.js 2>/dev/null || true

# ===== 替换官方 golang 为 kenzok8 的 1.27 分支（kenzo / small 中 Go 类插件需要）=====
if [ -d feeds/packages/lang/golang ]; then
  echo "==> 替换 golang：官方 → kenzok8 1.27"
  rm -rf feeds/packages/lang/golang
  git clone --depth=1 -b 1.27 https://github.com/kenzok8/golang.git feeds/packages/lang/golang || \
    echo "!! golang 1.27 替换失败，沿用官方 golang"
fi

# ===== 预置 AdGuardHome 核心二进制（ARM64，免首次联网下载）=====
# 放到 luci-app-adguardhome-tk 的默认 binpath：/usr/bin/AdGuardHome/AdGuardHome
# 版本可通过 AGH_VERSION 覆盖；下载或校验失败不阻断编译，插件仍可在线更新核心。
# 注意：已在固件内置核心，编译时不要再在 extra_packages 里添加 adguardhome 核心包（路径会冲突）。
AGH_VERSION="${AGH_VERSION:-v1.0.3}"
AGH_ARCH="${AGH_ARCH:-arm64}"
AGH_ASSET="AdGuardHome_linux_${AGH_ARCH}.tar.gz"
AGH_BIN="files/usr/bin/AdGuardHome/AdGuardHome"
echo "==> 预置 AdGuardHome 核心：$AGH_VERSION ($AGH_ARCH)"
(
  set -e
  tmp="$(mktemp -d)"
  trap 'rm -rf "$tmp"' EXIT
  rel="$(curl -fsSL --max-time 30 --retry 2 "https://api.github.com/repos/AdguardTeam/AdGuardHome/releases/tags/${AGH_VERSION}")"
  asset_id="$(printf '%s' "$rel" | python3 -c "import sys,json;d=json.load(sys.stdin);print(next(a['id'] for a in d['assets'] if a['name']=='$AGH_ASSET'))")"
  sum_id="$(printf '%s' "$rel" | python3 -c "import sys,json;d=json.load(sys.stdin);print(next(a['id'] for a in d['assets'] if a['name']=='checksums.txt'))")"
  curl -fsSL --max-time 300 --retry 3 --retry-all-errors -H "Accept: application/octet-stream" \
    "https://api.github.com/repos/AdguardTeam/AdGuardHome/releases/assets/${asset_id}" -o "$tmp/${AGH_ASSET}"
  curl -fsSL --max-time 30 -H "Accept: application/octet-stream" \
    "https://api.github.com/repos/AdguardTeam/AdGuardHome/releases/assets/${sum_id}" -o "$tmp/checksums.txt"
  grep "  \./${AGH_ASSET}\$" "$tmp/checksums.txt" | sed 's|\./||' > "$tmp/expect.sha256"
  (cd "$tmp" && sha256sum -c expect.sha256) || { echo "!! AdGuardHome 核心 SHA256 校验失败"; exit 1; }
  mkdir -p "$(dirname "$AGH_BIN")"
  tar -xzOf "$tmp/${AGH_ASSET}" "./AdGuardHome/AdGuardHome" > "$tmp/AdGuardHome" 2>/dev/null || \
    tar -xzOf "$tmp/${AGH_ASSET}" "AdGuardHome/AdGuardHome" > "$tmp/AdGuardHome"
  [ -s "$tmp/AdGuardHome" ]
  install -m 0755 "$tmp/AdGuardHome" "$AGH_BIN"
  echo "==> 核心已预置：$AGH_BIN ($(du -h "$AGH_BIN" | cut -f1))"
) || echo "!! AdGuardHome 核心预置失败（不影响编译，插件可在线下载核心）"
