# openssh-pq-backports

OpenSSH 10.6p2 `.deb` packages for Ubuntu 20.04, 22.04, 24.04 and 26.04 (`amd64`, `arm64`), built with
GitHub Actions. They let older Ubuntu releases use the post-quantum key exchange
`mlkem768x25519-sha256` (ML-KEM, NIST FIPS 203).

[中文說明](README_ZH.md) · [Changelog](CHANGELOG_en.md) · [Security policy](SECURITY.md)

> **Unofficial.** This is upstream OpenSSH plus Ubuntu's packaging, rebuilt for older releases. It is not
> affiliated with the OpenSSH project, Debian or Canonical, and it is not covered by Ubuntu security updates.

## Status

| Ubuntu | amd64 | arm64 | Real-VM systemd check |
| --- | --- | --- | --- |
| 26.04 | verified | verified | passed |
| 24.04 | verified | verified | passed |
| 22.04 | verified | verified | passed |
| 20.04 | verified | verified | not available (GitHub has no 20.04 runner) |

A Release is only published when every one of these jobs passed on the same commit.

"Verified" means a CI run passed: build, upgrade over the stock openssh, and a real login that negotiated
`mlkem768x25519-sha256`.

## What is in the packages

- **Source:** upstream `openssh-10.6p2.tar.gz`, checked on every build against a pinned PGP key fingerprint
  and SHA256.
- **Packaging:** Ubuntu's `debian/` for `1:10.6p2-1ubuntu2` (about 30 Debian/Ubuntu patches), vendored in
  `packaging/`, plus a few per-release patches listed in `packaging/overlays/<release>.series`.
- **Version:** `1:10.6p2-1ubuntu2~bpo<release>.<n>`; built without `ssh-askpass-gnome`.

| Ubuntu | sshd start-up | Per-release changes |
| --- | --- | --- |
| 26.04, 24.04 | `ssh.socket` (Ubuntu default) | none |
| 22.04 | `ssh.service` (as today) | keep service mode; backports for debhelper 13.6 |
| 20.04 | `ssh.service` (as today) | as 22.04, plus no built-in FIDO2 (libfido2 too old) and build fixes for GCC 9 without LTO |

## Build

Actions → **build-openssh-pq** → Run workflow.

| Input | Default | Meaning |
| --- | --- | --- |
| `releases` | `20.04,22.04,24.04,26.04` | Releases to build |
| `skip_tests` | off | Skip the build-time unit and compat tests |
| `publish` | off | Create a GitHub Release when every job passed |

Run once with `publish` off, check that everything is green, then run again with `publish` on.
Each release and architecture builds in an `ubuntu:<release>` container, then installs the packages over the
stock openssh in a fresh container (accounts, `ssh-agent` permissions, `sshd -t`, real ML-KEM login). On
22.04, 24.04 and 26.04 a real VM also checks that `ssh.service` / `ssh.socket` enablement and port 22 survive
the upgrade.

## Install

```
scripts/fetch-release.sh <tag>      # e.g. openssh-10.6p2-1ubuntu2-bpo2; unpacks into Ubuntu2004/ … Ubuntu2604/
```

Releases published after `-bpo1` carry a signed build provenance attestation (GitHub artifact attestation,
Sigstore). To check that a bundle was built by this repository's workflow (needs `gh`):

```
gh attestation verify openssh-10.6p2-ubuntu24.04-amd64.tar.gz \
    --repo chentim1019/openssh-pq-backports \
    --signer-workflow chentim1019/openssh-pq-backports/.github/workflows/build.yml
```

`fetch-release.sh` only checks `SHA256SUMS`, which detects a corrupted download but not a replaced one.
`-bpo1` was published before attestations existed and has none.

On one non-critical machine first, keeping your current SSH session open:

```
arch=$(dpkg --print-architecture)
sudo install -d -m 0755 /run/sshd   # sshd -t needs it; absent while ssh.service is idle
sudo sshd -t                        # check the current config before upgrading
sudo apt-get install ./openssh-client_*_${arch}.deb ./openssh-server_*_${arch}.deb \
    ./openssh-sftp-server_*_${arch}.deb ./openssh-common_*_${arch}.deb
ssh -vv <host> 2>&1 | grep 'kex: algorithm'    # expect mlkem768x25519-sha256 (both ends must be new)
```

Test a **new** session before closing the old one, have console access, and keep the old `.deb` files for rollback.

## Things to know

- **No Ubuntu security updates** for openssh on these machines. For each upstream or USN fix, update
  `config/versions.env` and rebuild.
- **Compatibility:** DSA is gone (10.0), sshd no longer offers `diffie-hellman-group*` by default, and
  clients since 10.1 warn when a server has no post-quantum KEX. Old clients and network gear may fail.
- The upgrade creates a new `MLDSA44-ED25519` host key (experimental PQ signature type new in 10.6).
- Only the upstream unit and compat tests run during the build, not the full regression suite.
- The packages name `openssh-pq-backports` as maintainer, but the version string and the SSH banner still say
  `Ubuntu` (inherited from the packaging). Canonical's trademark policy has not been reviewed.
- Not verified: whether established SSH connections survive the upgrade, and how 20.04 behaves on a host
  with running systemd (only its container smoke test ran).

## Updating the source version

1. Edit `config/versions.env` (upstream version, URL, SHA256; packaging file and hashes; `BACKPORT_REVISION`).
2. Put the new `debian.tar.xz` in `packaging/` and run
   `scripts/maintainer/verify-ubuntu-packaging.sh <suite> openssh <version> <file>`; use it only if it passes.
3. Check the patches in `packaging/patches/` still apply (`scripts/prepare-source.sh` stops on failure).

## License

The scripts, workflow, configuration and documentation in this repository are MIT licensed ([LICENSE](LICENSE)).
The packages are not: they contain OpenSSH under its BSD-style licences and Ubuntu's packaging (BSD-2-clause for
`debian/*`, GPL-2+ for the apport hooks), listed in `/usr/share/doc/openssh-common/copyright` inside the packages.
The patches in `packaging/patches/` modify that packaging, and the vendored `debian.tar.xz` keeps its own licence.

## Layout

```
.github/workflows/build.yml     plan → build + smoke test → systemd check → release
config/                         pinned versions and keys
packaging/                      Ubuntu debian/ tarball, per-release patches and their order
scripts/                        build, verification, smoke-test and release scripts
Ubuntu2004/ … Ubuntu2604/       where fetch-release.sh unpacks the packages
```
