#!/usr/bin/env bash
# Maintainer helper (run by a human when bumping the vendored packaging).
#
# Proves that a debian.tar.xz is exactly what the Ubuntu archive publishes:
#   InRelease  --gpgv(Ubuntu archive key)-->  hash of <component>/source/Sources.xz
#   Sources.xz --SHA512------------------->  Checksums-Sha512 of the file
#
# Usage:
#   verify-ubuntu-packaging.sh <suite> <source-package> <version> <file>
# Example:
#   verify-ubuntu-packaging.sh tenacious-proposed openssh 1:10.6p2-1ubuntu2 \
#       packaging/openssh_10.6p2-1ubuntu2.debian.tar.xz
#
# Environment:
#   UBUNTU_KEYRING  keyring holding the archive signing key
#                   (default: /usr/share/keyrings/ubuntu-archive-keyring.gpg)
#   UBUNTU_MIRROR   archive base URL (default: https://archive.ubuntu.com/ubuntu)
#   COMPONENT       archive component to read (default: main)
set -euo pipefail

if [ "$#" -ne 4 ]; then
    sed -n '2,17p' "$0" >&2
    exit 2
fi
suite=$1 pkg=$2 version=$3 file=$4
keyring=${UBUNTU_KEYRING:-/usr/share/keyrings/ubuntu-archive-keyring.gpg}
mirror=${UBUNTU_MIRROR:-https://archive.ubuntu.com/ubuntu}
component=${COMPONENT:-main}

[ -r "$keyring" ] || { echo "error: keyring not readable: $keyring" >&2; exit 1; }
[ -f "$file" ] || { echo "error: file not found: $file" >&2; exit 1; }

tmp=$(mktemp -d)
trap 'if [ -n "${tmp:-}" ] && [ -d "$tmp" ]; then rm -rf -- "$tmp"; fi' EXIT

echo "[1/4] Fetch and verify InRelease for suite '$suite'"
curl -fsSL -o "$tmp/InRelease" "$mirror/dists/$suite/InRelease"
# --output writes only the cleartext that the signature actually covers.
gpgv --quiet --keyring "$keyring" --output "$tmp/Release.signed" "$tmp/InRelease"

echo "[2/4] Read the SHA512 of $component/source/Sources.xz from the signed text"
want=$(awk -v path="$component/source/Sources.xz" '
    /^SHA512:/ {f=1; next}
    /^[A-Za-z]/ {f=0}
    f && $3 == path {print $1; exit}' "$tmp/Release.signed")
[ -n "$want" ] || { echo "error: no SHA512 entry for $component/source/Sources.xz" >&2; exit 1; }

echo "[3/4] Fetch Sources.xz and compare"
curl -fsSL -o "$tmp/Sources.xz" "$mirror/dists/$suite/$component/source/Sources.xz"
got=$(sha512sum "$tmp/Sources.xz" | cut -d' ' -f1)
[ "$got" = "$want" ] || { echo "error: Sources.xz hash mismatch" >&2; exit 1; }

echo "[4/4] Find $pkg $version and compare Checksums-Sha512 with $(basename "$file")"
xz -dc "$tmp/Sources.xz" | awk -v pkg="$pkg" -v ver="$version" '
    BEGIN {RS=""; FS="\n"}
    {
        p=""; v=""
        for (i=1; i<=NF; i++) {
            if ($i ~ /^Package: /) p=substr($i, 10)
            if ($i ~ /^Version: /) v=substr($i, 10)
        }
        if (p == pkg && v == ver) {print; found=1}
    }
    END {exit found ? 0 : 1}' > "$tmp/stanza" \
    || { echo "error: $pkg $version is not in $suite/$component Sources" >&2; exit 1; }

name=$(basename "$file")
listed=$(awk -v n="$name" '
    /^Checksums-Sha512:/ {f=1; next}
    /^[^ ]/ {f=0}
    f && $3 == n {print $1; exit}' "$tmp/stanza")
[ -n "$listed" ] || { echo "error: $name not listed in Checksums-Sha512" >&2; exit 1; }
actual=$(sha512sum "$file" | cut -d' ' -f1)
[ "$listed" = "$actual" ] || { echo "error: $name does not match the archive" >&2; exit 1; }

echo
echo "OK: $name is the file published in $suite ($pkg $version)."
echo "sha512  $actual"
echo "sha256  $(sha256sum "$file" | cut -d' ' -f1)"
