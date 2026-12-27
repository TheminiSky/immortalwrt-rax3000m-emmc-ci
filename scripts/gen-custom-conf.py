#!/usr/bin/env python3
# 生成 /etc/custom.conf（POSIX sh 语法，兼容 busybox ash）
# 使用单引号转义而非 shlex.quote：shlex.quote 对含换行的值会输出 bash 专用 $'...'，
# busybox ash 不支持；单引号字面换行在 POSIX sh 中合法，仅需把 ' 转义为 '\''。
import os
import sys

KEYS = ["WIFI_SSID", "WIFI_PASSWD", "ROOT_PASSWD", "PPPOE_USER", "PPPOE_PASSWD"]

def shquote(s):
    return "'" + s.replace("'", "'\\''") + "'"

def main():
    lines = []
    for k in KEYS:
        v = os.environ.get(k, "")
        if v:
            lines.append(f"{k}={shquote(v)}")
    if not lines:
        print("==> 未设置 Secrets，跳过 /etc/custom.conf")
        return
    path = sys.argv[1]
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8") as f:
        f.write("\n".join(lines) + "\n")
    os.chmod(path, 0o600)
    print("==> 已生成 /etc/custom.conf（来自 Secrets）")

if __name__ == "__main__":
    main()
