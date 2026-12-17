## 修改目的
<!-- 為什麼要做這個變更？解決什麼問題 / Issue？ -->

## 修改內容
<!-- 這個 PR 具體改了什麼 -->

## 影響範圍
<!-- 會影響哪些模組 / 服務 / API -->

## 測試方式
- [ ] Unit Test
- [ ] Integration Test
- [ ] Manual Test（說明步驟）

## 安全性檢查
- [ ] 沒有把密鑰、token、密碼寫死在程式或設定檔裡
- [ ] 沒有新增高風險或沒人維護的套件
- [ ] 沒有新增 public bucket、privileged container、對 0.0.0.0/0 開放的規則
- [ ] 已確認輸入驗證與權限控管
- [ ] 通過 Security Scan（Semgrep / Trivy / OSV / gitleaks / zizmor）
- [ ] 發版 PR：最近一次每週排程 Security Scan 為綠
      （Actions → Security Scan → 篩選 schedule，或 `gh run list --workflow security.yml --event schedule --limit 1`；
      完整 git 歷史的密鑰掃描只在排程執行）
- [ ] `ci / CI Gate` 與 `security / Security Gate` 都是綠的才 merge
      （repo 設不了分支保護時，GitHub 不會擋紅燈的 PR —— 這一條就是唯一的關卡）

## AI 使用說明
- [ ] 本 PR 有使用 AI 工具協助
- [ ] 已人工確認 AI 產生的內容
