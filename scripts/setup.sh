#!/usr/bin/env bash
# 拉取固定版本的 OpenWrt + feeds，叠加本仓库的 airoha target 与配置。
# 需在非 root 用户下执行（OpenWrt 禁止 root 编译）。
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=../versions.env
source "$REPO_DIR/versions.env"

BUILD_DIR="${BUILD_DIR:-$REPO_DIR/../owrt-build}"
SRC="$BUILD_DIR/openwrt"

mkdir -p "$BUILD_DIR"

if [ ! -d "$SRC/.git" ]; then
  echo "==> clone openwrt"
  git clone --filter=blob:none --no-checkout "$OPENWRT_REPO" "$SRC"
fi

echo "==> checkout $OPENWRT_COMMIT"
git -C "$SRC" fetch --depth 1 origin "$OPENWRT_COMMIT"
git -C "$SRC" checkout -f "$OPENWRT_COMMIT"

echo "==> overlay target/linux/airoha"
rsync -a --delete "$REPO_DIR/target/linux/airoha/" "$SRC/target/linux/airoha/"

if [ -d "$REPO_DIR/patches/openwrt" ]; then
  echo "==> overlay patches/openwrt"
  rsync -a "$REPO_DIR/patches/openwrt/" "$SRC/"
fi

echo "==> feeds.conf"
cp "$REPO_DIR/feeds.conf" "$SRC/feeds.conf"

cd "$SRC"
echo "==> feeds update"
./scripts/feeds update -a

echo "==> pin feeds"
for pair in \
  "packages:$PACKAGES_COMMIT" \
  "luci:$LUCI_COMMIT" \
  "routing:$ROUTING_COMMIT" \
  "telephony:$TELEPHONY_COMMIT" \
  "pon_drivers:$PON_DRIVERS_COMMIT" \
  "pon_userspace:$PON_USERSPACE_COMMIT"; do
  name="${pair%%:*}"
  commit="${pair##*:}"
  git -C "feeds/$name" checkout -f "$commit"
done

echo "==> apply local feed patches"
for feed in pon_drivers pon_userspace; do
  for p in "$REPO_DIR"/patches/feeds/"$feed"-*.patch; do
    [ -e "$p" ] || continue
    if git -C "feeds/$feed" apply --reverse --check "$p" >/dev/null 2>&1; then
      echo "already applied: $(basename "$p")"
    else
      git -C "feeds/$feed" apply "$p"
      echo "applied: $(basename "$p")"
    fi
  done
done

echo "==> feeds install"
./scripts/feeds install -a

echo "==> .config"
cp "$REPO_DIR/configs/nokia_xg040g.config" "$SRC/.config"
make defconfig

echo "==> done: $SRC"
