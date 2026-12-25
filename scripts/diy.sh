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
