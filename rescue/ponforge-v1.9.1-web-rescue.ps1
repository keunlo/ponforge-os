# PonForge V1.9.1 · Web U-Boot 一键自救（电脑端 · Windows PowerShell）
#
# 适用：系统进不去，但还能进 Web U-Boot（http://192.168.1.1：上电后约 0.5 秒按住 Reset，或自动恢复页/灯流水）
# 设备：Nokia XG-040G-MD（UBI）· 电脑网线插 1G LAN 口（2~4 口）
#
# 一键运行（PowerShell）：
#   powershell -NoProfile -ExecutionPolicy Bypass -Command "iwr -UseBasicParsing 'https://gitee.com/th-one/ponforge-os/raw/main/rescue/ponforge-v1.9.1-web-rescue.ps1' -OutFile \"$env:TEMP\pf-web-rescue.ps1\"; & \"$env:TEMP\pf-web-rescue.ps1\""
# 国际源：把网址换成 https://raw.githubusercontent.com/keunlo/ponforge-os/main/rescue/ponforge-v1.9.1-web-rescue.ps1
#
# 参数：-HostIp 192.168.1.1   -Dry（只下载+校验，不写入）   -NoReboot（写完不自动重启）
# 它会自动：重建 UBI → 写 BL2 → 写 U-Boot FIP(V1.9.1) → 写系统固件(V1.9) → 重启
# ⚠️ 会清空配置 / ri / bosa / 出厂 MAC：动手前请自己留好原厂 mtd6(bosa)/mtd7(ri) 备份。

