#!/usr/bin/env bash
set -euo pipefail
packages=(maofan-data luci-app-maofan luci-theme-maofan)
case "${1:-}" in
  fetch)
    work=$(mktemp -d)
    trap 'rm -rf "$work"' EXIT
    git clone --depth=1 --branch "$MAOFAN_TAG" https://github.com/huladabang/luci-theme-maofan.git "$work/source"
    mkdir -p package/maofan
    for pkg in "${packages[@]}"; do
      test -f "$work/source/packages/$pkg/Makefile"
      cp -a "$work/source/packages/$pkg" package/maofan/
    done
    git -C "$work/source" rev-parse HEAD
    ;;
  config)
    for pkg in "${packages[@]}"; do
      sed -i -e "/^CONFIG_PACKAGE_${pkg}=/d" -e "/^# CONFIG_PACKAGE_${pkg} is not set$/d" .config
      printf 'CONFIG_PACKAGE_%s=y\n' "$pkg" >> .config
    done
    ;;
  verify)
    for pkg in "${packages[@]}"; do
      grep -qx "CONFIG_PACKAGE_${pkg}=y" .config || { echo "Missing MaoFan package: $pkg" >&2; exit 1; }
    done
    ;;
  *) exit 2;;
esac
