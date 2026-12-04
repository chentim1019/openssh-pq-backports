# 變更記錄

English: [CHANGELOG_en.md](CHANGELOG_en.md)

## [openssh-10.6p2-1ubuntu2-bpo2] - 2026-12-04

### 新增

- `SECURITY.md`（英文，另附中文段落）：說明什麼問題該回報到哪裡、本 repo 沒有私下回報管道，
  以及不會自動追蹤上游安全公告。
- release job 會在建立 Release 之前，用 GitHub artifact attestation（Sigstore 建置來源證明）簽署 bundle 與
  `SHA256SUMS`；以 `gh attestation verify` 驗證。

### 變更

- 第 2 版使用與 `-bpo1` 相同的 OpenSSH 原始碼、Ubuntu packaging 與 patch，只有套件版本尾碼
  （`~bpo<版本>.2`）不同。它是第一個 bundle 與 `SHA256SUMS` 都附有簽章證明的 Release。

### 已知限制

- `-bpo1` 沒有簽章證明（它發佈時簽章步驟還不存在），維持未簽章。

## [openssh-10.6p2-1ubuntu2-bpo1] - 2026-12-04

### 新增

- 以 GitHub Actions 為 Ubuntu 20.04 / 22.04 / 24.04 / 26.04（`amd64`、`arm64`）建置 OpenSSH 10.6p2 的 `.deb`，
  支援後量子金鑰交換 `mlkem768x25519-sha256`。
- 來源驗證：上游 tarball 以釘死的 PGP 主金鑰指紋與 SHA256 驗證；Ubuntu packaging 以 archive 簽章鏈驗證並釘死雜湊。
- 每個 `版本 × 架構` 的烘培測試：在原廠 openssh 之上升級、檢查帳號/群組與 `ssh-agent` 權限、`sshd -t`，
  並以真實登入確認協商出 `mlkem768x25519-sha256`。
- 22.04 / 24.04 / 26.04 於真實 VM 檢查升級後 `ssh.service` / `ssh.socket` 啟用狀態、22 埠與
  `ssh-agent` 權限（`2755 root:_ssh`）符合預期。
- 以 GitHub Release 發佈（`publish` 預設關閉），並提供 `scripts/fetch-release.sh` 將成品放入
  `Ubuntu2004/`、`Ubuntu2204/`、`Ubuntu2404/`、`Ubuntu2604/`。
- repo 自己的檔案採 MIT 授權（`LICENSE`）；套件本身保留 OpenSSH 與 Ubuntu packaging 各自的授權。
- 文件改為英文優先：`README.md` 為英文版，`README_ZH.md` 為中文版（取代 `README_en.md`）。

### 變更

- 建置出的套件改以 `openssh-pq-backports` 為維護者（`config/versions.env` 的 `PACKAGE_MAINTAINER`），
  不再是 `Ubuntu Developers`；Debian 原維護者仍保留在 `XSBC-Original-Maintainer`。

### 已知限制

- 四個版本都在同一個 commit 上通過把關此次發佈的 CI job：建置、在原廠 openssh 之上升級安裝、兩種架構的
  ML-KEM 登入，以及 22.04 / 24.04 / 26.04 的真實 VM 檢查。
- 20.04 沒有真實 VM 檢查（GitHub 沒有 20.04 runner），只跑過容器內的烘培測試。它也沒有內建 FIDO2/security key
  支援（libfido2 過舊），並需要兩個建置 patch：修正 GCC 9 不接受的 `case` 標籤後宣告，以及不建置
  `sshd-socket-generator`（它只有在 LTO 下才能連結，focal 沒有 LTO，且 service 模式不會打包它）。
- 建置期間只執行上游的單元測試與相容性測試；完整的整合回歸測試（`openssh-tests` 套件）不會執行。
- 升級會由 postinst 自動產生新的 `MLDSA44-ED25519` 主機金鑰（10.6 新增的實驗性 PQ 簽章金鑰類型）。
- 升級後在 socket activation（24.04 / 26.04）下 `ssh.service` 會處於閒置（inactive），連線時才會啟動；
  已建立的連線是否會被中斷尚未驗證。
- 版本字串與 SSH banner 仍含 `Ubuntu`（沿用自 packaging）；尚未檢視 Canonical 的商標政策。
- 成品不再受 Ubuntu 安全更新涵蓋，需自行追蹤上游與 USN 並重新建置。
