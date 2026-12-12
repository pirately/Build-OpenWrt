#!/usr/bin/env bash
set -Eeuo pipefail

# 确保工作目录在 OpenWrt 源码根目录
[ -f "./scripts/feeds" ] || cd ..
ROOT="$PWD"

# 安装和更新软件包函数
UPDATE_PACKAGE() {
    local PKG_NAME=$1
    local PKG_REPO=$2
    local PKG_BRANCH=$3
    local PKG_SPECIAL=${4:-}
    local PKG_LIST=("$PKG_NAME" ${5:-})
    local REPO_NAME=${PKG_REPO#*/}
    local REPO_PATH="./package/$REPO_NAME"

    for NAME in "${PKG_LIST[@]}"; do
        echo "Search directory: $NAME"

        local FOUND_DIRS
        FOUND_DIRS=$(find ./feeds/luci/ ./feeds/packages/ \
            -maxdepth 3 -type d -iname "$NAME" 2>/dev/null)

        if [[ -n "$FOUND_DIRS" ]]; then
            while read -r DIR; do
                rm -rf "$DIR"
                echo "Delete directory: $DIR"
            done <<< "$FOUND_DIRS"
        fi
    done

    git clone --depth=1 --single-branch \
        --branch "$PKG_BRANCH" \
        "https://github.com/$PKG_REPO.git" "$REPO_PATH"

    if [[ "$PKG_SPECIAL" == "pkg" ]]; then
        find "$REPO_PATH"/*/ -maxdepth 3 \
            -type d -iname "*$PKG_NAME*" \
            -prune -exec cp -rf {} ./package \;
        rm -rf "$REPO_PATH"
    fi
}

# 添加第三方 Feeds，避免重复定义
ADD_FEED() {
    local NAME=$1
    local URL=$2

    grep -q "^src-git $NAME " feeds.conf.default ||
        printf 'src-git %s %s\n' "$NAME" "$URL" \
            >> feeds.conf.default
}

case "$WRT_PLUGIN" in
    passwall|passwall2)
        ADD_FEED passwall_packages \
            "https://github.com/Openwrt-Passwall/openwrt-passwall-packages.git^$DEP_HASH"

        ADD_FEED passwall_luci \
            "https://github.com/Openwrt-Passwall/openwrt-${WRT_PLUGIN}.git^$PLUGIN_HASH"
        ;;
    nikki)
        ADD_FEED nikki \
            "https://github.com/nikkinikki-org/OpenWrt-nikki.git^$PLUGIN_HASH"
        ;;
    dae)
        ADD_FEED daeuniverse 'https://github.com/daeuniverse/openwrt-packages.git;main' 
        ;;
    *)
        echo "Unsupported plugin: $WRT_PLUGIN"
        exit 1
        ;;
esac

# 统一更新所有 Feeds
cat feeds.conf.default
./scripts/feeds update -a

if [[ "$WRT_PLUGIN" == dae ]]; then
    git -C feeds/daeuniverse fetch origin "$DAE_FEED_HASH"
    git -C feeds/daeuniverse checkout --detach "$DAE_FEED_HASH"
    ./scripts/feeds update -i
fi

# 按需下载第三方主题
case "$WRT_THEME" in
    maofan)
        bash "$GITHUB_WORKSPACE/scripts/maofan.sh" fetch
        ;;
    argon)
        if ! find feeds/luci -type d -name luci-theme-argon | grep -q .; then
            git clone --depth=1 -b master https://github.com/jerrykuku/luci-theme-argon.git package/luci-theme-argon
        fi
        if ! find feeds/luci -type d -name luci-app-argon-config | grep -q .; then
            git clone --depth=1 https://github.com/jerrykuku/luci-app-argon-config.git package/luci-app-argon-config
        fi
        ;;
    aurora|shadcn)
        UPDATE_PACKAGE "luci-theme-$WRT_THEME" \
            "eamonxg/luci-theme-$WRT_THEME" "master"

        if [[ "$WRT_THEME" == "aurora" ]]; then
            UPDATE_PACKAGE "luci-app-aurora-config" \
                "eamonxg/luci-app-aurora-config" "master"
        fi

        # 删除或替换软件包后刷新索引
        ./scripts/feeds update -i
        ;;
esac

# 移除 ImmortalWrt 自带的 DAE，避免软件包冲突
if [[ "$WRT_PLUGIN" == dae ]]; then
    rm -rf \
        feeds/packages/net/dae \
        feeds/luci/applications/luci-app-dae \
        package/feeds/packages/dae \
        package/feeds/luci/luci-app-dae

    ./scripts/feeds update -i
fi

if [[ "$ENABLE_ADGUARDHOME" == true ]]; then
    bash "$GITHUB_WORKSPACE/scripts/adguardhome.sh"
    ./scripts/feeds update -i
fi

# 统一安装 Feeds
./scripts/feeds install -a

# 强制安装指定的第三方 Feeds
case "$WRT_PLUGIN" in
    passwall|passwall2)
        ./scripts/feeds install -a -f -p passwall_packages
        ./scripts/feeds install -a -f -p passwall_luci
        ;;
    nikki)
        ./scripts/feeds install -a -f -p nikki
        ;;
    dae)
        ./scripts/feeds install -f -p daeuniverse \
            vmlinux-btf-builtin \
            dae \
            luci-lib-daeuniverse \
            luci-app-dae

        git clone --depth=1 \
            --recurse-submodules \
            --shallow-submodules \
            --branch "$DAE_TAG" \
            https://github.com/daeuniverse/dae.git \
            feeds/daeuniverse/dae/src

        # 检查实际使用的软件包来源
        DAE_PKG="$(readlink -f package/feeds/daeuniverse/dae)"

        echo "===== DAE package verification ====="
        echo "DAE version: $DAE_TAG"
        echo "DAE package: $DAE_PKG"

        test -f "$DAE_PKG/Makefile"
        test ! -e package/feeds/packages/dae
        test ! -d feeds/packages/net/dae

        grep -nE 'DAE_VERSION|PKG_VERSION' "$DAE_PKG/Makefile"

        git -C feeds/daeuniverse/dae/src describe --tags --exact-match
        ;;
esac

echo "All package feeds are ready."
# Optional appearance defaults, only for selected theme.
case "$WRT_THEME" in
  argon)
    while IFS= read -r -d '' f; do
      sed -i "s/primary '.*'/primary '#31a1a1'/g; s/'0.2'/'0.5'/g; s/'none'/'bing'/g; s/'600'/'normal'/g" "$f"
    done < <(find feeds/luci package -path '*/luci-app-argon-config/root/etc/config/argon' -type f -print0)
    ;;
  aurora)
    find package/luci-app-aurora-config -name '*.template' -type f -exec sed -i "s/nav_type '.*'/nav_type 'dropdown'/g; s/struct_radius_base '.*'/struct_radius_base '0.125rem'/g" {} +
    ;;
esac
