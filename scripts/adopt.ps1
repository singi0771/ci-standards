#Requires -Version 5.1
# ⚠️⚠️ 這個檔案必須存成「UTF-8 **有** BOM」。別把 BOM 拿掉。⚠️⚠️
#
# Windows PowerShell 5.1 讀 .ps1 時，**沒有 BOM 就用 ANSI codepage 解讀**
# （繁中機器是 cp950）。本檔的訊息全是中文，於是每個中文字都變成亂碼，
# 亂碼還會湊出讓字串提前結束的位元組 —— 結果不是「執行出錯」而是
# **連 parse 都過不了**（實測 19 個 parser error，腳本完全無法載入）。
#
# pwsh 7 預設用 UTF-8，所以在 7 上完全正常 —— 這就是它一直沒被發現的原因。
# 偏偏本檔宣告 `#Requires -Version 5.1`，主打的就是「受管制公司環境不必
# 另外裝 pwsh」，等於**唯一的目標環境正好是壞的那個**。
#
# 驗證方式（改完務必跑一次）：
#   powershell -NoProfile -Command "$e=$null; [System.Management.Automation.Language.Parser]::ParseFile('scripts\adopt.ps1',[ref]$null,[ref]$e) | Out-Null; $e.Count"
#   -> 必須輸出 0
#
#   `| Out-Null` 不能省 —— ParseFile() 會回傳 ScriptBlockAst，不導掉的話
#   會先吐一千多行的 AST，$e.Count 淹沒在裡面，根本看不出過了沒。
#   另外一定要用 `powershell`（5.1），用 `pwsh`（7）永遠是 0 —— 7 預設吃
#   UTF-8，根本不會重現這個問題，等於白驗。
#
# 注意：BOM 只加在**這支腳本自己**。腳本**產出**的 YAML 仍然是
# UTF-8 無 BOM（見底下 Write-TextFile）—— 那是對的，別一起改。
<#
.SYNOPSIS
  把 ci-standards 公版導入 / 升級一個專案（Windows PowerShell 5.1 原生，零安裝）。

.DESCRIPTION
  與同目錄的 adopt.sh 行為一致，兩者的測試情境也相同（見 scripts/test-adopt.sh）。

  兩種模式會自動判斷：
    install —— 目標沒有呼叫端，整份範本鋪上去並依偵測結果填參數
    upgrade —— 目標已有呼叫端，改用「就地合併」：
                保留使用者調過的參數與 on: 觸發設定、更新 uses:、
                移除公版已廢除的 input、補上公版新增的 input

  專案專屬的檔案（pull_request_template.md、dependabot.yml、zizmor.yml）
  **絕不覆蓋** —— 已存在就只放一份 .new 供比對。

  相依：只需要 git 與 Windows 內建的 PowerShell 5.1。
  不用 gh / jq / yq / python / curl —— 受管制的公司環境上那些都不保證存在。

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File .\adopt.ps1 -DryRun

  公司電腦若因群組原則擋住 .ps1，用上面這種寫法就好，不需要改機器的執行原則。

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File .\adopt.ps1 -Notify "@alice @acme/team"

  -Notify：Branch Guard 違規（直接 push、強制 merge 到正式分支）時通知誰。必填；既有 branch-guard.yml 的 notify 已有值時可省略。

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File .\adopt.ps1 -Notify "@alice" -Flow develop -Prod master

  -Flow：develop（功能分支 -> develop -> 正式分支）或 trunk；預設依有無 develop 分支判斷。
  -Prod：正式分支名稱；預設取 origin/HEAD，其次 main、master。
#>
[CmdletBinding()]
param(
  [string]$Target   = (Get-Location).Path,
  [string]$Std      = "",
  [string]$Ref      = "v2",
  [string]$UsesRepo = "singi0771/ci-standards",
  [string]$Notify   = "",
  [string]$Flow     = "",
  [string]$Prod     = "",
  [switch]$DryRun
)

$ErrorActionPreference = 'Stop'
$StdRepoUrl = 'https://github.com/singi0771/ci-standards.git'

$TmpClone = ""
function Remove-TmpClone {
  if ($TmpClone -and (Test-Path -LiteralPath $TmpClone)) {
    Remove-Item -LiteralPath $TmpClone -Recurse -Force -ErrorAction SilentlyContinue
  }
}
# Die 一律先清暫存的 clone —— clone 失敗、或之後任何一步中止，都不該在 %TEMP% 留下 ci-std-* 目錄
function Die([string]$m) { Write-Host "[X] $m" -ForegroundColor Red; Remove-TmpClone; exit 1 }
function Warn([string]$m) { Write-Host "[!] $m" -ForegroundColor Yellow }

# YAML 一律寫成「UTF-8 無 BOM + LF」。
# PS 5.1 的 Set-Content -Encoding UTF8 會寫 BOM，有些 YAML 解析器會因此爆掉；
# Windows 預設的 CRLF 則會讓 actionlint / shellcheck 對 run: 區塊產生怪警告。
function Write-TextFile([string]$Path, [string]$Text) {
  $lf  = $Text -replace "`r`n", "`n"
  [System.IO.File]::WriteAllText($Path, $lf, (New-Object System.Text.UTF8Encoding($false)))
}
function Read-Lines([string]$Path) {
  # 跟 adopt.sh 的 tr -d '\r' 一致：所有 \r 都拿掉
  return ([System.IO.File]::ReadAllText($Path) -replace "`r", "") -split "`n"
}
# 行陣列 → 文字，保證以換行結尾（adopt.sh 的 awk 每一行都會補 \n，兩邊產出才會相同）
function Join-Lines([string[]]$Lines) {
  $t = $Lines -join "`n"
  if (-not $t.EndsWith("`n")) { $t += "`n" }
  return $t
}

if (-not (Get-Command git -ErrorAction SilentlyContinue)) { Die "找不到 git。這是唯一的必要相依。" }

# -Notify：GitHub 帳號（alice）或 team（acme/team），可加 @，空白或逗號隔開（與 adopt.sh 一致）。
# 正規化成「@a @b」再寫進 YAML 的雙引號字串 —— 只放行帳號字元，引號、反斜線進不來。
if ($Notify) {
  $norm = @()
  foreach ($t in ($Notify -replace ',', ' ' -split '\s+' | Where-Object { $_ })) {
    $n = $t -replace '^@', ''
    if ($n -cnotmatch '^[A-Za-z0-9._-]+(/[A-Za-z0-9._-]+)?$') {
      Die "-Notify 裡的「$t」不是 GitHub 帳號或 team（例如 @alice、@acme/team）"
    }
    $norm += "@$n"
  }
  $Notify = $norm -join ' '
}
if ($Flow -and $Flow -cne 'develop' -and $Flow -cne 'trunk') { Die "-Flow 只接受 develop 或 trunk（收到：$Flow）" }
if ($Prod -and ($Prod -cnotmatch '^[A-Za-z0-9/._-]+$' -or $Prod -match '^/' -or $Prod -match '/$')) { Die "-Prod 不是合法的分支名稱：$Prod" }

# -Std / -Target 可能是相對路徑，而下面會 Set-Location 到目標 repo 根目錄。
if ($Std) {
  if (-not (Test-Path -LiteralPath $Std)) { Die "-Std 指的路徑不存在：$Std" }
  $Std = (Resolve-Path -LiteralPath $Std).Path
}