param(
    [string]$HostIp = "192.168.1.1",
    [switch]$Dry,
    [switch]$NoReboot
)
$ErrorActionPreference = "Stop"
try { [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12 } catch { }
$ProgressPreference = "SilentlyContinue"

$base = "http://$HostIp"
$pfg = "https://gitee.com/th-one/ponforge-boot/releases/download/v1.9.1"
$pfh = "https://github.com/keunlo/ponforge-boot/releases/download/v1.9.1"
$osg = "https://gitee.com/th-one/ponforge-os/releases/download/v1.9"
$osh = "https://github.com/keunlo/ponforge-os/releases/download/v1.9"
$BL2 = "PonForge-V1.9.1-nokia-xg-040g-md-bl2-preloader.bin"
$FIP = "PonForge-V1.9.1-bl31-uboot.fip"
$OSI = "PonForge-V1.9-xg040g-sysupgrade.itb"
$BL2_SHA = "9fcac4ef227e4eab6e7cf8d4fb7b7935add7ad7f013682a4b6c5f5cb371b2859"
$FIP_SHA = "d798aea3c9e470e684ba3838a650150cd572a35081cdb6e678ae1a46d6948fca"
$OS_SHA = "42a480356c200a235bb3247af1383f4299bcd5aaf5b0bdd9b60d14468f9c400c"

function Say($m) { Write-Host $m }
function Die($m) { Write-Host "[STOP] $m"; exit 1 }
function GetJson($url, $timeout = 15) {
    $r = Invoke-WebRequest -UseBasicParsing -Uri $url -TimeoutSec $timeout
    return $r.Content
}
function PostJson($url, $obj, $timeout = 30) {
    $json = $obj | ConvertTo-Json -Compress
    $r = Invoke-WebRequest -UseBasicParsing -Method Post -Uri $url -Body $json -ContentType "application/json" -TimeoutSec $timeout
    return $r.Content
}
function ShaOf($p) { return (Get-FileHash -Algorithm SHA256 -Path $p).Hash.ToLower() }

function Download-Asset($name, $sha, $urls, $dir) {
    $out = Join-Path $dir $name
    if ((Test-Path $out) -and ((ShaOf $out) -eq $sha)) { Say "  [已缓存] $name"; return $true }
    foreach ($u in $urls) {
        Say "  下载 $name <- $u"
        try {
            Invoke-WebRequest -UseBasicParsing -Uri $u -OutFile "$out.part" -TimeoutSec 900
            if ((Test-Path "$out.part") -and ((Get-Item "$out.part").Length -gt 0)) { Move-Item -Force "$out.part" $out; break }
        } catch { Say "    下载失败：$($_.Exception.Message)" }
    }
    if (-not (Test-Path $out)) { Say "  [FAIL] $name 下载失败"; return $false }
    if ((ShaOf $out) -ne $sha) { Say "  [FAIL] $name SHA256 不符！已中止，未写 flash。"; return $false }
    Say "  [OK] $name（$((Get-Item $out).Length) 字节，SHA256 校验通过）"
    return $true
}

function Run-Task($op, [long]$uid = 0, [int]$timeout = 600) {
    try { [void](PostJson "$base/api/task" @{ operation = $op; upload_id = $uid } 20) }
    catch { Say "  [FAIL] 提交任务 $op 失败：$($_.Exception.Message)"; return $false }
    $t0 = Get-Date
    while (((Get-Date) - $t0).TotalSeconds -lt $timeout) {
        Start-Sleep -Milliseconds 1000
        try { $ts = (GetJson "$base/api/task" 8) | ConvertFrom-Json } catch { continue }
        if ($ts.state -eq "done") {
            if ($ts.code -and ($ts.code -ne 0)) { Say "  [FAIL] $op 返回错误：$($ts.output)"; return $false }
            Say "  [OK] $op 完成"; return $true
        }
    }
    Say "  [FAIL] $op 超时（${timeout}s）"; return $false
}

function Upload-File($path) {
    $r = Invoke-WebRequest -UseBasicParsing -Method Post -Uri "$base/api/upload" -InFile $path -ContentType "application/octet-stream" -TimeoutSec 600
    $id = $null
    if ($r.Content -match '"upload_id"\s*:\s*(\d+)') { $id = [long]$Matches[1] }
    if (-not $id) {
        try { $st = (GetJson "$base/api/task" 10) | ConvertFrom-Json; if ($st.upload_id) { $id = [long]$st.upload_id } } catch { }
    }
    return $id
}

Say "== PonForge Web U-Boot 一键自救 (V1.9.1) =="
try { $dev = GetJson "$base/api/device" 6 } catch {
    Die "打不开 $base/api/device。请确认：① 电脑网线插在 1G LAN 口（2~4 口，不是 2.5G 的 LAN1）；② 电脑是 192.168.1.x 网段；③ 已进入 Web U-Boot（灯流水 / 上电后 0.5 秒按住 Reset）。"
}
Say "[Web U-Boot] 已连接：$($dev.Substring(0, [Math]::Min(200, $dev.Length)))"
if ($dev -notmatch 'XG-040G-MD') { Die "机型不是 Nokia XG-040G-MD（/api/device 里没看到 XG-040G-MD）。本脚本只带 MD 的 BL2/FIP，其它机型不要用。" }
if ($dev -match 'XG-040G-TF') { Die "检测到 XG-040G-TF——TF 有安全启动，必须用 TF 专用 BL2/FIP；本脚本不支持。" }

$W = Join-Path $env:TEMP ("pf-web-rescue-" + $PID)
New-Item -ItemType Directory -Force -Path $W | Out-Null
Say ""
Say "将按顺序执行：① 重建 UBI  ② 写 BL2  ③ 写 U-Boot FIP V1.9.1  ④ 写系统固件 V1.9  ⑤ 重启"
Say "⚠️ 重建 UBI 会清空配置、ri/bosa、出厂 MAC。若你有原厂 mtd6(bosa)/mtd7(ri) 备份，之后可写回。"
Say "文件缓存目录：$W"
Say ""
Say "== 下载 + 校验文件 =="
if (-not (Download-Asset $BL2 $BL2_SHA @("$pfg/$BL2", "$pfh/$BL2") $W)) { Die "BL2 下载/校验失败" }
if (-not (Download-Asset $FIP $FIP_SHA @("$pfg/$FIP", "$pfh/$FIP") $W)) { Die "FIP 下载/校验失败" }
if (-not (Download-Asset $OSI $OS_SHA @("$osg/$OSI", "$osh/$OSI") $W)) { Die "OS 下载/校验失败" }

if ($Dry) { Say ""; Say "[DRY] 仅下载+校验（未写入任何东西）。去掉 -Dry 才是真执行。"; exit 0 }

$FAILMSG = "⛔ 没有完成！现在千万不要断电/重启：UBI 可能已被清空。请重新运行本脚本，或手动在 Boot Web 把 BL2 + FIP + 固件写齐。"
Say ""
Say "== [1/5] 重建 UBI =="
if (-not (Run-Task "ubi-rebuild" 0 600)) { Say $FAILMSG; exit 1 }
Say "== [2/5] 写 BL2 =="
$uid = Upload-File (Join-Path $W $BL2)
if (-not $uid) { Say "  [FAIL] 上传 BL2 失败"; Say $FAILMSG; exit 1 }
if (-not (Run-Task "flash-bl2" $uid 180)) { Say $FAILMSG; exit 1 }
Say "== [3/5] 写 U-Boot FIP (V1.9.1) =="
$uid = Upload-File (Join-Path $W $FIP)
if (-not $uid) { Say "  [FAIL] 上传 FIP 失败"; Say $FAILMSG; exit 1 }
if (-not (Run-Task "flash-uboot" $uid 240)) { Say $FAILMSG; exit 1 }
Say "== [4/5] 写系统固件 (V1.9) =="
$uid = Upload-File (Join-Path $W $OSI)
if (-not $uid) { Say "  [FAIL] 上传 OS 失败"; Say $FAILMSG; exit 1 }
if (-not (Run-Task "flash" $uid 420)) { Say $FAILMSG; exit 1 }
Say "== [5/5] 重启进入 PonForge OS =="
if ($NoReboot) { Say "  -NoReboot：不自动重启。请在 Boot Web 点「重启」，或拔电重上电。" }
else {
    try { [void](PostJson "$base/api/task" @{ operation = "reset"; upload_id = 0 } 10) } catch { }
    Say "  已发送重启指令…"
}
Say ""
Say "✔ 自救流程已完成：UBI 重建 + BL2 + FIP(V1.9.1) + 系统(V1.9) 全部写入。"
Say "  等约 1–2 分钟，浏览器打开 http://$HostIp 进入开箱向导；首次登录后请立刻设密码。"
Say "  ⚠️ 重建 UBI 会丢 ri/bosa/出厂 MAC：之后可用 Boot Web「按卷写入→出厂数据」写回 mtd6(bosa)/mtd7(ri) 备份。"
exit 0
