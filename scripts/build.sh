#!/usr/bin/env bash
# 编译固件（先确保已执行 scripts/setup.sh）
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILD_DIR="${BUILD_DIR:-$REPO_DIR/../owrt-build}"
SRC="$BUILD_DIR/openwrt"

cd "$SRC"

echo "==> download sources"
make -j"$(nproc)" download

echo "==> clean PON packages"
make package/feeds/pon_userspace/luci-app-pon/clean
make package/feeds/pon_userspace/airoha-pon-debug/clean

echo "==> build"
make -j"$(nproc)" V=s 2>&1 | tee "$BUILD_DIR/build.log"

echo "==> artifacts"
ls -lh bin/targets/airoha/an7581/*.itb
