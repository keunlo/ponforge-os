#!/bin/bash
# PonForge V1.9.1 · Web U-Boot 一键自救（电脑端运行）
#
# 适用：系统进不去，但还能进 Web U-Boot（http://192.168.1.1：上电后约 0.5 秒按住 Reset，或自动恢复页/灯流水）
# 设备：Nokia XG-040G-MD（UBI）· 需要电脑网线插 1G LAN 口，能打开 http://192.168.1.1
#
# 用法（Linux / macOS / WSL）：
#   curl -fsSL https://gitee.com/th-one/ponforge-os/raw/main/rescue/ponforge-v1.9.1-web-rescue.sh | bash
# 国际源：
#   curl -fsSL https://raw.githubusercontent.com/keunlo/ponforge-os/main/rescue/ponforge-v1.9.1-web-rescue.sh | bash
#
# 环境变量：PF_HOST=192.168.1.1  PF_DRY=1（只下载+校验，不写入）  PF_NO_REBOOT=1
# 它会自动：重建 UBI → 写 BL2 → 写 U-Boot FIP(V1.9.1) → 写系统固件(V1.9) → 重启
# ⚠️ 会清空配置 / ri / bosa / 出厂 MAC：动手前请自己留好原厂 mtd6(bosa)/mtd7(ri) 备份。
set -u
HOST="${PF_HOST:-192.168.1.1}"
BASE="http://$HOST"
PFG="https://gitee.com/th-one/ponforge-boot/releases/download/v1.9.1"
PFH="https://github.com/keunlo/ponforge-boot/releases/download/v1.9.1"
OSG="https://gitee.com/th-one/ponforge-os/releases/download/v1.9"
OSH="https://github.com/keunlo/ponforge-os/releases/download/v1.9"
BL2="PonForge-V1.9.1-nokia-xg-040g-md-bl2-preloader.bin"
FIP="PonForge-V1.9.1-bl31-uboot.fip"
OSI="PonForge-V1.9-xg040g-sysupgrade.itb"
BL2_SHA="9fcac4ef227e4eab6e7cf8d4fb7b7935add7ad7f013682a4b6c5f5cb371b2859"
FIP_SHA="d798aea3c9e470e684ba3838a650150cd572a35081cdb6e678ae1a46d6948fca"
OS_SHA="42a480356c200a235bb3247af1383f4299bcd5aaf5b0bdd9b60d14468f9c400c"

