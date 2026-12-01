#!/usr/bin/env bash
set -Eeuo pipefail

# DAE 最新正式版本
DAE_TAG=$(curl -fsSL --retry 3 \
  https://api.github.com/repos/daeuniverse/dae/releases/latest |
  jq -er '.tag_name')

[[ "$DAE_TAG" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]]

# DAE 官方 OpenWrt feed
DAE_FEED_HASH=$(git ls-remote --exit-code \
  https://github.com/daeuniverse/openwrt-packages.git \
  refs/heads/main | awk '{print $1}')

[[ "$DAE_FEED_HASH" =~ ^[a-f0-9]{40}$ ]]

# doona 最新发布版本（包含预发行版）
DOONA_TAG=$(curl -fsSL --retry 3 \
  'https://api.github.com/repos/Zakkaus/doona/releases?per_page=30' |
  jq -er '[.[] | select(.draft == false)][0].tag_name')

[[ "$DOONA_TAG" =~ ^v[0-9]+\.[0-9]+\.[0-9]+(-[a-zA-Z0-9.]+)?$ ]]

# 输出版本信息
printf 'DAE_TAG=%s\nDAE_VERSION=%s\nDAE_FEED_HASH=%s\nDOONA_TAG=%s\n' \
  "$DAE_TAG" "${DAE_TAG#v}" "$DAE_FEED_HASH" "$DOONA_TAG"