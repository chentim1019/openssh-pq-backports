# 變更記錄

English: [CHANGELOG_en.md](CHANGELOG_en.md)

## [Unreleased] - 2026-12-04

### 新增

- 以 GitHub Actions 為 Ubuntu 20.04 / 22.04 / 24.04（`amd64`、`arm64`）建置 OpenSSH 10.6p2 的 `.deb`，
  支援後量子金鑰交換 `mlkem768x25519-sha256`。
- 來源驗證：上游 tarball 以釘死的 PGP 主金鑰指紋與 SHA256 驗證；Ubuntu packaging 以 archive 簽章鏈驗證並釘死雜湊。
- 每個 `版本 × 架構` 的烘培測試：在原廠 openssh 之上升級、檢查帳號/群組與 `ssh-agent` 權限、`sshd -t`，
  並以真實登入確認協商出 `mlkem768x25519-sha256`。
- 22.04 / 24.04 於真實 VM 檢查升級前後 `ssh.service` / `ssh.socket` 啟用狀態與 22 埠不變。
- 以 GitHub Release 發佈（`publish` 預設關閉），並提供 `scripts/fetch-release.sh` 將成品放入 `Ubuntu2004/`、`Ubuntu2204/`、`Ubuntu2404/`。

### 已知限制

- **只有 24.04 在 CI 完整驗證過**（`amd64`、`arm64`：建置、升級安裝、ML-KEM 登入、真實 VM 的 systemd 狀態檢查）。
  22.04 與 20.04 尚未在 CI 執行；它們的 patch 僅在本機驗證過套用，以及 22.04 組裝樹在 debhelper 13.6 下的 `dh --no-act` 步驟順序。
- 建置期間只執行上游的單元測試與相容性測試；完整的整合回歸測試（`openssh-tests` 套件）不會執行。
- 升級會由 postinst 自動產生新的 `MLDSA44-ED25519` 主機金鑰（10.6 新增的實驗性 PQ 簽章金鑰類型）。
- 升級後 `ssh.service` 在 socket activation 下會處於閒置（inactive），連線時才會啟動；已建立的連線是否會被中斷尚未驗證。
- 20.04 的 systemd 245 無法在本機測試：`sshd-socket-generator` 所需的 `systemd_system_generator_dir` 變數在 focal 不存在
  （預期只會多裝一個不進套件的檔案），`.sysusers` 檔案能否被 systemd 245 解析也未驗證。
- 20.04 因 libfido2 過舊，不含內建 FIDO2/security key 支援。
- 成品不再受 Ubuntu 安全更新涵蓋，需自行追蹤上游與 USN 並重新建置。
