param([string]$SubUrl = "")
$ProgressPreference = 'SilentlyContinue'
# GoNet · Windows AI 工作站一键初始化与连通自检
$ErrorActionPreference = "Continue"
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

Write-Host ""
Write-Host "==================================================" -ForegroundColor Blue
Write-Host "  GoNet · Windows AI 工作站一键初始化与连通自检" -ForegroundColor Blue
Write-Host "==================================================" -ForegroundColor Blue
Write-Host ""

$arch = $env:PROCESSOR_ARCHITECTURE
Write-Host "[1/5] 系统环境: Windows ($arch)" -ForegroundColor Green

# 2. Check / Install Node.js via domestic npmmirror
Write-Host ""
Write-Host "[2/5] 检查 Node.js 与 npm 环境..." -ForegroundColor Blue
$nodeCmd = Get-Command node -ErrorAction SilentlyContinue
if (-not $nodeCmd) {
    $defaultNodeDir = "$env:ProgramFiles\nodejs"
    if (Test-Path "$defaultNodeDir\node.exe") {
        $env:PATH = "$defaultNodeDir;$env:PATH"
        $nodeCmd = Get-Command node -ErrorAction SilentlyContinue
    }
}

if ($nodeCmd) {
    $nv = & node -v
    $npmv = & npm -v
    Write-Host "  ✓ Node.js $nv / npm $npmv" -ForegroundColor Green
} else {
    Write-Host "  ! 未检测到 Node.js，正在从国内 npmmirror 镜像下载安装 LTS 版本..." -ForegroundColor Yellow
    $nodeMsiUrl = "https://npmmirror.com/mirrors/node/v22.14.0/node-v22.14.0-x64.msi"
    $tmpNodeMsi = "$env:TEMP\node-gonet-x64.msi"
    try {
        & curl.exe -fL --max-time 120 $nodeMsiUrl -o $tmpNodeMsi
        $p = Start-Process msiexec.exe -ArgumentList "/i `"$tmpNodeMsi`" /qn /norestart" -Wait -PassThru
        if ($p.ExitCode -eq 0 -or (Test-Path "$env:ProgramFiles\nodejs\node.exe")) {
            $env:PATH = "$env:ProgramFiles\nodejs;$env:APPDATA\npm;$env:PATH"
            Write-Host "  ✓ Node.js 安装成功 ($(& node -v))" -ForegroundColor Green
        } else {
            Write-Host "  ! Node.js 静默安装需要管理员权限，请手动下载安装: $nodeMsiUrl" -ForegroundColor Yellow
        }
        Remove-Item $tmpNodeMsi -Force -ErrorAction SilentlyContinue
    } catch {
        Write-Host "  ! Node.js 下载或安装失败，可手动下载: $nodeMsiUrl" -ForegroundColor Yellow
    }
}

# 3. Detect / Install Clash Verge Rev & check proxy port
Write-Host ""
Write-Host "[3/5] 检测代理客户端与本地代理端口..." -ForegroundColor Blue
$clashPaths = @(
    "$env:LOCALAPPDATA\Programs\Clash Verge\clash-verge.exe",
    "$env:ProgramFiles\Clash Verge\clash-verge.exe",
    "$env:LOCALAPPDATA\Clash Verge\clash-verge.exe"
)
$installedProxy = $clashPaths | Where-Object { Test-Path $_ } | Select-Object -First 1

if (-not $installedProxy) {
    Write-Host "  ! 当前尚未安装代理客户端，正在下载 Clash Verge Rev (约 58MB)，请稍候..." -ForegroundColor Yellow
    $exeUrls = @(
        "https://gh-proxy.com/https://github.com/clash-verge-rev/clash-verge-rev/releases/download/v2.6.0/Clash.Verge_2.6.0_x64-setup.exe",
        "https://v6.gh-proxy.com/https://github.com/clash-verge-rev/clash-verge-rev/releases/download/v2.6.0/Clash.Verge_2.6.0_x64-setup.exe",
        "https://go.1001058.xyz:8443/dl/Clash.Verge_x64-setup.exe",
        "https://gonet.1001058.xyz/downloads/Clash.Verge_x64-setup.exe"
    )
    $tmpExe = "$env:TEMP\ClashVerge-GoNet-$PID.exe"
    Remove-Item $tmpExe -Force -ErrorAction SilentlyContinue
    foreach ($u in $exeUrls) {
        Write-Host "  尝试下载源: $u" -ForegroundColor Gray
        if ($u -like "*go.1001058.xyz*") {
            & curl.exe -fL --max-time 360 $u -o $tmpExe
        } else {
            & curl.exe -fL --speed-limit 200000 --speed-time 10 --max-time 60 $u -o $tmpExe
        }
        if ($LASTEXITCODE -eq 0 -and (Test-Path $tmpExe) -and ((Get-Item $tmpExe).Length -gt 20000000)) {
            break
        }
        Remove-Item $tmpExe -Force -ErrorAction SilentlyContinue
    }
    if (Test-Path $tmpExe) {
        Write-Host "  正在安装 Clash Verge Rev..."
        Start-Process -FilePath $tmpExe -ArgumentList "/S" -Wait -ErrorAction SilentlyContinue
        $installedProxy = $clashPaths | Where-Object { Test-Path $_ } | Select-Object -First 1
        if ($installedProxy) {
            Write-Host "  ✓ 已自动安装 Clash Verge Rev ($installedProxy)" -ForegroundColor Green
            Start-Process -FilePath $installedProxy -ErrorAction SilentlyContinue
            Write-Host "  ✓ 已启动 Clash Verge！请登录控制台导入订阅并开启「系统代理」或「TUN 模式」：" -ForegroundColor Green
            Write-Host "    https://go.1001058.xyz:8443"
        } else {
            Write-Host "  ! 安装包已下载至 $tmpExe，请双击完成安装后启动" -ForegroundColor Yellow
        }
    } else {
        Write-Host "  ! 下载安装包失败或超时，请访问网页手动下载: https://gonet.1001058.xyz/#clients" -ForegroundColor Yellow
    }
} else {
    Write-Host "  ✓ 已检测到代理客户端: $installedProxy" -ForegroundColor Green
}

# Detect Windows system proxy or common local proxy ports
$detectedProxy = $null
try {
    $reg = Get-ItemProperty -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings" -ErrorAction SilentlyContinue
    if ($reg.ProxyEnable -eq 1 -and $reg.ProxyServer) {
        $srv = $reg.ProxyServer -replace '^http=','' -split ';' | Select-Object -First 1
        $detectedProxy = "http://$srv"
    }
} catch {}

if (-not $detectedProxy) {
    foreach ($p in @(7897, 7890, 7891, 10808, 10809, 20171)) {
        try {
            $tcp = New-Object System.Net.Sockets.TcpClient
            $iar = $tcp.BeginConnect("127.0.0.1", $p, $null, $null)
            if ($iar.AsyncWaitHandle.WaitOne(200, $false) -and $tcp.Connected) {
                $tcp.Close()
                $detectedProxy = "http://127.0.0.1:$p"
                break
            }
            $tcp.Close()
        } catch {}
    }
}

if ($detectedProxy) {
    Write-Host "  ✓ 检测到本地代理: $detectedProxy" -ForegroundColor Green
    $env:HTTP_PROXY = $detectedProxy
    $env:HTTPS_PROXY = $detectedProxy
} else {
    Write-Host "  ! 暂未检测到运行中的本地代理端口（如已开启 TUN 模式可忽略）" -ForegroundColor Yellow
}

# Auto-import GoNet subscription URL into Clash Verge if provided
if (-not $SubUrl -and -not $detectedProxy) {
    try {
        if ([Environment]::UserInteractive -and -not [Console]::IsInputRedirected) {
            $SubUrl = Read-Host "  如有 GoNet 订阅链接可粘贴在此一键导入（直接回车跳过）"
        }
    } catch {}
}
if (-not [string]::IsNullOrWhiteSpace($SubUrl)) {
    $encodedSub = [System.Uri]::EscapeDataString($SubUrl.Trim())
    Start-Process "clash://install-config?url=$encodedSub&name=GoNet" -ErrorAction SilentlyContinue
    Write-Host "  ✓ 已唤起 Clash Verge 导入订阅 (GoNet)，请在客户端内开启「系统代理」或「TUN 模式」" -ForegroundColor Green
    Start-Sleep -Seconds 3
}

# 4. Select & Install AI Clients (Desktop Apps by default: ChatGPT, Claude, Antigravity)
Write-Host ""
Write-Host "[4/5] 选择并安装 AI 客户端（直接回车默认安装全部桌面端）..." -ForegroundColor Blue
Write-Host "  [1] ChatGPT 桌面端 (OpenAI / Codex)"
Write-Host "  [2] Claude 桌面端 (Anthropic)"
Write-Host "  [3] Antigravity (AGY) 桌面端 (Google)"
Write-Host "  [4] 开发者命令行 CLI (Codex CLI + Claude Code CLI)"
Write-Host "  [0] 暂不安装，直接进行连通性检测"

$clientChoice = ""
try {
    if ([Environment]::UserInteractive -and -not [Console]::IsInputRedirected) {
        $clientChoice = Read-Host "  请输入编号（可多选如 1 2 3 4，直接回车默认 1 2 3 桌面端）"
    }
} catch {}
if ([string]::IsNullOrWhiteSpace($clientChoice)) {
    $clientChoice = "1 2 3"
}

$npmReg = "https://registry.npmmirror.com"
if (Test-Path "$env:APPDATA\npm") {
    $env:PATH = "$env:APPDATA\npm;$env:PATH"
}

function Install-AiCli {
    param([string]$Pkg, [string]$Bin, [string]$Label)
    $exists = Get-Command $Bin -ErrorAction SilentlyContinue
    if ($exists) {
        Write-Host "  ✓ $Label 已安装 ($($exists.Source))" -ForegroundColor Green
        return
    }
    $npmCmd = Get-Command npm -ErrorAction SilentlyContinue
    if ($npmCmd) {
        Write-Host "  正在通过国内镜像安装 $Label ($Pkg)..."
        & npm install -g $Pkg --registry=$npmReg 2>$null | Out-Null
        $existsAfter = Get-Command $Bin -ErrorAction SilentlyContinue
        if ($existsAfter) {
            Write-Host "  ✓ $Label 安装成功" -ForegroundColor Green
        } else {
            Write-Host "  ! $Label 安装未完成，可手动执行: npm install -g $Pkg --registry=$npmReg" -ForegroundColor Yellow
        }
    } else {
        Write-Host "  ! 跳过 $Label（需先安装 Node.js）" -ForegroundColor Yellow
    }
}

function Install-ChatGPTDesktop {
    $winget = Get-Command winget -ErrorAction SilentlyContinue
    if ($winget) {
        Write-Host "  正在通过 winget 安装 ChatGPT 桌面端..."
        & winget install --id OpenAI.ChatGPT-Desktop --accept-package-agreements --accept-source-agreements --silent 2>$null | Out-Null
        if ($LASTEXITCODE -eq 0) {
            Write-Host "  ✓ ChatGPT 桌面端安装成功" -ForegroundColor Green
            return
        }
    }
    Write-Host "  ! 正在为你打开 ChatGPT 官方桌面端下载页..." -ForegroundColor Yellow
    Start-Process "https://chatgpt.com/download" -ErrorAction SilentlyContinue
    Write-Host "    官网下载地址: https://chatgpt.com/download"
}

function Install-ClaudeDesktop {
    $claudeExe = "$env:LOCALAPPDATA\AnthropicClaude\claude.exe"
    if (Test-Path $claudeExe) {
        Write-Host "  ✓ Claude 桌面端已安装 ($claudeExe)" -ForegroundColor Green
        return
    }
    $winget = Get-Command winget -ErrorAction SilentlyContinue
    if ($winget) {
        Write-Host "  正在通过 winget 安装 Claude 桌面端..."
        & winget install --id Anthropic.Claude --accept-package-agreements --accept-source-agreements --silent 2>$null | Out-Null
        if ($LASTEXITCODE -eq 0 -or (Test-Path $claudeExe)) {
            Write-Host "  ✓ Claude 桌面端安装成功" -ForegroundColor Green
            return
        }
    }
    Write-Host "  ! 正在为你打开 Claude 官方桌面端下载页..." -ForegroundColor Yellow
    Start-Process "https://claude.ai/download" -ErrorAction SilentlyContinue
    Write-Host "    官网下载地址: https://claude.ai/download"
}

function Install-Antigravity {
    $agyPaths = @(
        "$env:LOCALAPPDATA\Programs\Antigravity\Antigravity.exe",
        "$env:ProgramFiles\Antigravity\Antigravity.exe"
    )
    $agyInstalled = $agyPaths | Where-Object { Test-Path $_ } | Select-Object -First 1
    if ($agyInstalled -or (Get-Command agy -ErrorAction SilentlyContinue)) {
        Write-Host "  ✓ Antigravity (AGY) 已安装" -ForegroundColor Green
        return
    }

    Write-Host "  正在检查 Antigravity (AGY) 下载通道..."
    $dlPage = & curl.exe -fsSL --max-time 8 "https://antigravity.google/download" 2>$null
    if (-not $dlPage) {
        Write-Host "  ! Antigravity 安装包需在代理/TUN 模式下下载：" -ForegroundColor Yellow
        Write-Host "    请先在 Clash Verge 中导入 GoNet 订阅并开启「TUN 模式」，然后重新运行本脚本选择 [3] 即可自动安装。"
        Write-Host "    官网下载地址: https://antigravity.google/download"
        return
    }

    $agyUrl = $null
    if ($env:PROCESSOR_ARCHITECTURE -eq "ARM64") {
        if ($dlPage -match 'https://storage\.googleapis\.com/[^"''\s]+windows-arm/Antigravity-arm64\.exe') { $agyUrl = $Matches[0] }
        if (-not $agyUrl) { $agyUrl = "https://storage.googleapis.com/antigravity-public/antigravity-hub/2.41.1-6030960702128128/windows-arm/Antigravity-arm64.exe" }
    } else {
        if ($dlPage -match 'https://storage\.googleapis\.com/[^"''\s]+windows-x64/Antigravity-x64\.exe') { $agyUrl = $Matches[0] }
        if (-not $agyUrl) { $agyUrl = "https://storage.googleapis.com/antigravity-public/antigravity-hub/2.41.1-6030960702128128/windows-x64/Antigravity-x64.exe" }
    }

    $tmpAgy = "$env:TEMP\Antigravity-GoNet-$PID.exe"
    Write-Host "  正在下载 Antigravity (AGY) 桌面端..."
    & curl.exe -fL --max-time 240 $agyUrl -o $tmpAgy
    if ($LASTEXITCODE -eq 0 -and (Test-Path $tmpAgy)) {
        Write-Host "  正在启动 Antigravity 安装程序..."
        Start-Process -FilePath $tmpAgy -ArgumentList "/SILENT" -Wait -ErrorAction SilentlyContinue
        $agyInstalled = $agyPaths | Where-Object { Test-Path $_ } | Select-Object -First 1
        if ($agyInstalled) {
            Write-Host "  ✓ Antigravity (AGY) 安装成功 ($agyInstalled)" -ForegroundColor Green
        } else {
            Write-Host "  ! 安装包已下载至 $tmpAgy，如未自动完成请双击安装" -ForegroundColor Yellow
        }
    } else {
        Write-Host "  ! Antigravity 下载超时，请确认代理稳定后访问: https://antigravity.google/download" -ForegroundColor Yellow
    }
}

if ($clientChoice -ne "0") {
    if ($clientChoice -match "1") { Install-ChatGPTDesktop }
    if ($clientChoice -match "2") { Install-ClaudeDesktop }
    if ($clientChoice -match "3") { Install-Antigravity }
    if ($clientChoice -match "4") {
        Install-AiCli -Pkg "@openai/codex" -Bin "codex" -Label "OpenAI Codex CLI"
        Install-AiCli -Pkg "@anthropic-ai/claude-code" -Bin "claude" -Label "Claude Code CLI"
    }
}

# 5. Connectivity check
Write-Host ""
Write-Host "[5/5] 正在测试三大 AI 平台接口连通性..." -ForegroundColor Blue
$failCount = 0

function Test-Endpoint {
    param([string]$Name, [string]$Url)
    try {
        $code = & curl.exe -sI --max-time 6 -o NUL -w "%{http_code}" $Url 2>$null
        $code = ($code -replace '[^0-9]', '')
        if ($code -and $code -ne "000") {
            Write-Host "  [PASS] $Name ($Url) -> HTTP $code" -ForegroundColor Green
            return $true
        }
    } catch {}
    Write-Host "  [FAIL] $Name ($Url) -> 无法连通（请确认已导入 GoNet 订阅并开启代理 / TUN 模式）" -ForegroundColor Red
    return $false
}

if (-not (Test-Endpoint -Name "OpenAI (Codex)" -Url "https://api.openai.com")) { $failCount++ }
if (-not (Test-Endpoint -Name "Anthropic (Claude)" -Url "https://api.anthropic.com")) { $failCount++ }
if (-not (Test-Endpoint -Name "Google AI (AGY)" -Url "https://generativelanguage.googleapis.com")) { $failCount++ }

Write-Host ""
Write-Host "==================================================" -ForegroundColor Blue
if ($failCount -eq 0) {
    Write-Host "  ✓ 全部 3 项连通性测试通过！可直接运行 codex 或 claude" -ForegroundColor Green
} else {
    Write-Host "  ! 有 $failCount 项未连通。请先打开 Clash Verge 导入 GoNet 订阅" -ForegroundColor Yellow
    Write-Host "  并开启「系统代理」或「TUN 模式」后，重新运行本脚本复测。" -ForegroundColor Yellow
}
Write-Host "==================================================" -ForegroundColor Blue
Write-Host ""
