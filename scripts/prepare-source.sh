#!/usr/bin/env bash
# Assemble a buildable source tree: verified upstream tarball + vendored Ubuntu
# debian/ directory + the per-release patches listed in packaging/overlays/<release>.series.
#
# Usage: prepare-source.sh <release> <upstream-tarball> <workdir>
#   release           20.04 | 22.04 | 24.04
#   upstream-tarball  a tarball that scripts/fetch-upstream.sh already verified
#   workdir           must not exist or be empty; receives openssh-<version>/ and VERSION
set -euo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
# shellcheck source=scripts/lib.sh
. "$ROOT/scripts/lib.sh"
# shellcheck source=config/versions.env
. "$ROOT/config/versions.env"

release=${1:?usage: prepare-source.sh <release> <upstream-tarball> <workdir>}
tarball=${2:?missing upstream tarball}
workdir=${3:?missing workdir}

codename=$(codename_for "$release")
series="$ROOT/packaging/overlays/$release.series"
packaging="$ROOT/packaging/$PACKAGING_FILE"
[ -f "$series" ] || die "no overlay series for $release: $series"
[ -f "$tarball" ] || die "tarball not found: $tarball"

# The vendored packaging must be exactly what was verified against the Ubuntu archive.
echo "$PACKAGING_SHA256  $packaging" | sha256sum -c - >/dev/null || die "packaging SHA256 mismatch"
echo "$PACKAGING_SHA512  $packaging" | sha512sum -c - >/dev/null || die "packaging SHA512 mismatch"

mkdir -p "$workdir"
[ -z "$(ls -A "$workdir")" ] || die "workdir is not empty: $workdir"

tar -xzf "$tarball" -C "$workdir"
src="$workdir/openssh-$UPSTREAM_VERSION"
[ -d "$src" ] || die "expected directory $src after extracting $tarball"
tar -xJf "$packaging" -C "$src"
[ -f "$src/debian/rules" ] || die "debian/rules missing after extracting $PACKAGING_FILE"

applied=()
while IFS= read -r line || [ -n "$line" ]; do
    name=${line%%#*}
    name=$(echo "$name" | tr -d '[:space:]')
    [ -n "$name" ] || continue
    patch_file="$ROOT/packaging/patches/$name"
    [ -f "$patch_file" ] || die "patch listed in $series not found: $name"
    echo "applying $name"
    patch -p1 --fuzz=0 --no-backup-if-mismatch --remove-empty-files -d "$src" < "$patch_file"
    applied+=("$name")
done < "$series"

# The vendored control file names "Ubuntu Developers" as maintainer, but these are not Ubuntu's
# packages: name ourselves. XSBC-Original-Maintainer (Debian's) stays as the credit.
[ -n "${PACKAGE_MAINTAINER:-}" ] || die "PACKAGE_MAINTAINER is not set in config/versions.env"
case "$PACKAGE_MAINTAINER" in
    *' <'*'@'*'>') ;;
    *) die "PACKAGE_MAINTAINER must look like 'Name <address>': $PACKAGE_MAINTAINER" ;;
esac
control="$src/debian/control"
[ "$(grep -c '^Maintainer: ' "$control")" -eq 1 ] || die "expected exactly one Maintainer line in debian/control"
M="$PACKAGE_MAINTAINER" awk '/^Maintainer: /{print "Maintainer: " ENVIRON["M"]; next} {print}' "$control" > "$control.new"
mv "$control.new" "$control"
[ "$(grep -c "^Maintainer: ${PACKAGE_MAINTAINER}\$" "$control")" -eq 1 ] || die "failed to set the Maintainer in debian/control"

version="${PACKAGING_DEB_VERSION}~bpo${release}.${BACKPORT_REVISION}"
if [ "${#applied[@]}" -gt 0 ]; then
    adjustments=$(IFS=,; echo "${applied[*]}")
    adjustments=${adjustments//,/, }
else
    adjustments="none"
fi

{
    printf 'openssh (%s) %s; urgency=medium\n\n' "$version" "$codename"
    printf '  * Rebuild of Ubuntu packaging %s from %s on the signature-verified\n' "$PACKAGING_DEB_VERSION" "$PACKAGING_SUITE"
    printf '    upstream OpenSSH %s tarball, for Ubuntu %s.\n' "$UPSTREAM_VERSION" "$release"
    printf '  * Packaging adjustments for this release: %s.\n' "$adjustments"
    printf '\n -- %s  %s\n\n' "$CHANGELOG_MAINTAINER" "$(date -R -u)"
    cat "$src/debian/changelog"
} > "$src/debian/changelog.new"
mv "$src/debian/changelog.new" "$src/debian/changelog"

echo "$version" > "$workdir/VERSION"
echo "OK: $src ready, version $version"
