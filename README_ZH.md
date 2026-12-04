# openssh-pq-backports

用 GitHub Actions 為 Ubuntu 20.04、22.04、24.04 與 26.04（`amd64`、`arm64`）建置 OpenSSH 10.6p2 的 `.deb`，
讓較舊的 Ubuntu 也能使用後量子金鑰交換 `mlkem768x25519-sha256`（ML-KEM，NIST FIPS 203）。

[English](README.md) · [變更記錄](CHANGELOG.md) · [安全政策](SECURITY.md)

> **非官方。** 成品是上游 OpenSSH 加上 Ubuntu 的 packaging，為較舊的版本重新建置。與 OpenSSH 專案、
> Debian、Canonical 無關，也不在 Ubuntu 的安全更新涵蓋範圍內。

## 狀態

| Ubuntu | amd64 | arm64 | 真實 VM 的 systemd 檢查 |
| --- | --- | --- | --- |
| 26.04 | 已驗證 | 已驗證 | 通過 |
| 24.04 | 已驗證 | 已驗證 | 通過 |
| 22.04 | 已驗證 | 已驗證 | 通過 |
| 20.04 | 已驗證 | 已驗證 | 無（GitHub 沒有 20.04 runner） |

只有以上所有 job 在同一個 commit 上都通過，才會發佈 Release。

「已驗證」指 CI 通過：建置、在原廠 openssh 之上升級安裝，以及真實登入協商出 `mlkem768x25519-sha256`。

## 套件內容

- **來源：** 上游 `openssh-10.6p2.tar.gz`，每次建置都比對釘死的 PGP 金鑰指紋與 SHA256。
- **Packaging：** Ubuntu `1:10.6p2-1ubuntu2` 的 `debian/`（約 30 個 Debian/Ubuntu patch），放在 `packaging/`，
  再加上 `packaging/overlays/<版本>.series` 列出的各版本少量 patch。
- **版本：** `1:10.6p2-1ubuntu2~bpo<版本>.<n>`；不含 `ssh-askpass-gnome`。

| Ubuntu | sshd 啟動方式 | 各版本調整 |
| --- | --- | --- |
| 26.04、24.04 | `ssh.socket`（Ubuntu 預設） | 無 |
| 22.04 | `ssh.service`（維持現狀） | 維持 service 模式；debhelper 13.6 相容調整 |
| 20.04 | `ssh.service`（維持現狀） | 同 22.04，另外無內建 FIDO2（libfido2 過舊），並修正無 LTO 的 GCC 9 建置問題 |

## 建置

Actions → **build-openssh-pq** → Run workflow。

| 輸入 | 預設 | 說明 |
| --- | --- | --- |
| `releases` | `20.04,22.04,24.04,26.04` | 要建置的版本 |
| `skip_tests` | 關 | 跳過建置時的單元與相容性測試 |
| `publish` | 關 | 所有 job 成功後建立 GitHub Release |

先用 `publish` 關閉跑一次，確認全綠後再開啟重跑。
每個版本與架構會在 `ubuntu:<版本>` 容器內建置，再於全新容器中把套件裝在原廠 openssh 之上實測
（帳號、`ssh-agent` 權限、`sshd -t`、真實 ML-KEM 登入）。22.04、24.04 與 26.04 另在真正的 VM 上檢查升級後
`ssh.service` / `ssh.socket` 的啟用狀態與 22 埠是否不變。

## 安裝

```
scripts/fetch-release.sh <tag>      # 例如 openssh-10.6p2-1ubuntu2-bpo1；解開到 Ubuntu2004/ … Ubuntu2604/
```

`-bpo1` 之後發佈的 Release 附有簽署過的建置來源證明（GitHub artifact attestation，Sigstore）。
要確認某個 bundle 是由本 repo 的 workflow 建出來的（需要 `gh`）：

```
gh attestation verify openssh-10.6p2-ubuntu24.04-amd64.tar.gz \
    --repo chentim1019/openssh-pq-backports \
    --signer-workflow chentim1019/openssh-pq-backports/.github/workflows/build.yml
```

`fetch-release.sh` 只檢查 `SHA256SUMS`，它能發現下載損毀，但發現不了被替換的檔案。
`-bpo1` 是在有簽章之前發佈的，沒有這項證明。

先在一台非關鍵機器上做，並保留目前的 SSH 連線：

```
arch=$(dpkg --print-architecture)
sudo install -d -m 0755 /run/sshd   # sshd -t 需要它；ssh.service 閒置時不存在
sudo sshd -t                        # 升級前先檢查現有設定
sudo apt-get install ./openssh-client_*_${arch}.deb ./openssh-server_*_${arch}.deb \
    ./openssh-sftp-server_*_${arch}.deb ./openssh-common_*_${arch}.deb
ssh -vv <host> 2>&1 | grep 'kex: algorithm'    # 應為 mlkem768x25519-sha256（兩端都要是新版）
```

**新開**連線測試成功後才關閉舊連線，確保有 console 可用，並保留舊版 `.deb` 以便回滾。

## 注意事項

- 這些機器上的 openssh **不再有 Ubuntu 安全更新**。每次有上游或 USN 修正，都要更新 `config/versions.env` 並重新建置。
- **相容性：** 10.0 起移除 DSA，sshd 預設不再提供 `diffie-hellman-group*`；10.1 起 client 連到沒有後量子 KEX
  的伺服器會警告。舊的 client 與網路設備可能連不上。
- 升級會產生新的 `MLDSA44-ED25519` 主機金鑰（10.6 新增的實驗性後量子簽章類型）。
- 建置時只執行上游的單元與相容性測試，不含完整回歸測試。
- 套件的維護者已標示為 `openssh-pq-backports`，但版本字串與 SSH banner 仍含 `Ubuntu`（沿用自 packaging）。
  尚未檢視 Canonical 的商標政策。
- 未驗證：升級時已建立的 SSH 連線是否會中斷，以及 20.04 在 systemd 執行中的主機上的行為
  （只跑過容器內的烘培測試）。

## 升級來源版本

1. 編輯 `config/versions.env`（上游版本、URL、SHA256；packaging 檔名與雜湊；`BACKPORT_REVISION`）。
2. 把新的 `debian.tar.xz` 放進 `packaging/`，執行
   `scripts/maintainer/verify-ubuntu-packaging.sh <suite> openssh <版本> <檔案>`，通過才採用。
3. 確認 `packaging/patches/` 內的 patch 仍能套用（`scripts/prepare-source.sh` 失敗會直接停止）。

## 授權

本 repo 自己的腳本、workflow、設定與文件採 MIT 授權（[LICENSE](LICENSE)）。
套件本身不是：其中包含以 BSD 系授權散佈的 OpenSSH，以及 Ubuntu 的 packaging（`debian/*` 為 BSD-2-clause，
apport hook 為 GPL-2+），詳見套件內的 `/usr/share/doc/openssh-common/copyright`。
`packaging/patches/` 內的 patch 修改的是該 packaging，而放在 repo 內的 `debian.tar.xz` 保留它自己的授權。

## 目錄結構

```
.github/workflows/build.yml     plan → 建置 + 烘培測試 → systemd 檢查 → release
config/                         釘死的版本與金鑰
packaging/                      Ubuntu debian/ tarball、各版本 patch 與套用順序
scripts/                        建置、驗證、烘培測試與發佈腳本
Ubuntu2004/ … Ubuntu2604/       fetch-release.sh 解開成品的位置
```
