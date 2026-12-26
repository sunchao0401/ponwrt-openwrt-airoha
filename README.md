# OpenWrt SNAPSHOT (6.18) + PonWrt PON stack for Nokia XG-040G-MD / XG-040G-TF

基于官方 OpenWrt 主线源码，叠加 PonWrt 的 airoha target、PON 驱动/用户态 feed 与本地修复，
用于编译 Nokia XG-040G-MD、XG-040G-TF（AN7581 / UBI）的固件。

## 仓库结构

```
target/linux/airoha/          # 本次编译使用的 airoha target（来自 PonWrt 22ef18f + 本地修改）
configs/nokia_xg040g.config   # 精简 .config（不含 luci-app-iptv，需要时自行加回）
feeds.conf                    # OpenWrt 官方 feed + pon_drivers / pon_userspace
patches/feeds/
  pon_drivers-rx-mbi-overrun-recovery.patch  # airoha-xpon 默认启用 RX MBI overrun 自动恢复
  pon_userspace-rust.patch    # pon_userspace Rust 包适配主线 rust-package.mk 的补丁
patches/openwrt/              # 叠加到 OpenWrt 主源码树的补丁（如 procd watchdog 28s）
scripts/setup.sh              # 拉取固定版本 OpenWrt、叠加 target/配置
scripts/build.sh              # 下载源码并编译
versions.env                  # 固定的 OpenWrt / 各 feed commit
```

不直接提交整个 OpenWrt 源码树，而是通过 `scripts/setup.sh` 按 `versions.env` 拉取固定 commit
并叠加本仓库内容，这样仓库体积小、可复现、方便随上游更新。

## 相对上游（PonWrt 22ef18f）的本地修改

1. `dts/an758x-nokia_xg-040g-common.dtsi`
   - LAN/label MAC 使用 factory base MAC（`macaddr_factory_3e 0`）
   - PON WAN（gdm2）使用 base+1（`macaddr_factory_3e 1`）
   - 与原厂 hcfg `Lan.Mac.Offset=0 / Wan.Mac.Offset=1` 一致，修复 lan1 与 pon0 MAC 重复问题
2. `dts/an7581.dtsi`
   - i2c0 增加 `resets = <&scuclk EN7581_I2C_MASTER_RST>`
   - i2c1 增加 `resets = <&scuclk EN7581_I2C2_RST>`
3. `patches-6.18/997-clk-en7523-add-pulse-reset-op.patch`
   - 为 `en7581_reset_ops` 增加 `.reset` 脉冲复位实现（assert → 20us → deassert）
   - 配合上面的 `resets` 属性，使 `i2c-mt7621` 的 `device_reset()` 真正复位成功，
     消除 `I2C reset failed!`（此前只加 `resets` 会因 ENOTSUPP 继续报错）
4. `patches/feeds/pon_userspace-rust.patch`
   - `airoha-ponctl` / `airoha-pon-daemons` 改用主线 `include/rust-package.mk`，
     依赖 `@aarch64 +libstd-rust`，解决旧版 rust-package 与 6.18 Rust 工具链不兼容问题
5. `patches/openwrt/package/system/procd/patches/100-watchdog-default-timeout-28.patch`
   - AN7581 硬件看门狗最大超时为 28s，procd 默认 `wdt_drv_timeout = 30` 会导致
     `WDT failed to set timeout 30s: Invalid argument` 并回退到 24s；
     将默认值改为 28s（`wdt_frequency` 仍为 5s）
6. `configs/nokia_xg040g.config`
   - 保留 `CONFIG_PACKAGE_kmod-nft-bridge=y`（iptv 软桥依赖），仅移除 `luci-app-iptv` 相关包
   - 启用 `CONFIG_PACKAGE_kmod-wireguard=y`（`target/linux/airoha/an7581/config-6.18` 增加 `CONFIG_WIREGUARD=m`）
7. `patches/feeds/pon_drivers-rx-mbi-overrun-recovery.patch`
   - 基于 `pon_drivers` `bea1486`（airoha-xpon r72），`PKG_RELEASE` 升到 73
   - `rx_mbi_threshold` 默认值由 0 改为 3（权限 0444 → 0644）：稳态 O5 下出现
     `int=0x8000 fifo=0x180`（RX MBI header/payload overrun）风暴时，10 秒窗口内达到阈值
     即触发 MAC epoch reset（保留 PHY RX）并重新注册，不再需要整机重启
   - `debugfs .../mac` 增加 MAC 错误/恢复计数，新增 `.../recover_mac` 测试入口；
     FIFO 错误日志补充 `ploamd_fifo` / `ploamd_recv` 上下文

## 固定版本

见 `versions.env`，主要包括：

- OpenWrt: `2d24f29baa2b547fe03f7d55e6374b34758cefb6`（Linux 6.18.68）
- pon_drivers: `bea1486fc63c4ad4c381fb179848b64b1a64e04b`
- pon_userspace: `4b9cef832da4ec69e50b8d6a4d8364b750107444`（本地 fork）

