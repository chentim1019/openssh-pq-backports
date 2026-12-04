# Changelog

中文: [CHANGELOG.md](CHANGELOG.md)

## [openssh-10.6p2-1ubuntu2-bpo2] - 2026-12-04

### Added

- `SECURITY.md` (English with a Chinese section): what to report where, that there is no private reporting
  channel for this repository, and that upstream advisories are not monitored automatically.
- The release job signs the bundles and `SHA256SUMS` with a GitHub artifact attestation (Sigstore build
  provenance) before it creates the Release; verify with `gh attestation verify`.

### Changed

- Revision 2 uses the same OpenSSH source, Ubuntu packaging and patches as `-bpo1`; only the package version
  suffix (`~bpo<release>.2`) changes. It is the first Release whose bundles and `SHA256SUMS` are attested.

### Known limitations

- `-bpo1` has no attestation (it was published before the attestation step existed) and stays unsigned.

## [openssh-10.6p2-1ubuntu2-bpo1] - 2026-12-04

### Added

- GitHub Actions builds OpenSSH 10.6p2 `.deb` packages for Ubuntu 20.04 / 22.04 / 24.04 / 26.04
  (`amd64`, `arm64`), supporting the post-quantum key exchange `mlkem768x25519-sha256`.
- Source verification: the upstream tarball is checked against a pinned PGP primary-key fingerprint and SHA256;
  the Ubuntu packaging is verified through the archive signature chain and its hashes are pinned.
- Smoke test for every `release × architecture`: upgrade over the stock openssh, check accounts/groups and
  `ssh-agent` permissions, `sshd -t`, and a real login confirming `mlkem768x25519-sha256` is negotiated.
- On 22.04 / 24.04 / 26.04, a real VM checks that `ssh.service` / `ssh.socket` enablement, port 22 and the
  `ssh-agent` mode (`2755 root:_ssh`) are as expected after the upgrade.
- Publishing as a GitHub Release (`publish` is off by default), plus `scripts/fetch-release.sh` to place the
  packages into `Ubuntu2004/`, `Ubuntu2204/`, `Ubuntu2404/` and `Ubuntu2604/`.
- MIT licence for the repository's own files (`LICENSE`); the packages keep the licences of OpenSSH and of Ubuntu's packaging.
- The documentation is now English first: `README.md` is English and `README_ZH.md` is the Chinese version
  (replacing `README_en.md`).

### Changed

- The built packages name `openssh-pq-backports` as maintainer (`PACKAGE_MAINTAINER` in `config/versions.env`)
  instead of `Ubuntu Developers`; Debian's original maintainer stays in `XSBC-Original-Maintainer`.

### Known limitations

- All four releases passed the CI jobs that gate this release on the same commit: build, upgrade over the stock
  openssh and ML-KEM login on both architectures, plus the real-VM check on 22.04 / 24.04 / 26.04.
- 20.04 has no real-VM check because GitHub has no 20.04 runner; only its container smoke test ran. It also
  has no built-in FIDO2/security-key support (libfido2 is too old) and needs two build patches: declarations
  after `case` labels for GCC 9, and no `sshd-socket-generator` (it only links with LTO, which focal lacks, and
  it is not packaged in service mode).
- Only the upstream unit and compat tests run during the build; the full integration regression suite
  (the `openssh-tests` package) is not run.
- The upgrade makes postinst generate a new `MLDSA44-ED25519` host key (a new experimental PQ signature key type in 10.6).
- After the upgrade `ssh.service` is idle (inactive) under socket activation (24.04 / 26.04) and starts on the
  next connection; whether established connections survive the upgrade has not been verified.
- The version string and the SSH banner still contain `Ubuntu` (inherited from the packaging); Canonical's
  trademark policy has not been reviewed.
- The packages are no longer covered by Ubuntu security updates; upstream and USN fixes must be tracked and rebuilt by hand.
