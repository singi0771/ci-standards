# Changelog

本 repo 是**中央公版**：所有專案用 `uses: .../@v2` 呼叫它（1.x 時期是 `@v1`，功能更新到 1.4.x 為止，之後只修 bug）。
一次改動會同時影響所有專案，所以每次發佈都必須記在這裡。

版本規則見 [README — 版本策略](README.md#版本策略)。每次發佈打兩個 tag：
不可變的 `vX.Y.Z`（還原點）+ 會移動的 `vX`（大家指向的別名）。

格式參考 [Keep a Changelog](https://keepachangelog.com/zh-TW/1.1.0/)。
2.1.0 起每版第一段為「需要專案動作」：只移動 `v2` 就會自動生效的不列；要各專案重跑導入腳本、
手動改呼叫端或改設定的才列，沒有就寫「無」。發佈時這一版的內容同時是 GitHub Release 的內文。

---

## [2.8.0] — 2026-12-17

Branch Guard 不再守 develop：develop 的變更在發版 PR 一次檢查，功能分支合併進 develop 不再耗用 Actions 分鐘。
判斷放在公版，移動 `v2` 後所有專案即生效，不需重跑導入腳本。

### 需要專案動作
無。以下為選擇性：
- 重跑導入腳本可清掉不再需要的設定：`branch-guard.yml` 的 `on.push.branches` 由 `[正式分支, develop]` 改回 `[正式分支]`，
  移除 develop 用的 `required-checks` 運算式（只處理 2.2.0～2.7.0 腳本原樣寫入的這兩行）。不清也不影響：push 到 develop 時 job 略過、不計分鐘。
- 仍要守 develop 的專案：在 `branch-guard.yml` 的 `with:` 加 `guard-branches: "main,develop"`（逗號分隔、不加空白）。
- 已導入專案的 PR 範本不會被覆蓋：要採用「發版前確認每週排程 Security Scan」的，手動把範本新增的那一條 checklist 加進 `.github/pull_request_template.md`。

### 新增
- `branch-guard-reusable.yml`：`guard-branches` input（預設空白）。空白時守呼叫端 `on.push` 列的分支，但 develop 除外
  （develop 為 Default branch 時照守）；不在名單內的 push 以 job 層 `if:` 略過整個 job，不佔 runner、不計分鐘。
- PR 範本：發版 PR 確認最近一次每週排程 Security Scan 為綠（完整 git 歷史的密鑰掃描只在排程執行）。

### 變更
- 導入腳本：develop 流程的 `branch-guard.yml` 只守正式分支，不再加 `required-checks` 運算式；
  升級時移除 2.2.0～2.7.0 原樣寫入的 `[正式分支, develop]` 與 `required-checks` 行，使用者自訂的寫法不動。
  Actions 分鐘數預估的「功能分支 → develop」改為 0 分鐘。
- 本 repo 的 Branch Guard 只守 main。

### 文件
- README Branch Guard 一節、參數表、觸發條件（發版前確認排程結果的原因）；ACTIONS-MINUTES、AI-ADOPT、KNOWN-LIMITATIONS。

---

## [2.7.0] — 2026-12-01

`ci-reusable` 新增 Node 檢查（`run-node`），在 `CI Gate` job 內執行，取代各專案另建的 Node job／workflow。

### 需要專案動作
- Node 專案要採用的：重跑導入腳本（`adopt.sh` / `adopt.ps1`），根目錄有 `package.json` 時會補上 `run-node: true`；
  `package.json` 在子目錄的，手動加 `run-node: true` 與 `node-working-directory`。
- 另建了 Node job 或另一支 Node workflow（例如 `ci-lang.yml`、`ci-node.yml`）的專案：改用 `run-node` 後刪除。
  另一支 workflow 不受 2.6.0 呼叫端 `pull_request.branches` 限制，發往 develop 的 PR 仍會執行並計費；
  若該 job 被設為 required check，一併從分支保護移除。
- 根目錄有 `package.json` 但 Node 檢查放在別的 runner（例如需要 Windows）的專案：導入腳本補上的 `run-node` 改為 `false`。

### 新增
- `ci-reusable.yml`：`run-node`、`node-version`、`node-working-directory`、`node-scripts` 四個 input（預設關）。
  - 依 lockfile 決定套件管理工具：`pnpm-lock.yaml` → `pnpm install --frozen-lockfile`、`yarn.lock` → `yarn install --immutable`（Yarn 1 為 `--frozen-lockfile`）、
    `package-lock.json`／`npm-shrinkwrap.json` → `npm ci`；沒有 lockfile 失敗。pnpm／yarn 經 Node 內附的 corepack 啟用；Node 25 起不再內附，pnpm／yarn 專案請用 Node 24 以下（不在 CI 臨時安裝 corepack）。
  - `node-version` 空白時依序採用 `.nvmrc`、`.node-version`、`22`。
  - 依序執行 `node-scripts`（預設 `lint typecheck test build`）中 `package.json` 有定義的 script；一項失敗仍執行其餘各項，結果列在 job summary。
    一個都沒定義時通過並顯示警告（比照 pytest 沒有測試）。
  - 結果納入 `Evaluate all CI results` 判定（開了就必須 success），不另開 job。
- 導入腳本：根目錄有 `package.json` 時 `run-node: true`；偵測結果多印 Node 一行。
- 本 repo 的 CI 以 `tests/node`（npm、附 `.nvmrc`）與 `tests/node-pnpm`（pnpm、經 corepack 依 `packageManager` 啟用）實際執行 `run-node`，兩者皆無相依套件。

### 文件
- README 參數表、前端專案、涵蓋範圍；KNOWN-LIMITATIONS 改為「只內建 Python、Node 與 .NET」，前端一節改列剩餘限制。

## [2.6.0] — 2026-11-26

範本的 CI／Security 只在 PR 發往正式分支時執行，功能分支 → develop 的 PR 不再執行，降低私有 repo 的 Actions 分鐘數。
公版 reusable 沒有變更，不重跑導入腳本的專案不受影響。

### 需要專案動作
- 要採用的專案重跑導入腳本（`adopt.sh` / `adopt.ps1`）。升級模式會自動：
  - `ci.yml`、`security.yml` 的 `pull_request` 加上 `branches: [<正式分支>]`（已有 `branches` 的不動）
  - `security.yml` 加上 `edited`，job `if` 與 `concurrency` 一併更新（範本原樣才自動改，否則提示手動修改）
  - develop 流程的 `branch-guard.yml` 加上 `required-checks`，合併進 develop 時不檢查 Gate
- **develop 有分支保護且要求 Gate 的專案（必做，否則發往 develop 的 PR 永遠 pending）**：
  正式分支與 develop 分開設定，再刪除舊的共用 ruleset：
  ```bash
  ./scripts/setup-branch-protection.sh <owner>/<repo> main
  REQUIRED_CHECKS=none ./scripts/setup-branch-protection.sh <owner>/<repo> develop
  gh api -X DELETE repos/<owner>/<repo>/rulesets/<舊的 CI Standard (branches: develop main) 的 id>
  ```
  Free 方案的私有 repo 沒有 ruleset，不需處理。
- 要維持每個 PR 都檢查的專案：重跑導入腳本前，先把兩支呼叫端的 `pull_request` 加上 `branches: ['**']`。

### 變更
- 範本 `ci.yml`、`security.yml`：`pull_request.branches: [main]`，導入腳本依 `--prod` 代換。
  發往 develop 的功能 PR 與 Dependabot 版本更新不執行，於 develop → 正式分支的發版 PR 一併檢查；
  hotfix/*、Dependabot 資安更新（發往預設分支）照常檢查。
- 範本 `security.yml`：`pull_request` 加 `edited`。PR 先發往 develop 再把 base 改成正式分支時，Security Gate 才會回報。
- 範本 `branch-guard.yml`（develop 流程）：
  `required-checks: ${{ github.ref_name != 'develop' && 'ci / CI Gate,security / Security Gate' || '' }}`。
- `setup-branch-protection.sh`：`REQUIRED_CHECKS=none` 建立只要求 PR、禁止 force push 與刪除的 ruleset（不含 check 規則）。
- 導入腳本：分鐘數預估改為新的觸發方式；develop 流程提醒 develop 的分支保護不可要求 Gate；
  產生的 `dependabot.yml` 註解改為說明發往 develop 的 PR 不執行檢查。
- 本 repo 自己的呼叫端維持每個 PR 都執行（公開 repo 不計費，公版改壞要在功能 PR 上就發現）。

### 文件
- README「觸發條件」「develop 流程設定」「以腳本設定」、ACTIONS-MINUTES、FLOW、AI-ADOPT、SETUP 依新觸發方式更新。
- KNOWN-LIMITATIONS 新增「發往 develop 的 PR 不檢查」：問題延到發版 PR 才出現；密鑰外洩在 develop 歷史中須撤銷換新。

## [2.5.0] — 2026-11-26

CI 與 Security 各合併為一個 job，降低私有 repo 的 Actions 分鐘數；新增分鐘數計費說明，導入腳本印出預估。

### 需要專案動作
- 無。`ci / CI Gate`、`security / Security Gate` 名稱不變，移動 `v2` 後自動生效。
- 例外：分支保護的 required check 若設了 Gate 以外的子 job（例如 `ci / Python lint + test`、
  `security / SAST (Semgrep)`），這些 check 不再出現、PR 會卡在 pending。改為只要求兩個 Gate。

### 變更
- `ci-reusable.yml`：Python、.NET、Docker build（含 hadolint）、actionlint／shellcheck、PR 來源分支政策
  改為 `CI Gate` job 的步驟，不再各自一個 job。`dotnet-runner` 不是 `ubuntu-latest` 時，.NET 仍為獨立 job，CI Gate 等它結束後一併判定。
- `security-reusable.yml`：gitleaks、Semgrep、zizmor、OSV-Scanner、Trivy（檔案系統、SBOM、image）
  改為 `Security Gate` job 的步驟。Semgrep 由 container job 改為 `docker run` 同一個釘死 digest 的 image。
- 計費依據：每個 job 不滿一分鐘以一分鐘計。以某私有專案 2026-11 前 26 天為例，實際執行 137 分鐘、計費 406 分鐘，
  94% 的 job 不到 1 分鐘。每次 PR 推送最少由 6～10 分鐘降為 2 分鐘。
- 一項檢查失敗不再讓同 job 的其他檢查被跳過：各步驟設 `continue-on-error`，最後的 Evaluate 依各步驟 `outcome`
  判定，「開了就必須 success」的規則不變。各項結果列在 job summary。
- 同一項檢查內前一步失敗時，後續步驟不執行並判定失敗（例如 pip install 失敗不跑 pytest）。
  hadolint 失敗時仍執行 docker build、dotnet format 失敗時仍執行 build 與 test，結果一次列出。
- 代價：原本並行的檢查改為依序執行，單次等待時間變長。

### 新增
- `docs/ACTIONS-MINUTES.md`：計費規則（每個 job 進位、同一擁有者的私有 repo 共用額度、公開 repo 免費、runner 單價）、
  各情境的最低分鐘數、查詢實際用量的指令。
- 導入腳本（`adopt.sh` / `adopt.ps1`）結束時印出 Actions 分鐘數預估（每次 PR 推送、發版、排程重掃）。
- `tests/python/test_reusable_sync.py`：檢查 CI Gate 與獨立 .NET job 的 `.NET:` 步驟腳本一致。

### 文件
- README「Actions 用量」、SETUP、FLOW、CONTRIBUTING、DEVSECOPS-NOTES、KNOWN-LIMITATIONS 依新結構更新；
  Windows／macOS 改以單價比（約 1.7 倍、10 倍）說明，取代舊的 2 倍、10 倍乘數。
- 版本策略：會開新主版本的是變更 **Gate** job 名稱。

## [2.4.0] — 2026-11-24

Dependabot 資安更新不再被來源分支政策擋住；選配範本 `release-tag` 修正查詢失敗時重複打 tag，
版號規則可自訂；文件更正 PR 重跑時機。

### 需要專案動作
- develop 流程的專案：`ci.yml` 的 `allowed-head-branches` 加上 `dependabot/*`
  （例：`"develop hotfix/* dependabot/*"`）。導入腳本不改既有設定值，需手動修改。
  資安更新合併進正式分支後，比照 hotfix 將正式分支合回 develop。
- 已複製選配範本 `release-tag` 的專案：以新版覆蓋 `release-tag.sh`；發版標題不是 `release: vX.Y.Z …` 者，
  於 `release-tag.yml` 的 `env:` 設定 `RELEASE_VERSION_PATTERN`。

### 變更
- 導入腳本 develop 流程的 `allowed-head-branches` 預設改為 `"develop hotfix/* dependabot/*"`。
  Dependabot 資安更新不套用 `target-branch`，固定發往預設分支，來源分支為 `dependabot/...`，原設定下 CI Gate 永遠失敗。
- 選配範本 `release-tag`：新增環境變數 `RELEASE_VERSION_PATTERN`（bash ERE，第 1 組為版號），
  支援 `… Ver X.Y.Z` 等標題格式；符合的整段自 Release 標題移除。標題含 `X.Y.Z` 但不符規則時發 notice，改打日期 tag。

### 修正
- 選配範本 `release-tag`：查詢既有 tag 的 `gh api … | grep … || true` 在 pipefail 下會連同 API 失敗一起吞掉，
  誤判為無 tag 而重複打 tag。改為先存 API 結果，`|| true` 只套用於 grep。

### 文件
- 更正「目標分支有新 commit 時 PR 自動重跑」的說法（呼叫端範本 `ci.yml` 註解、README）：
  `synchronize` 只在來源分支有新 commit 時觸發。feature → develop 的 PR 在 develop 前進後仍顯示先前結果；
  需要時以 `STRICT_CHECKS=true` 要求分支同步後才可 merge，否則由 develop → main 的發版 PR 驗證合併後結果。

## [2.3.0] — 2026-11-12

選配範本 `release-tag` 修正連續合併漏打 tag；導入腳本新增 .NET 換行設定不一致的提醒。

### 需要專案動作
- 已複製選配範本 `release-tag` 的專案：以新版 `templates/optional/release-tag/.github/` 覆蓋
  `release-tag.yml` 與 `release-tag.sh`（正式分支名稱照原本修改）。
- .NET 專案的 dotnet format 在 Linux 上整片 `ENDOFLINE` 者：依 README「dotnet format 回報 ENDOFLINE」補 `.gitattributes`。

### 修正
- 選配範本 `release-tag`：連續合併三次以上時，中間那次的 run 被 concurrency 取消，漏打 tag。
  GitHub 同一 concurrency 群組只保留一個等待中的 run，新的會取消舊的等待者。
  改為不設 concurrency、各次 run 平行執行；tag 改以 API 建立 ref（同名已存在即失敗，不會覆蓋），
  日期流水號撞號時往下一號重試。tag 已建立但 Release 未建成時，Re-run 會補建 Release。
  平行執行時流水號順序可能與合併順序相反。

### 新增
- 導入腳本（`adopt.sh` / `adopt.ps1`）偵測 `.editorconfig` 對 `.cs` 規定的 `end_of_line`
  與 `.gitattributes` 的 `eol` 不一致時提醒（`crlf` 未設 `eol=crlf`；或 `lf` 未設 `eol=lf` 且 repo 內存有 CRLF）。

### 文件
- README 疑難排解：dotnet format 整片 `ENDOFLINE` 時，本機 Windows 執行 `dotnet format` 無法修正，
  改以 `.gitattributes` 指定 `eol` 並 `git add --renormalize .`。
- `dotnet-project`：方案內含 `docker-compose.dcproj` 時不需處理，維持空白；勿改指單一專案檔。
- 移除「將 GitHub Default branch 設為 `develop`」的建議（README、導入指引、導入腳本輸出、Dependabot 範本註解）。
  Default branch 維持正式分支；develop 流程由來源分支政策與 Dependabot `target-branch` 處理。

## [2.2.3] — 2026-11-09

工具下載加上重試與 Actions 快取，減少 GitHub Releases 偶發 504 讓掃描 job 紅燈。

### 需要專案動作
無。

### 修正
- 各掃描 job 從 GitHub Releases 下載工具（actionlint、hadolint、OSV-Scanner、Trivy、zizmor）時，
  GitHub 偶爾回 `curl: (22) The requested URL returned error: 504`，整個 job 與 Gate 跟著紅燈。
  下載改為失敗時最多重試 6 次（間隔 10 秒，約 1 分鐘）；重試用完仍失敗照樣紅燈，不會在沒掃描的情況下亮綠燈。

### 變更
- 上述工具改為先從 Actions 快取還原，沒命中才下載（key 為工具版本 + sha256）。快取屬於各專案 repo，
  第一次執行、升版或 7 天未使用被清除時仍會下載一次。還原的檔案照樣驗 sha256，不符就重新下載。
  會佔用各專案少量 Actions 快取空間（五個工具合計約 100 MB）。

## [2.2.2] — 2026-11-09

修正 Docker build check 與 Docker image (Trivy) 在 `ubuntu-latest` 上建置失敗。

### 需要專案動作
無。開著 Docker 檢查、近期出現下列錯誤而暫時關閉 `run-docker-build`／`scan-docker-image` 的專案，可改回 `true`。

### 修正
- `Docker build check`（CI）與 `Docker image (Trivy)`（Security）在 `ubuntu-latest` 上失敗，
  錯誤為 `ERROR: no builder "." found`。原因是 build context 放在環境變數 `DOCKER_CONTEXT`，
  與 Docker CLI 用來指定 docker context 的同名變數衝突；改名為 `BUILD_CONTEXT`。
  `docker-context` input 的用法不變。

## [2.2.1] — 2026-11-05

gitleaks 在 PR 上只掃 PR 新增的 commit，降低歷史較大的 repo 每個 PR 的 Actions 分鐘數。

### 需要專案動作
無。

### 變更
- `gitleaks` job：`pull_request` 事件只掃 `base..head` 範圍的 commit；`schedule` 等其他事件仍掃完整 git 歷史。
  原本每個 PR 都重掃全部歷史，約 190 MB 的 repo 每次需約 5 分鐘，佔 Security Scan 分鐘數一半以上。
  舊 commit 已在先前的 PR 掃過，範本的每週排程另做完整掃描。

## [2.2.0] — 2026-11-05

導入腳本補齊分支流程相關設定，Branch Guard 通知對象改為必填；新增給 AI 代理的導入指引。reusable workflow 不變。

### 需要專案動作
無。已導入的專案下次重跑導入腳本時：
- 沒有 `branch-guard.yml`，或其 `notify` 為空字串時，須加 `--notify` / `-Notify`，否則腳本中止。
- 有 develop 分支（或指定 `--flow develop`）時，腳本會在 `ci.yml` 補上來源分支政策、在 `branch-guard.yml` 補守 develop；
  不採用時加 `--flow trunk`。

### 變更
- `adopt.sh`、`adopt.ps1`：`--notify` / `-Notify` 改為必填。未指定且既有 `branch-guard.yml` 沒有通知對象時中止，不再略過 Branch Guard；
  `--dry-run` 只提醒、不中止。

### 新增
- `adopt.sh`、`adopt.ps1`：`--flow develop|trunk`、`--prod <branch>`。未指定時，有 develop 分支即為 `develop` 流程；
  正式分支依序取 origin/HEAD、`main`、`master`。`develop` 流程：
  - `ci.yml` 補上 `restricted-base-branches: "<正式分支>"`、`allowed-head-branches: "develop hotfix/*"`（已設定者不動）。
  - `branch-guard.yml` 守 `[<正式分支>, develop]`；既有檔案只守正式分支時補上 develop，自訂寫法不動。
  - 沒有 develop 分支時，於「接下來」列出建立指令。
- 導入腳本依偵測結果產生 `dependabot.yml`：只列實際使用的生態系（根目錄有相依清單的 pip、npm，.NET 的 nuget，
  Dockerfile 所在目錄的 docker，github-actions）；`develop` 流程每一項設 `target-branch: "develop"`。
  原本照抄範本，非 Python 專案會留下報錯的 pip 項目，develop 流程的 Dependabot PR 會被來源分支政策擋住。
- 導入腳本核對呼叫端 `with:` 的 input 皆存在於 `--ref` 指定的版本（本機公版查得到該 ref 時），不存在者列入報告。
  本機公版比 `--ref` 新時，寫入未發佈的 input 會使 workflow `startup_failure`。
- 導入腳本的「接下來」補上：啟用 Issues、Default branch 設為 develop、develop → 正式分支不使用 squash、不開「Automatically delete head branches」。
- `docs/AI-ADOPT.md`：給 AI 代理依序執行的導入步驟與回報清單。
- `templates/optional/release-tag/`：選配的自動 release tag 範本（正式分支收到 push 時打 tag 並建立 GitHub Release），導入腳本不使用。

## [2.1.2] — 2026-11-04

修正 gitleaks 在 git 歷史較大的 repo 偶發逾時。

### 需要專案動作
無。

### 修正
- `gitleaks` job 的 `timeout-minutes` 由 5 改為 15。gitleaks 連 git 歷史一起掃，約 190 MB 的 repo 需 4～5 分鐘，
  超過 5 分鐘即被取消，Security Gate 紅燈。

## [2.1.1] — 2026-11-04

修正 Trivy 安裝失敗導致 Security Gate 紅燈。

### 需要專案動作
無。

### 修正
- `trivy`、`trivy-image` 改從 GitHub Release 安裝 trivy 0.70.0（釘版本 + sha256），不再經 `setup-trivy`。
  `setup-trivy` 從 `get.trivy.dev` 下載，該網域自 2026-11-03 無法解析（aquasecurity/setup-trivy#42），
  沒有 trivy 快取的 PR 在 Install Trivy 失敗（curl exit code 6）。`trivy-action` 改設 `skip-setup-trivy: true`，
  弱點 DB 下載與快取仍由它處理。

### 變更
- 新增 `release.yml`（本 repo 自用）：推 `vX.Y.Z` tag 時自動建立 GitHub Release，內文取自 CHANGELOG。
  tag 不在 main、主版本別名未先移動、CHANGELOG 缺該版段落或「需要專案動作」時失敗，不建 Release。
  發佈順序改為先移 `v2`、再推 `vX.Y.Z`；開新主版本時先建立 `v3`、再推 `v3.0.0`。

## [2.1.0] — 2026-10-30

新增 Branch Guard；CI / Security 範本改為只在 PR 上執行。既有呼叫端不受影響。

### 需要專案動作
- **啟用 Branch Guard**（選配，建議）：重跑導入腳本並加上通知對象：
  `adopt.sh --notify "@帳號 @組織/team"` 或 `adopt.ps1 -Notify "@帳號 @組織/team"`。
  repo 需啟用 Issues。走 develop 流程且也要守 develop 時，把 `branch-guard.yml` 的 `on.push.branches` 改為 `[main, develop]`。
- **移除合併後重跑**（選配）：導入腳本不動 `on:`，要省下合併後那一輪，手動刪除 `ci.yml`、`security.yml` 的 `on.push` 區塊。
  刪除前建議先啟用 Branch Guard，直接 push 才仍會被發現。

### 新增
- `branch-guard-reusable.yml`：受保護分支收到 push 時，偵測直接 push、強制 push，
  以及 required check 未通過即合併的強制 merge；違規時開 Issue（label `branch-guard`），
  指派並 @ `notify` 指定的人員，該次執行標為失敗。
  GitHub 內建的失敗通知只寄給觸發者本人，無法用來通知負責人。
- 呼叫端範本 `templates/consumer-repo/.github/workflows/branch-guard.yml`。權限獨立宣告
  （`issues: write` 等），CI / Security 的呼叫端維持唯讀。
- `adopt.sh --notify` / `adopt.ps1 -Notify`：導入時指定通知對象，正規化為 `@a @b` 寫入 `notify`；
  格式不符時中止。未指定時不建立 `branch-guard.yml` 並於報告提醒；已存在時依既有規則升級，保留既有的 `notify`。
- 本 repo 以 `uses: ./` 呼叫 Branch Guard，守 `main` 與 `develop`。

### 變更
- 呼叫端範本 `ci.yml`、`security.yml` 移除 `push` 觸發，只在 PR 上檢查；`security.yml` 保留每週排程重掃。
  PR 檢查的就是合併後的結果，develop → main 的 PR 會再驗一次累積的變更，合併後再跑一輪多半重複。
  直接 push 與強制 merge 改由 Branch Guard 偵測。一個功能從 develop 到 main 由 4 輪降為 2 輪。
  既有呼叫端不會被導入腳本改動（升級時不動 `on:`），要套用請自行刪除 `on.push`。
- 本 repo 的 `ci.yml`、`security.yml`、`adopt-tests.yml` 同步移除 `push` 觸發。
- 發佈流程新增建立 GitHub Release（內文取自 CHANGELOG），各專案可 Watch 公版的 Release 得知更新；
  CHANGELOG 每版新增「需要專案動作」一段。

## [2.0.1] — 2026-10-22

文件與提示文字修正，workflow 行為無變更，呼叫端不需調整。

### 變更
- README 全面改寫：改為書面語並精簡；導入流程改為「下載 `adopt.ps1` / `adopt.sh` 至暫存目錄 → 執行」兩行指令，
  不需 clone 公版（腳本找不到本機公版時本來就會自動淺層 clone 範本）。分支保護腳本同樣改為下載後執行。
- `adopt.sh`、`adopt.ps1`、`setup-branch-protection.sh` 提示文字中的 README 章節名稱改為「無法設定分支保護時」，與新 README 一致。
- 其他文件指向 README 的錨點同步更新。

## [2.0.0] — 2026-10-22

**新主版本 `v2`。** 包含下方 1.4.0 的全部內容（PR 來源分支政策、`dockerfile` / `docker-context`、
分支保護腳本可指定分支），再加上幾個破壞性變更：把 Copilot 自動修 / 自動審整組拿掉、公版只剩 CI 與 Security 兩條線；
CI 多了 .NET；Docker 檢查預設改成找全 repo；修掉「改 PR 的 base 就能繞過來源分支政策」等一批洞。

1.4.0 都是新增 input、留空行為不變，所以先沿用 `v1` 發佈；這一版有好幾個破壞性變更
（移除 input、改預設值、移除 workflow），依[版本策略](README.md#版本策略)開 `v2`：

- **`v1` 的功能更新到 1.4.x 為止。** 1.4.0 是 `v1` 最後一個功能版，之後 `v1` 只修 bug、不再加功能。
  還指向 `@v1` 的專案照常能跑。
- 各專案要自己把 `@v1` 換成 `@v2`，步驟見 [README — 從 v1 升級到 v2](README.md#從-v1-升級到-v2)
  （重跑一次 `adopt.sh` / `adopt.ps1` 會處理大部分，`--ref` 預設已經是 `v2`）。

### ⚠️ 破壞性變更

- **`ci-reusable` 的 `run-python` 預設改成 `false`。** 語言相關的檢查一律「用到才開」，公版不再假設專案是 Python。
  `adopt.sh` / `adopt.ps1` 會依偵測結果明確寫出 `run-python: true/false`；
  手寫呼叫端、又靠預設值跑 Python 的專案，要自己加 `run-python: true`，否則 ruff / pytest 不會跑。
- **`security-reusable` 移除 `python-version` 與 `upload-sarif` 兩個 input。** 呼叫端還在傳的話，
  整支 workflow 會因 `invalid input` 起不來。`adopt.sh` / `adopt.ps1` 升級時會自動拿掉。
  - `python-version`：沒有任何步驟用到。
  - `upload-sarif`：從沒真正能用過。被呼叫的 reusable 只能縮減、不能擴張呼叫端給的權限，
    要它能動，**每一個**呼叫端都得授予 `security-events: write`（沒授予的整支 `startup_failure`）。
    為一個沒驗證過、多數私有 repo 也用不到的功能讓所有人多給寫入權限，不划算。
    Semgrep 結果一律存成 artifact `semgrep-sarif`，功能上沒有損失。
- **`fail-on-findings: false` 不再用 `continue-on-error`。** Semgrep、Trivy、gitleaks 改成只把「有找到問題」的
  exit code 壓掉（Semgrep 不加 `--error`、Trivy 與 gitleaks 用 `exit-code 0`）；規則下載失敗、弱點資料庫下載失敗、
  工具當掉這類**掃描本身出錯**，現在會讓 job 變紅。舊寫法會把「沒掃成」也一起吞成綠燈。
  OSV-Scanner 異常結束（不是 0 / 1 / 128）不論 `fail-on-findings` 都是紅的。
- **`dockerfile` 預設改成留空＝自動找全 repo、可列多個、`路徑:context`。** 1.4.0 的預設是 `"Dockerfile"`（只看根目錄）；
  v2 留空時會找全 repo 的 `Dockerfile`、`*.Dockerfile`、`Dockerfile.*`（略過 `node_modules`），每一個都 build / hadolint / 掃描。
  以前沒被檢查到的子目錄 Dockerfile，升級後第一次可能多出紅燈。1.4.0 的單一路徑寫法照樣能用，見下方「Dockerfile 找全 repo」。
- **Copilot 自動修 / 自動審整組移除。** 已導入的專案升級後，留在專案裡的 `copilot-*` 呼叫端 workflow
  會指向不存在的 reusable，每次 PR 直接 `startup_failure`。
  `adopt.sh` **不會**幫忙刪（它從不刪專案裡既有的檔案），必須各專案自己動手：

  ```bash
  git rm .github/workflows/copilot-autofix-ci-security.yml \
         .github/workflows/copilot-autofix-review.yml \
         .github/workflows/copilot-autoreview-gate.yml \
         .github/workflows/copilot-setup-steps.yml
  ```

  repo secret `COPILOT_TRIGGER_PAT` 已無人使用，可一併刪除；
  `.github/zizmor.yml` 裡若還留著對那幾支的 `dangerous-triggers` 放行，也要拿掉。
- **呼叫端要改指向 `@v2`。**

#### 為什麼拿掉 Copilot 那套

- 要 **Copilot Business** 授權，還要每個 repo 各設一支真人 fine-grained PAT（`COPILOT_TRIGGER_PAT`）——
  `github-actions[bot]` 發的 `@copilot` mention 會被 coding agent 忽略，這是平台限制，繞不掉。
- Copilot 每推一次 commit，觸發的 CI/Security run 都會卡在 `action_required`，
  要人在 PR 頁面按一次「Approve and run workflows」。**GitHub 硬性規定，沒有開關可調。**
  等於「全自動」流程每一輪都還是要人動手。
- 六支 workflow（約 850 行）與 `adopt.sh` / `adopt.ps1` 裡整條「整份換新 + 搬回設定」的升級路徑
  都是為了它而存在，維護成本大於效益。

掃描與 Gate 完全不受影響 —— 公版本來就是「找問題、擋 PR」，修與決定交回給人。

### 移除
- `.github/workflows/copilot-autofix-ci-security.yml`、`copilot-autofix-reusable.yml`、
  `copilot-autofix-review.yml`、`copilot-autofix-review-reusable.yml`、
  `copilot-autoreview-gate.yml`、`copilot-autoreview-reusable.yml`
- `templates/consumer-repo/.github/` 底下的三支呼叫端、`copilot-setup-steps.yml`、`copilot-instructions.md`
- `security-reusable` 的 `python-version`、`upload-sarif` input（見上）

### 新增 —— .NET（ci-reusable）
- 新 job `.NET build + test`（`run-dotnet`，預設 `false`）：`dotnet restore` → `dotnet format --verify-no-changes`
  → `dotnet build -c Release` → `dotnet test`。C# / F# / VB 都適用；方案裡沒有測試專案時不擋。已加進 `ci-gate` 的 `needs`。
- `dotnet-version`：留空＝有 `global.json` 就照它；沒有就讀 `*.csproj` / `*.fsproj` / `*.vbproj` / `Directory.Build.props`
  的 `TargetFramework(s)`，把用到的版本全部裝起來（`net8.0` → `8.0.x`，否則只裝新版 SDK 時測試會找不到 8.0 runtime；
  `net48` 這類 .NET Framework 不算）；都找不到才用 `10.0.x`。可填多個版本，用換行隔開。
- `dotnet-project`：留空＝自動找。只有一個 `.sln` / `.slnx` 就用它；沒有方案檔時只有一個專案檔就用它；
  **兩個以上直接紅、要求明確指定**（猜錯的話綠燈只代表其中一個建得起來）。
- `run-dotnet-format`（預設 `true`）：讀專案的 `.editorconfig`，地位等同 Python 的 ruff；舊專案過渡期可先關。
- `dotnet-runner`（預設 `ubuntu-latest`）：`net*-windows`（WPF / WinForms）或 .NET Framework 專案設 `windows-latest`
  （分鐘數 2 倍）。job 一律用 bash，兩種 runner 同一份腳本。
- 有 `packages.lock.json` 才開 NuGet 快取（setup-dotnet 找不到 lock 檔會直接失敗）。
- `adopt.sh` / `adopt.ps1` 偵測 `.sln` / `.slnx` / `.csproj` / `.fsproj` / `.vbproj`（往下四層）寫入 `run-dotnet`，
  方案檔不只一個時提醒補 `dotnet-project`。

### 變更 —— Dockerfile 找全 repo（ci-reusable、security-reusable）
- `dockerfile`（兩支都有，寫法相同）預設從 `"Dockerfile"` 改成 `""`：留空＝自動找全 repo 的 `Dockerfile`、`*.Dockerfile`、`Dockerfile.*`
  （略過 `node_modules`；1.4.0 以前只看根目錄或指定的那一個，monorepo 其他子目錄的完全沒被檢查到）。
- 也可以明確列多個，空白隔開；每一項寫 `路徑` 或 `路徑:build context`。沒寫 `:context` 的用 `docker-context`
  （預設 `.`＝repo 根目錄，跟 Visual Studio / docker-compose 的 .NET 慣例一致，也跟 1.4.0 相容）。
  1.4.0 的單一路徑寫法（`dockerfile: "src/Web.Api/Dockerfile"`）照樣能用。
- Docker build、hadolint、Trivy image 掃描都吃這份清單。明確列出的路徑不存在會直接紅；
  只有 1.4.0 的字面預設值 `Dockerfile` 例外（呼叫端明寫 `dockerfile: "Dockerfile"`、根目錄卻沒有時，跟 1.4.0 一樣略過、不會變紅）。
- `trivy-image` 改用 `setup-trivy` + trivy CLI `v0.70.0`（與 trivy-action v0.36.0 內部同一版）跑迴圈，
  因為 trivy-action 一次只能掃一個 image。
- `adopt.sh` / `adopt.ps1` **不再寫 `dockerfile:`**（公版自己會找）；全 repo 任何一處有 Dockerfile 就打開
  `run-docker-build` / `run-hadolint` / `scan-docker-image`，有好幾個也照開（公版會逐一 build）。
  呼叫端原本寫好的 `dockerfile:` 是使用者的設定，升級時原樣保留。

### PR 來源分支政策（ci-reusable）
- 功能與 1.4.0 相同（`restricted-base-branches` / `allowed-head-branches`，見下方 1.4.0）。

### 修正 —— 改 PR 的 base 就能繞過來源分支政策
- PR 先發到 `develop` 拿到綠燈、再到網頁上把 base 改成 `main`，預設的 `pull_request` 事件不會重跑，
  同一個 head SHA 上的綠燈直接滿足 required check。
- 範本 `ci.yml` 的 `edited` 觸發、`if`、`concurrency` 跟 1.4.0 範本完全相同（見下方 1.4.0）。
- 1.4.0 時已知「重跑 adopt 不會改到這段」；2.0.0 的 `adopt.sh` / `adopt.ps1` 升級時，呼叫端若還是 **v1 範本原樣**，
  三行一起自動換成上面的寫法；1.4.0 範本的呼叫端本來就是新寫法，不會再動；改過的不動，只印出「請手動處理」的提醒。

### 變更 —— CI（ci-reusable）
- Python job：只有 `pyproject.toml` 含 `[project]` 或 `[build-system]` 時才 `pip install -e .`
  （只放 ruff / pytest 設定的 pyproject 不是可安裝的套件）；拿掉 `|| true`，真的裝不起來會紅，
  不再讓後面的 pytest 噴一堆看不懂的 ImportError。

### 變更 —— 範本
- `security.yml` 的 `concurrency` group 加上 `event_name`：同一分支上的每週排程重掃與 push 不再互相取消
  （被取消的那一輪 Security Gate 是紅的）。升級時若還是 v1 範本那行，導入腳本會自動換掉。
- `ci.yml` / `security.yml` 指向 `@v2`；`ci.yml` 明寫 `run-python: true`，並附上 `run-dotnet` 的註解範例。
- `dependabot.yml` 檔尾附上 `nuget`、`npm` 的註解範例。
- `push.branches` 補上註解說明（`on:` 不吃運算式，走 develop 流程要自己把分支列進去）；
  `ci.yml` 檔頭新增分支政策的用法說明。

### 變更 —— 分支保護腳本（setup-branch-protection.sh）
- 包含 1.4.0 的全部改動（可指定分支、`CI Standard (branches: …)` 命名、`REQUIRED_CHECKS`、`--dry-run`，見下方 1.4.0）。
  不給分支時維持舊行為（只保護 default branch、ruleset 名稱 `CI Standard - main protection`），既有 repo 重跑是更新而不是新增一份。
- required check 綁定來源是 GitHub Actions（`integration_id: 15368`），擋掉有人用 commit status API
  貼一個同名綠燈。`CHECKS_INTEGRATION_ID` 可改綁，設空字串＝不綁。
- 找既有 ruleset 時加 `--paginate`（超過 30 份也找得到）與 `includes_parents=false`（不把組織層的同名 ruleset 當成自己的）。
- 檢查 `REQUIRED_APPROVALS`（非負整數）與 `STRICT_CHECKS`（`true` / `false`），打錯直接中止。
- repo 不能用 ruleset 時（Free 方案的 private repo 回 403「Upgrade to GitHub Pro」）講清楚原因再結束；404 提示名稱或權限問題。

### 變更 —— 導入腳本（adopt.sh / adopt.ps1）
- `--ref` / `-Ref` 預設改成 `v2`。
- **三類檔案策略變成兩類**：`SHELL_FILES`（只負責觸發的呼叫端 workflow → 整份換新、舊檔留 `.bak`）
  已無成員，該條路徑與 `carry_knobs` / `inject_knobs` / `with_keys` 三個函式一併移除；
  `PROJECT_OWNED` 從五個減為三個：`pull_request_template.md`、`dependabot.yml`、`zizmor.yml`。
  移除 1.2.0 的 `COPILOT_TRIGGER_PAT` / COMMENTED 觸發條件最後檢查。
- 修正 `with:` 區塊解析：區塊裡的空行不再被當成區塊結束；`with:   # 註解` 認得出來。
- 修正 `uses:` 行尾有空白或註解時沒被更新；而且只動指向 `ci-reusable` / `security-reusable` 的 `uses:`。
- 讀不到公版 reusable 宣告的 inputs 時**中止**。之前會把呼叫端 `with:` 的設定全部當成已廢除刪掉。
- 範本缺檔時回報，不再安靜略過；暫存 clone 在失敗時也會清掉。
- 偵測到 1.x 留下的 `copilot-*` 呼叫端時，在計畫與報告各印一次警告並附上 `git rm` 指令（照原則不自動刪）。
- `adopt.sh`：`.python-version` 的 UTF-8 BOM 與 CRLF 會去掉（PowerShell 5.1 寫的檔常帶 BOM，留著 setup-python 會失敗）；
  `adopt.sh` 改在任何 `cd` 之前算出腳本位置（相對路徑呼叫、不帶 `--std` 時以前會找不到公版）。
- 偵測範圍改成跟公版 reusable 一致：全 repo、不限深度、略過 `node_modules`、檔名分大小寫（以前只看前幾層，深層的 Dockerfile / `.sh` 會被判成沒有、把檢查安靜關掉）。
- `adopt.ps1`：呼叫 git 時不再因為 PowerShell 5.1 把 stderr 當成錯誤而中止（不帶 `-Std` 的 HTTPS clone 路徑以前一定失敗）。
- 觸發條件修補也處理「使用者只手動加了 `edited`、沒改 `if` / concurrency」的半套狀態。
- 兩支都把呼叫端的 CRLF 統一成 LF；`zizmor.yml` 換 owner 時保留原本的換行格式。
- 兩支輸出仍 **byte-identical**。

### 變更 —— 測試
- `test-adopt.sh` 新增情境 A2（.NET、`.python-version` 帶 BOM、Dockerfile 在子目錄）、
  升級 fixture 加上 `with:` 裡的空行、註解、行尾空白、情境 G（v1 範本原樣的觸發條件修補 + CRLF + 重跑不再改動）、
  情境 H（讀不到 inputs 時中止）、情境 I（深層偵測、分大小寫、相對路徑呼叫、1.4.0 範本的觸發條件不再改動）、
  情境 J（子資料夾 Dockerfile 不寫 `dockerfile:`、升級保留使用者的 `dockerfile:`、多個 Dockerfile 照開）、半套觸發條件；
  拿掉幾條恆真的 Copilot 斷言，改成情境 K（1.x 留下的 Copilot 呼叫端要被點名）。共 84 項。
- `adopt-tests.yml` 的 Windows 對拍除了全新導入，再加一個刻意塞滿難搞寫法的升級 fixture，兩支都要 byte-identical；
  `push` 也在 `develop` 上跑。

### 變更 —— 其他
- `.github/zizmor.yml`（本 repo 與範本）：`dangerous-triggers` 的放行已無對象，移除。
- `.gitignore`：忽略 Office 開檔時的鎖定檔（`~$*`）與手動備份（`*.bak*`）。
- README：新增「沒辦法設分支保護時」（Free 方案 private repo、公司統一管制的 repo 怎麼補位）、
  「C# / .NET 專案」、「前端（React / Vue / Node）」三節；「分支模型：PR 要發到哪裡」一章；
  第 4 章「自動修、自動審」整章移除；版本策略改成以 `v2` 為準並加上「從 v1 升級到 v2」。
- `docs/KNOWN-LIMITATIONS.md`：
  - 「`upload-sarif: true` 尚未驗證可用」**移除** —— 隨 `upload-sarif` input 一起拿掉，不再是限制。
  - 「只有 Python 的 lint/test」改成「只內建 Python 與 .NET 的 lint/test」，並寫明前端的涵蓋範圍。
  - 兩條 Copilot 限制（`action_required`、bot mention 喚不醒 Agent）隨流程移除一併刪除。
- `docs/SETUP.md` 的 §B「啟用 Copilot 兩個 Agent」整節移除，後續章節遞補。

### 相容性
- **job 名稱完全沒動**：`ci / CI Gate`、`security / Security Gate` 不變 —— 既有 ruleset 不必改
  （想補 `integration_id` 的話重跑一次 `setup-branch-protection.sh`）。
- 新增的 input 都有預設值；**移除**的是 `security-reusable` 的 `python-version`、`upload-sarif`，
  **改預設值**的是 `ci-reusable` 的 `run-python`（`true` → `false`）與兩支的 `dockerfile`（`"Dockerfile"` → `""`）。
- 還指向 `@v1` 的專案完全不受影響（`v1` 之後只收 1.4.x 的 bug 修正）。

---

## [1.4.0] — 2026-10-22

**新增兩個選配功能：PR 來源分支政策、Dockerfile 不在根目錄的專案。全部是新增 input，留空＝行為不變。**既有專案重跑 adopt 時，Dockerfile 在子資料夾的專案會補上缺少的 `dockerfile:`（ci.yml、security.yml 各一行），其他缺少的預設 input 也照舊補上；下面「呼叫端範本」的觸發條件變更**不會**自動套到既有專案，要用來源分支政策的專案請照該段手動修改。

從 #36 拆出來先發：#36 其餘的「移除 Copilot 自動修 / 自動審」是破壞性變更，依[版本策略](README.md#版本策略)改走 `v2.0.0`。

### 新增 —— PR 來源分支政策（ci-reusable）
- 兩個選配 input：`restricted-base-branches`（要管制的 base，空白隔開、支援 glob）與
  `allowed-head-branches`（允許的來源分支）。**留空＝不啟用**，既有呼叫端行為完全不變。
- 新 job `PR source branch policy`，只在 `pull_request` 事件且 `restricted-base-branches`
  有值時執行，結果收進 `ci / CI Gate` —— **專案端的 ruleset 一個字都不用改**。
- 判定順序：base 不受管制→通過；受管制但沒列允許來源→失敗（視為漏填）；
  來自 fork→失敗；head 符合允許樣式→通過，否則失敗並在 Summary 印出目標／來源／允許清單。
- 公版不寫死任何分支名稱，也不預設任何分支模型。

### 變更 —— 呼叫端範本（templates/consumer-repo）
- `ci.yml` 的 `pull_request.types` 加上 `edited`，job 只在「改了目標分支」的 edited 才跑：
  PR 從 develop 改發到 main 時來源分支政策會重跑，不會沿用舊的綠燈；改標題、內文不重跑。
  **⚠️ 已導入的專案重跑 adopt 不會改到這段**（adopt 升級只合併 `with:`，不動 `on:`、`if:`、`concurrency:`）。
  有設 `restricted-base-branches` 的專案要手動把 `.github/workflows/ci.yml` 改成和範本一致：
  `pull_request.types` 加 `edited`、`jobs.ci.if` 與 `concurrency.group` 照範本改。
  沒用來源分支政策的專案可以不改。
- `ci.yml` 的 `concurrency.group`：改標題／內文的 edited 改用獨立 group，
  不會把同一個 PR 正在跑的 CI 取消掉（否則該 commit 會沒有 CI Gate 結果）。

### 新增 —— Dockerfile 路徑（ci-reusable、security-reusable）
- 新 input `dockerfile`（預設 `Dockerfile`）與 `docker-context`（預設 `.`），
  Docker build check、hadolint、Trivy image 掃描都改用它們。
  特別指定的路徑找不到時直接失敗（避免打錯字讓檢查被靜靜略過）；預設值找不到維持「略過」。Dockerfile 放在子資料夾
  （例如 `src/Web.Api/Dockerfile`）的專案不必再整組關掉。
- `adopt.sh` / `adopt.ps1` 也會找子資料夾裡的 Dockerfile：只有一個時自動填入兩個 input，
  多個時印出清單請使用者挑。

### 變更 —— 分支保護腳本（setup-branch-protection.sh）
- 可指定任意分支：`./scripts/setup-branch-protection.sh <owner>/<repo> main develop`，支援 fnmatch 樣式。
  不給分支時維持舊行為（只保護 default branch）。
- 新增 `REQUIRED_CHECKS` 環境變數與 `--dry-run`。
- 指定分支時 ruleset 名稱為 `CI Standard (branches: <排序後的分支清單>)`，與無參數模式的
  `CI Standard - main protection` 不同名，不同分支清單也不會撞名而互相覆蓋；名稱放進查詢前會跳脫，
  讀取 ruleset 清單失敗時中止，不再誤判「不存在」而重複建立。

---

## [1.3.1] — 2026-09-15

**只改用詞，沒有任何行為變更。** 指向 `@v1` 的專案 CI 行為完全不變；因為範本與導入腳本的
註解、輸出訊息也跟著改，所以還是照規矩發一版。

### 文件與註解
- 「薄殼」全部改成「呼叫端 workflow」；三支 copilot 那幾支要特別區分時寫
  「只負責觸發的呼叫端 workflow」。README 那一節改名為「為什麼呼叫端只放觸發條件、不整包複製」。
- 其他自創的簡語一併換成平常講話的說法：接線約定→呼叫方式、狗糧→公版拿自己當第一個使用者、
  擋門→擋 PR、安全閥→保護措施、白付→多付、雙綠／雙 Gate→兩個 Gate 都綠、前哨 job→判斷要不要跑的 job、
  打通→能用、消費端→使用端、技術棧→使用的技術、拼裝品→東拼西湊的東西、硬規定→硬性規定、
  收尾→最後、退回點→還原點。
- 保留的詞：「公版」（台灣本來就有這個用法，指大家共用的那一份；README 開頭補了一句解釋）、
  「範本」、「呼叫端」、「就地合併」、「整份換新」。
- 回歸測試的 57 項只改了顯示文字，檢查內容不變。

---

## [1.3.0] — 2026-09-14

**一次大整理：多三個可選的安全檢查、下載的工具全部釘校驗碼、CI 少開 job、文件改成台灣口語。**
對既有呼叫端**完全相容**：新 input 都有預設值、`ci / CI Gate` 與 `security / Security Gate` 名稱不變。
但有幾個行為變更（見「相容性」），而且呼叫端 workflow 與新參數要**重跑一次 `adopt.sh`** 才會進到你的專案。

### 新增 —— 安全檢查（security-reusable）
- **zizmor**（`run-zizmor`，預設 `false`，範本與 adopt 預設打開）：檢查 `.github/workflows` 本身的安全 ——
  把 PR 標題塞進 `run:` 的腳本注入、`pull_request_target` / `workflow_run` 這類危險觸發器、
  沒釘 SHA 的第三方 action、權限給太大、checkout 留下 token 又上傳 artifact。
  這是 actionlint 管不到的一整類問題。放行規則放專案的 `.github/zizmor.yml`（範本已附一份，
  放行公版刻意用的 `@v1` 與兩支用 `workflow_run` 觸發的呼叫端 workflow）；`zizmor-min-severity` 可調門檻。
  `fail-on-findings: false` 時用 zizmor 的 `--no-exit-codes` 而不是 `continue-on-error`：
  只把「有找到問題」壓成綠燈，工具本身當掉或找不到任何 workflow 照樣紅（採納 PR #32 的 Copilot 審查意見）。
- **SBOM**（`generate-sbom`，預設 `false`）：用 Trivy 產出 CycloneDX JSON 存成 artifact `sbom-cyclonedx`。
  掃到弱點時也會照產（`!cancelled()`），那正是最需要它的時候。
- **`semgrep-rules`** input：Semgrep 規則包可換（預設不變），要加 `p/python`、或拿掉會回傳統計的 `auto` 都在這。
- **`trivy-scanners`** input：Trivy 檔案系統掃描要開哪些（`vuln` / `misconfig` / `secret` / `license`）。

### 新增 —— CI（ci-reusable）
- **hadolint**（`run-hadolint`，預設 `false`，adopt 偵測到 Dockerfile 就打開）：build 之前先檢查 Dockerfile 寫法。
  放在 Docker build 那個 job 裡當一個步驟，**不多付一分鐘**；warning 以上才算失敗，`.hadolint.yaml` 可忽略規則。

### 變更 —— 供應鏈
- 直接下載的執行檔（OSV-Scanner、actionlint、zizmor、hadolint）全部**釘版本 + sha256**，
  `curl --fail` → `sha256sum -c` → `--version` 三關都過才用。
- Semgrep 與 gitleaks 的 container image 改釘 **tag + digest**（`@sha256:…`）。只釘 tag 的話上游重推同一個 tag 你不會知道。
- 所有 `actions/checkout` 加 `persist-credentials: false`（沒有任何 job 需要 push；zizmor `artipacked`）。
- 呼叫端（本 repo 的與範本的）都加 workflow 層 `permissions: contents: read`（zizmor `excessive-permissions`）。
- 範本的 `copilot-setup-steps.yml` 從 checkout v4 / setup-python v5 升到 v7.0.1 / v7.0.0。
- 這些人工釘死的版本 Dependabot 不會動，升版步驟寫在 `CONTRIBUTING.md` §6。

### 變更 —— 省 Actions 分鐘（每個 job 不滿一分鐘也算一分鐘）
- **actionlint 與 shellcheck 合成一個 job**「Workflow + shell lint (actionlint, shellcheck)」。
  兩個加起來不到 30 秒，拆兩個 job 多付一分鐘。CI Gate 的判定跟著改（兩個 input 任一為 true 就必須 success）。
  這兩個 job 名稱**不是** required check，改名不影響任何 ruleset。
- **actionlint 改抓執行檔**（2 MB），不再拉 docker image（每次省 20–40 秒）；shellcheck 用 runner 內建的。
- Python job 不再 `pip install --upgrade pip`。
- **兩支用 `workflow_run` 觸發的呼叫端 workflow（autofix-ci-security、autoreview-gate）只理「PR 觸發」的 run**
  （`github.event.workflow_run.event == 'pull_request'`）。以前推到 main 或每週排程完成也會起 job，
  進去發現沒 PR 再跳過 —— 每次合併多付 2 分鐘。**這是呼叫端 workflow `if:` 的變更，要重跑 `adopt.sh` 才會換上。**
- **草稿 PR 整個跳過**（範本呼叫端）：`pull_request.types` 多列 `ready_for_review`，job 加
  `if: !github.event.pull_request.draft`。草稿本來就不能 merge，沒有安全上的損失。
  升級模式不動 `on:`，既有專案要的話照範本手動改。
- **Trivy 預設不再掃 secret**（`trivy-scanners` 預設 `vuln,misconfig`）：gitleaks 已連 git 歷史一起掃過，
  再掃一次工作區是重複的。要的話自己加回 `secret`。
- **Dependabot 範本**：docker 與 github-actions 改**每月**，pip 維持每週（小版本併一個 PR）。
  每個 Dependabot PR 都會跑整套 CI + Security，少開 PR 就少跑。本 repo 自己的也改每月。
- 各 job 的 `timeout-minutes` 收緊（gate 3、小工具 5、Semgrep / Trivy 10），跑不完就砍，不會吊著燒分鐘。
- **本 repo 的 adopt 三平台測試**多了一個便宜的判斷 job：只動文件的 PR 整個跳過 matrix
  （macOS runner 算 10 倍分鐘），並新增 `adopt regression gate` 當唯一該設成 required 的 check。

### 變更 —— 導入腳本（adopt.sh / adopt.ps1 / test-adopt.sh）
- 新專案：`ci.yml` 多寫 `run-hadolint`（有 Dockerfile 才 true），`security.yml` 多寫 `run-zizmor: true`、
  **不再傳 `python-version`**（security-reusable 從來沒有任何步驟用到它；input 保留只為相容舊呼叫端）。
- 升級：既有專案會補上 `run-hadolint` / `run-zizmor`，你調過的其他值不動。
- `zizmor.yml` 加入「絕不覆蓋」的專案專屬檔案清單；`--uses-repo` / `-UsesRepo` 會把它裡面的放行規則換成新 owner ——
  新建的、**既有的**（只換那一個字串，使用者自己加的規則原樣保留）、另存的 `.new` 都會換。
- 回歸測試 43 → **57 項**；`adopt-tests.yml` 的 Windows job 多了兩步：「PowerShell 5.1 能 parse `adopt.ps1` 且 BOM 還在」
  （1.2.3 留下的缺口，HANDOFF §3 ⑦），以及真的跑 `adopt.ps1` 與 `adopt.sh` 比對產出 byte-identical。
- `adopt-tests.yml` 的「純文件就跳過」只排除 `docs/`、根目錄與 `.github/` 的 `.md`、Issue 表單、LICENSE；
  `templates/` 底下的 `.md` 會被原樣複製到專案裡，動到它們一樣要跑測試。

### 文件
- **全面改成台灣口語**：閉環→自動流程、去重→防重複、靜默→悄悄、排查→查問題、回滾→退回、冪等→可重複執行、
  契約→呼叫方式、旋鈕→設定、收斂→停下來、升級人工→轉交人工、坑→雷…，以及 dogfooding、canary、marker
  這類直接用英文的地方補上白話。
- README 重寫：開頭加「白話版三句話」、每個掃描器「抓什麼 / 抓不到什麼」的表、新的
  「省 Actions 分鐘」一節、疑難排解補上 zizmor 常見紅燈與校驗碼對不上的處理。
- `docs/DEVSECOPS-NOTES.md` 重寫成「工具怎麼選」：公版裡每一套為什麼是它、以及 Bandit / pip-audit /
  Checkov / TruffleHog / CodeQL / SonarQube / ZAP / Scorecard / Syft / Dockle / cosign 逐一說明為什麼沒放。
- 修正一個說了很久但不準的說法：有 `if` 條件的 job 被跳過時，GitHub **不一定**是「永遠 pending」，
  也可能被當成通過（等於沒檢查）。兩種都不是你要的，結論不變：只把 Gate 設成 required。
- `docs/HANDOFF.md` 同步：1.3.0 已發佈、⑦ ⑧ 完成、④ 改成加 `adopt regression gate`、新增 ⑨（AdminAutoTools 重跑 adopt）、
  記下「本 repo 沒設 `COPILOT_TRIGGER_PAT`」與「公司 Windows 的 curl 要 `--ssl-no-revoke`」。

### 相容性 —— 既有專案要注意的
- 對既有呼叫端**完全相容**：新 input 都有預設值，job id 與兩個 Gate 名稱不變，reusable 新版移了 `v1` 就生效。
- 行為變更（移 `v1` 就吃到）：Trivy 預設不掃 secret；CI 的兩個 lint job 合併成一個（Summary 表少一列）。
- 要吃到的話得重跑 `adopt.sh`：呼叫端 workflow 只理 PR 觸發的 run、`zizmor.yml`、`run-hadolint` / `run-zizmor`。
- 要手動改 `on:` 才有：草稿 PR 跳過、Dependabot 每月。
- 已知仍存在的人工關卡不變：Copilot 推的 commit 觸發的 run 要人按一次「Approve and run workflows」。

### 相依更新（自 1.2.3 以來）
- `security-reusable.yml`：`github/codeql-action/upload-sarif` 4.37.4 → 4.37.7（Dependabot #27，2026-09-05 合併）。
  只影響 `upload-sarif: true` 那條路徑，預設關閉且仍列在已知限制。

### 1.2.3 之後、1.3.0 之前累積的文件變更（原「未發佈」段）

### 新增
- `docs/HANDOFF.md` —— 交接文件：現況快照、待辦（依序，含驗收標準）、
  踩過的雷、以及「雲端 session 做得到／做不到」對照表。
  換人或換機器接手時先讀這份，不必從 CHANGELOG 重新推導。
  這是一份**活的**文件，做完一段工作就更新。

### 變更
- `docs/HANDOFF.md` 同步 1.2.2：更新現況快照（`main`、`v1`、adopt.sh 的驗證狀態），
  並把「43 項全過只證明它在測試那台機器上會過」寫進「踩過的雷」——
  含 bash 3.2 會把**全形標點的首位元組併進變數名**（`$STD（` → 變數 `STD\xef`）、
  BSD awk 不接受 `-v` 帶換行這兩個具體地雷。
  §6 的對照表也更正：雲端只跑得到 Linux 那條。

- `docs/HANDOFF.md` §3 新增待辦：把 `adopt regression` 的三個 check
  （`ubuntu-latest` / `macos-latest` / `windows-latest`）加進本 repo 的 ruleset。
  `adopt-tests.yml` 是獨立 workflow，
  它的 job **不在 `ci / CI Gate` 底下**，所以現在測試失敗只會在 PR 顯示紅燈、
  不會擋下合併 —— 而 1.2.2 的整個教訓就是「這條路徑沒被守住」。
  這是本 repo 專屬的設定，不進 `scripts/setup-branch-protection.sh`
  （consumer 沒有這支 workflow，列進去會變成永遠不回報的 required check → PR 卡死）。

### 修正
- `scripts/test-adopt.sh`：讀 workflow 檔時明寫 `encoding='utf-8'`。
  原本的 `open(f)` 用的是 **locale 編碼**，在繁中 Windows（cp950）上讀這些
  含中文註解的 UTF-8 檔會噴 `UnicodeDecodeError` —— 於是「這台機器的 locale
  不是 UTF-8」被誤報成「adopt 產生的 YAML 壞了」。實際產出完全正常。

  這是繼 bash 3.2、BSD awk 之後**同一類問題的第三次**：某個平台的預設值
  跟開發機不一樣，而那條路徑沒有人測過。Python 3.15 才會把預設改成 UTF-8。

- `scripts/test-adopt.sh`：YAML 檢查失敗時印出**檔名與原因**，不再 `2>/dev/null`
  吃掉錯誤。原本只印「YAML 解析失敗」五個字，診斷成本遠高於印訊息的成本。

- `scripts/test-adopt.sh`：有項目被跳過時**不再印「全部通過 ✅」，改為 exit 1**。
  被跳過的只有「產生的 workflow YAML 是否合法」那一項，而它正是唯一在驗
  adopt 產出正確性的檢查 —— 缺了它還宣告全過就是假綠燈。
  CI 有前置斷言擋住，本機這條路徑先前沒人守（採納 PR #22 的 Copilot 審查意見）。

### 變更（CI）
- `adopt-tests.yml` 的 matrix 加入 `windows-latest`，並用 `defaults.run.shell: bash`
  讓三個平台走同一條路（Windows 上是 Git Bash —— 使用者實際跑 `adopt.sh` 的環境）。

  ⚠️ 範圍要說清楚：runner 的 locale 是 UTF-8，**這條 matrix 抓不到上面那個
  cp950 bug**。真正防住它的是程式碼裡明寫的 `encoding='utf-8'`；matrix 守的是
  「Git Bash 這個 shell 環境」本身。

- `adopt-tests.yml` 新增一步：斷言 `python3` + PyYAML 真的可用。
  `test-adopt.sh` 內部找不到 `python3` 時會**安靜地 skip** YAML 檢查，
  而那正是抓到這次 bug 的那一項 —— 讓「跳過」當場紅燈，不要變成假綠燈。
  安裝改用 `python -m pip`（Windows 的 setup-python 只保證 `python` 在 PATH 上）。

- `docs/HANDOFF.md`：開發機 2026-08-13 從 macOS 移轉到 Windows，§4「環境與路徑」
  整節改寫（舊的 `/Users/kimi/...` 與 `$CODE_WORK` 全部作廢），§6 對照表更新為
  「本機 = Windows」。同時記下移轉本身踩到的兩個雷：`core.filemode` 要設 `false`
  （否則在 Windows commit 會剝掉 `.sh` 的執行權限），以及用 robocopy 搬
  使用中的 git repo 會搬出一個工作區混著多個 commit 的東西。

  ⚠️ 連帶影響：**本機不再測得到 macOS 那條路徑**（以前開發機就是 Mac，
  等於天然有涵蓋），現在只剩 CI 的 `macos-latest` 在守。

- `docs/HANDOFF.md` §2／§3：待辦 ①②（AdminAutoTools 重跑 adopt、設
  `COPILOT_TRIGGER_PAT`）經查證**其實都已完成**，改標為完成並附驗證指令；
  ③（驗 `adopt.ps1`）因為開發機變成 Windows 而**從封鎖變成可執行**，升為現在的重點。
  新增待辦 ⑥：AdminAutoTools 的三支 copilot 呼叫端 workflow 釘的是 `@main` 而不是 `@v1`，
  等於繞過發佈閘門，要改回來。

### 文件
- 新增 `docs/openspec-dev-standards-report-2026-08-29.md`：跨 16 個專案的開發規範
  盤點、OpenSpec 世代差異、CLAUDE.md／rules／hooks 分層建議與多 Agent 工作流評估。
  它是「下一階段（把 ci-standards 接進 label 驅動的自動開發流程）」的規劃依據，
  不是公版本體的一部分。
- `README.md` 檔案地圖補上先前漏列的 `adopt-tests.yml`、`scripts/test-adopt.sh`、
  `.github/ISSUE_TEMPLATE/` 與上述報告；版本策略一節加上「怎麼看 `v1` 落後了什麼」
  的一行指令與發佈步驟的指引。
- `docs/HANDOFF.md` 同步 2026-09-05 現況：新增待辦 ⑧（發佈 1.2.4），
  並記下殘留 worktree／分支已清理。
- `docs/HANDOFF.md`：AdminAutoTools「Actions 全面停擺」經查證**已恢復**
  （9/4 的 run 每個 job 都有 steps），那條從第一優先改為已解決；
  現在的問題是 Dependabot PR 上 ruff／pytest、Semgrep、OSV-Scanner 真的失敗，
  屬 AdminAutoTools 自己的事，記下查法。

---

## [1.2.3] — 2026-08-13

**`adopt.ps1` 在它唯一宣稱支援的環境（Windows PowerShell 5.1）連 parse 都過不了。**
一樣只動導入工具，reusable 與 `templates/` 一個字都沒動，指向 `@v1` 的專案
CI 行為完全不變。

### 修正
- `scripts/adopt.ps1` 改存為 **UTF-8 有 BOM**。

  Windows PowerShell 5.1 讀 `.ps1` 時，**沒有 BOM 就用 ANSI codepage 解讀**
  （繁中機器是 cp950）。本檔訊息全是中文，於是每個中文字都變亂碼，
  亂碼又湊出讓字串提前結束的位元組 —— 結果不是「執行出錯」，而是
  **連載入都失敗**（實測 19 個 parser error）。

  pwsh 7 預設 UTF-8，所以在 7 上一切正常 —— 這就是它從未被發現的原因。
  偏偏本檔宣告 `#Requires -Version 5.1`，主打「受管制公司環境不必另外裝
  pwsh」，等於**唯一的目標環境正好是壞的那個**。

  範圍：BOM 只加在腳本自己；腳本**產出**的 YAML 仍是 UTF-8 無 BOM（那是對的）。

  這是繼 bash 3.2、BSD awk、Python cp950 之後**同一類問題的第四次**：
  某個平台的預設值跟開發機不一樣，而那條路徑沒有人測過。

- `.gitattributes` 加註說明，避免有人為了「統一成無 BOM」把它拿掉。

### 驗證
`adopt.ps1` **首次在真的 Windows 上執行**（此前只有逐段對譯 + 語法檢視）：

- `powershell.exe` 5.1 parse errors：修正前 **19** → 修正後 **0**
- `pwsh` 7.6.3 parse errors：0（修正前後皆是）
- 實跑（install 模式，Python + Docker + shell 偵測）：5.1 與 7 皆 exit 0
- **產出與 `adopt.sh` byte-identical**（`diff -r` 無差異）
- 產出的 YAML 維持 UTF-8 無 BOM + LF
- 1.2.1 修的 `SetCurrentDirectory()` 那個相對路徑 bug 確認已修好：
  從別的工作目錄呼叫，`.github\` 正確落在 `-Target`，公版自身未被污染

> ⚠️ **殘留風險**：BOM 是看不見的，編輯器一次「另存新檔」就可能弄掉，
> 而目前 **CI 沒有守這條**。`adopt-tests.yml` 只測 `adopt.sh`，
> 沒有任何一步會在 5.1 上 parse `adopt.ps1`。改這支腳本後請照檔頭那行指令
> 自己驗一次。加自動守門列在 `docs/HANDOFF.md` §3 的待辦。

---

## [1.2.2] — 2026-08-13

**`adopt.sh` 在 macOS 上完全跑不起來。** 一樣只動導入工具，reusable 與
`templates/` 一個字都沒動，指向 `@v1` 的專案 CI 行為完全不變。

1.2.1 的回歸測試「43 項全過」是在雲端（Linux + bash 5.x + GNU awk）跑出來的。
macOS 的預設環境是 **bash 3.2.57 + BSD awk**，兩者都會踩 —— 也就是說
`docs/ADOPT.md` 列在第一順位的平台，腳本從第 120 行就直接中止。

### 修正

- **bash 3.2 會把全形標點的首位元組吃進變數名。**
  `"── 公版：$STD（ref: ...）"` 這種寫法，在 UTF-8 locale 下的 bash 3.2
  會解析成變數 `STD\xef`，配上腳本的 `set -u` 就是
  `STD?: unbound variable`，執行立刻中止。

  bash 5.x 不會，`LC_ALL=C` 也不會 —— 所以 Linux CI 與雲端 session 都測不到。
  修法：`$VAR` 後面接非 ASCII 字元時一律改成 `${VAR}`（`adopt.sh` 6 處、
  `test-adopt.sh` 2 處）。

- **BSD awk 不接受 `-v` 的值裡有換行。**
  `filter_with_block` 與 `replace_with_block` 用 `-v` 傳多行字串
  （`known` / `additions` / `blk`），macOS 內建的 awk（BWK awk 20200816）會噴
  `awk: newline in string ... at source line 1` 並放棄整個程式，GNU awk 才容忍。
  改走 `ENVIRON[]` 傳遞 —— POSIX awk 皆支援，兩邊行為一致。

  腳本開頭有 `set -euo pipefail`，所以 awk 的非零狀態會讓它**當場中止** ——
  後面的 `mv "$f.tmp" "$f"` 不會執行，**原檔完好**，最多留下一個 0 bytes 的
  `.tmp`。症狀是「導入跑到一半整個停掉」，不是檔案被寫壞。

- 回歸測試現已在 macOS（bash 3.2 + BSD awk）實際跑過，43 項全過。
  這是 `test-adopt.sh` 第一次在 macOS 上執行。

- **`test-adopt.sh` 會把「環境缺套件」誤報成「測試失敗」。**
  「所有 workflow YAML 仍可解析」那一項只檢查 `python3` 存在，沒檢查
  **PyYAML 裝了沒**；`ImportError` 被 `2>/dev/null` 吃掉，於是印出
  `❌ YAML 解析失敗`。macOS runner 正好有 python3、沒有 PyYAML ——
  新加的 CI 第一次跑就踩到。

  改成先驗 `python3 -c 'import yaml'`，缺套件時走新的 `skip()`（`⊘`），
  與 `FAIL` 分開計數、不影響 exit code。CI 那邊則直接把 PyYAML 裝起來，
  讓這項真的驗到而不是跳過。

### 新增

- **`.github/workflows/adopt-tests.yml`：`test-adopt.sh` 首次進 CI，並跨
  `ubuntu-latest` × `macos-latest` 兩個平台跑。**

  在此之前這 43 項回歸測試**完全不在 CI 裡**，全靠人記得手動執行 ——
  1.2.2 這兩個 bug 能活到現在正是因為這個缺口。macOS job 刻意用
  `/bin/bash`（而非 `bash`）呼叫，避免 runner 的 PATH 上有 Homebrew 的
  bash 5.x 而測不到系統內建的 3.2.57。

  最後一步會比對 `git status --porcelain`，確保測試沒有污染本 repo ——
  呼應 2026-08-08 那次「破壞性測試跑在 ci-standards 自己身上、還 commit
  進 main」的事故。

  這支 workflow 是本 repo 自己的工具測試，**不是給 consumer 呼叫的公版**，
  也刻意不列為 required check（Gate 仍只有兩個）。

---

## [1.2.1] — 2026-08-12

**修的是「導入工具」，不是公版邏輯。** reusable 與 `templates/` 一個字都沒動，
所以指向 `@v1` 的專案 CI 行為完全不變 —— 但**停在 1.2.0 之前的專案要重跑一次
`adopt.sh` 才會真正拿到 1.2.0 的自動修迴圈**（1.2.0 那版的升級路徑補不進去）。

### 修正
- **`scripts/adopt.sh` / `adopt.ps1`：升級模式漏掉 1.2.0 的呼叫方式變更。**
  原本五支呼叫端一律走「就地合併」，而就地合併只碰 `with:` 區塊。
  1.2.0 真正改的是三支 `copilot-*` 呼叫端 workflow 的 `if:` 條件與 `secrets:` 區塊
  （多收 Copilot 的 `COMMENTED` review、把 `COPILOT_TRIGGER_PAT` 傳進公版），
  所以舊 consumer 升級後會拿到**新的 `uses:` 卻留著舊的 `if:` 和缺席的 `secrets:`**
  —— 版本號變了、自動修迴圈還是壞的。腳本雖然會印一行警告要人「從 templates/ 重新複製」，
  但一鍵導入卻要人手動補檔，等於這條路沒有真正走通。

  改成**檔案分三類**：
  - `ci.yml` / `security.yml`（真的帶專案設定）→ 維持就地合併
  - 三支 `copilot-*` 呼叫端 workflow（`if:`／`with:` 怎麼傳參數／`secrets:` 都是公版規定的呼叫方式）→ **整份換成新範本**，
    只把使用者自己打開過的設定（`max-attempts`、`max-review-requests`）搬回來，
    舊檔留成 `.bak`；內容沒變就不留，維持可重複執行
  - 專案專屬的四個檔 → 維持絕不覆蓋

  「哪些設定該搬」不寫死：判準是「舊檔有設、而新範本沒設」，且公版 reusable
  仍認得該 input（不認得的照樣移除並回報）。原本的呼叫方式檢查改成最後才做的
  最後再驗一次的檢查 —— 會叫就代表 `--std` 指到的公版比 1.2.0 舊。

  回歸測試新增 15 項（`scripts/test-adopt.sh` 情境 B），模擬停在 1.2.0 之前、
  且調過 `max-attempts` 的 consumer（AdminAutoTools 就是這個狀態）。

- **`scripts/adopt.ps1` 會把檔案寫錯地方（Windows 專屬）。**
  `Set-Location` 只改 PowerShell 的位置，不改行程的工作目錄；而腳本為了控制
  「UTF-8 無 BOM + LF」用的是 `[System.IO.File]` 這組 .NET API，相對路徑會解到
  **PowerShell 當初啟動的目錄**。用 `-Target` 指向別的專案時，`.github\...`
  會落在錯的地方。補上 `[System.IO.Directory]::SetCurrentDirectory()`。

- `docs/KNOWN-LIMITATIONS.md` 的 `action_required` 一節有**兩份重複的查問題的步驟**，
  而且都指向 fork PR 的核准設定 —— 那條路已知無效（Copilot 推的是同 repo 分支不是 fork；
  `POST /actions/runs/{id}/approve` 對這些 run 回 403，而該 API 只服務 fork PR）。
  改寫成「這是 GitHub 對 coding agent 的安全設計，沒有開關可調」，並保留那兩個佐證，
  免得日後有人再花時間去調那個沒用的設定。總表該列也從「這條要先解」一併更正。

### 變更
- `docs/ADOPT.md` 升級一節改寫成「三類檔案、三種策略」，並說明呼叫端 workflow 為什麼不能就地合併。
- 導入完的提示新增「設定 repo secret `COPILOT_TRIGGER_PAT`」——
  沒設的話 CI 會過，但自動修迴圈不會動工，是導入後最容易漏掉的一步。
- `docs/SETUP.md` 新增「只留一個 review 觸發源」與「Review thread 一律要求 resolve」兩節。
  GitHub 原生的「每個 PR 自動請 Copilot review」與公版的 `copilot-autoreview-gate`
  同時開著會互相打架：原生那條在 CI 之前就審，違反「先讓免費掃描器擋掉明顯問題、
  確定值得看了才花 AI credits」的設計順序，還會審到 Dependabot 的純版本更新
  （gate 刻意跳過那類）。2026-08-09 PR #15 就是實例 —— 降級模式（Copilot 自陳
  unable to run its full agentic suite）下的 review 提出結論錯誤的建議，
  照做之後把 `security-reusable.yml` 改出一個回歸。
  建議關掉原生自動 review，只留 gate 驅動的那條；thread resolution 則維持強制。

---

## [1.2.0] — 2026-08-09

**這一版讓「Copilot 依 review 意見自動修正」第一次真正動起來。**
實測（AdminAutoTools PR #52–#63）證明 1.1.0 的自動修正迴圈存在兩個致命斷點，
等於**從未實際運作過**——所有「採納 Copilot 意見」的修正 commit 其實都是人工完成的：

1. **觸發條件錯配**：autofix-review 那支呼叫端 workflow 只認 `changes_requested`，但 Copilot code review
   永遠只送 `COMMENTED`（它不會、也不能 request changes）→ Copilot 的意見從不觸發自動修正。
2. **mention 無效**：`@copilot` 留言由 `github-actions[bot]`（`GITHUB_TOKEN`）發出，
   coding agent 會忽略 bot 的 mention（GitHub 防 bot 迴圈機制）→ 就算觸發了也叫不動 Agent。

### 新增 —— Copilot 迴圈真的能動了（ci-standards PR #12）

- `copilot-autofix-review-reusable.yml`：
  - 新增 `review-id` / `review-state` 輸入：COMMENTED review 先確認**真的有 inline 意見**
    才動作（Copilot「審完沒問題」也是送 COMMENTED，0 則意見即跳過，不吃 attempt 次數）；
    `review-state=commented` 但缺 `review-id` 時 直接跳過（寧可擋下也不放行）。
  - 新增 `copilot-trigger-pat` secret：`@copilot` mention 改由**有 Copilot 授權的使用者 PAT**
    發出；未設定時退回 bot token 並發 `::warning::`（留言照貼保留計數，但 Agent 不會動工）。
- `copilot-autofix-reusable.yml`（CI/Security 失敗那條）：同樣新增 `copilot-trigger-pat`
  secret 與未設定警告 —— 這條的 mention 過去同樣是 bot 發的、同樣無效。
- `copilot-autoreview-reusable.yml`：步驟 5 移除無效的 `@copilot` mention，改為純防重複
  標記＋狀態說明（「請審」走 API 本來就有效；「修」的職責交給 autofix-review 那條路）。
- consumer 範本 `copilot-autofix-review.yml` / `copilot-autofix-ci-security.yml`：
  觸發條件與 `secrets:` 傳遞同步更新（見下方相容性）。
- **觸發條件資安強化**（採納 PR #14 的 Copilot 審查意見）：真人 `changes_requested`
  限定信任身分（OWNER/MEMBER/COLLABORATOR）——公開 repo 上陌生帳號的 review
  不得驅動 agent 執行其指示；Copilot login 改精確比對（`contains` 可被相似帳號名繞過）。
- 本 repo **自己用的呼叫端 workflow**同步至新約定（公版拿自己當第一個使用者：1.2.0 起 ci-standards 自己的 PR
  也走完整迴圈；需在本 repo secrets 設 `COPILOT_TRIGGER_PAT`）。
- `adopt` 的呼叫方式檢查同時涵蓋 `secrets:` 與 COMMENTED 觸發條件兩塊——只補其一
  仍會被警告，避免「半升級」被誤判為相容。
- README 新增 **`COPILOT_TRIGGER_PAT` 設定步驟**（fine-grained PAT，
  Issues:write + Pull requests:write，範圍限單一 repo）。

### 修正 —— OSV-Scanner 不再被上游故障癱瘓（ci-standards PR #13）

- 🔴 **deps.dev 解析服務故障會讓所有 PR 全紅**（2026-08-08 起連續兩天實測）：
  osv-scanner 對 manifest（requirements.txt）做間接依賴解析時，Google deps.dev 回
  `rpc error: Internal`，即使**實際弱點數為 0** 也以 exit 1 收場 → Security Gate 把所有 PR 都擋下，
  且錯誤訊息被誤標成「Vulnerabilities found!」。
- 修法：偵測到「非零 exit + `failed resolution`/`rpc error` 字樣 + **第一輪弱點數為 0**」
  三個條件同時成立，才自動以 `--no-resolve` 重掃一次 —— 直接依賴照掃、有弱點照擋，
  僅 manifest 間接依賴當輪降級，並以 `::warning::` 明示。
  第一輪已掃出弱點時**不進 fallback**，避免視野較窄的第二輪把弱點判定蓋成綠燈
  （此守門條件採納自 Copilot code review 意見 —— 也是本迴圈第一次實戰自我修正）。

### 新增 —— 一鍵導入（自 [未發佈] 收入本版）

- **一鍵導入腳本**，跨平台雙版本：
  - `scripts/adopt.sh` —— macOS / Linux / Windows Git Bash
  - `scripts/adopt.ps1` —— Windows PowerShell 5.1（**系統內建，零安裝**）

  會自動偵測 Dockerfile / Python / shell script 並把 `ci.yml`、`security.yml` 的參數填好。

  **兩種模式**：目標沒有呼叫端就整份鋪上（`install`）；已經有舊版就改用**就地合併**
  （`upgrade`）—— 保留使用者調過的參數與自訂的 `on:` 觸發、保留 `with:` 裡的註解、
  **移除公版已廢除的 input**（留著會讓 workflow 直接 `invalid input` 起不來）、
  補上公版新增的 input、更新 `uses:` 的 ref，而 **job id 絕不更動**（分支保護綁著它）。

  「公版有哪些 input」是直接讀 reusable 的 `workflow_call.inputs` 宣告，
  不是腳本裡寫死的清單 —— 公版加減 input 時自動跟上。

  `copilot-instructions.md` / `copilot-setup-steps.yml` / `pull_request_template.md` /
  `dependabot.yml` 含專案專屬內容，**已存在時絕不覆蓋**，只另存一份 `.new` 供比對。
- `scripts/test-adopt.sh` —— 回歸測試，涵蓋全新導入、升級舊版、可重複執行、
  `--dry-run`、`--uses-repo` 五個情境共 26 項檢查。
- `adopt.sh` / `adopt.ps1` 新增 `--uses-repo` / `-UsesRepo` —— 搬到組織時
  一併換掉 `uses:` 的 `owner/repo`，不用另外 sed。

  **相依只有 `git`** —— 刻意不用 `gh` / `jq` / `yq` / `python` / `curl`，
  因為受管制的公司環境上那些都不保證裝得起來。導入本身是純檔案操作，不碰網路。
- `docs/ADOPT.md` —— 跨平台用法、內網／離線／Proxy 的做法，以及
  「哪些步驟其實不需要 `gh`」的對照表（結論：`gh` 完全是選配）。
- **`.gitattributes`** —— 強制 `.sh` / `.yml` / `.ps1` 以 LF 簽出。
  沒有它的話，Git for Windows 預設 `core.autocrlf=true` 會把 shell script
  轉成 CRLF，bash 會噴 `bad interpreter: /usr/bin/env: ...^M` ——
  而且 `\r` 不顯示，錯誤訊息完全看不出原因。推廣到 Windows 環境前必須先有這個。

### 變更
- README 的「步驟 1」改為以一鍵導入為主、手動複製收進 `<details>`。
  用一鍵版時步驟 2 的 ①② 可以跳過。

### 相容性 —— 既有 consumer 要做的事

- 公版新增的 input 與 secret 都是 optional，**舊的呼叫端 workflow 呼叫新公版不會壞**，
  只是自動修正迴圈維持原本的「不會動」狀態。
- **要啟用迴圈，既有專案必須做兩件事**：
  1. 在 repo secrets 加 `COPILOT_TRIGGER_PAT`（設定步驟見 README）。
  2. **重新複製** `copilot-autofix-review.yml` 與 `copilot-autofix-ci-security.yml`
     兩支呼叫端 workflow —— 這是罕見的**呼叫端 workflow 呼叫方式的變更**（`if:` 觸發條件 + `secrets:` 區塊），
     `adopt` 的升級模式只同步 `uses:` 與 `with:`，**不會**更新這兩個部分
     （腳本偵測到缺 `secrets:` 時會提醒）。
- 已知仍存在的人工關卡（GitHub 硬性規定）：Copilot 推的 commit 觸發的 workflow run
  需要人按一次「Approve and run workflows」；替代法是自己推空 commit。
  詳見 `docs/KNOWN-LIMITATIONS.md`。

---

## [1.1.0] — 2026-08-06

**這一版把 `v1` 從 2026-07-25 的初版一路推到現在**，中間累積了三種會讓 PR 永久卡死的死鎖、
一個會讓相依弱點掃描悄悄失效的漏洞，以及 Copilot 自動化迴圈的停止條件。
`v1` 長期停在 1.0.0 期間，任何照文件導入的專案拿到的都是含上述問題的舊版。

### 新增 —— 公版能力

- `ci-reusable.yml` 新增 `run-python`、`run-actionlint`、`actionlint-paths`、
  `run-shellcheck`、`shellcheck-paths`。**非 Python 專案現在可以直接用公版**
  （`run-python: false`），不必自己另寫一支 CI，也就不會失去 `ci / CI Gate` 這個統一的 check 名稱。
- 本 repo 自己套用公版（公版拿自己當第一個使用者）：`.github/workflows/` 下的 `ci.yml`、`security.yml`
  與三支 `copilot-auto*` 呼叫端 workflow，全部用 `./` 呼叫自己的 reusable ——
  改壞公版時當場就會紅，不會等到別人的專案才爆。
- `.github/copilot-instructions.md`、`.github/dependabot.yml`。

### 修正 —— 這是必須發佈的理由

- 🔴 **`CI Gate` 會把「沒跑到」當成「通過」**（2026-08-06 由本 repo 自己的 PR 實測踩到）。
  GitHub 因 runner 排隊過久取消了 `actionlint` 與 `shellcheck`，run 整體 `conclusion: failure`，
  但 `ci / CI Gate` 回報 **success** —— 而分支保護只認這個 Gate，等於**兩個檢查一行沒跑，PR 照樣可以合併**。

  原因：`ci-gate` 用的是黑名單（`只擋 failure|cancelled`），而被取消的 job 傳進
  `needs.<job>.result` 的值並不是 `cancelled`，所以漏掉了。
  同一批 job 之下 `security / Security Gate` 正確地失敗了 —— 它用的是白名單（`!= success` 就擋）。

  修法：兩個 Gate 一律改成白名單判定 —— **啟用了就必須是 `success`**，只有未啟用才允許非 success。
  `security-gate` 的 `trivy-image` 也有同型的洞（只擋 `failure`），一併補上。
- **`copilot-autofix` 的失敗清單可能是空的**：只挑 `conclusion == "failure"` 的 job，
  遇到「全部被取消」或 startup failure 時會貼出空清單。改為同時涵蓋
  `cancelled` / `timed_out` / `startup_failure`，全空時明講原因。
- **消除三種「PR 永遠 merge 不了」的死鎖**：`skipped` 的 required check 永遠不回報、
  呼叫端 `pull_request` 的 `paths-ignore` 會擋掉純文件 PR、required approvals 設 1 但沒人能 approve。
- **掃描失敗不再被當成通過**：OSV-Scanner 下載改用 `curl --fail` 並先驗 `--version`；
  非 0/1/128 的 exit code 一律視為掃描失敗而擋下（舊版把 127 當良性 warning 放行，
  等於**相依弱點掃描悄悄失效卻依然綠燈**）。
- **掃描器釘死版本**：`semgrep/semgrep:1.171.0`、`ghcr.io/gitleaks/gitleaks:v8.30.1`、
  `rhysd/actionlint:1.7.12`。不釘的話上游新增規則會讓沒改碼的 repo 突然變紅，也是供應鏈風險。
- **Copilot 自動化迴圈有了停止條件**：autoreview 加上次數上限與同一個 SHA 不重複、autofix 加上 15 分鐘 cooldown
  與「轉交人工後就不再留言」marker、補上貼 label 缺少的 `issues: write`（少了會悄悄 403）。
- 所有 action 改為釘 commit SHA；`copilot-autofix-review-reusable.yml` 的
  `${{ github.repository }}` 改走 `env:`，不再直接插進 `run:` 字串。
- Dependabot `cooldown` 只保留 `default-days`（`semver-major-days` 會讓 github-actions
  ecosystem 判為 invalid config）。
- 修掉自我掃描抓到的 22 個 Semgrep findings。
- `setup-branch-protection.sh` 補上執行權限；重複執行改為 `PUT` 更新，不再建出第二份同名 ruleset。

### 相依更新

- `actions/checkout` v4 → v7.0.1、`actions/setup-python` v5 → v7.0.0、
  `actions/upload-artifact` v4 → v7.0.1、`github/codeql-action/upload-sarif` v3 → v4.37.3。
  全部維持 commit SHA 釘版本。

### 文件

- `docs/KNOWN-LIMITATIONS.md` —— **導入前必看**。實測過但還不能用的功能，
  每條附「怎麼測的 + 結果 + 逐步查問題」。這些結論原本只存在於已關閉 PR 的留言裡。

  實測摘要：Gate 擋 PR、cooldown 防重複、autoreview 防重複全部正常；Copilot Code Review 正常；
  **Copilot Coding Agent 指派 Issue 可用**（會立刻開 PR），但
  ① Actions 貼的 `@copilot` 喚不醒它（GitHub 對 bot 觸發 bot 的防迴圈限制）、
  ② **Copilot 開的 PR，其 CI/Security run 全部卡在 `action_required`**
  → required check 永遠不回報 → 那個 PR 永遠 merge 不了。②才是自動修真正的擋路石。
- `docs/MIGRATION-TO-ORG.md` —— 搬到組織的完整 checklist，含所有寫死的 `owner/repo` 位置。
- `CONTRIBUTING.md`、`SECURITY.md`、`LICENSE`（MIT）、`CHANGELOG.md`、`.github/CODEOWNERS`、
  `.github/pull_request_template.md`（本 repo 自己的，原本只有給 consumer 的範本）。
- README 參數表補上遺漏的 5 個 `ci-reusable` input —— 這些 input 早就存在，
  但文件沒寫，等於功能沒人知道。
- README「專案不是 Python」改寫；運作原理圖補上 actionlint / shellcheck；
  檔案地圖補上 自己用的 workflow；版本策略改為雙 tag。
- `docs/DEVSECOPS-NOTES.md` 的釘版本說明與實作對應（實際用 commit SHA 與直接下載 binary）。

### consumer 範本

- 去掉寫死的專案名稱，改成佔位符，並在 `copilot-instructions.md` 加上逐段「要不要改」對照表。
- `security.yml` 的 `scan-docker-image` 預設從 `true` 改回 `false`（與公版預設一致）——
  沒有 Dockerfile 的專案不會白起一個 job。**有 Dockerfile 的專案要自己改成 `true`。**

### 相容性

- 對既有呼叫端**完全相容**：新增的 input 都有預設值，不改任何 input 或 job 名稱，
  `ci / CI Gate` 與 `security / Security Gate` 這兩個 required check 名稱不變。
- 兩個行為變更，都是刻意的：
  1. 掃描器異常結束現在會擋下 PR（舊版放行）。
  2. 範本的 `scan-docker-image` 預設改為 `false` —— **只影響新導入的專案**，
     既有 repo 自己的 `security.yml` 不會被動到。

---

## [1.0.0] — 2026-07-25（`c19ff64`）

初版。`v1` tag 長期停在這裡。

⚠️ **不要使用這一版**：含 1.1.0 修掉的三種死鎖與掃描悄悄失效問題，
且 `ci-reusable.yml` 只有 3 個 input，寫 `run-python: false` 會直接 invalid input 啟動失敗。
留著只作為還原點。
