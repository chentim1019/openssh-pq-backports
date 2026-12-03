#!/usr/bin/env bash
# Download a GitHub Release (private repo: needs an authenticated `gh`), verify the
# checksums, and unpack the bundles into Ubuntu2004/, Ubuntu2204/, Ubuntu2404/ and Ubuntu2604/.
#
# Usage: fetch-release.sh <tag> [<owner/repo>]
#   owner/repo defaults to the repository of the current directory.
set -euo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
# shellcheck source=scripts/lib.sh
. "$ROOT/scripts/lib.sh"

tag=${1:?usage: fetch-release.sh <tag> [<owner/repo>]}
repo_args=()
if [ -n "${2:-}" ]; then repo_args=(--repo "$2"); fi

tmp=$(mktemp -d)
trap 'if [ -n "${tmp:-}" ] && [ -d "$tmp" ]; then rm -rf -- "$tmp"; fi' EXIT

gh release download "$tag" "${repo_args[@]}" --dir "$tmp" --pattern '*.tar.gz' --pattern SHA256SUMS
( cd "$tmp" && sha256sum -c SHA256SUMS )

shopt -s nullglob
for bundle in "$tmp"/openssh-*-ubuntu*.tar.gz; do
    base=$(basename "$bundle" .tar.gz)        # openssh-10.6p2-ubuntu22.04-amd64
    rest=${base#*-ubuntu}                     # 22.04-amd64
    release=${rest%-*}
    target="$ROOT/$(release_dir_name "$release")"
    codename_for "$release" >/dev/null
    mkdir -p "$target"
    tar -xzf "$bundle" -C "$target"
    echo "unpacked $(basename "$bundle") -> $target"
done
