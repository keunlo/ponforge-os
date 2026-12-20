#!/bin/sh
# PonForge V1.9.1 · 系统内自救脚本（V1.9 原厂迁移后「已刷入、还没重启」的机器专用）
#
# 用法（在路由器上 root 执行，一条命令）：
#   wget -qO- https://gitee.com/th-one/ponforge-os/raw/main/rescue/ponforge-v1.9.1-rescue.sh | sh
#   （国际源：curl -fsSL https://raw.githubusercontent.com/keunlo/ponforge-os/main/rescue/ponforge-v1.9.1-rescue.sh | sh）
#
# 它做什么：
#   1) 检查确实是 UBI 布局的 PonForge OS（mtd1=bl2、mtd2=ubi）并做备份（/tmp/pf-rescue-*）
#   2) 清理启动闸门（oc_pending/oc_stage），避免“重启又进恢复页”的循环
#   3) 下载并升级 U-Boot FIP 到 V1.9.1（只写 UBI 的 fip 卷，逐字节回读校验；不动系统/配置）
#   4) 检查 BL2 和 UBI 卷是否齐全，给出下一步（正常→可直接重启；缺 BL2→进 Web U-Boot 补写三件套）
#
# 可选环境变量：
#   PF_DRY=1        只检查与备份，不下载/不写 FIP（演练）
#   PF_NO_FIP=1     不升级 FIP（只清闸门 + 检查）
#   PF_REBOOT=1     全部通过后自动 reboot
#   PF_ALLOW_FUDAN=1 允许在复旦微 NAND 上继续（默认遇到复旦微就停手，避免再出事故）

set -u
GOOD_FIP_SHA="d798aea3c9e470e684ba3838a650150cd572a35081cdb6e678ae1a46d6948fca"
FIP_NAME="PonForge-V1.9.1-bl31-uboot.fip"
FIP_GITEE="https://gitee.com/th-one/ponforge-boot/releases/download/v1.9.1/$FIP_NAME"
FIP_GITHUB="https://github.com/keunlo/ponforge-boot/releases/download/v1.9.1/$FIP_NAME"
DEFAULT_BOOTCMD='if test "${oc_pending}" = "1"; then setenv oc_pending 0; saveenv; echo "### previous boot did not confirm -> web recovery ###"; run web_uboot_boot_forever; fi; setenv oc_pending 1; saveenv; run check_buttons; run boot_ubi'
FAIL=0

say() { echo "$*"; }
hr() { echo "------------------------------------------------------------"; }

hr
say "PonForge V1.9.1 系统内自救脚本  `date`"
say "适用：原厂→PonForge 首次迁移后刷了 V1.9、还没重启、现在 SSH 还能进的机器"
hr

[ "$(id -u 2>/dev/null || echo 1)" = "0" ] || { say "[STOP] 请用 root 执行（SSH 登录 root@192.168.1.1）"; exit 1; }

# ---- 0. 备份 + 诊断 ----
BK="/tmp/pf-rescue-$(date +%Y%m%d-%H%M%S)"
mkdir -p "$BK"
cat /proc/mtd > "$BK/proc_mtd.txt" 2>&1
ubinfo -a > "$BK/ubinfo.txt" 2>&1
fw_printenv > "$BK/uboot_env.txt" 2>&1
dmesg 2>/dev/null | grep -iE 'nand|spi' > "$BK/dmesg_nand.txt" 2>&1
sysupgrade -b "$BK/config-backup.tar.gz" >/dev/null 2>&1 || true
say "[备份] 已保存到 $BK （含 proc_mtd / ubinfo / uboot_env / dmesg_nand / config 备份）"
say "       可下到电脑：scp -O root@192.168.1.1:$BK/* .   （或 Flash → 备份与恢复）"
say ""

# ---- 1. 基本前提：UBI 布局 ----
if ! grep -q '"bl2"' /proc/mtd 2>/dev/null || ! grep -q '"ubi"' /proc/mtd 2>/dev/null; then
  say "[STOP] 当前不是 PonForge 的 UBI 布局（/proc/mtd 没看到 bl2 + ubi）。"
  say "       本脚本只用于已经 UBI 布局、只是“还没重启”的机器；"
  say "       还是原厂/ tcboot 布局 → 请按 docs/10_救砖指南 §2.5 用 TTL 首次迁移，别跑本脚本。"
  exit 1
fi
if [ ! -x /usr/sbin/ponforge-update ]; then
  say "[STOP] 没找到 /usr/sbin/ponforge-update，这不是 PonForge OS？只做检查，不修复。"
  FAIL=1
