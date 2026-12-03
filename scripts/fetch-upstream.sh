#!/usr/bin/env bash
# Download the upstream OpenSSH tarball and verify it before anything uses it.
#
# Checks (all must pass):
#   1. the detached PGP signature is valid and made by the pinned primary key
#      (UPSTREAM_SIGNING_KEY_FPR, imported from config/openssh-release-key.asc);
#   2. the tarball SHA256 equals the pinned UPSTREAM_SHA256.
#
# Usage: fetch-upstream.sh <dest-dir>
set -euo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
# shellcheck source=scripts/lib.sh
. "$ROOT/scripts/lib.sh"
# shellcheck source=config/versions.env
. "$ROOT/config/versions.env"

dest=${1:?usage: fetch-upstream.sh <dest-dir>}
mkdir -p "$dest"

curl -fsSL --retry 3 -o "$dest/$UPSTREAM_TARBALL" "$UPSTREAM_URL"
curl -fsSL --retry 3 -o "$dest/$UPSTREAM_TARBALL.asc" "$UPSTREAM_SIG_URL"

gnupghome=$(mktemp -d)
chmod 700 "$gnupghome"
trap 'if [ -n "${gnupghome:-}" ] && [ -d "$gnupghome" ]; then rm -rf -- "$gnupghome"; fi' EXIT
export GNUPGHOME=$gnupghome

gpg --batch --quiet --import "$ROOT/config/openssh-release-key.asc"

status=$(gpg --batch --status-fd 1 --verify "$dest/$UPSTREAM_TARBALL.asc" "$dest/$UPSTREAM_TARBALL" 2>/dev/null) \
    || die "PGP verification of $UPSTREAM_TARBALL failed"

if printf '%s\n' "$status" | grep -qE '^\[GNUPG:\] (BADSIG|EXPKEYSIG|REVKEYSIG|ERRSIG)'; then
    die "unacceptable signature status for $UPSTREAM_TARBALL"
fi

# The last field of VALIDSIG is the primary key fingerprint.
primary=$(printf '%s\n' "$status" | awk '$1 == "[GNUPG:]" && $2 == "VALIDSIG" {print $NF}')
[ "$primary" = "$UPSTREAM_SIGNING_KEY_FPR" ] \
    || die "signed by '$primary', expected $UPSTREAM_SIGNING_KEY_FPR"

echo "$UPSTREAM_SHA256  $dest/$UPSTREAM_TARBALL" | sha256sum -c - \
    || die "SHA256 of $UPSTREAM_TARBALL does not match the pinned value"

echo "OK: $UPSTREAM_TARBALL verified (signer $primary)"
