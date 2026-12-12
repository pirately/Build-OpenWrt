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
# Replace source/build metadata while retaining native service, conffiles and install paths.
python3 - "$recipe" "${AGH_TAG#v}" <<'PY'
import re,sys,pathlib
p=pathlib.Path(sys.argv[1]); s=p.read_text()
s,n=re.subn(r'^PKG_VERSION\s*:?=.*$', 'PKG_VERSION:='+sys.argv[2],s,flags=re.M); assert n==1
s=re.sub(r'^PKG_(?:SOURCE[^\s:=]*|HASH|MIRROR_HASH|BUILD_DEPENDS)\s*:?=.*\n','',s,flags=re.M)
s=re.sub(r'^include .*golang[^\n]*\n','',s,flags=re.M)
s=re.sub(r'^\$\(eval \$\(call GoPackage,[^\n]*\n','',s,flags=re.M)
s=re.sub(r'^define Build/(?:Prepare|Compile|Configure)\n.*?^endef\n','',s,flags=re.M|re.S)
# Native install recipes generally use GO_PKG_BUILD_BIN_DIR/AdGuardHome.
s,n=re.subn(r'\$\(GO_PKG_BUILD_BIN_DIR\)/AdGuardHome', '$(PKG_BUILD_DIR)/AdGuardHome',s); assert n>=1, 'Unsupported native AGH install recipe'
block='define Build/Prepare\n\tmkdir -p $(PKG_BUILD_DIR)\n\tcp ./files/AdGuardHome $(PKG_BUILD_DIR)/AdGuardHome\nendef\n\ndefine Build/Compile\nendef\n\ndefine Build/Configure\nendef\n\n'
pos=s.index('$(eval $(call BuildPackage,'); s=s[:pos]+block+s[pos:]; p.write_text(s)
PY
echo "===== AdGuard Home ready ====="
echo "Version: $AGH_TAG"
echo "Package: $recipe"