fi
BOARD=$(cat /tmp/sysinfo/board_name 2>/dev/null | tr -d '\r\n')
MODEL=$(cat /tmp/sysinfo/model 2>/dev/null | tr -d '\r\n')
DIST=$(grep -m1 '^DISTRIB_DESCRIPTION=' /etc/openwrt_release 2>/dev/null)
say "[设备] $MODEL ($BOARD) · $DIST"

# ---- 2. NAND 型号检查（复旦微先停手）----
NANDLINE=$(grep -iE 'spi.?nand.*(found|Fudan|SkyHigh)|FudanMicro|FM25G02' "$BK/dmesg_nand.txt" | head -1)
say "[NAND] ${NANDLINE:-（dmesg 没读到 NAND 行，请人工确认）}"
if echo "$NANDLINE" | grep -qi 'fudan\|fm25'; then
  say ""
  say "[STOP] 检测到 复旦微 NAND！UBI 布局 + 复旦微 的兼容性我们还没有实机验证，"
  say "       请不要重启、不要再写闪存；把 $BK 里的文件和串口/日志发到 QQ 群 278338957。"
  say "       （确实要继续可加 PF_ALLOW_FUDAN=1，但风险自负）"
  [ "${PF_ALLOW_FUDAN:-0}" = "1" ] || exit 2
fi

# ---- 3. 启动闸门 ----
say ""
say "== 修复启动闸门（oc_pending 等） =="
fw_setenv oc_pending 0 2>/dev/null || { say "[WARN] fw_setenv oc_pending 0 失败"; FAIL=1; }
fw_setenv oc_stage idle 2>/dev/null
case "$(fw_printenv -n oc_state 2>/dev/null)" in saved|failed|"") : ;; *) fw_setenv oc_state saved 2>/dev/null ;; esac
BC=$(fw_printenv -n bootcmd 2>/dev/null)
case "$BC" in
  *boot_ubi*) say "  bootcmd 正常（含 oc_pending 闸门 + boot_ubi）" ;;
  *) say "  [WARN] bootcmd 不含 boot_ubi，恢复为默认闸门启动命令"
     fw_setenv bootcmd "$DEFAULT_BOOTCMD" 2>/dev/null || { say "  恢复 bootcmd 失败"; FAIL=1; } ;;
esac
say "  oc_pending = $(fw_printenv -n oc_pending 2>/dev/null)  （应为 0）"

# ---- 4. U-Boot FIP → V1.9.1（运行态，仅写 fip 卷，回读校验）----
say ""
say "== 升级 U-Boot FIP 到 V1.9.1（只写 UBI fip 卷，不动系统/配置） =="
FIP_OK=0
case "$BOARD" in
  nokia,xg-040g-md-ubi) : ;;
  *) say "  [SKIP] 本脚本目前只为 Nokia XG-040G-MD (nokia,xg-040g-md-ubi) 自动升级 FIP；其它机型跳过 FIP。"; FIP_OK=1 ;;
esac
if [ "$BOARD" = "nokia,xg-040g-md-ubi" ]; then
  if [ "${PF_DRY:-0}" = "1" ]; then
    say "  [DRY] 跳过下载与写 FIP（PF_DRY=1 演练）"; FIP_OK=1
  elif [ "${PF_NO_FIP:-0}" = "1" ]; then
    say "  [SKIP] PF_NO_FIP=1，不升级 FIP"; FIP_OK=1
  else
    TMPF="/tmp/ponforge-fip.bin"
    rm -f "$TMPF"
    dlok=0
    if command -v curl >/dev/null 2>&1; then
      curl -fsSL --max-time 180 -o "$TMPF" "$FIP_GITEE" 2>/dev/null && dlok=1
      [ "$dlok" = "1" ] || { say "  国内源下载失败，试 GitHub…"; curl -fsSL --max-time 180 -o "$TMPF" "$FIP_GITHUB" 2>/dev/null && dlok=1; }
    else
      wget -q -T 180 -O "$TMPF" "$FIP_GITEE" 2>/dev/null && dlok=1
      [ "$dlok" = "1" ] || { say "  国内源下载失败，试 GitHub…"; wget -q -T 180 -O "$TMPF" "$FIP_GITHUB" 2>/dev/null && dlok=1; }
    fi
    if [ "$dlok" != "1" ] || [ ! -s "$TMPF" ]; then
      say "  [FAIL] 下载 FIP 失败（Gitee/GitHub 都不通）。可以手动把 $FIP_NAME 传到 /tmp/ponforge-fip.bin 再跑本脚本。"
      FAIL=1
    else
      got=$(sha256sum "$TMPF" | awk '{print $1}')
      if [ "$got" != "$GOOD_FIP_SHA" ]; then
        say "  [FAIL] FIP SHA256 不符！期望 $GOOD_FIP_SHA 实际 $got —— 文件不对，已中止，未写 flash。"
        rm -f "$TMPF"; FAIL=1
      else
        say "  FIP 下载完成，SHA256 校验通过（$got）"
        out=$(/usr/sbin/ponforge-update fip_flash 2>&1); rc=$?
        say "$out" | sed 's/^/    /'
        if [ "$rc" = "0" ] && echo "$out" | grep -q '^OK U-Boot (FIP)'; then
          say "  [OK] FIP 已写入 fip 卷并回读校验一致，下次重启生效。"; FIP_OK=1
        else
          say "  [FAIL] FIP 写入/校验失败。请勿重启，先把日志发群里！"; FAIL=1
        fi
      fi
    fi
  fi
