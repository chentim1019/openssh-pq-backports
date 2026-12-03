#!/usr/bin/env bash
# Install the freshly built .debs over the distro's own openssh and exercise them.
# DISPOSABLE CONTAINER ONLY: it installs packages, creates a user and starts sshd.
#
# What it proves:
#   - the debs are installable as an upgrade of the distro packages (dependencies satisfiable);
#   - the sshd user and the _ssh group exist after install, and the packaged tmpfiles.d file makes
#     ssh-agent setgid _ssh (applied by hand: the postinst skips it without a running systemd);
#   - sshd accepts its default configuration (sshd -t);
#   - a real login negotiates mlkem768x25519-sha256.
# What it cannot prove: how systemd enables ssh.service/ssh.socket (no systemd here);
# scripts/systemd-upgrade-check.sh covers that on a VM.
#
# Usage: smoke-test.sh <release> <debs-dir>
set -euo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
# shellcheck source=scripts/lib.sh
. "$ROOT/scripts/lib.sh"
# shellcheck source=config/versions.env
. "$ROOT/config/versions.env"

require_container

release=${1:?usage: smoke-test.sh <release> <debs-dir>}
debs=$(cd "${2:?missing debs dir}" && pwd)
export DEBIAN_FRONTEND=noninteractive

# Never start daemons from maintainer scripts inside the container.
printf '#!/bin/sh\nexit 101\n' > /usr/sbin/policy-rc.d
chmod +x /usr/sbin/policy-rc.d

fail() { echo "SMOKE FAIL: $*" >&2; exit 1; }

echo "::group::Install the distro's openssh (the 'before' state)"
apt-get update
apt-get install -y --no-install-recommends ca-certificates openssh-client openssh-server
echo "before: $(ssh -V 2>&1)"
echo "::endgroup::"

echo "::group::Upgrade to the built packages"
debs_to_install=()
for f in "$debs"/*.deb; do
    case "$(basename "$f")" in
        openssh-tests_* | ssh-askpass-gnome_*) continue ;;
    esac
    debs_to_install+=("$f")
done
[ "${#debs_to_install[@]}" -gt 0 ] || fail "no .deb files in $debs"
apt-get install -y --no-install-recommends "${debs_to_install[@]}"
dpkg-query -W -f='${Package} ${Version}\n' 'openssh-*' ssh
echo "::endgroup::"

echo "::group::Assertions"
ssh -V 2>&1 | grep -q "^OpenSSH_${UPSTREAM_VERSION}" || fail "ssh -V is not OpenSSH_${UPSTREAM_VERSION}: $(ssh -V 2>&1)"
for p in openssh-client openssh-server openssh-sftp-server openssh-common; do
    st=$(dpkg-query -W -f='${Status}' "$p" 2>/dev/null || true)
    [ "$st" = "install ok installed" ] || fail "$p status is '$st'"
done
getent passwd sshd >/dev/null || fail "user sshd does not exist"
getent group _ssh >/dev/null || fail "group _ssh does not exist"
# The postinst only runs systemd-tmpfiles when systemd is running (/run/systemd/system exists), which
# is not the case in a container. Apply the packaged tmpfiles.d file the way a real host would, so
# the check also proves this release's systemd can parse it ("z /usr/bin/ssh-agent 2755 root _ssh").
echo "ssh-agent right after install (no systemd running): $(stat -c '%a %U:%G' /usr/bin/ssh-agent)"
command -v systemd-tmpfiles >/dev/null || fail "systemd-tmpfiles is not installed"
systemd-tmpfiles --create openssh-client.conf || fail "systemd-tmpfiles could not apply openssh-client.conf"
agent=$(stat -c '%a %U:%G' /usr/bin/ssh-agent)
[ "$agent" = "2755 root:_ssh" ] || fail "/usr/bin/ssh-agent is '$agent', expected '2755 root:_ssh'"

ssh-keygen -A
# sshd -t insists on the privilege separation directory. On a real host the service
# (RuntimeDirectory=sshd) or systemd-tmpfiles creates it; there is no systemd here.
mkdir -p /run/sshd
sshd -t || fail "sshd -t rejected the default configuration"
echo "version, accounts, ssh-agent permissions and sshd -t: OK"
echo "::endgroup::"

echo "::group::Real login over loopback"
useradd --create-home --shell /bin/bash -p '*' smoke
install -d -m 700 -o smoke -g smoke /home/smoke/.ssh
ssh-keygen -q -t ed25519 -N '' -f /root/smoke_key
install -m 600 -o smoke -g smoke /root/smoke_key.pub /home/smoke/.ssh/authorized_keys

/usr/sbin/sshd -D -e -p 2222 -o ListenAddress=127.0.0.1 -o PidFile=/run/sshd-smoke.pid 2>/root/sshd.log &
sshd_pid=$!
trap 'kill "$sshd_pid" 2>/dev/null || true' EXIT

for _ in $(seq 1 20); do
    if (exec 3<>/dev/tcp/127.0.0.1/2222) 2>/dev/null; then break; fi
    sleep 0.5
done

out=$(ssh -vv -p 2222 -i /root/smoke_key -o IdentitiesOnly=yes -o StrictHostKeyChecking=no \
    -o UserKnownHostsFile=/dev/null smoke@127.0.0.1 'echo smoke-login-ok' 2>/root/ssh-client.log) \
    || { tail -n 40 /root/ssh-client.log >&2; tail -n 40 /root/sshd.log >&2; fail "login failed"; }
[ "$out" = "smoke-login-ok" ] || fail "unexpected command output: '$out'"

kex=$(grep -m1 'kex: algorithm:' /root/ssh-client.log || true)
echo "negotiated: $kex"
echo "$kex" | grep -q 'mlkem768x25519-sha256' || fail "ML-KEM was not negotiated"
echo "::endgroup::"

echo "SMOKE OK ($release): upgrade, accounts, sshd -t and ML-KEM login all passed"