## 环境要求

- 非 root 用户，Linux 本地文件系统（ext4），建议 ≥ 50 GB 可用空间、≥ 8 GB 内存
- 依赖安装参考 OpenWrt 官方文档（或 PonWrt README）：
  `apt install build-essential bonnie++ bzip2 ccache clang cmake cpio curl file gawk g++ \
   gcc-multilib git gnutls-dev gperf haveged help2man intltool libc6-dev-i386 libelf-dev \
   libglib2.0-dev libgmp3-dev libltdl-dev libmpc-dev libmpfr-dev libncurses-dev libpython3-dev \
   libreadline-dev libssl-dev libtool libz-dev lld llvm lrzsz mkisofs ninja-build p7zip \
   patch pkgconf python3 python3-pip python3-docutils python3-pyelftools qemu-utils re2c \
   rsync scons squashfs-tools swig texinfo uglifyjs unzip vim wget xmlto xxd zlib1g-dev zstd`

## 编译

```bash
bash scripts/setup.sh
bash scripts/build.sh
```

产物位于 `../owrt-build/openwrt/bin/targets/airoha/an7581/`，包含
`nokia_xg-040g-md-ubi`、`nokia_xg-040g-tf-ubi` 的 sysupgrade 与 initramfs-recovery 镜像。

## 修改 luci-app-iptv 等 pon_userspace 包

包源码位于 `feeds/pon_userspace/luci-app-iptv/`（本仓库使用 fork：`sunchao0401/openwrt-pon-userspace`，上游为 `pbs05/openwrt-pon-userspace`），
`feeds/` 下每个目录是独立的 git 仓库，不会被 OpenWrt 主仓库跟踪，`feeds update` 也会重置它。
因此修改后需选一种方式固化到本仓库：

### 方式 A：导出补丁（小改动）

1. 在构建树里直接改 `feeds/pon_userspace/luci-app-iptv/...`；
2. 导出补丁到本仓库：
   ```bash
   git -C ../owrt-build/openwrt/feeds/pon_userspace diff -- luci-app-iptv \
     > patches/feeds/pon_userspace-iptv-myfix.patch
   ```
3. `scripts/setup.sh` 会按文件名顺序自动应用 `patches/feeds/pon_userspace-*.patch`，
   所以重新 setup/编译时改动会自动生效。

### 方式 B：Fork 自己的 feed（推荐用于长期、较大改动）

1. 在 GitHub fork `pbs05/openwrt-pon-userspace`；
2. 在 fork 的 `main`（或新分支）修改 `luci-app-iptv` 并提交；
3. 把 `feeds.conf` 中 `pon_userspace` 地址改成你的 fork；
4. 把 `versions.env` 的 `PON_USERSPACE_COMMIT` 更新为新提交 SHA；
5. 上游更新时直接 rebase 你的分支即可。

### 本地开发与验证

```bash
# 只重编 IPTV 包，无需全量编译
make package/feeds/pon_userspace/luci-app-iptv/compile V=s -j$(nproc)
# 产物（apk）位于 bin/packages/aarch64_cortex-a53/pon_userspace/
```

刷到设备后可清 LuCI 缓存并重启服务：

```sh
rm -rf /tmp/luci-indexcache* /tmp/luci-modulecache/* /tmp/luci-*cache
/etc/init.d/iptv restart
/etc/init.d/rpcd restart
```

`luci-app-iptv` 的关键文件：

- `root/etc/config/iptv`：UCI 配置
- `root/etc/init.d/iptv`：服务脚本
- `root/usr/libexec/iptv-apply`：配置应用到 nftables/bridge 的核心逻辑
- `po/zh_Hans/iptv.po`：中文翻译

## 说明与限制

- **XG-040G-TF（Nokia）** 来自 PonWrt 原生机型；**XG-140G-TF** 当前不被支持，需另行补 DTS/分区适配。
- 刷机前需备份整片 flash（`an758x-stock2ubi`）并用 `uboot-an758x` 建立 UBI 布局；刷后恢复原机
  `bosa`、`ri` 两个校准/身份分区，否则 PON 无法注册。
- 已知日志修复：
  - `WDT failed to set timeout 30s`：已通过 procd 补丁将默认超时改为 28s 修复
  - `i2c reset failed!` 已通过本次补丁消除
  - `XG-PON MAC error`（`int=0x8000 fifo=0x180`）风暴导致断网：已通过 pon_drivers 补丁启用
    RX MBI overrun 自动恢复（实测约 19 秒回到 O5 并重拨成功）
- 上游 PonWrt 每 6.18 更新可能调整 target，合并时先 diff `target/linux/airoha`。

## 许可与致谢

- OpenWrt：GPL-2.0
- PonWrt / openwrt-pon-drivers / openwrt-pon-userspace：GPL-2.0-only
- 本仓库仅做移植与适配，修改部分同样遵循 GPL-2.0
