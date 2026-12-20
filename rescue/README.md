# PonForge 系统内自救脚本（V1.9.1）

用于 **原厂→PonForge 首次迁移后刷了 V1.9、还没重启、SSH 还能进** 的 Nokia XG-040G-MD。
一条命令（在路由器上以 root 运行）：

```sh
wget -qO- https://gitee.com/th-one/ponforge-os/raw/main/rescue/ponforge-v1.9.1-rescue.sh | sh
```

（国际源：`curl -fsSL https://raw.githubusercontent.com/keunlo/ponforge-os/main/rescue/ponforge-v1.9.1-rescue.sh | sh`）

脚本会：
1. 备份诊断信息与配置到 `/tmp/pf-rescue-*`（先别重启，先拷出）；
2. 清启动闸门 `oc_pending`（避免“重启又进 web recovery”）；
3. 下载并升级 U-Boot FIP 到 V1.9.1（只写 UBI `fip` 卷、逐字节回读校验；不动系统/配置）；
4. 检查 BL2/UBI 卷；全部通过才提示可重启，否则给出 Web U-Boot / TTL 下一步。

演练：`PF_DRY=1 wget -qO- URL | sh`（只检查备份）；不升级 FIP：`PF_NO_FIP=1`；自动重启：`PF_REBOOT=1`。
❌ 不适用于：还没迁移的原厂/tcboot 布局、已重启进不了系统的机器（走 Web U-Boot / TTL 救砖）、复旦微 NAND（脚本会停手并提示）。

详见 docs/10_救砖指南.md。
## 二、Web U-Boot 还能进 → 电脑端一键自救

系统进不去，但能打开 `http://192.168.1.1`（Web U-Boot：上电后约 0.5 秒按住 Reset，或自动恢复页/灯流水）。在**电脑**上跑：

**Windows（PowerShell）**
```powershell
powershell -NoProfile -ExecutionPolicy Bypass -Command "iwr -UseBasicParsing 'https://gitee.com/th-one/ponforge-os/raw/main/rescue/ponforge-v1.9.1-web-rescue.ps1' -OutFile \"$env:TEMP\pf-web-rescue.ps1\"; & \"$env:TEMP\pf-web-rescue.ps1\""
```

**Linux / macOS / WSL**
```sh
curl -fsSL https://gitee.com/th-one/ponforge-os/raw/main/rescue/ponforge-v1.9.1-web-rescue.sh | bash
```

脚本会自动：检查 Web U-Boot → 下载并校验 BL2 + FIP(V1.9.1) + OS(V1.9) → 重建 UBI → 写 BL2 → 写 FIP → 写固件 → 重启；任一步失败会提示“别重启”并给下一步。
可选参数：`-Dry` / `PF_DRY=1`（只下载校验不写入）、`-NoReboot` / `PF_NO_REBOOT=1`。
⚠️ 重建 UBI 会清空配置/ri/bosa/出厂 MAC；先备份。需要 Web U-Boot 带 lwIP API（PonForge Boot V1.9/V1.9.1；很老的 Boot 若打不开 `/api/device` 请改用页面手动「UBI 操作 + 写三件套」）。