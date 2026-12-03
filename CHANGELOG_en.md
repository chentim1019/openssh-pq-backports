# Changelog

中文: [CHANGELOG.md](CHANGELOG.md)

## [Unreleased] - 2026-12-04

### Added

- GitHub Actions builds OpenSSH 10.6p2 `.deb` packages for Ubuntu 20.04 / 22.04 / 24.04 (`amd64`, `arm64`),
  supporting the post-quantum key exchange `mlkem768x25519-sha256`.
- Source verification: the upstream tarball is checked against a pinned PGP primary-key fingerprint and SHA256;
  the Ubuntu packaging is verified through the archive signature chain and its hashes are pinned.
- Smoke test for every `release × architecture`: upgrade over the stock openssh, check accounts/groups and
  `ssh-agent` permissions, `sshd -t`, and a real login confirming `mlkem768x25519-sha256` is negotiated.
- On 22.04 / 24.04, a real VM checks that `ssh.service` / `ssh.socket` enablement and port 22 are unchanged by the upgrade.
- Publishing as a GitHub Release (`publish` is off by default), plus `scripts/fetch-release.sh` to place the
  packages into `Ubuntu2004/`, `Ubuntu2204/` and `Ubuntu2404/`.

### Known limitations

- **Only 24.04 is fully verified in CI** (`amd64`, `arm64`: build, upgrade over the stock openssh, ML-KEM login,
  systemd state check on a real VM). 22.04 and 20.04 have not run in CI; their patches were only checked locally for
  application, plus the `dh --no-act` step order of the 22.04 tree under debhelper 13.6.
- Only the upstream unit and compat tests run during the build; the full integration regression suite
  (the `openssh-tests` package) is not run.
- The upgrade makes postinst generate a new `MLDSA44-ED25519` host key (a new experimental PQ signature key type in 10.6).
- After the upgrade `ssh.service` is idle (inactive) under socket activation and starts on the next connection;
  whether established connections survive the upgrade has not been verified.
- 20.04's systemd 245 could not be tested locally: the `systemd_system_generator_dir` variable that
  `sshd-socket-generator` uses does not exist on focal (expected to leave one extra file that goes into no package),
  and whether systemd 245 parses the `.sysusers` files is unverified.
- 20.04 has no built-in FIDO2/security-key support because its libfido2 is too old.
- The packages are no longer covered by Ubuntu security updates; upstream and USN fixes must be tracked and rebuilt by hand.