say() { echo "$*" >&2; }
die() { echo "[STOP] $*" >&2; exit 1; }
sha_of() { if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1" | awk '{print $1}'; else shasum -a 256 "$1" | awk '{print $1}'; fi; }
jget() { sed -n 's/.*"'"$1"'"[[:space:]]*:[[:space:]]*"\{0,1\}\([^",}]*\).*/\1/p' | head -1; }

say "== PonForge Web U-Boot 一键自救 (V1.9.1) =="
command -v curl >/dev/null 2>&1 || die "需要 curl（Linux/macOS 自带；Windows 请用 PowerShell 版）"
DEV=$(curl -fsS --max-time 6 "$BASE/api/device" 2>/dev/null) || die "打不开 $BASE/api/device。
请确认：① 电脑网线插在 1G LAN 口（2~4 口，不是 2.5G 的 LAN1）；② 电脑是 192.168.1.x 网段；③ 已进入 Web U-Boot（灯流水 / 上电后 0.5 秒按住 Reset）。"
say "[Web U-Boot] 已连接：$(echo "$DEV" | cut -c1-200)"

if ! echo "$DEV" | grep -qi 'XG-040G-MD'; then
  die "机型不是 Nokia XG-040G-MD（/api/device 里没看到 XG-040G-MD）。本脚本只带 MD 的 BL2/FIP，其它机型不要用。"
fi
if echo "$DEV" | grep -qi 'XG-040G-TF'; then die "检测到 XG-040G-TF——TF 有安全启动，必须用 TF 专用 BL2/FIP；本脚本不支持。"; fi

W="${TMPDIR:-/tmp}/pf-web-rescue-$$"
mkdir -p "$W" || die "创建临时目录失败"
say ""
say "将按顺序执行：① 重建 UBI  ② 写 BL2  ③ 写 U-Boot FIP V1.9.1  ④ 写系统固件 V1.9  ⑤ 重启"
say "⚠️ 重建 UBI 会清空配置、ri/bosa、出厂 MAC。若你有原厂 mtd6(bosa)/mtd7(ri) 备份，之后可写回。"
say "文件缓存目录：$W"

dl() { # dl NAME SHA URL1 [URL2]
  local nm="$1" sha="$2" out="$W/$1" u
  shift 2
  if [ -s "$out" ] && [ "$(sha_of "$out")" = "$sha" ]; then say "  [已缓存] $nm"; return 0; fi
  for u in "$@"; do
    say "  下载 $nm ← $u"
    if curl -fL --max-time 900 -o "$out.part" "$u" 2>/dev/null && [ -s "$out.part" ]; then mv -f "$out.part" "$out"; break; fi
  done
  if [ ! -s "$out" ]; then say "  [FAIL] $nm 下载失败"; return 1; fi
  if [ "$(sha_of "$out")" != "$sha" ]; then say "  [FAIL] $nm SHA256 不符！已中止，未写 flash。"; return 1; fi
  say "  [OK] $nm ($(wc -c < "$out" | tr -d ' ') 字节，SHA256 校验通过)"
  return 0
}

say ""
say "== 下载 + 校验文件 =="
dl "$BL2" "$BL2_SHA" "$PFG/$BL2" "$PFH/$BL2" || die "BL2 下载/校验失败"
dl "$FIP" "$FIP_SHA" "$PFG/$FIP" "$PFH/$FIP" || die "FIP 下载/校验失败"
dl "$OSI" "$OS_SHA" "$OSG/$OSI" "$OSH/$OSI" || die "OS 下载/校验失败"

if [ "${PF_DRY:-0}" = "1" ]; then say ""; say "[DRY] 仅下载+校验（未写入任何东西）。去掉 PF_DRY=1 才是真执行。"; exit 0; fi

run_task() { # op uid timeout
  local op="$1" uid="${2:-0}" tmo="${3:-600}" resp st code t0
  resp=$(curl -fsS --max-time 20 -H 'Content-Type: application/json' -d "{\"operation\":\"$op\",\"upload_id\":$uid}" "$BASE/api/task" 2>/dev/null) || { say "  [FAIL] 提交任务 $op 失败"; return 1; }
  t0=$(date +%s)
  while :; do
    sleep 1
    resp=$(curl -fsS --max-time 8 "$BASE/api/task" 2>/dev/null) || { [ $(( $(date +%s) - t0 )) -gt "$tmo" ] && break; continue; }
    st=$(echo "$resp" | jget state)
    if [ "$st" = "done" ]; then
      code=$(echo "$resp" | jget code); [ -n "$code" ] || code=0
      if [ "$code" = "0" ]; then say "  [OK] $op 完成"; return 0; fi
      say "  [FAIL] $op 返回错误：$(echo "$resp" | cut -c1-300)"; return 1
    fi
    [ $(( $(date +%s) - t0 )) -gt "$tmo" ] && break
  done
  say "  [FAIL] $op 超时（${tmo}s）"; return 1
}

upload() { # file -> prints upload_id
  local f="$1" url="$BASE/api/upload" resp id
  resp=$(curl -fsS --max-time 600 -X POST -H 'Content-Type: application/octet-stream' --data-binary "@$f" "$url" 2>/dev/null) || return 1
  id=$(echo "$resp" | sed -n 's/.*"upload_id"[[:space:]]*:[[:space:]]*\([0-9][0-9]*\).*/\1/p' | head -1)
  if [ -z "$id" ]; then
    resp=$(curl -fsS --max-time 10 "$BASE/api/task" 2>/dev/null)
    id=$(echo "$resp" | sed -n 's/.*"upload_id"[[:space:]]*:[[:space:]]*\([0-9][0-9]*\).*/\1/p' | head -1)
  fi
  [ -n "$id" ] || return 1
  echo "$id"
}

FAILMSG="⛔ 没有完成！现在千万不要断电/重启：UBI 可能已被清空。请重新运行本脚本，或手动在 Boot Web 把 BL2 + FIP + 固件写齐。"
say ""
say "== [1/5] 重建 UBI =="
run_task ubi-rebuild 0 600 || { say "$FAILMSG"; exit 1; }

say "== [2/5] 写 BL2 =="
uid=$(upload "$W/$BL2") || { say "  [FAIL] 上传 BL2 失败"; say "$FAILMSG"; exit 1; }
run_task flash-bl2 "$uid" 180 || { say "$FAILMSG"; exit 1; }

say "== [3/5] 写 U-Boot FIP (V1.9.1) =="
uid=$(upload "$W/$FIP") || { say "  [FAIL] 上传 FIP 失败"; say "$FAILMSG"; exit 1; }
run_task flash-uboot "$uid" 240 || { say "$FAILMSG"; exit 1; }

say "== [4/5] 写系统固件 (V1.9) =="
uid=$(upload "$W/$OSI") || { say "  [FAIL] 上传 OS 失败"; say "$FAILMSG"; exit 1; }
run_task flash "$uid" 420 || { say "$FAILMSG"; exit 1; }

say "== [5/5] 重启进入 PonForge OS =="
if [ "${PF_NO_REBOOT:-0}" = "1" ]; then say "  PF_NO_REBOOT=1：不自动重启。请在 Boot Web 点「重启」，或拔电重上电。"
else
  curl -sS --max-time 10 -H 'Content-Type: application/json' -d '{"operation":"reset","upload_id":0}' "$BASE/api/task" >/dev/null 2>&1 || true
  say "  已发送重启指令…"
fi
say ""
say "✔ 自救流程已完成：UBI 重建 + BL2 + FIP(V1.9.1) + 系统(V1.9) 全部写入。"
say "  等约 1–2 分钟，浏览器打开 http://$HOST 进入开箱向导；首次登录后请立刻设密码。"
say "  ⚠️ 重建 UBI 会丢 ri/bosa/出厂 MAC：之后可用 Boot Web「按卷写入→出厂数据」写回 mtd6(bosa)/mtd7(ri) 备份。"
exit 0
