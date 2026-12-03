# OpenSSH 10.6p2（ML-KEM）for Ubuntu 20.04 / 22.04 / 24.04

用 GitHub Actions 為三個 Ubuntu LTS 版本、`amd64` 與 `arm64` 建置 OpenSSH 10.6p2 的 `.deb`，
讓機器能使用標準化的後量子金鑰交換 `mlkem768x25519-sha256`（ML-KEM，NIST FIPS 203）。

English: [README_en.md](README_en.md)

> **狀態（2026-12-04）：只有 24.04 在 CI 完整驗證過；22.04 與 20.04 尚未在 CI 執行。**
> 24.04（`amd64`、`arm64`）已通過：建置、在原廠 openssh 之上升級安裝、真實登入協商出
> `mlkem768x25519-sha256`，以及在真實 VM 上升級後 `ssh.service` / `ssh.socket` 啟用狀態與 22 埠不變。
> 22.04 / 20.04 的 patch 只在本機驗證過套用與 debhelper 步驟順序，預期需要依 log 微調（尤其是 20.04）。
> 尚未建立過任何 Release。詳見 [CHANGELOG.md](CHANGELOG.md)。

## 這不是什麼

- **不是純上游 OpenSSH。** 成品是「上游 10.6p2 tarball」加上 Ubuntu 的 `debian/` packaging
  （約 30 個 Debian/Ubuntu patch）再加上每個版本的少量調整。
- **不會自動取得 Ubuntu 安全更新。** 裝了這些套件的機器，openssh 不再由 Ubuntu 的安全更新涵蓋，
  之後每次有新的上游或 USN 修正，都要自行更新 `config/versions.env` 並重新建置。

## 來源與信任鏈

| 輸入 | 驗證方式 |
| --- | --- |
| 上游 `openssh-10.6p2.tar.gz` | 每次建置都驗證：PGP 簽章須由釘死的主金鑰指紋簽署（`config/openssh-release-key.asc`），並比對釘死的 SHA256 |
| Ubuntu `debian/`（`openssh_10.6p2-1ubuntu2.debian.tar.xz`） | 已放入 repo（`packaging/`）。取得時以 `scripts/maintainer/verify-ubuntu-packaging.sh` 驗證：`InRelease` 簽章（Ubuntu archive key）→ `Sources.xz` SHA512 → 檔案 SHA512。每次建置再核對釘死的 SHA256/SHA512 |

釘死的值都在 `config/versions.env`。Ubuntu 的 `1:10.6p2-1ubuntu2` 目前位於開發版 `tenacious-proposed`，
pool 內的檔案日後可能被取代，所以才把這個 tarball 放進 repo。

## 每個版本的差異

| Ubuntu | packaging 調整（`packaging/overlays/<版本>.series`） |
| --- | --- |
| 24.04 | 無（所有 Build-Depends 在 noble 都有）。維持 Ubuntu 預設的 `ssh.socket` socket activation |
| 22.04 | `service-mode`（維持現有的 `ssh.service` 啟動方式，不悄悄改成 socket activation）、`sysusers-compat`（debhelper 13.6 沒有 `dh-sequence-installsysusers`，改在 `rules` 明確呼叫 `dh_installsysusers`，並排在 `dh_installtmpfiles` 之前，確保 `sshd` 使用者與 `_ssh` 群組先建立）、`unit-dir-compat`（13.6 的 `dh_installsystemd` 只掃描 `lib/systemd/system`，所以 unit 改裝到該處，否則不會產生啟用/重啟的 snippet）、`systemd-dev-compat`（jammy 沒有 `systemd-dev`） |
| 20.04 | 同 22.04，另加 `no-libfido2`（focal 的 libfido2 1.3.1 低於所需的 1.5.0，**失去內建 FIDO2/security key 支援**），並從 `focal-backports` 安裝 debhelper 13.6 |

建置選擇：`pkg.openssh.nognome` profile（不產生 `ssh-askpass-gnome`，不需要 GTK）。
建置時會執行上游的單元測試與相容性測試（Debian packaging 的 `make unit compat-tests`）；
**完整的整合回歸測試不會執行**（它被放在 `openssh-tests` 套件，由 Debian 的 autopkgtest 使用）。
可在 workflow 輸入 `skip_tests` 跳過建置時的測試（會記錄在 Release notes）。

