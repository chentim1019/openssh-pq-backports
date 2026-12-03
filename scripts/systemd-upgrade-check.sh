#!/usr/bin/env bash
# Check, on a real VM with systemd, that upgrading to the built packages does not change
# how sshd is started (ssh.service vs ssh.socket enablement) and that sshd keeps listening.
# Meant for a throw-away CI runner VM. Needs root (call with sudo).
#
# Usage: systemd-upgrade-check.sh <debs-dir>
set -euo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
# shellcheck source=scripts/lib.sh
. "$ROOT/scripts/lib.sh"
# shellcheck source=config/versions.env
. "$ROOT/config/versions.env"

[ "$(id -u)" -eq 0 ] || die "run as root"
[ "${CI:-}" = "true" ] || [ "${ALLOW_HOST_RUN:-}" = "1" ] \
    || die "refusing to modify this machine outside CI (set ALLOW_HOST_RUN=1 to override)"
[ -d /run/systemd/system ] || die "systemd is not running here"

debs=$(cd "${1:?usage: systemd-upgrade-check.sh <debs-dir>}" && pwd)
export DEBIAN_FRONTEND=noninteractive

# Compared across the upgrade: which unit is enabled, and whether port 22 is served.
snapshot() {
    local u
    for u in ssh.service ssh.socket; do
        printf '%s enabled=%s\n' "$u" "$(systemctl is-enabled "$u" 2>&1 || true)"
    done
    if [ "$(ss -ltn 'sport = :22' | tail -n +2 | wc -l | tr -d ' ')" -gt 0 ]; then
        echo "port-22=listening"
    else
        echo "port-22=not-listening"
    fi
}

# Informational only: with socket activation ssh.service may legitimately be idle.
activity() {
    local u
    for u in ssh.service ssh.socket; do
        printf '%s active=%s\n' "$u" "$(systemctl is-active "$u" 2>&1 || true)"
    done
}

apt-get update
apt-get install -y --no-install-recommends openssh-server openssh-client
systemctl start ssh.service 2>/dev/null || systemctl start ssh.socket 2>/dev/null || true
sleep 2
before=$(snapshot)
echo "== before =="; echo "$before"; activity; echo "version: $(ssh -V 2>&1)"

debs_to_install=()
for f in "$debs"/*.deb; do
    case "$(basename "$f")" in
        openssh-tests_* | ssh-askpass-gnome_*) continue ;;
    esac
    debs_to_install+=("$f")
done
apt-get install -y --no-install-recommends "${debs_to_install[@]}"
sleep 2
after=$(snapshot)
echo "== after =="; echo "$after"; activity; echo "version: $(ssh -V 2>&1)"

ssh -V 2>&1 | grep -q "^OpenSSH_${UPSTREAM_VERSION}" || die "upgrade did not install OpenSSH ${UPSTREAM_VERSION}"
# /run/sshd is the RuntimeDirectory of ssh.service. Under socket activation (the 24.04
# default) the service is idle after the upgrade, so the directory does not exist and
# sshd -t would fail with "Missing privilege separation directory". Create it as the service would.
install -d -m 0755 /run/sshd
sshd -t || die "sshd -t failed after upgrade"

# On a host with running systemd the postinst applies the tmpfiles.d file itself.
agent=$(stat -c '%a %U:%G' /usr/bin/ssh-agent)
echo "ssh-agent after upgrade: $agent"
[ "$agent" = "2755 root:_ssh" ] || die "/usr/bin/ssh-agent is '$agent' after the upgrade, expected '2755 root:_ssh'"

# Enablement and the listening state must be unchanged by the upgrade.
if [ "$before" != "$after" ]; then
    diff <(echo "$before") <(echo "$after") || true
    die "systemd enablement or listening state changed across the upgrade"
fi
echo "SYSTEMD CHECK OK: ssh.service/ssh.socket enablement and port 22 unchanged"
