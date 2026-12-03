# OpenSSH 10.6p2 (ML-KEM) for Ubuntu 20.04 / 22.04 / 24.04

Builds OpenSSH 10.6p2 `.deb` packages with GitHub Actions for three Ubuntu LTS releases on `amd64`
and `arm64`, so machines can use the standardised post-quantum key exchange
`mlkem768x25519-sha256` (ML-KEM, NIST FIPS 203).

中文: [README.md](README.md)

> **Status (2026-12-04): only 24.04 is fully verified in CI; 22.04 and 20.04 have not run in CI yet.**
> 24.04 (`amd64`, `arm64`) passed: build, upgrade over the stock openssh, a real login negotiating
> `mlkem768x25519-sha256`, and on a real VM unchanged `ssh.service` / `ssh.socket` enablement and port 22 after the upgrade.
> The 22.04 / 20.04 patches were only checked locally for application and debhelper step order; expect to
> adjust them from the logs (20.04 especially). No Release has been created yet. See [CHANGELOG_en.md](CHANGELOG_en.md).

## What this is not

- **Not vanilla upstream OpenSSH.** The result is the upstream 10.6p2 tarball plus Ubuntu's `debian/`
  packaging (about 30 Debian/Ubuntu patches) plus a few per-release adjustments.
- **No automatic Ubuntu security updates.** On machines running these packages, openssh is no longer
  covered by Ubuntu's security updates. For every new upstream or USN fix you must update
  `config/versions.env` and rebuild.

## Sources and chain of trust

| Input | How it is verified |
| --- | --- |
| Upstream `openssh-10.6p2.tar.gz` | On every build: the PGP signature must come from the pinned primary key fingerprint (`config/openssh-release-key.asc`) and the SHA256 must equal the pinned value |
| Ubuntu `debian/` (`openssh_10.6p2-1ubuntu2.debian.tar.xz`) | Vendored in `packaging/`. When fetched it was verified with `scripts/maintainer/verify-ubuntu-packaging.sh`: `InRelease` signature (Ubuntu archive key) → `Sources.xz` SHA512 → file SHA512. Every build re-checks the pinned SHA256/SHA512 |

All pinned values live in `config/versions.env`. Ubuntu's `1:10.6p2-1ubuntu2` currently sits in the
development series pocket `tenacious-proposed`; files in the pool can be superseded, which is why the
tarball is vendored.

## Per-release differences

| Ubuntu | Packaging adjustments (`packaging/overlays/<release>.series`) |
| --- | --- |
| 24.04 | None (every Build-Depends exists in noble). Keeps Ubuntu's default `ssh.socket` socket activation |
| 22.04 | `service-mode` (keep today's `ssh.service` start-up instead of silently switching to socket activation), `sysusers-compat` (debhelper 13.6 has no `dh-sequence-installsysusers`, so `rules` calls `dh_installsysusers` explicitly, ahead of `dh_installtmpfiles`, so the `sshd` user and `_ssh` group exist first), `unit-dir-compat` (13.6's `dh_installsystemd` only scans `lib/systemd/system`, so the units are installed there; otherwise no enable/restart snippets are generated), `systemd-dev-compat` (jammy has no `systemd-dev`) |
| 20.04 | Same as 22.04 plus `no-libfido2` (focal's libfido2 1.3.1 is below the required 1.5.0, so **built-in FIDO2/security-key support is lost**); debhelper 13.6 comes from `focal-backports` |

Build choices: the `pkg.openssh.nognome` profile (no `ssh-askpass-gnome`, no GTK needed). The upstream
unit and compat tests run during the build (the Debian packaging's `make unit compat-tests`); the **full
integration regression suite is not run** (it ships in the `openssh-tests` package, used by Debian's autopkgtest).
The workflow input `skip_tests` skips the build-time tests (recorded in the Release notes).

## Usage

1. Create a **private** GitHub repository and push this directory (branch name per your convention).
2. Actions → `build-openssh-pq` → Run workflow:
   - `releases`: releases to build, default `20.04,22.04,24.04`
   - `skip_tests`: default off
   - `publish`: default `false`. **Run with `false` first**; once every job is green run with `true` to create the Release
3. Every `release × architecture` builds in an `ubuntu:<release>` container, then installs the `.deb`
   files over the stock openssh in a fresh container and exercises them (`sshd -t`, accounts/groups,
   `ssh-agent` permissions, a real login that negotiates `mlkem768x25519-sha256`). 22.04 and 24.04 are
   also checked on a real VM: after the upgrade, `ssh.service` / `ssh.socket` enablement and port 22 must be unchanged.
4. After publishing, place the packages in the three directories (needs an authenticated `gh`):

   ```
   scripts/fetch-release.sh <tag>      # e.g. openssh-10.6p2-1ubuntu2-bpo1
   ```

   It verifies `SHA256SUMS` and unpacks into `Ubuntu2004/`, `Ubuntu2204/` and `Ubuntu2404/`
   (both architectures share a directory; file names contain the architecture).

## Deploying to machines (start small)

- Do **one** non-critical machine first. Keep your current SSH session open and test with a **new**
  session before closing the old one; make sure you have console or out-of-band access.
- Both architectures share one directory, so the install globs must include the architecture or they
  match amd64 and arm64 together:

  ```
  arch=$(dpkg --print-architecture)
  sudo apt-get install ./openssh-client_*_${arch}.deb ./openssh-server_*_${arch}.deb \
      ./openssh-sftp-server_*_${arch}.deb ./openssh-common_*_${arch}.deb
  ```

- Run `sshd -t` on the old version first to confirm the current config is valid, and again after upgrading.
  `sshd -t` needs `/run/sshd` (the `RuntimeDirectory` of `ssh.service`). On a host that uses socket
  activation with an idle service (the 24.04 default) the directory does not exist and `sshd -t` reports
  `Missing privilege separation directory: /run/sshd`; run `sudo install -d -m 0755 /run/sshd` first.
  This is a limitation of `sshd -t`, not a configuration problem.
- Keep the old `.deb` files (`apt-get download` or `/var/cache/apt/archives`) for rollback.
- Compatibility: DSA was removed in 10.0; sshd's default KEX no longer includes `diffie-hellman-group*`
  or group-exchange, so old clients or network gear may fail to connect; since 10.1 a client warns when a
  server offers no post-quantum KEX.
- Acceptance: `ssh -vv <host> 2>&1 | grep 'kex: algorithm'` should show `mlkem768x25519-sha256`
  (both ends must be new enough).

## Bumping the source version (maintenance)

1. Update `config/versions.env` (upstream version, URL, SHA256; packaging file name and SHA256/SHA512; bump or reset `BACKPORT_REVISION`).
2. Put the new `debian.tar.xz` into `packaging/` and run
   `scripts/maintainer/verify-ubuntu-packaging.sh <suite> openssh <version> <file>`; adopt it only if it passes.
3. Check that `packaging/patches/*.patch` still apply (`scripts/prepare-source.sh` stops on failure).

## Layout

```
.github/workflows/build.yml    CI: plan → build(+smoke) → systemd-check → release
config/                        Pinned versions and keys (versions.env, openssh-release-key.asc)
packaging/                     Ubuntu debian/ tarball, per-release patches and their order (overlays/*.series)
scripts/                       Build, verification, smoke-test and packaging scripts (maintainer/ is for humans)
Ubuntu2004/ Ubuntu2204/ Ubuntu2404/   where fetch-release.sh unpacks the packages
```
