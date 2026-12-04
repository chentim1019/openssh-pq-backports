# Security policy

中文說明在本文件後半。

## What this project is

An unofficial rebuild of upstream OpenSSH 10.6p2 for Ubuntu 20.04, 22.04, 24.04 and 26.04, published as
GitHub Releases. It is maintained by one person on a best-effort basis.

## Where to report

| The problem is in … | Report to |
| --- | --- |
| **OpenSSH itself** (the daemon, client, protocol) | The OpenSSH project, privately: `openssh@openssh.com` (see <https://www.openssh.com/security.html>). Not here. |
| **Ubuntu's or Debian's packaging** | Ubuntu or Debian respectively. |
| **This repository**: build scripts, the workflow, the patches in `packaging/`, or a package that installs wrongly (wrong file mode, unexpected config change, checksum mismatch) | A [public issue](https://github.com/chentim1019/openssh-pq-backports/issues) here. |

**There is no private channel for this repository.** GitHub private vulnerability reporting is not enabled and
there is no security mailbox. In a public issue, name the release and architecture and describe the impact, but
do not post working exploits, keys or other secrets. If the details must stay private, say only that in the
issue; the maintainer may then enable private reporting or agree another way to receive them.

## Supported versions

Only the latest [Release](https://github.com/chentim1019/openssh-pq-backports/releases) is considered:
currently `openssh-10.6p2-1ubuntu2-bpo2` (OpenSSH 10.6p2). Ubuntu 20.04 has also reached the end of Ubuntu's
standard support, and this build adds no guarantees for it.

## What to expect

- **No promised response or fix time.**
- **Upstream advisories are not monitored automatically.** The workflow only runs when started by hand. A new
  OpenSSH release or Ubuntu security notice means someone must update `config/versions.env` and publish a
  new Release. Follow the OpenSSH release announcements yourself, and do not assume these packages are current.
- Machines running these packages no longer receive Ubuntu's security updates for openssh.

## Verifying downloads

Releases published after `-bpo1` carry a signed build provenance attestation (GitHub artifact attestation,
Sigstore), which ties each bundle to the workflow run and commit that built it. Verify it with
`gh attestation verify <bundle> --repo chentim1019/openssh-pq-backports` (the full command is in the README).
That proves where a file was built; it does not prove that the code is free of vulnerabilities.

`openssh-10.6p2-1ubuntu2-bpo1` was published before attestations existed and is **not signed**: its
`SHA256SUMS` detects a corrupted download, but it sits next to the files, so it does not protect against someone
who can replace both. The sources are checked at build time (upstream PGP signature and pinned hashes); if you
need stronger assurance, review the repository and build it yourself from a pinned commit.

---

## 安全政策（中文）

### 這是什麼專案

為 Ubuntu 20.04、22.04、24.04、26.04 重新建置的非官方 OpenSSH 10.6p2，以 GitHub Release 發佈。
由一個人以盡力而為的方式維護。

### 該回報到哪裡

| 問題出在 … | 回報給 |
| --- | --- |
| **OpenSSH 本身**（daemon、client、協定） | OpenSSH 專案，請私下寄到 `openssh@openssh.com`（見 <https://www.openssh.com/security.html>），不要回報在這裡。 |
| **Ubuntu 或 Debian 的 packaging** | 分別回報給 Ubuntu 或 Debian。 |
| **本 repo**：建置腳本、workflow、`packaging/` 內的 patch，或套件安裝後不正確（檔案權限錯誤、設定被非預期改動、雜湊不符） | 在這裡開[公開 Issue](https://github.com/chentim1019/openssh-pq-backports/issues)。 |

**本 repo 沒有私下回報管道。** GitHub 的私密漏洞回報沒有啟用，也沒有安全信箱。請在公開 Issue 中寫明版本與架構、
描述影響，但**不要貼可用的 exploit、金鑰或其他機密**。若細節必須保密，請在 Issue 裡只說明這件事，
維護者可能會再啟用私密回報或另行約定收件方式。

### 支援的版本

只考慮最新的 [Release](https://github.com/chentim1019/openssh-pq-backports/releases)：目前是
`openssh-10.6p2-1ubuntu2-bpo2`（OpenSSH 10.6p2）。Ubuntu 20.04 也已結束 Ubuntu 的標準支援，這個建置不對它提供額外保證。

### 預期

- **不承諾回覆或修復時間。**
- **不會自動追蹤上游的安全公告。** workflow 只有手動啟動才會執行。上游釋出新版或 Ubuntu 發出安全公告時，
  必須有人更新 `config/versions.env` 並發佈新的 Release。請自行關注 OpenSSH 的發佈公告，不要假設這些套件是最新的。
- 裝了這些套件的機器，openssh 不再收到 Ubuntu 的安全更新。

### 驗證下載

`-bpo1` 之後發佈的 Release 附有簽署過的建置來源證明（GitHub artifact attestation，Sigstore），
把每個 bundle 綁定到建出它的 workflow 執行與 commit。用
`gh attestation verify <bundle> --repo chentim1019/openssh-pq-backports` 驗證（完整指令見 README）。
它證明的是檔案在哪裡建出來，不代表程式碼沒有漏洞。

`openssh-10.6p2-1ubuntu2-bpo1` 是在有簽章之前發佈的，**沒有簽章**：它的 `SHA256SUMS` 只能偵測下載損毀，
而且與檔案放在同一處，擋不住能同時替換兩者的人。建置時會檢查來源（上游 PGP 簽章與釘死的雜湊）；
若需要更強的保證，請審閱 repo 並從固定的 commit 自行建置。
