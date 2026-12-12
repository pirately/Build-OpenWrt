#!/usr/bin/env bash
set -euo pipefail
release() {
  curl -fsSL --retry 3 "https://api.github.com/repos/$1/releases/latest" | jq -er 'select(.draft == false and .prerelease == false) | .tag_name'
}
head_commit() { git ls-remote --exit-code "https://github.com/$1.git" "refs/heads/$2" | awk 'NR==1 {print $1}'; }
resolve_components() {
  AGH_TAG=; MAOFAN_TAG=; DAE_TAG=; DAE_FEED_HASH=; DOONA_TAG=; PLUGIN_HASH=; DEP_HASH=; THEME_HASH=; THEME_CONFIG_HASH=
  if [[ "$ENABLE_ADGUARDHOME" == true ]]; then AGH_TAG=$(release AdguardTeam/AdGuardHome); fi
  case "$WRT_THEME" in
    maofan) MAOFAN_TAG=$(release huladabang/luci-theme-maofan);;
    argon) THEME_HASH=$(head_commit jerrykuku/luci-theme-argon master); THEME_CONFIG_HASH=$(git ls-remote https://github.com/jerrykuku/luci-app-argon-config.git HEAD | cut -f1);;
    aurora|shadcn) THEME_HASH=$(head_commit "eamonxg/luci-theme-$WRT_THEME" master);;
  esac
  case "$WRT_PLUGIN" in
    nikki) PLUGIN_HASH=$(head_commit nikkinikki-org/OpenWrt-nikki main);;
    passwall|passwall2) PLUGIN_HASH=$(head_commit "Openwrt-Passwall/openwrt-$WRT_PLUGIN" main); DEP_HASH=$(head_commit Openwrt-Passwall/openwrt-passwall-packages main);;
    dae) DAE_TAG=$(release daeuniverse/dae); DAE_FEED_HASH=$(head_commit daeuniverse/openwrt-packages main); DOONA_TAG=$(release Zakkaus/doona);;
  esac
  DAE_VERSION=${DAE_TAG#v}
}
component_env() { local k; for k in AGH_TAG MAOFAN_TAG DAE_TAG DAE_VERSION DAE_FEED_HASH DOONA_TAG PLUGIN_HASH DEP_HASH THEME_HASH THEME_CONFIG_HASH; do printf '%s=%s\n' "$k" "${!k}"; done; }
build_key() { { printf '%s\n' "$WRT_REPO" "$WRT_BRANCH" "$WRT_COMMIT"; component_env; git rev-parse HEAD; } | sha256sum | awk '{print "build-success-v3-"$1}'; }
