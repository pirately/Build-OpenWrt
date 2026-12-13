#!/usr/bin/env bash
set -euo pipefail
: "${REPO_TOKEN:?}"
git clone --depth=1 https://x-access-token:$REPO_TOKEN@github.com/pirately/OpenWrt_Files
printf 'Private overlay commit: %s\n' "$(git -C OpenWrt_Files rev-parse HEAD)"
cp -f OpenWrt_Files/diy/banner openwrt/package/base-files/files/etc/banner
sed -i "s/%D %V, %C/OpenWrt by Jeffen ${WRT_TIME}/g" openwrt/package/base-files/files/etc/banner
mkdir -p openwrt/files
cp -a OpenWrt_Files/diy/files/. openwrt/files/
cp -f OpenWrt_Files/scripts/diy.sh "$GITHUB_WORKSPACE/scripts/"
if [[ -d OpenWrt_Files/$WRT_PLUGIN/files ]]; then
    cp -a "OpenWrt_Files/$WRT_PLUGIN/files/." openwrt/files/
fi
if [[ "$ENABLE_ADGUARDHOME" != true ]]; then
    rm -rf openwrt/files/etc/adguardhome openwrt/files/etc/config/adguardhome
fi
if [[ "$WRT_PLUGIN" == nikki && -n "${RULE_REPO:-}" ]]; then
    [[ "$RULE_REPO" =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ ]] || exit 1
    git clone --depth=1 "https://x-access-token:$REPO_TOKEN@github.com/$RULE_REPO" rule-source
    printf 'Rule commit: %s\n' "$(git -C rule-source rev-parse HEAD)"
    python3 -c 'import yaml' || python3 -m pip install --user PyYAML
    python3 rule-source/scripts/generate-nikki.py
    python3 "$GITHUB_WORKSPACE/scripts/merge-nikki.py" rule-source/clash/nikki-home.yaml openwrt/files/etc/nikki/profiles/nikki-home.yaml
    rm -rf rule-source
fi
rm -rf OpenWrt_Files
chmod +x "$GITHUB_WORKSPACE/scripts/diy.sh"
