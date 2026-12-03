# shellcheck shell=bash
# Shared helpers. Source this file; do not execute it.

die() {
    echo "error: $*" >&2
    exit 1
}

# Absolute path of the repository root (the parent of scripts/).
repo_root() {
    local here
    here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
    dirname "$here"
}

# Scripts that install packages or create users must never run on a real host.
require_container() {
    if [ ! -f /.dockerenv ] && [ ! -f /run/.containerenv ] && [ "${ALLOW_HOST_RUN:-}" != "1" ]; then
        die "refusing to run outside a disposable container (set ALLOW_HOST_RUN=1 to override)"
    fi
}

codename_for() {
    case "$1" in
        20.04) echo focal ;;
        22.04) echo jammy ;;
        24.04) echo noble ;;
        26.04) echo resolute ;;
        *) die "unsupported Ubuntu release: $1" ;;
    esac
}

# Ubuntu2004 / Ubuntu2204 / Ubuntu2404 / Ubuntu2604
release_dir_name() {
    echo "Ubuntu${1//./}"
}
