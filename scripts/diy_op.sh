#!/bin/bash
set -euo pipefail
ROOT="$PWD"

# ImmortalWrt 默认设置包
if [[ "$WRT_REPO" != *"immortalwrt/immortalwrt"* ]]; then
  git clone --depth=1 --filter=blob:none --sparse \
    https://github.com/immortalwrt/immortalwrt.git "$ROOT/immortalwrt-defaults"
  (cd "$ROOT/immortalwrt-defaults" && git sparse-checkout set package/emortal/default-settings && cp -a package/emortal/default-settings "$ROOT/package/")
  rm -rf "$ROOT/immortalwrt-defaults"
fi

# 修改固件版本信息
# 加入作者信息, %Y表示4位数年份如2023, %y表示2位数年份如23
INFO_FILE="package/base-files/files/etc/openwrt_release"
if [[ -f "$INFO_FILE" ]]; then
  sed -i "s/DISTRIB_REVISION='[^']*'/DISTRIB_REVISION='${WRT_TIME}'/" "$INFO_FILE"
  sed -i "s/DISTRIB_DESCRIPTION='[^']*'/DISTRIB_DESCRIPTION='ImmortalWrt by Jeffen (${WRT_BRANCH})'/" "$INFO_FILE"
fi

cat >> .config <<'KCONFIG'
CONFIG_PACKAGE_default-settings=y
CONFIG_PACKAGE_default-settings-chn=y
CONFIG_KERNEL_BUILD_USER="Jeffen"
CONFIG_KERNEL_BUILD_DOMAIN="ImmortalWrt"
KCONFIG

# 相关插件
if [[ $WRT_PLUGIN == "passwall" ]] ; then
  # 增加luci界面
  echo "CONFIG_PACKAGE_luci-app-passwall=y" >> .config
  # 关闭不需要的 多余插件
  echo "CONFIG_PACKAGE_shadowsocks-rust-sslocal=n" >> .config
  echo "CONFIG_PACKAGE_luci-app-passwall_INCLUDE_Shadowsocks_Rust_Client=n" >> .config
  echo "CONFIG_PACKAGE_luci-app-passwall_INCLUDE_Shadowsocks_Rust_Server=n" >> .config
  echo "CONFIG_PACKAGE_luci-app-passwall_INCLUDE_Simple_Obfs=n" >> .config
  echo "CONFIG_PACKAGE_luci-app-passwall_INCLUDE_V2ray_Plugin=n" >> .config
fi
if [[ $WRT_PLUGIN == "passwall2" ]] ; then
  echo "CONFIG_PACKAGE_luci-app-passwall2=y" >> .config
  # 适配新版 PassWall2 Makefile 的单选菜单（同时包含 Xray 和 SingBox）
  echo "CONFIG_PACKAGE_luci-app-passwall2_Basic_Core_All=y" >> .config
  # 强制选中底层内核包
  # echo "CONFIG_PACKAGE_xray-core=y" >> .config
  # echo "CONFIG_PACKAGE_sing-box=y" >> .config
  # 关闭不需要的 多余插件
  echo "CONFIG_PACKAGE_luci-app-passwall_INCLUDE_Haproxy=n" >> .config
  echo "CONFIG_PACKAGE_luci-app-passwall_INCLUDE_Shadowsocks_Rust_Client=n" >> .config
  echo "CONFIG_PACKAGE_luci-app-passwall_INCLUDE_Shadowsocks_Rust_Server=n" >> .config
  echo "CONFIG_PACKAGE_luci-app-passwall_INCLUDE_Simple_Obfs=n" >> .config
  echo "CONFIG_PACKAGE_luci-app-passwall_INCLUDE_SingBox=n" >> .config
  echo "CONFIG_PACKAGE_luci-app-passwall_INCLUDE_SmartDNS=n" >> .config
  echo "CONFIG_PACKAGE_luci-app-passwall_INCLUDE_V2ray_Geoview=n" >> .config
  echo "CONFIG_PACKAGE_luci-app-passwall_INCLUDE_V2ray_Plugin=n" >> .config
  echo "CONFIG_PACKAGE_luci-app-passwall_INCLUDE_Xray=n" >> .config
  echo "CONFIG_PACKAGE_luci-app-passwall2_INCLUDE_Shadowsocks_Rust_Client=n" >> .config
  echo "CONFIG_PACKAGE_luci-app-passwall2_INCLUDE_Shadowsocks_Rust_Server=n" >> .config
  echo "CONFIG_PACKAGE_luci-app-passwall2_INCLUDE_ShadowsocksR_Libev_Client=n" >> .config
  echo "CONFIG_PACKAGE_luci-app-passwall2_INCLUDE_Simple_Obfs=n" >> .config
  echo "CONFIG_PACKAGE_luci-app-passwall2_INCLUDE_V2ray_Plugin=n" >> .config
  echo "CONFIG_PACKAGE_v2ray-plugin=n" >> .config
fi
if [[ $WRT_PLUGIN == "nikki" ]] ; then
  # 增加luci界面
  echo "CONFIG_PACKAGE_nikki=y" >> .config
  echo "CONFIG_PACKAGE_luci-app-nikki=y" >> .config
  echo "CONFIG_PACKAGE_luci-i18n-nikki-zh-cn=y" >> .config
fi
if [[ "$ENABLE_ADGUARDHOME" == true ]]; then
  echo "CONFIG_PACKAGE_adguardhome=y" >> .config
fi
# DAE
if [[ "$WRT_PLUGIN" == "dae" ]]; then
  cat "$GITHUB_WORKSPACE/config/dae.config" >> .config

  # 下载 doona Web UI
  (
    set -euo pipefail

    echo "Installing doona ${DOONA_TAG}..."

    WORK_DIR="$(mktemp -d)"
    trap 'rm -rf "$WORK_DIR"' EXIT

    FILE="doona-${DOONA_TAG#v}.tar.gz"
    BASE_URL="https://github.com/Zakkaus/doona/releases/download/${DOONA_TAG}"
    DEST_DIR="$ROOT/files/usr/share/doona-web"

    curl -fsSL --retry 3 \
      "$BASE_URL/$FILE" \
      -o "$WORK_DIR/$FILE"

    curl -fsSL --retry 3 \
      "$BASE_URL/SHA256SUMS" \
      -o "$WORK_DIR/SHA256SUMS"

    # SHA256 校验
    (
      cd "$WORK_DIR"
      awk -v f="$FILE" '$2 == f' SHA256SUMS | sha256sum -c -
    )

    # 安装 Web UI
    mkdir -p "$DEST_DIR"
    tar -xzf "$WORK_DIR/$FILE" -C "$DEST_DIR"

    test -s "$DEST_DIR/index.html"

    echo "doona ${DOONA_TAG} installed successfully."

    # 输出编译版本信息
    if [[ -n "${GITHUB_STEP_SUMMARY:-}" ]]; then
      printf 'DAE=%s\nFeed=%s\ndoona=%s\n' \
        "$DAE_TAG" "$DAE_FEED_HASH" "$DOONA_TAG" \
        >> "$GITHUB_STEP_SUMMARY"
    fi
  )
fi