# ── 目標 repo ────────────────────────────────────────────────
if (-not (Test-Path -LiteralPath $Target)) { Die "進不去 $Target" }
Set-Location -LiteralPath $Target
# PS 5.1 在 $ErrorActionPreference='Stop' 底下，native 指令寫到 stderr 的東西（連 2>$null 也一樣）
# 會變成終止例外 —— git 的 "fatal: not a git repository"、"Cloning into ..." 都會讓腳本當場炸掉，
# 走不到後面的提示與清理。呼叫 git 的地方一律暫時改成 Continue，改看 $LASTEXITCODE。
$ErrorActionPreference = 'Continue'
$TargetRoot = (& git rev-parse --show-toplevel 2>$null)
$ErrorActionPreference = 'Stop'
if ($LASTEXITCODE -ne 0 -or -not $TargetRoot) {
  # 往下找一層再回報。OneDrive / 網路磁碟很常見「外層資料夾包著真正的 clone」
  # 這種結構，只回一句「不是 git repo」會讓人以為 clone 壞了。
  $suggest = Get-ChildItem -Directory -ErrorAction SilentlyContinue |
             Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName '.git') } |
             ForEach-Object { "      " + $_.FullName }
  if ($suggest) {
    Die ("$Target 不是 git repo，但它底下這些子目錄是 —— 你要的應該是其中之一：`n" +
         ($suggest -join "`n") +
         "`n`n    cd 進去之後再跑一次，或用 -Target 指過去。" +
         "`n    （OneDrive／網路磁碟常見：外層資料夾包著真正的 clone）")
  }
  Die "$Target 不是 git repo（請先 git init 或 clone）"
}
Set-Location -LiteralPath ($TargetRoot.Trim())
$TargetRoot = (Get-Location).Path
# Set-Location 只改 PowerShell 的位置，不改行程的工作目錄，而本腳本用
# [System.IO.File] 讀寫（要控制編碼與換行）—— 那是 .NET API，相對路徑會解到
# 「PowerShell 當初啟動的目錄」而不是這裡。兩邊一起設，.github\... 才會落在目標 repo。
[System.IO.Directory]::SetCurrentDirectory($TargetRoot)

# 保護措施：不准把公版導入公版自己。
# 公版的呼叫端刻意用 `uses: ./...` 呼叫自己，當自己的第一個使用者；改成 owner/repo@ref 之後，
# PR 上跑的就不再是「這個 PR 的版本」，綠燈會變成假的。
if (Test-Path -LiteralPath (Join-Path $TargetRoot 'templates\consumer-repo\.github')) {
  Die "目標看起來就是 ci-standards 公版本身（有 templates\consumer-repo\）。公版不需要導入自己。要測試這支腳本請用 scripts/test-adopt.sh。"
}

# ── 公版範本 ─────────────────────────────────────────────────
if (-not $Std) {
  $scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
  $cands = @()
  # 只有 CODE_WORK 真的有值才加進候選，否則會組出 "\ci-standards" 這種
  # 落在磁碟根目錄的路徑，機器上剛好有同名目錄就會誤判成公版。
  if ($env:CODE_WORK) { $cands += (Join-Path $env:CODE_WORK 'ci-standards') }
  $cands += (Join-Path $scriptDir '..')
  foreach ($c in $cands) {
    if (Test-Path -LiteralPath (Join-Path $c 'templates\consumer-repo\.github')) {
      $Std = (Resolve-Path -LiteralPath $c).Path; break
    }
  }
}
if (-not $Std) {
  Write-Host "本機找不到公版，改用 HTTPS 淺層 clone（只需要 443 埠）..."
  $script:TmpClone = Join-Path ([System.IO.Path]::GetTempPath()) ("ci-std-" + [Guid]::NewGuid().ToString('N'))
  $ErrorActionPreference = 'Continue'   # 理由同上面的 git rev-parse
  & git clone --depth 1 --branch $Ref $StdRepoUrl (Join-Path $TmpClone 'ci-standards') 2>$null | Out-Null
  $ErrorActionPreference = 'Stop'
  if ($LASTEXITCODE -ne 0) {
    Die "clone 失敗。內網請確認 git 的 proxy 設定（git config --global http.proxy ...），或用 -Std 指向本機既有的 clone。"
  }
  $Std = Join-Path $TmpClone 'ci-standards'
}
$Tpl = Join-Path $Std 'templates\consumer-repo\.github'
if (-not (Test-Path -LiteralPath $Tpl)) { Die "$Std 底下找不到 templates\consumer-repo\.github" }

Write-Host "-- 目標: $TargetRoot"
Write-Host "-- 公版: $Std (ref: $Ref, uses: $UsesRepo)"
Write-Host ""

# ── 偵測用了哪些技術 ───────────────────────────────────────────────
# 偵測範圍與檔名規則跟 adopt.sh 一致，也跟公版 reusable「實際會檢查的範圍」一致：
#   - 全 repo（不限深度），略過 .git 與 node_modules（自己遞迴，才能整個跳過 node_modules，
#     不然 Get-ChildItem -Recurse 會先把幾萬個檔案全走一遍）
#   - 檔名分大小寫（-cmatch），跟 adopt.sh 的 find -name、reusable 的 find 一樣
# Python 例外：只看根目錄的相依清單與兩層內的 .py。
# 深度對照：adopt.sh 的 find -maxdepth N ＝ 這裡的 $Max N（根目錄的檔案算第 1 層）；-1 ＝不限。
function Get-RepoFiles([string]$Dir, [int]$Level, [int]$Max) {
  foreach ($i in (Get-ChildItem -LiteralPath $Dir -Force -ErrorAction SilentlyContinue)) {
    if ($i.PSIsContainer) {
      if ($i.Name -ceq '.git' -or $i.Name -ceq 'node_modules') { continue }
      if ($Max -lt 0 -or $Level -lt $Max) { Get-RepoFiles $i.FullName ($Level + 1) $Max }
    } else { $i }
  }
}
function Measure-Files([string]$NameRegex, [int]$Max) {
  return @(Get-RepoFiles '.' 1 $Max | Where-Object { $_.Name -cmatch $NameRegex }).Count
}
function Test-AnyFile([string]$NameRegex, [int]$Max) { return ((Measure-Files $NameRegex $Max) -gt 0) }
function B([bool]$v) { if ($v) { 'true' } else { 'false' } }

# Dockerfile：跟公版一樣找 Dockerfile / *.Dockerfile / Dockerfile.*（不含 *.dockerignore）
$HasDockerfile = [bool](Get-RepoFiles '.' 1 -1 | Where-Object {
  $_.Name -cmatch '^(Dockerfile|.*\.Dockerfile|Dockerfile\..*)$' -and $_.Name -cnotmatch '\.dockerignore$'
} | Select-Object -First 1)
$HasPy = (Test-Path 'requirements.txt') -or (Test-Path 'pyproject.toml') -or
         (Test-Path 'setup.py') -or (Test-AnyFile '\.py$' 2)
