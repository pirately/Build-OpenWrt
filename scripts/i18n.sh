#!/usr/bin/env bash
set -euo pipefail
# defconfig has generated the package Kconfig. Only select available translations.
test -s tmp/.config-package.in
mapfile -t translations < <(awk '$1=="config" && $2 ~ /^PACKAGE_luci-i18n-.*-zh-cn$/ {print $2}' tmp/.config-package.in | sort -u)
for symbol in "${translations[@]}"; do
  name=${symbol#PACKAGE_luci-i18n-}; name=${name%-zh-cn}
  if grep -Eq "^CONFIG_PACKAGE_luci-(app|mod|theme|proto)-${name}=y$" .config || [[ "$name" == base ]]; then
    sed -i -e "/^CONFIG_${symbol}=/d" -e "/^# CONFIG_${symbol} is not set$/d" .config
    printf 'CONFIG_%s=y\n' "$symbol" >> .config
  fi
done
make defconfig
printf '\n===== Selected Chinese translations =====\n'
grep -E '^CONFIG_PACKAGE_luci-i18n-.*-zh-cn=y$' .config || true
