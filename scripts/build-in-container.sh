#!/usr/bin/env bash
# Build the OpenSSH .debs for ONE Ubuntu release inside a disposable container.
# Runs as root in the container; the compile itself runs as an unprivileged user,
# like a distro build daemon would.
#
# Usage: build-in-container.sh <release> <outdir>
#   release  20.04 | 22.04 | 24.04 | 26.04  (must match the container's /etc/os-release)
#   outdir   receives *.deb, SHA256SUMS-<arch> and build.log
#
# Environment:
#   SKIP_TESTS=1         add DEB_BUILD_OPTIONS=nocheck (skip the build-time unit/compat tests)
#   HOST_UID, HOST_GID   chown the outputs to this owner when finished
set -euo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
# shellcheck source=scripts/lib.sh
. "$ROOT/scripts/lib.sh"
# shellcheck source=config/versions.env
. "$ROOT/config/versions.env"

require_container

release=${1:?usage: build-in-container.sh <release> <outdir>}
outdir=${2:?missing outdir}
codename=$(codename_for "$release")

# shellcheck disable=SC1091
. /etc/os-release
[ "${VERSION_ID:-}" = "$release" ] || die "container is Ubuntu ${VERSION_ID:-?}, expected $release"

export DEBIAN_FRONTEND=noninteractive
arch=$(dpkg --print-architecture)
mkdir -p "$outdir"

echo "::group::Install tooling"
apt-get update
# The Docker images are frozen snapshots (the 20.04 one dates from 2025-04); bring them current.
apt-get -y upgrade
apt-get install -y --no-install-recommends \
    build-essential ca-certificates curl dpkg-dev fakeroot gnupg patch tar util-linux xz-utils
if [ "$release" = "20.04" ]; then
    # packaging needs debhelper >= 13.1; focal ships 12.10.
    mirror=$(awk '$1 == "deb" {print $2; exit}' /etc/apt/sources.list)
    echo "deb $mirror focal-backports main universe" > /etc/apt/sources.list.d/focal-backports.list
    apt-get update
    apt-get install -y --no-install-recommends -t focal-backports debhelper
fi
echo "::endgroup::"

work=/build
mkdir -p "$work"

echo "::group::Fetch and verify upstream"
"$ROOT/scripts/fetch-upstream.sh" "$work/dl"
echo "::endgroup::"

echo "::group::Prepare source tree"
"$ROOT/scripts/prepare-source.sh" "$release" "$work/dl/$UPSTREAM_TARBALL" "$work/tree"
echo "::endgroup::"
src="$work/tree/openssh-$UPSTREAM_VERSION"
version=$(cat "$work/tree/VERSION")

echo "::group::Install build dependencies"
( cd "$src" && apt-get build-dep -y --no-install-recommends -o "APT::Build-Profiles=$BUILD_PROFILES" ./ )
echo "::endgroup::"

id -u builder >/dev/null 2>&1 || useradd --create-home --shell /bin/bash builder
chown -R builder:builder "$work/tree"

opts="parallel=$(nproc)"
if [ "${SKIP_TESTS:-0}" = "1" ]; then
    opts="$opts nocheck"
fi
echo "Building $version for Ubuntu $release ($codename, $arch); DEB_BUILD_OPTIONS='$opts' profiles='$BUILD_PROFILES'"

echo "::group::dpkg-buildpackage"
# The single-quoted script is intentional: $1 and $2 expand in the inner bash, not here.
# shellcheck disable=SC2016
runuser -u builder -- env DEB_BUILD_OPTIONS="$opts" \
    bash -c 'cd "$1" && dpkg-buildpackage -us -uc -b -rfakeroot -P"$2"' _ "$src" "$BUILD_PROFILES" \
    2>&1 | tee "$outdir/build.log"
echo "::endgroup::"

# Only regular .deb files; the udebs are for the Debian installer.
cp "$work"/tree/*.deb "$outdir/"
( cd "$outdir" && sha256sum ./*.deb > "SHA256SUMS-$arch" )

if [ -n "${HOST_UID:-}" ] && [ -n "${HOST_GID:-}" ]; then
    chown -R "$HOST_UID:$HOST_GID" "$outdir"
fi

echo "Built packages:"
ls -l "$outdir"/*.deb