fi

# ---- 5. BL2 + UBI 卷检查 ----
say ""
say "== 检查 BL2 与 UBI 卷 =="
BL2_OK=0
if [ -e /dev/mtd1 ]; then
  VERS=$(dd if=/dev/mtd1 bs=1 skip=2048 count=16384 2>/dev/null | strings 2>/dev/null | grep -m1 'an7581-bl2')
  H=$(dd if=/dev/mtd1 bs=1 skip=2048 count=8 2>/dev/null | hexdump -v -e '8/1 "%02x"' 2>/dev/null)
  if [ -n "$VERS" ]; then
    say "  BL2: 正常（$VERS）"; BL2_OK=1
  elif [ -n "$H" ] && [ "$H" != "ffffffffffffffff" ]; then
    say "  BL2: 有数据（$H...）但没识别到版本串——建议进 Web U-Boot 再写一次 BL2"; BL2_OK=1
  else
    say "  [WARN] BL2 区看起来是空的（偏移 0x800 是 FF）！"; BL2_OK=0
  fi
else
  say "  [WARN] /dev/mtd1 不存在"; BL2_OK=0
fi

UB=$(cat "$BK/ubinfo.txt" 2>/dev/null)
for v in fip fit rootfs_data ubootenv bosa ri; do
  if echo "$UB" | grep -q "Name: *$v"; then :; else say "  [WARN] UBI 卷缺失：$v"; fi
done
FIPDATA=$(ubinfo -d 0 -N fip 2>/dev/null | grep -i 'Data bytes' | head -1)
say "  fip 卷：${FIPDATA:-（读不到）}"

# ---- 6. 结论 ----
say ""
hr
if [ "$FAIL" = "0" ] && [ "$BL2_OK" = "1" ]; then
  say "✔ 自救完成："
  say "   · 启动闸门已清（oc_pending=0）"
  if [ "${PF_DRY:-0}" = "1" ] || [ "${PF_NO_FIP:-0}" = "1" ]; then
    say "   · FIP 未写（演练/跳过）"
  else
    say "   · U-Boot FIP 已升级到 V1.9.1 并逐字节回读校验通过"
  fi
  say "   · BL2 区有正常预加载器数据"
  say ""
  say "下一步：直接重启即可 → 输入 reboot （约 1–2 分钟回到 http://192.168.1.1）。"
  say "如想再稳一点：重启前先确认备份目录 $BK 已拷出。"
  if [ "${PF_REBOOT:-0}" = "1" ]; then
    say "PF_REBOOT=1 → 3 秒后自动重启…"; sleep 3; reboot
  fi
else
  say "⚠ 自动步骤未全部通过（FAIL=$FAIL BL2_OK=$BL2_OK）。先别重启！"
  say "下一步（不用 TTL）："
  say "  1) PonForge Flash V1.9.1 → 诊断 →「一键重启进 U-Boot」（或 SSH: /usr/sbin/ponforge-update enter_uboot）"
  say "  2) 浏览器 http://192.168.1.1 → 重建 UBI → 写 BL2 → 写 U-Boot(FIP) → 写系统固件（PonForge-V1.9-xg040g-sysupgrade.itb）→ 回读通过后再重启"
  say "     文件：Boot 发布里的 PonForge-V1.9.1-bl31-uboot.fip + PonForge-V1.9.1-nokia-xg-040g-md-bl2-preloader.bin；OS：PonForge-V1.9-xg040g-sysupgrade.itb"
  say "  3) 或者直接用 Flash V1.9.1 的「TTL 串口救砖（X 模式）」勾「首次迁移」重做一遍（需 USB-TTL）"
  say "  4) 把备份目录 $BK 和上面的输出发 QQ 群 278338957 / 发给我"
fi
hr
exit "$FAIL"
