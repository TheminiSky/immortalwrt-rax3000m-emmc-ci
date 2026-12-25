#!/bin/bash

#更改默认地址为192.168.6.1
sed -i 's/192.168.1.1/192.168.6.1/g' package/base-files/files/bin/config_generate

# ===== 第三方软件源（feeds）=====
# 格式：名称|仓库URL|分支（分支填 AUTO 时按当前源码自动匹配，留空则用 master）
# 追加条目后会自动写入 feeds.conf.default、更新并安装该源；
# 要在固件中内置其中的包，再到对应 .config 里启用（如 CONFIG_PACKAGE_node=y）。
EXTRA_FEEDS="
node|https://github.com/nxhack/openwrt-node-packages.git|AUTO
"

KVER="$(grep -m1 '^KERNEL_PATCHVER' target/linux/mediatek/Makefile 2>/dev/null | sed -n 's/.*=\s*\([0-9.]*\).*/\1/p')"
[ -z "$KVER" ] && KVER="$(grep -m1 '^KERNEL_PATCHVER' target/linux/generic/Makefile 2>/dev/null | sed -n 's/.*=\s*\([0-9.]*\).*/\1/p')"
case "$KVER" in
  5.4*) NODE_BRANCH="openwrt-21.02" ;;
  *)    NODE_BRANCH="openwrt-23.05" ;;
esac
echo "==> 当前内核 $KVER，第三方 node 源分支选为 $NODE_BRANCH"

for line in $EXTRA_FEEDS; do
  [ -z "$line" ] && continue
  IFS='|' read -r name url branch <<< "$line"
  [ "$branch" = "AUTO" ] && branch="$NODE_BRANCH"
  [ -z "$branch" ] && branch="master"
  if grep -q "^src-git ${name} " feeds.conf.default; then
    echo "==> 第三方源 $name 已存在，跳过"
    continue
  fi
  echo "==> 添加第三方源：$name ($url;$branch)"
  echo "src-git ${name} ${url};${branch}" >> feeds.conf.default
  ./scripts/feeds update "$name" || { echo "!! 第三方源 $name 更新失败，跳过"; continue; }
  if [ "$name" = "node" ]; then
    # 替换官方 node 包软链，避免与第三方 Node 22 冲突
    rm -f package/feeds/packages/node package/feeds/packages/node-*
  fi
  ./scripts/feeds install -a -p "$name" || { echo "!! 第三方源 $name 安装失败，跳过"; continue; }
done
