#!/usr/bin/env bash
set -Eeuo pipefail

trap 'echo "::error file=adguardhome.sh,line=$LINENO::Failed: $BASH_COMMAND" >&2' ERR

: "${WRT_TARGET:?WRT_TARGET is not set}"
: "${AGH_TAG:?AGH_TAG is not set}"

echo "===== AdGuard Home ====="
echo "Target: $WRT_TARGET"
echo "Version: $AGH_TAG"

[[ "$WRT_TARGET" == x86_64 ]] || { echo 'AGH binary packaging currently supports x86_64 only' >&2; exit 1; }
mapfile -t recipes < <(
    find feeds/packages -iname adguardhome \
        -type d -exec find {} -maxdepth 1 \
        -name Makefile -type f \;
)

if [[ ${#recipes[@]} != 1 ]]; then
    echo "::error::Expected one AGH Makefile, found ${#recipes[@]}"
    printf '%s\n' "${recipes[@]}"
    exit 1
fi

recipe=${recipes[0]}
echo "AGH Makefile: $recipe"
echo "===== Original AdGuard Home Makefile ====="
cat "$recipe"
echo "===== AdGuard Home package files ====="
ls -la "$(dirname "$recipe")/files"

work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
asset=AdGuardHome_linux_amd64.tar.gz
url="https://github.com/AdguardTeam/AdGuardHome/releases/download/$AGH_TAG"
curl -fsSL --retry 3 "$url/$asset" -o "$work/$asset"
curl -fsSL --retry 3 "$url/checksums.txt" -o "$work/checksums.txt"
echo "===== Verifying AdGuard Home SHA256 ====="

(
    cd "$work"

    python3 - "$asset" <<'PY'
import re
import sys
import hashlib
from pathlib import Path

asset = sys.argv[1]
checksums = Path("checksums.txt").read_text()
matches = []

for line in checksums.splitlines():
    if asset not in line:
        continue

    hashes = re.findall(
        r"(?<![0-9a-fA-F])[0-9a-fA-F]{64}(?![0-9a-fA-F])",
        line
    )

    if len(hashes) == 1:
        matches.append(hashes[0].lower())

if len(matches) != 1:
    print("::error::Unable to identify unique SHA256 checksum")
    print(checksums)
    sys.exit(1)

expected = matches[0]

with open(asset, "rb") as f:
    actual = hashlib.file_digest(f, "sha256").hexdigest()

print(f"Expected SHA256: {expected}")
print(f"Actual SHA256:   {actual}")

if actual != expected:
    sys.exit("SHA256 verification failed")

print(f"{asset}: OK")
PY
)
echo "===== Extracting AdGuard Home ====="

mkdir -p "$work/extracted"
tar -xzf "$work/$asset" -C "$work/extracted"

mapfile -t binaries < <(
    find "$work/extracted" -type f -name AdGuardHome
)

if [[ ${#binaries[@]} -ne 1 ]]; then
    echo "::error::Expected one AGH binary, found ${#binaries[@]}"
    tar -tzf "$work/$asset"
    exit 1
fi

binary="${binaries[0]}"

echo "AGH binary: $binary"

chmod +x "$binary"

echo "===== Checking AdGuard Home version ====="
"$binary" --version | grep -F "${AGH_TAG#v}"

echo "===== Installing AdGuard Home binary ====="
mkdir -p "$(dirname "$recipe")/files"
install -m 0755 "$binary" "$(dirname "$recipe")/files/AdGuardHome"

echo "===== Generating AdGuard Home Makefile ====="

cat > "$recipe" <<'MAKEFILE'
# SPDX-License-Identifier: GPL-2.0-only

include $(TOPDIR)/rules.mk

PKG_NAME:=adguardhome
PKG_VERSION:=__AGH_VERSION__
PKG_RELEASE:=1

PKG_BUILD_DIR:=$(BUILD_DIR)/AdGuardHome-$(PKG_VERSION)

PKG_LICENSE:=GPL-3.0-only
PKG_CPE_ID:=cpe:/a:adguard:adguardhome

include $(INCLUDE_DIR)/package.mk

define Package/adguardhome
  SECTION:=net
  CATEGORY:=Network
  TITLE:=Network-wide ads and trackers blocking DNS server
  URL:=https://github.com/AdguardTeam/AdGuardHome
  DEPENDS:=@TARGET_x86_64 +ca-bundle
  USERID:=adguardhome=853:adguardhome=853
endef

define Package/adguardhome/description
  Free and open source, powerful network-wide ads and trackers blocking DNS server.
endef

define Package/adguardhome/conffiles
/etc/adguardhome/adguardhome.yaml
/etc/config/adguardhome
endef

define Build/Prepare
	$(INSTALL_DIR) $(PKG_BUILD_DIR)
	$(INSTALL_BIN) ./files/AdGuardHome $(PKG_BUILD_DIR)/AdGuardHome
endef

define Build/Configure
endef

define Build/Compile
endef

define Package/adguardhome/install
	$(INSTALL_DIR) $(1)/usr/bin
	$(INSTALL_BIN) $(PKG_BUILD_DIR)/AdGuardHome $(1)/usr/bin/AdGuardHome

	$(INSTALL_DIR) $(1)/etc/capabilities
	$(INSTALL_CONF) ./files/adguardhome.json $(1)/etc/capabilities/adguardhome.json

	$(INSTALL_DIR) $(1)/etc/config
	$(INSTALL_CONF) ./files/adguardhome.conf $(1)/etc/config/adguardhome

	$(INSTALL_DIR) $(1)/etc/init.d
	$(INSTALL_BIN) ./files/adguardhome.init $(1)/etc/init.d/adguardhome

	$(INSTALL_DIR) $(1)/etc/sysctl.d
	$(INSTALL_CONF) ./files/adguardhome.sysctl $(1)/etc/sysctl.d/50-adguardhome.conf

	$(INSTALL_DIR) $(1)/etc/uci-defaults
	$(INSTALL_BIN) ./files/adguardhome.defaults $(1)/etc/uci-defaults/adguardhome
endef

$(eval $(call BuildPackage,adguardhome))
MAKEFILE

sed -i "s/__AGH_VERSION__/${AGH_TAG#v}/g" "$recipe"

echo "===== Checking package files ====="

for file in \
    AdGuardHome \
    adguardhome.json \
    adguardhome.conf \
    adguardhome.init \
    adguardhome.sysctl \
    adguardhome.defaults
do
    if [[ ! -s "$(dirname "$recipe")/files/$file" ]]; then
        echo "::error::Missing AGH package file: $file"
        exit 1
    fi
done

echo "===== Checking AdGuard Home service ====="
grep -nE 'AdGuardHome|/usr/bin|/usr/sbin' \
    "$(dirname "$recipe")/files/adguardhome.init"

echo "===== Generated AdGuard Home Makefile ====="
cat "$recipe"
echo "===== AdGuard Home ready ====="
echo "Version: $AGH_TAG"
echo "Package: $recipe"
