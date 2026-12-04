#!/usr/bin/env bash
# Turn the per-job build artifacts into release assets.
#
# Input layout (what actions/download-artifact produces without merge-multiple):
#   <artifacts-dir>/debs-<release>-<arch>/*.deb  and  SHA256SUMS-<arch>
# Output in <dist-dir>:
#   openssh-<upstream>-ubuntu<release>-<arch>.tar.gz   (debs + SHA256SUMS-<arch>)
#   SHA256SUMS                                         (checksums of the tarballs)
#   RELEASE_NOTES.md, TAG
#
# Tarballs are used instead of loose .deb files because GitHub rewrites some special
# characters (such as "~") in asset names, which would break the checksum file.
#
# Usage: make-release.sh <artifacts-dir> <dist-dir>
# Environment: TESTS_SKIPPED=1 records that the build-time unit/compat tests were skipped.
set -euo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
# shellcheck source=scripts/lib.sh
. "$ROOT/scripts/lib.sh"
# shellcheck source=config/versions.env
. "$ROOT/config/versions.env"

artifacts=${1:?usage: make-release.sh <artifacts-dir> <dist-dir>}
dist=${2:?missing dist dir}
mkdir -p "$dist"
[ -z "$(ls -A "$dist")" ] || die "dist dir is not empty: $dist"

shopt -s nullglob
dirs=("$artifacts"/debs-*)
[ "${#dirs[@]}" -gt 0 ] || die "no debs-* directories in $artifacts"

for d in "${dirs[@]}"; do
    name=$(basename "$d")                 # debs-22.04-amd64
    rest=${name#debs-}                    # 22.04-amd64
    release=${rest%-*}
    arch=${rest##*-}
    codename_for "$release" >/dev/null
    debs=("$d"/*.deb)
    [ "${#debs[@]}" -gt 0 ] || die "no .deb files in $d"
    ( cd "$d" && sha256sum -c "SHA256SUMS-$arch" >/dev/null ) || die "checksum mismatch inside $d"
    bundle="openssh-${UPSTREAM_VERSION}-ubuntu${release}-${arch}.tar.gz"
    files=()
    for f in "${debs[@]}"; do files+=("$(basename "$f")"); done
    tar --sort=name --mtime='@0' --owner=0 --group=0 --numeric-owner \
        -C "$d" -czf "$dist/$bundle" "${files[@]}" "SHA256SUMS-$arch"
    echo "bundled $bundle (${#debs[@]} debs)"
done

( cd "$dist" && sha256sum ./*.tar.gz | sed 's#  \./#  #' > SHA256SUMS )

tag="openssh-${PACKAGING_DEB_VERSION#*:}-bpo${BACKPORT_REVISION}"
echo "$tag" > "$dist/TAG"

if [ "${TESTS_SKIPPED:-0}" = "1" ]; then
    tests_line="skipped (DEB_BUILD_OPTIONS=nocheck)"
else
    tests_line="unit and compat tests run during the build (the full regression suite in openssh-tests was not run)"
fi

cat > "$dist/RELEASE_NOTES.md" <<EOF
# OpenSSH ${UPSTREAM_VERSION} for Ubuntu 20.04 / 22.04 / 24.04 / 26.04 (unofficial rebuild)

Upstream OpenSSH ${UPSTREAM_VERSION} with ML-KEM (mlkem768x25519-sha256) key exchange, packaged
as .deb for amd64 and arm64. This is NOT vanilla upstream: it carries the ~30 Debian/Ubuntu
patches of the packaging below plus the per-release adjustments listed here.

- Upstream tarball: ${UPSTREAM_TARBALL}, PGP signature verified against primary key
  \`${UPSTREAM_SIGNING_KEY_FPR}\`, SHA256 \`${UPSTREAM_SHA256}\`
- Packaging: Ubuntu \`${PACKAGING_DEB_VERSION}\` from \`${PACKAGING_SUITE}\`, SHA256 \`${PACKAGING_SHA256}\`
- Package version: \`${PACKAGING_DEB_VERSION}~bpo<release>.${BACKPORT_REVISION}\`
- Upstream tests: ${tests_line}
- Build profile: \`${BUILD_PROFILES}\` (no ssh-askpass-gnome)
- Per-release adjustments: see packaging/overlays/*.series in the repository
- Licences: the packages carry OpenSSH's BSD-style licences and Ubuntu's packaging licences, see
  /usr/share/doc/openssh-common/copyright; the build scripts in the repository are MIT
- Maintainer field: \`${PACKAGE_MAINTAINER}\` (unofficial rebuild, not affiliated with OpenSSH, Debian or Canonical)
- Ubuntu 20.04: no built-in FIDO2/security-key support (libfido2 is too old), and it was only tested in a container,
  not on a host running systemd

## Install (per machine)

\`\`\`
sha256sum -c SHA256SUMS
gh attestation verify openssh-${UPSTREAM_VERSION}-ubuntu<release>-<arch>.tar.gz \\
    --repo ${GITHUB_REPOSITORY:-chentim1019/openssh-pq-backports} \\
    --signer-workflow ${GITHUB_REPOSITORY:-chentim1019/openssh-pq-backports}/.github/workflows/build.yml
tar -xzf openssh-${UPSTREAM_VERSION}-ubuntu<release>-<arch>.tar.gz
sudo install -d -m 0755 /run/sshd   # sshd -t needs it; absent while ssh.service is idle
sudo sshd -t                        # on the OLD version first, to see your current config is valid
arch=\$(dpkg --print-architecture)
sudo apt-get install ./openssh-client_*_\${arch}.deb ./openssh-server_*_\${arch}.deb \\
    ./openssh-sftp-server_*_\${arch}.deb ./openssh-common_*_\${arch}.deb
\`\`\`

Keep your current SSH session open until a NEW session has connected successfully.
Distro security updates no longer cover openssh on machines running these packages.
EOF

echo "tag: $tag"
ls -l "$dist"