## 使用方式

1. 建立**私有** GitHub repo 並 push 本目錄（分支名稱依你的慣例）。
2. 到 Actions → `build-openssh-pq` → Run workflow：
   - `releases`：要建置的版本，預設 `20.04,22.04,24.04`
   - `skip_tests`：預設不跳過
   - `publish`：預設 `false`。**先用 `false` 跑通**，確認所有 job 成功後再用 `true` 建立 Release
3. 每個 `版本 × 架構` 都會：在 `ubuntu:<版本>` 容器內建置 → 在全新容器內把 `.deb` 安裝在原廠 openssh 之上並實測
   （`sshd -t`、帳號/群組、`ssh-agent` 權限、真實登入且協商出 `mlkem768x25519-sha256`）。
   22.04 與 24.04 另在真正的 VM 上檢查升級後 `ssh.service` / `ssh.socket` 的啟用狀態與 22 埠是否不變。
4. 發佈後，把成品放進三個目錄（需已登入 `gh`）：

   ```
   scripts/fetch-release.sh <tag>      # 例如 openssh-10.6p2-1ubuntu2-bpo1
   ```

   成品會驗證 `SHA256SUMS` 後解開到 `Ubuntu2004/`、`Ubuntu2204/`、`Ubuntu2404/`（兩種架構的 `.deb` 都在同一目錄，檔名含架構）。

## 部署到機器（務必先小規模）

- 先在**一台**非關鍵機器上做，保留目前的 SSH 連線，**新開**一個連線測試成功後才關舊的；確保有 console 或帶外管理。
- 兩種架構的 `.deb` 在同一目錄，安裝時萬用字元要帶架構，否則會同時匹配 amd64 與 arm64：

  ```
  arch=$(dpkg --print-architecture)
  sudo apt-get install ./openssh-client_*_${arch}.deb ./openssh-server_*_${arch}.deb \
      ./openssh-sftp-server_*_${arch}.deb ./openssh-common_*_${arch}.deb
  ```

- 先在舊版上執行 `sshd -t`，確認現有設定有效；升級後再執行一次。
  `sshd -t` 需要 `/run/sshd`（`ssh.service` 的 `RuntimeDirectory`）。在使用 socket activation 且服務閒置的主機
  （24.04 預設）該目錄不存在，會報 `Missing privilege separation directory: /run/sshd`，
  先執行 `sudo install -d -m 0755 /run/sshd` 即可。這是 `sshd -t` 的限制，不代表設定有問題。
- 保留舊版 `.deb`（`apt-get download` 或 `/var/cache/apt/archives`）以便回滾。
- 相容性：10.0 起移除 DSA；sshd 預設 KEX 不再包含 `diffie-hellman-group*` 與 group-exchange，
  舊的 client 或網路設備可能連不上；10.1 起 client 連到沒有 PQ KEX 的伺服器會顯示警告。
- 驗收：`ssh -vv <host> 2>&1 | grep 'kex: algorithm'` 應為 `mlkem768x25519-sha256`（兩端都要是新版）。

## 升級來源版本（維護）

1. 更新 `config/versions.env`（上游版本、URL、SHA256；packaging 檔名與 SHA256/SHA512；遞增或重設 `BACKPORT_REVISION`）。
2. 取得新的 `debian.tar.xz` 放進 `packaging/`，執行
   `scripts/maintainer/verify-ubuntu-packaging.sh <suite> openssh <版本> <檔案>`，通過才採用。
3. 檢查 `packaging/patches/*.patch` 是否仍能套用（`scripts/prepare-source.sh` 失敗會直接停止）。

## 目錄結構

```
.github/workflows/build.yml    CI：plan → build(+smoke) → systemd-check → release
config/                        釘死的版本與金鑰（versions.env、openssh-release-key.asc）
packaging/                     Ubuntu debian/ tarball、各版本 patch 與套用順序（overlays/*.series）
scripts/                       建置、驗證、烘培測試與打包腳本（maintainer/ 為人工使用）
Ubuntu2004/ Ubuntu2204/ Ubuntu2404/   fetch-release.sh 解開成品的位置
```