$HasSh = Test-AnyFile '\.sh$' -1
# .NET：方案檔（.sln / .slnx）或專案檔（.csproj / .fsproj / .vbproj）
$DotnetSln  = Measure-Files '\.(sln|slnx)$' -1
$DotnetProj = Measure-Files '\.(csproj|fsproj|vbproj)$' -1
$HasDotnet  = ($DotnetSln -gt 0) -or ($DotnetProj -gt 0)
# dotnet format 換行檢查（與 adopt.sh 一致）：.editorconfig 對 .cs / .vb 規定的 end_of_line
# 與 Linux runner 簽出的換行不一致時，CI 的 format 步驟會整片 ENDOFLINE。
$EolWarn = ''
if ($HasDotnet -and (Test-Path -LiteralPath '.editorconfig')) {
  $EditorEol = ''
  $hit = $false
  foreach ($l in (Read-Lines '.editorconfig')) {
    if ($l -match '^\s*\[') { $hit = ($l -match '^\s*\[\*\]\s*$') -or ($l -match '(\.|\{|,)cs(\]|,|\})'); continue }
    if ($hit -and $l -match '^\s*end_of_line\s*=\s*([A-Za-z]*)') { $EditorEol = $Matches[1].ToLower() }
  }
  $ErrorActionPreference = 'Continue'
  $csFile = @(& git ls-files -- '*.cs' '*.vb' 2>$null) | Select-Object -First 1
  if (($EditorEol -eq 'crlf' -or $EditorEol -eq 'lf') -and $csFile) {
    $csAttr = ((& git check-attr eol -- $csFile 2>$null) -replace '^.*: eol: ', '')
    if ($csAttr -ne $EditorEol) {
      # crlf：repo 內存的多半是 LF，Linux 簽出就是 LF → 一定紅。lf：只有 repo 內存了 CRLF 才會紅。
      $idxCrlf = [bool](@(& git ls-files --eol -- '*.cs' '*.vb' 2>$null) | Where-Object { $_ -match '^i/(crlf|mixed)' } | Select-Object -First 1)
      if ($EditorEol -eq 'crlf' -or $idxCrlf) { $EolWarn = $EditorEol }
    }
  }
  $ErrorActionPreference = 'Stop'
}
$PyVer = '3.12'
if (Test-Path -LiteralPath '.python-version') {
  # ReadAllText 會自動去掉 UTF-8 BOM；Trim 去掉空白與換行（adopt.sh 用 tr 做同一件事）
  $PyVer = ([System.IO.File]::ReadAllText('.python-version')) -replace '[\s\uFEFF]', ''
}
# dependabot.yml 用：根目錄有相依清單才有 pip / npm 可更新（沒有清單時 Dependabot 會報錯）
$HasPyManifest = (Test-Path 'requirements.txt') -or (Test-Path 'pyproject.toml') -or (Test-Path 'setup.py') -or (Test-Path 'Pipfile')
$HasNpm = Test-Path 'package.json'
# Dockerfile 所在目錄（/ 開頭、序數排序、去重），給 dependabot 的 docker 項目（與 adopt.sh 一致）
$rootLen = $TargetRoot.TrimEnd('\', '/').Length
$dirs = @(Get-RepoFiles '.' 1 -1 | Where-Object {
  $_.Name -cmatch '^(Dockerfile|.*\.Dockerfile|Dockerfile\..*)$' -and $_.Name -cnotmatch '\.dockerignore$'
} | ForEach-Object {
  $rel = $_.DirectoryName.Substring($rootLen) -replace '\\', '/'
  if ($rel) { $rel } else { '/' }
})
[string[]]$DockerDirs = @($dirs | Select-Object -Unique)
[Array]::Sort($DockerDirs, [System.StringComparer]::Ordinal)
$DockerDirs = @($DockerDirs | Where-Object { $_ } | Get-Unique)

# ── 分支流程（與 adopt.sh 一致）──────────────────────────────
# 正式分支：origin/HEAD 指向的分支，其次本機或遠端有的 main、master，都沒有就當 main。只看本機 ref，不連網路。
function Test-Ref([string]$Name) {
  $ErrorActionPreference = 'Continue'
  & git show-ref -q --verify "refs/heads/$Name" 2>$null
  if ($LASTEXITCODE -eq 0) { return $true }
  & git show-ref -q --verify "refs/remotes/origin/$Name" 2>$null
  return ($LASTEXITCODE -eq 0)
}
if (-not $Prod) {
  $ErrorActionPreference = 'Continue'
  $h = (& git symbolic-ref -q --short refs/remotes/origin/HEAD 2>$null)
  $ErrorActionPreference = 'Stop'
  if ($LASTEXITCODE -eq 0 -and $h) { $Prod = ($h.Trim() -replace '^origin/', '') }
  if (-not $Prod) { foreach ($b in @('main', 'master')) { if (Test-Ref $b) { $Prod = $b; break } } }
  if (-not $Prod) { $Prod = 'main' }
}
$FlowHow = '指定'
if (-not $Flow) {
  $FlowHow = '依有無 develop 分支判斷'
  if (Test-Ref 'develop') { $Flow = 'develop' } else { $Flow = 'trunk' }
}
if ($Flow -eq 'develop' -and $Prod -eq 'develop') { Die "-Flow develop 時正式分支不能是 develop（用 -Prod 指定 main 或 master）" }
$HasDevelop = Test-Ref 'develop'

$Mode = 'install'
if ((Test-Path '.github\workflows\ci.yml') -or (Test-Path '.github\workflows\security.yml')) {
  $Mode = 'upgrade'
}

Write-Host "偵測結果:"
Write-Host ("  模式         : {0}" -f $Mode)
Write-Host ("  Dockerfile   : {0}" -f (B $HasDockerfile))
Write-Host ("  Python       : {0} (版本 {1})" -f (B $HasPy), $PyVer)
Write-Host ("  shell script : {0}" -f (B $HasSh))
Write-Host ("  Node         : {0} (根目錄 package.json)" -f (B $HasNpm))
Write-Host ("  .NET         : {0} (方案檔 {1}、專案檔 {2})" -f (B $HasDotnet), $DotnetSln, $DotnetProj)
if ($DotnetSln -gt 1 -or ($DotnetSln -eq 0 -and $DotnetProj -gt 1)) {
  Warn '找到不只一個 .NET 方案 / 專案檔，公版無法自動決定要建置哪一個 —— 導入後請在 ci.yml 的 with: 加上 dotnet-project: "<路徑>"'
}
if ($EolWarn) {
  Warn (".editorconfig 規定 .cs 用 {0} 換行，但 .gitattributes 沒讓 .cs 以 {0} 簽出 —— Linux runner 上 dotnet format 會整片 ENDOFLINE。請在 .gitattributes 加上「*.cs text eol={0}」（有 .vb 也加），再 git add --renormalize . 後 commit（見 README 疑難排解）" -f $EolWarn)
}
Write-Host ("  正式分支     : {0}" -f $Prod)
Write-Host ("  分支流程     : {0} ({1})" -f $Flow, $FlowHow)
if ($Flow -eq 'develop' -and -not $HasDevelop) { Warn '還沒有 develop 分支，導入後請建立（指令見最後的「接下來」）' }
Write-Host ""

# ── 公版宣告了哪些 input（事實來源是公版自己，不在腳本裡寫死清單）──
function Get-ReusableInputs([string]$Path) {
  $names = @()
  $inBlk = $false
  foreach ($line in (Read-Lines $Path)) {
    if ($line -match '^    inputs:\s*$') { $inBlk = $true; continue }
    if ($inBlk -and ($line -match '^\S' -or $line -match '^  [a-z]')) { $inBlk = $false }
    if ($inBlk -and $line -match '^      ([A-Za-z0-9_-]+):\s*$') { $names += $Matches[1] }
  }
  return $names
}

$ReusableFor = @{
  'ci.yml'       = 'ci-reusable.yml'
  'security.yml' = 'security-reusable.yml'
  'branch-guard.yml' = 'branch-guard-reusable.yml'
}

# 就地更新 uses: 的 owner/repo 與 ref。
# 刻意跳過 `uses: ./...` —— 公版自己用相對路徑呼叫自己的 reusable（公版拿自己當第一個使用者）。
# 只動指向公版那三支 reusable 的 uses:，而且只換「owner/repo/.github/workflows/<檔名>@<ref>」那一段，
# 行尾空白與 `# 註解` 原樣保留（與 adopt.sh 的 patch_uses 一致）。
function Update-UsesLines([string[]]$Lines) {
  $out = @()
  $re = '^(\s*uses:.*?)[^ \t]+/\.github/workflows/((?:ci|security|branch-guard)-reusable\.ya?ml)@[^ \t#]+(.*)$'
  foreach ($line in $Lines) {
    if ($line -match '^\s*uses:\s*\./') { $out += $line; continue }
    if ($line -cmatch $re) {
      $out += ("{0}{1}/.github/workflows/{2}@{3}{4}" -f $Matches[1], $UsesRepo, $Matches[2], $Ref, $Matches[3])
      continue
    }
    $out += $line
  }
  return $out
}

# 過濾 with: 區塊：註解與空行原樣保留、公版仍有的 key 保留使用者的值、
# 公版已廢除的 key 移除（留著會讓 workflow 直接 invalid input 起不來）、最後補上缺的 key。
# 空行先暫存：下一行還是區塊內容就照原樣放回去；區塊結束了就先補 key 再放空行（與 adopt.sh 一致）。
function Merge-WithBlock([string[]]$Lines, [string[]]$Known, [string[]]$Additions, [ref]$Dropped, [ref]$Found) {
  $out = @(); $inBlk = $false; $done = $false; $seen = @{}; $pend = @()
  function Append-Missing {
    param($seen, $Known, $Additions)
    $add = @()
    foreach ($a in $Additions) {
      if (-not $a) { continue }
      $ak = ($a -split ':')[0]
      if (-not $seen.ContainsKey($ak) -and ($Known -contains $ak)) { $add += ("      " + $a) }
    }
    return $add
  }
  foreach ($line in $Lines) {
    if (-not $done -and $line -match '^    with:\s*(#.*)?$') { $out += $line; $inBlk = $true; $done = $true; continue }
    if ($inBlk) {
      if ($line -match '^\s*$') { $pend += $line; continue }
      if ($line -match '^      ') {
        $out += $pend; $pend = @()
        if ($line -match '^      #') { $out += $line; continue }
        if ($line -match '^      ([A-Za-z0-9_-]+):') {
          $k = $Matches[1]; $seen[$k] = $true
          if ($Known -contains $k) { $out += $line } else { $Dropped.Value += $k }
          continue
        }
        $out += $line; continue
      }
      $out += (Append-Missing $seen $Known $Additions)
      $out += $pend; $pend = @()
      $inBlk = $false
    }
    $out += $line
  }
  if ($inBlk) { $out += (Append-Missing $seen $Known $Additions); $out += $pend }
  $Found.Value = $done
  return $out
}

# ── v1 → v2：呼叫端觸發條件的修補（與 adopt.sh 的 patch_v2_triggers 一致）──
# 2.0.0 修了「PR 改 base 就能繞過來源分支政策」：ci.yml 的 pull_request 要多聽 edited，
# job 的 if 與 concurrency 一起改。只認 v1 範本原封不動的寫法，三行要嘛一起換、要嘛都不動。
$V1Types   = '    types: [opened, synchronize, reopened, ready_for_review]'
$V2Types   = '    types: [opened, synchronize, reopened, ready_for_review, edited]'
$V1CiConc  = '  group: ci-${{ github.ref }}'
$V2CiConc  = '  group: ${{ github.event.action == ''edited'' && github.event.changes.base == null && format(''ci-edit-{0}'', github.run_id) || format(''ci-{0}'', github.ref) }}'
$V1If      = '    if: ${{ github.event_name != ''pull_request'' || !github.event.pull_request.draft }}'
$V2If      = '    if: ${{ github.event_name != ''pull_request'' || (!github.event.pull_request.draft && (github.event.action != ''edited'' || github.event.changes.base != null)) }}'
$V1SecConc = '  group: security-${{ github.ref }}'
$V2SecConc = '  group: security-${{ github.event_name }}-${{ github.ref }}'
# 2.6.0：security.yml 也聽 edited（PR 先發到 develop、再把 base 改成正式分支時要掃描），改標題的 edited 另開一組
$V3SecConc = '  group: ${{ github.event.action == ''edited'' && github.event.changes.base == null && format(''security-edit-{0}'', github.run_id) || format(''security-{0}-{1}'', github.event_name, github.ref) }}'
$PrBranchesLine = "    branches: [$Prod]"

# 2.6.0：pull_request 只在發到正式分支時觸發（與 adopt.sh 的 add_pr_branches 一致）。
# 只認兩格縮排的「  pull_request:」，區塊內已有 branches / branches-ignore 就不動。沒插入回傳 $null。
function Add-PrBranches([string[]]$Lines) {
  $p = -1
  for ($i = 0; $i -lt $Lines.Count; $i++) { if ($Lines[$i] -ceq '  pull_request:') { $p = $i; break } }
  if ($p -lt 0) { return $null }
  for ($i = $p + 1; $i -lt $Lines.Count; $i++) {
    $s = $Lines[$i]
    if ($s -match '^[ 	]*$' -or $s -match '^[ 	]*#') { continue }
    if ($s -cnotmatch '^    ') { break }
    if ($s -cmatch '^    branches(-ignore)?:') { return $null }
  }
  $out = @()
  for ($i = 0; $i -lt $Lines.Count; $i++) { $out += $Lines[$i]; if ($i -eq $p) { $out += $PrBranchesLine } }
  return $out
}

function Update-V2Triggers([string[]]$Lines, [string]$Name, [ref]$Report) {
  $has = { param($l) $Lines -ccontains $l }
  # PowerShell 的 @{} 比對 key 不分大小寫；這裡要「整行完全相同」才換，跟 adopt.sh 一致
  $map = New-Object System.Collections.Hashtable ([System.StringComparer]::Ordinal)
  if ($Name -eq 'ci.yml') {
    # 三行各自要是「v1 原樣」或「已經是 v2」其中之一（與 adopt.sh 一致）：
    # 使用者只手動加了 edited、沒改 if 與 concurrency 的半套狀態也要補齊
    if ((& $has $V2Types) -and (& $has $V2CiConc) -and (& $has $V2If)) {
    } elseif (((& $has $V1Types) -or (& $has $V2Types)) -and ((& $has $V1CiConc) -or (& $has $V2CiConc)) -and ((& $has $V1If) -or (& $has $V2If))) {
      $map[$V1Types] = $V2Types; $map[$V1CiConc] = $V2CiConc; $map[$V1If] = $V2If
      $Report.Value += '    ci.yml -> pull_request 加上 edited（改 base 時重跑來源分支政策），job if 與 concurrency 一併更新'
    } else {
      $Report.Value += '    ci.yml -> [!] 觸發條件不是範本原樣，沒有自動改。請照公版範本手動加上 edited 與對應的 if / concurrency'
      $Report.Value += '             （有設 restricted-base-branches 時一定要做，否則 PR 改 base 就能繞過來源分支政策）'
    }
  } elseif ($Name -eq 'security.yml') {
    # 跟 ci.yml 同一套：三行各自是舊範本原樣或已是新版，才一起換（與 adopt.sh 一致）
    if ((& $has $V2Types) -and (& $has $V3SecConc) -and (& $has $V2If)) {
    } elseif (((& $has $V1Types) -or (& $has $V2Types)) -and ((& $has $V1SecConc) -or (& $has $V2SecConc) -or (& $has $V3SecConc)) -and ((& $has $V1If) -or (& $has $V2If))) {
      $map[$V1Types] = $V2Types; $map[$V1SecConc] = $V3SecConc; $map[$V2SecConc] = $V3SecConc; $map[$V1If] = $V2If
      $Report.Value += '    security.yml -> pull_request 加上 edited（PR 改 base 到正式分支時掃描），job if 與 concurrency 一併更新'
    } else {
      if (& $has $V1SecConc) {
        $map[$V1SecConc] = $V2SecConc
        $Report.Value += '    security.yml -> concurrency 依事件分組（排程重掃不再跟 push 互相取消）'
      }
      $Report.Value += '    security.yml -> [!] 觸發條件不是範本原樣，沒有自動加上 edited。PR 先發到 develop 再把 base 改成正式分支時'
      $Report.Value += '                   Security Gate 不會回報，請照公版範本手動加上 edited 與對應的 if / concurrency'
    }
  }
  $out = @()
  foreach ($line in $Lines) {
    if ($map.ContainsKey($line)) { $out += $map[$line] } else { $out += $line }
  }
  if ($Name -eq 'ci.yml' -or $Name -eq 'security.yml') {
    $added = Add-PrBranches $out
    if ($null -ne $added) {
      $out = $added
      $Report.Value += ("    {0} -> pull_request 只在發到 {1} 的 PR 執行（branches: [{1}]；要每個 PR 都跑改成 ['**']）" -f $Name, $Prod)
    }
  }
  return $out
}

# 全新安裝：整個 with: 區塊直接換成偵測結果
function Set-WithBlock([string[]]$Lines, [string[]]$Additions) {
  $out = @(); $inBlk = $false; $done = $false
  foreach ($line in $Lines) {
    if (-not $done -and $line -match '^    with:\s*$') {
      $out += $line
      foreach ($a in $Additions) { if ($a) { $out += ("      " + $a) } }
      $inBlk = $true; $done = $true; continue
    }
    if ($inBlk -and $line -match '^      ') { continue }
    $inBlk = $false
    $out += $line
  }
  return $out
}

$CiAdditions = @(
  ('run-python: {0}'       -f (B $HasPy)),
  ('python-version: "{0}"' -f $PyVer),
  ('run-node: {0}'         -f (B $HasNpm)),
  ('run-dotnet: {0}'       -f (B $HasDotnet)),
  ('run-docker-build: {0}' -f (B $HasDockerfile)),
  ('run-hadolint: {0}'     -f (B $HasDockerfile)),
  'run-actionlint: true',
  ('run-shellcheck: {0}'   -f (B $HasSh))
)
# develop 流程：正式分支只收 develop、hotfix/*、dependabot/* 的 PR。升級時只補缺的 key，使用者已設定的值不動。
# dependabot/*：Dependabot 資安更新不看 target-branch，固定發到 repo 的預設分支（正式分支），不放行會永遠紅燈。
if ($Flow -eq 'develop') {
  $CiAdditions += ('restricted-base-branches: "{0}"' -f $Prod)
  $CiAdditions += 'allowed-head-branches: "develop hotfix/* dependabot/*"'
}
# security-reusable 的 python-version 其實沒有任何步驟用到，新導入的專案不再傳它。
# run-zizmor 預設打開：workflow 的安全檢查很便宜，而且範本附的 zizmor.yml 已把公版的例外放行。
$SecAdditions = @(
  ('scan-docker-image: {0}'   -f (B $HasDockerfile)),
  'run-zizmor: true'
)
$GuardAdditions = @()
if ($Notify) { $GuardAdditions = @(('notify: "{0}"' -f $Notify)) }
# develop 流程（2.6.0 起，與 adopt.sh 一致）：發到 develop 的 PR 不跑 CI／Security，合併進 develop 時只檢查是否經 PR。
# 必須寫成 != 'develop' && '<check>' || ''：反過來寫的話 '' 是 false，永遠拿到 || 後面那串。
if ($Flow -eq 'develop') {
  $GuardAdditions += 'required-checks: ${{ github.ref_name != ''develop'' && ''ci / CI Gate,security / Security Gate'' || '''' }}'
}
# Branch Guard 一定要有通知對象：沒有分支保護時，直接 push、強制 merge 只能靠它發現。
# 既有 branch-guard.yml 的 notify 已有值才可以不給 -Notify（與 adopt.sh 一致）。
$GuardFile = '.github\workflows\branch-guard.yml'
$NeedNotify = $false
if (-not $Notify) {
  if (-not (Test-Path -LiteralPath $GuardFile)) { $NeedNotify = $true }
  elseif (-not ((Read-Lines $GuardFile) | Where-Object { $_ -cmatch '^      notify: "[^"]+"' })) { $NeedNotify = $true }
}
$NotifyMsg = "必須指定 -Notify：Branch Guard 在直接 push、強制 push、Gate 沒綠就 merge 時開 Issue 通知這些人。`n" +
             '    例：-Notify "@帳號 @組織/team"（GitHub 帳號或 team，通常是專案負責人）'
# 要守的分支：正式分支；develop 流程連 develop 一起守
$GuardBranches = "[$Prod]"
if ($Flow -eq 'develop') { $GuardBranches = "[$Prod, develop]" }

# ── 兩類檔案，兩種策略（與 adopt.sh 一致）────────────────────
# Configured：真的帶專案設定（severity / python-version / 自訂 cron…）→ 就地合併。
$Configured = @('ci.yml','security.yml','branch-guard.yml')
# zizmor.yml 也算專案專屬：使用者會在裡面放自己的放行規則。
$ProjectOwned = @('pull_request_template.md','dependabot.yml','zizmor.yml')

# 公版 reusable 宣告的 input 清單。讀不到（reusable 不見了、或 inputs: 的縮排變了）時一定要停 ——
# 空清單會讓 Merge-WithBlock 把使用者 with: 裡的每一個 key 都當成「已廢除」刪掉。
$KnownFor = @{}
foreach ($n in $Configured) {
  $reu = Join-Path $Std (".github\workflows\" + $ReusableFor[$n])
  $k = @()
  if (Test-Path -LiteralPath $reu) { $k = @(Get-ReusableInputs $reu) }
  if ($k.Count -eq 0) {
    Die "讀不到 $reu 宣告的 inputs。公版 clone 不完整，或 reusable 的格式變了 —— 繼續的話會把呼叫端 with: 的設定全部當成已廢除刪掉，所以中止。"
  }
  $KnownFor[$n] = $k
}

Write-Host "計畫:"
foreach ($n in $Configured) {
  if (Test-Path ".github\workflows\$n") { Write-Host "  ~ 合併  .github\workflows\$n" }
  else { Write-Host "  + 新增  .github\workflows\$n" }
}
foreach ($r in $ProjectOwned) {
  if (Test-Path ".github\$r") { Write-Host "  = 保留  .github\$r（只另存 .new）" }
  else { Write-Host "  + 新增  .github\$r" }
}
Write-Host ""

# ── 1.x 留下的 Copilot 呼叫端（與 adopt.sh 一致）──────────────
# 2.0.0 移除了 Copilot 自動修 / 自動審，v2 已經沒有它們呼叫的 reusable。
# 腳本照原則不刪專案既有的檔案，但一定要講出來：計畫階段一次（-DryRun 也看得到）、報告最後一次。
$CopilotLeftovers = @(
  '.github/workflows/copilot-autofix-ci-security.yml', '.github/workflows/copilot-autofix-review.yml',
  '.github/workflows/copilot-autoreview-gate.yml', '.github/workflows/copilot-setup-steps.yml'
) | Where-Object { Test-Path -LiteralPath $_ -PathType Leaf }
function Show-CopilotLeftovers {
  if (-not $CopilotLeftovers) { return }
  Warn "這個專案還留著 1.x 的 Copilot 呼叫端，2.0.0 已經沒有它們呼叫的 reusable，請刪掉："
  foreach ($f in $CopilotLeftovers) { Write-Host "      $f" }
  Write-Host ("    git rm " + ($CopilotLeftovers -join ' '))
  Write-Host "    （repo secret COPILOT_TRIGGER_PAT 也可以一併刪除；.github/zizmor.yml 裡對它們的放行規則也拿掉）"
  Write-Host ""
}
Show-CopilotLeftovers

if ($NeedNotify) {
  if ($DryRun) { Warn $NotifyMsg; Write-Host "" } else { Die $NotifyMsg }
}

if ($DryRun) { Write-Host "(-DryRun: 到此為止，沒有動任何檔案)"; Remove-TmpClone; exit 0 }

New-Item -ItemType Directory -Force -Path '.github\workflows' | Out-Null
$Created = @(); $Merged = @(); $Kept = @(); $DroppedReport = @()
$TriggerReport = @(); $NoWithReport = @(); $MissingTpl = @(); $BranchReport = @()

# 整行完全相同才換（與 adopt.sh 的 replace_lines 一致）
function Set-Line([string[]]$Lines, [string]$Old, [string]$New) {
  return @($Lines | ForEach-Object { if ($_ -ceq $Old) { $New } else { $_ } })
}

# ── Configured：就地合併 ─────────────────────────────────────
foreach ($n in $Configured) {
  $dst = ".github\workflows\$n"
  $known = $KnownFor[$n]

  if (-not (Test-Path -LiteralPath $dst)) {
    Copy-Item -LiteralPath (Join-Path $Tpl "workflows\$n") -Destination $dst -Force
    $lines = Read-Lines $dst
    if ($n -eq 'ci.yml')       { $lines = Set-WithBlock $lines $CiAdditions }
    if ($n -eq 'security.yml') { $lines = Set-WithBlock $lines $SecAdditions }
    if ($n -eq 'ci.yml' -or $n -eq 'security.yml') { $lines = Set-Line $lines '    branches: [main]' "    branches: [$Prod]" }
    if ($n -eq 'branch-guard.yml') {
      $lines = Set-WithBlock $lines $GuardAdditions
      $lines = Set-Line $lines '    branches: [main]' "    branches: $GuardBranches"
    }
    $lines = Update-UsesLines $lines
    Write-TextFile $dst (Join-Lines $lines)
    $Created += $n
  } else {
    $dropped = @()
    $adds = @()
    if ($n -eq 'ci.yml')       { $adds = $CiAdditions }
    if ($n -eq 'security.yml') { $adds = $SecAdditions }
    if ($n -eq 'branch-guard.yml') { $adds = $GuardAdditions }
    $found = $false
    $before = Read-Lines $dst
    $hadPolicy = [bool]($before | Where-Object { $_ -cmatch '^      restricted-base-branches:' })
    $hadReq = [bool]($before | Where-Object { $_ -cmatch '^      required-checks:' })
    $lines = Merge-WithBlock $before $known $adds ([ref]$dropped) ([ref]$found)
    if ($n -eq 'branch-guard.yml' -and -not $hadReq -and ($lines | Where-Object { $_ -cmatch '^      required-checks:' })) {
      $BranchReport += '    branch-guard.yml -> 合併進 develop 時不檢查 Gate（發到 develop 的 PR 不跑 CI／Security）'
    }
    if ($n -eq 'ci.yml' -and $Flow -eq 'develop' -and -not $hadPolicy -and ($lines | Where-Object { $_ -cmatch '^      restricted-base-branches:' })) {
      $BranchReport += ("    ci.yml -> 加上來源分支政策：{0} 只收 develop、hotfix/*、dependabot/* 的 PR" -f $Prod)
    }
    $lines = Update-UsesLines $lines
    $lines = Update-V2Triggers $lines $n ([ref]$TriggerReport)
    # 既有的 notify 有值就保留；是空的而這次有給 -Notify，才補上（與 adopt.sh 一致）
    if ($n -eq 'branch-guard.yml' -and $Notify) {
      $lines = Set-Line $lines '      notify: ""' ('      ' + $GuardAdditions[0])
    }
    # develop 流程而既有的只守正式分支 → 把 develop 加進去；其他寫法是使用者自訂的，不動
    if ($n -eq 'branch-guard.yml' -and $Flow -eq 'develop' -and ($lines -ccontains "    branches: [$Prod]")) {
      $lines = Set-Line $lines "    branches: [$Prod]" "    branches: $GuardBranches"
      $BranchReport += '    branch-guard.yml -> on.push.branches 加上 develop'
    }
    Write-TextFile $dst (Join-Lines $lines)
    foreach ($k in $dropped) { $DroppedReport += ("    {0} -> 移除已廢除的 input: {1}" -f $n, $k) }
    if (-not $found) { $NoWithReport += $n }
    $Merged += $n
  }
}

# zizmor.yml 裡有一條「指向公版的 uses: 只要求釘 tag」的放行規則，寫死了公版的 owner/repo。
# 搬到組織（-UsesRepo）時要跟著換，否則那條規則對不到、zizmor 會開始抱怨 @v1 沒釘 SHA。
# 只換那一個字串，使用者自己加的規則原樣保留；既有的檔案、新建的檔案、另存的 .new 都要換。
# 行尾原樣保留（不經過 Write-TextFile 的 CRLF→LF）—— 這是使用者自己的檔案，
# adopt.sh 的 awk 也只換那個字串、其餘位元組不動，兩邊產出才會相同。
function Update-ZizmorOwner([string]$Path) {
  $txt = [System.IO.File]::ReadAllText($Path)
  $txt = $txt.Replace('"singi0771/ci-standards/*"', ('"{0}/*"' -f $UsesRepo))
  [System.IO.File]::WriteAllText($Path, $txt, (New-Object System.Text.UTF8Encoding($false)))
}

# dependabot.yml 依偵測結果產生，不直接複製範本（與 adopt.sh 的 gen_dependabot 逐字相同）：
# 只列真的有的生態系；develop 流程每項都加 target-branch（發到正式分支會被來源分支政策擋住）。
function New-DepEntry([string]$Eco, [string]$Interval, [string]$GName, [string]$GKind, [string[]]$Dirs) {
  $o = @('', ('  - package-ecosystem: "{0}"' -f $Eco), '    cooldown:', '      default-days: 7')
  if ($Dirs.Count -eq 1) { $o += ('    directory: "{0}"' -f $Dirs[0]) }
  else { $o += '    directories:'; foreach ($d in $Dirs) { $o += ('      - "{0}"' -f $d) } }
  if ($Flow -eq 'develop') { $o += '    target-branch: "develop"' }
  $o += '    schedule:'
  $o += ('      interval: "{0}"' -f $Interval)
  if ($GKind -eq 'minor') { $o += @('    open-pull-requests-limit: 5', '    groups:', ('      {0}:' -f $GName), '        update-types: ["minor", "patch"]') }
  if ($GKind -eq 'all')   { $o += @('    groups:', ('      {0}:' -f $GName), '        patterns: ["*"]') }
  return $o
}
function New-DependabotText {
  $o = @(
    '# Dependabot（GitHub 內建、免費）—— 由 ci-standards 導入腳本依偵測到的技術產生',
    '#',
    '# 發到正式分支的 Dependabot PR 會跑 CI + Security，頻率要看著用：',
    '#   - 套件（pip / npm / nuget）：每週，小版本併成一個 PR，major 單獨開',
    '#   - docker / github-actions：每月一次',
    '# cooldown：剛發布的版本先觀察 7 天再更新，避免搶到被動過手腳的新版。',
    '# 緊急的安全更新走 Dependabot security updates（Settings → Code security 打開），不受排程限制。'
  )
  if ($Flow -eq 'develop') {
    $o += '# develop 流程：版本更新 PR 一律發到 develop，不跑 CI／Security，於 develop → 正式分支的發版 PR 一併檢查。'
    $o += '# 資安更新不看 target-branch，固定發到預設分支（正式分支）並照常檢查，合併後比照 hotfix 把正式分支合回 develop。'
  }
  $o += @('version: 2', '', 'updates:')
  if ($HasPyManifest) { $o += New-DepEntry 'pip' 'weekly' 'pip-minor-patch' 'minor' @('/') }
  if ($HasNpm)        { $o += New-DepEntry 'npm' 'weekly' 'npm-minor-patch' 'minor' @('/') }
  if ($HasDotnet)     { $o += New-DepEntry 'nuget' 'weekly' 'nuget-minor-patch' 'minor' @('/') }
  # 目錄名含空白時會被拆開（與 adopt.sh 的分詞相同，屬已知限制）
  $dockerArgs = @((($DockerDirs -join "`n") -split '\s+') | Where-Object { $_ })
  if ($dockerArgs.Count) { $o += New-DepEntry 'docker' 'monthly' '' 'none' $dockerArgs }
  $o += New-DepEntry 'github-actions' 'monthly' 'actions-all' 'all' @('/')
  return (Join-Lines $o)
}
$GenDependabot = Join-Path ([System.IO.Path]::GetTempPath()) ("ci-std-dep-" + [Guid]::NewGuid().ToString('N') + ".yml")
Write-TextFile $GenDependabot (New-DependabotText)

foreach ($r in $ProjectOwned) {
  $src = Join-Path $Tpl $r
  if ($r -eq 'dependabot.yml') { $src = $GenDependabot }
  $dst = ".github\$r"
  # 範本不見了要講出來（多半是公版改了檔名），不能安靜跳過、還印「導入完成」
  if (-not (Test-Path -LiteralPath $src)) { $MissingTpl += $r; continue }
  New-Item -ItemType Directory -Force -Path (Split-Path -Parent $dst) | Out-Null
  $migrateZizmor = ($r -eq 'zizmor.yml' -and $UsesRepo -ne 'singi0771/ci-standards')
  if (Test-Path -LiteralPath $dst) {
    if ($migrateZizmor) { Update-ZizmorOwner $dst }
    Copy-Item -LiteralPath $src -Destination ($dst + '.new') -Force
    if ($migrateZizmor) { Update-ZizmorOwner ($dst + '.new') }
    # 跟範本（換過 owner 之後）一模一樣就不留 .new —— 否則每次重跑都會生一份沒差異的檔案
    if ((Get-FileHash ($dst + '.new')).Hash -eq (Get-FileHash $dst).Hash) {
      Remove-Item -LiteralPath ($dst + '.new') -Force
      $Kept += ($r + "(相同)")
    } else {
      $Kept += $r
    }
  } else {
    Copy-Item -LiteralPath $src -Destination $dst -Force
    if ($migrateZizmor) { Update-ZizmorOwner $dst }
    $Created += $r
  }
}
Remove-Item -LiteralPath $GenDependabot -Force -ErrorAction SilentlyContinue

# ── 核對 with: 的 input 在 $Ref 確實存在（與 adopt.sh 一致）──
# input 清單是從本機公版的工作目錄讀的，但呼叫端釘的是 $Ref。本機公版比 $Ref 新時，
# 寫進去的 input 可能還沒發佈 —— workflow 會 startup_failure，Gate 永遠不回報。
# 臨時 clone 本來就是 $Ref，不必核對；本機查不到 $Ref（沒 fetch tag）就講出來。
function Get-WithKeys([string[]]$Lines) {
  $keys = @(); $inb = $false
  foreach ($line in $Lines) {
    if ($line -match '^    with:\s*(#.*)?$') { $inb = $true; continue }
    if ($inb -and $line -match '^      ([A-Za-z0-9_-]+):') { $keys += $Matches[1]; continue }
    if ($inb -and ($line -match '^\s*$' -or $line -match '^      ')) { continue }
    $inb = $false
  }
  return $keys
}
$RefReport = @(); $RefUnchecked = $false
if (-not $TmpClone) {
  $ErrorActionPreference = 'Continue'
  & git -C $Std rev-parse -q --verify "$Ref^{commit}" 2>$null | Out-Null
  $refOk = ($LASTEXITCODE -eq 0)
  $ErrorActionPreference = 'Stop'
  if ($refOk) {
    foreach ($n in $Configured) {
      $dst = ".github\workflows\$n"
      if (-not (Test-Path -LiteralPath $dst)) { continue }
      $reu = $ReusableFor[$n]
      $ErrorActionPreference = 'Continue'
      $atRef = @(& git -C $Std show "${Ref}:.github/workflows/$reu" 2>$null)
      $showOk = ($LASTEXITCODE -eq 0)
      $ErrorActionPreference = 'Stop'
      if (-not $showOk) { $RefReport += "    $n -> $Ref 沒有 $reu，uses: 會 startup_failure"; continue }
      $tmpReu = Join-Path ([System.IO.Path]::GetTempPath()) ("ci-std-reu-" + [Guid]::NewGuid().ToString('N') + ".yml")
      Write-TextFile $tmpReu (Join-Lines $atRef)
      $knownRef = @(Get-ReusableInputs $tmpReu)
      Remove-Item -LiteralPath $tmpReu -Force -ErrorAction SilentlyContinue
      foreach ($k in (Get-WithKeys (Read-Lines $dst))) {
        if ($knownRef -notcontains $k) { $RefReport += "    $n -> $k（$Ref 還沒有這個 input）" }
      }
    }
  } else { $RefUnchecked = $true }
}

Remove-TmpClone

Write-Host "-----------------------------------------------------------"
if ($Created.Count)   { Write-Host ("+ 新增: " + ($Created -join ' ')) }
if ($Merged.Count)    { Write-Host ("~ 合併: " + ($Merged  -join ' ')) }
if ($Kept.Count)      { Write-Host ("= 保留（未覆蓋，另存 .new）: " + ($Kept -join ' ')) }
if ($DroppedReport.Count) {
  Write-Host ""
  Warn "以下 input 在新版公版已不存在，已從呼叫端移除（留著會讓 workflow 直接 invalid input 起不來）:"
  $DroppedReport | ForEach-Object { Write-Host $_ }
}
if ($TriggerReport.Count) {
  Write-Host ""
  Write-Host "觸發條件（v2）:"
  $TriggerReport | ForEach-Object { Write-Host $_ }
}
if ($NoWithReport.Count) {
  Write-Host ""
  Warn ("這些檔案找不到「    with:」區塊，input 沒有合併（沒移除廢除的、也沒補新的），請手動對照範本: " + ($NoWithReport -join ' '))
}
if ($MissingTpl.Count) {
  Write-Host ""
  Warn ("公版裡找不到這些範本，沒有導入: " + ($MissingTpl -join ' ') + "（公版 clone 可能不完整）")
}
if ($BranchReport.Count) {
  Write-Host ""
  Write-Host ("分支流程（{0}）:" -f $Flow)
  $BranchReport | ForEach-Object { Write-Host $_ }
}
if ($RefReport.Count) {
  Write-Host ""
  Warn "以下設定在 $Ref 不存在，workflow 會 startup_failure、Gate 永遠不回報。請移除，或等含這些 input 的版本發佈:"
  $RefReport | ForEach-Object { Write-Host $_ }
}
if ($RefUnchecked) {
  Write-Host ""
  Write-Host "[i] 本機公版查不到 $Ref，沒有核對 with: 的 input 是否存在於該版（git -C `"$Std`" fetch --tags 後重跑即可核對）。"
}
if ($CopilotLeftovers) { Write-Host ""; Show-CopilotLeftovers }
Write-Host "-----------------------------------------------------------"

# ── Actions 分鐘數預估 ─────────────────────────────────────────────
# 只算「最低」：每個 job 不滿一分鐘以一分鐘計，CI Gate、Security Gate 各至少 1 分鐘。
# 規則與估算方式見 docs/ACTIONS-MINUTES.md（改這段要同步改 adopt.sh 與該文件）。
Write-Host ""
Write-Host "Actions 分鐘數預估（私有 repo 才計費；公開 repo 使用 GitHub 代管 runner 免費）:"
Write-Host "  計費：每個 job 不滿 1 分鐘以 1 分鐘計；同一帳號（或組織）的所有私有 repo 共用每月額度"
Write-Host "        （Free 方案約 2,000 分鐘 Linux）。"
Write-Host "  PR -> $Prod 每次推送（CI Gate＋Security Gate）      ：最少 2 分鐘"
if ($Flow -eq 'develop') {
  Write-Host "  功能分支 -> develop：PR 不跑檢查，合併後 Branch Guard  ：最少 1 分鐘"
  Write-Host "  develop -> $Prod 發版，推送 1 次後合併（＋Branch Guard）：最少 3 分鐘"
} else {
  Write-Host "  PR -> $Prod，推送 1 次後合併（＋Branch Guard）        ：最少 3 分鐘"
}
Write-Host "  每週排程重掃（Security Gate）                         ：最少 1 分鐘／次，約 5 分鐘／月"
if ($HasDockerfile) {
  Write-Host "  [i] 有 Dockerfile：docker build 與 image 掃描通常讓兩個 Gate 各多 1～3 分鐘。"
}
if ($HasDotnet) {
  Write-Host "  [i] .NET 若改用 dotnet-runner: windows-latest，每次 CI 多 1 個 Windows job（單價約 Linux 的 1.7 倍）。"
}
Write-Host "  詳細規則：https://github.com/singi0771/ci-standards/blob/main/docs/ACTIONS-MINUTES.md"
if ($Flow -eq 'develop') {
  Write-Host ""
  Warn "develop 流程：發到 develop 的 PR 不跑 CI／Security（2.6.0 起）。develop 的分支保護不能要求 Gate，"
  Write-Host "    否則 PR 永遠 pending。設定方式見公版 README「develop 流程設定」（REQUIRED_CHECKS=none）。"
}
Write-Host "-----------------------------------------------------------"

$BaseBranch = $Prod
if ($Flow -eq 'develop') { $BaseBranch = 'develop' }
Write-Host ""
Write-Host "接下來:"
Write-Host ""
if ($Flow -eq 'develop' -and -not $HasDevelop) {
  Write-Host " 0. 建立 develop 分支（從正式分支開出）:"
  Write-Host "      git branch develop origin/$Prod; git push -u origin develop"
  Write-Host ""
}
@'
 1. git diff  <- 先看清楚改了什麼，尤其是升級模式

 2. 若有 *.new 檔案: 那是新版範本，跟現有的比對後自行取捨，處理完把 .new 刪掉。
    (zizmor.yml、dependabot.yml 這類是專案專屬內容，腳本刻意不覆蓋。)

'@ | Write-Host
Write-Host " 3. 送出（不需要 gh，PR 可以用瀏覽器開；PR 發到 $BaseBranch）"
@'
      git checkout -b chore/adopt-ci-standards
      git add .github
      git commit -m "chore: 導入/升級 ci-standards 公版"
      git push -u origin chore/adopt-ci-standards

 4. 等第一次 CI 跑完，再開分支保護（見公版 README）。
    develop 流程：發往 develop 的 PR 不跑 CI／Security，第一次會在 develop -> 正式分支的 PR 執行；
    develop 的 ruleset 不要求 Gate（setup-branch-protection.sh 加 REQUIRED_CHECKS=none）。
    不是每個 repo 都設得了（例如 Free 方案的 private repo）—— 設不了時 Gate 照跑、
    紅燈只能提醒、擋不住 merge，補位做法見 README「無法設定分支保護時」。

 5. 第一次跑 Security Scan 時，zizmor（workflow 安全檢查）可能會挑你自己寫的
    workflow 的毛病（沒釘 SHA 的 action、權限太大…）。那是真的該修；
    確定是誤判才放進 .github\zizmor.yml，寫法見公版 README。

 6. Branch Guard 違規時開 Issue 通知 notify 裡的人：repo 要啟用 Issues
    （Settings -> General -> Features -> Issues），否則 Issue 開不出來、只有執行結果標為失敗。

 7. 合併規則：develop -> 正式分支用 merge commit，不要 squash（兩邊歷史分岔後發版 PR 會衝突、Gate 不跑）；
    不要開「Automatically delete head branches」（發版 PR 合併後會把 develop 刪掉）。

 [i] job id (ci / security) 刻意不動 —— 分支保護的 check 名稱綁著它。
'@ | Write-Host
