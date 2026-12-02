# Windows 开发笔记（本机，P4-CAN）

基座：`CARyanChan/P4can-universal-noreboot` = 上游 **v3.35.3** + 免重启(`tlssc_norestart.h`) + WiFi 中继 + 抓包页
本 fork：`tanwen101024-oss/P4can-universal-noreboot`（upstream 已加，`git fetch upstream && git merge upstream/main` 跟版）

## 硬件前提（踩错就是砖）

| 项 | 要求 |
|---|---|
| 主控 | ESP32-P4（rev **V3.x = postv3** / V1.x = prev3），**32 MB Flash**，PSRAM |
| 无线 | P4 自身无 WiFi：板上需 ESP32-C6（原厂按 C6 编译）或 C5（须用 xiaowoniu928/p4can-zh-cn 的 C5 适配，否则 abort） |
| 收发器 | 3 × SN65HVD230：拆掉板载 120Ω（CANH–CANL > 1kΩ），RS 脚接 GND（高速模式） |
| 接线 | TWAI0 BODY = GPIO20(TX)/21(RX)，TWAI1 CHASSIS = 22/23，TWAI2 PARTY = 26/27 |

> 16 MB 板**绝对不能**刷这套（分区表 `app5M_fat24M_32MB`），连 bootloader 都起不来。

## 工具链（都在 H:）

| 项 | 值 |
|---|---|
| arduino-cli | `H:\arduino\bin\arduino-cli.exe` v1.6.0 |
| 配置 | `H:\arduino\arduino-cli.yaml`（data/downloads/user 全指 H:） |
| ESP32 core | **3.3.12**（必须；3.3.13 改了 TWAI HAL 符号编不过，4.0.0 未验证） |
| 索引 | 官方 espressif.github.io + jihulab 镜像（大陆下载用 `ghfast.top` 预取 zip 到 `H:\arduino\staging\packages` 再 install） |
| 库 | 不需要额外库（3 路 TWAI 走 IDF 驱动，仓库自带 `p4_twai_driver.c`） |

## 编译

```cmd
build.cmd            :: postv3 (V3.x 硅片) × {en, zh-CN}
build.cmd prev3      :: prev3  (V1.x 硅片) × {en, zh-CN}
set FSZ=16 && build.cmd   :: 16MB 板（本机实际用的板是 16MB！）
```

> **本机板子是 16MB**（不是 32MB）。用 `build-p4.sh` 时带 `FSZ=16`（或 `build.cmd` 前 `set FSZ=16`），
> 分区表换成 `app3M_fat9M_16MB`（双 OTA 槽各 3MB + ffat 9.88MB），产物名带 `.16MB` 标记。
> 32MB 是 upstream 默认；刷 16MB 板只能用 `.16MB` 那套，否则砖。

FQBN（32MB / app5M，注意**不要**用仓库里那个 `Compile-P4-Variants.ps1`，它写的是 upstream 的 `app3M_fat9M_16MB`，与本仓库分区表不一致）：

```
esp32:esp32:esp32p4:ChipVariant=postv3,FlashSize=32M,PartitionScheme=app5M_fat24M_32MB,\
PSRAM=enabled,USBMode=hwcdc,CDCOnBoot=cdc,FlashMode=qio
```

实测（core 3.3.12）：

| 变体 | 程序占用 (上限 4,718,592) | 静态 RAM (上限 327,680) |
|---|---|---|
| postv3 en | 1,573,664 B (33%) | 159,768 B (48%) |
| postv3 zh-CN | 1,578,256 B (33%) | 159,768 B (48%) |
| prev3 en | 1,571,920 B (33%) | 同量级 |
| prev3 zh-CN | 1,576,512 B (33%) | 同量级 |

产物（`Final-Build/`）：

- `*.OTA.<REV>.bin` — 网页 OTA 用（~1.54MB，只写 app 分区）
- `*.FULLFLASH.<REV>.merged.bin` — 32MB 整片（首次刷写 / 救砖）

## 刷写

```cmd
:: 1) 先确认板子和芯片（必须显示 32MB / ESP32-P4 rev v3.x 或 v1.x）
H:\arduino\data\packages\esp32\tools\esptool_py\5.3.1\esptool.exe --chip esp32p4 -p COM5 flash_id

:: 2) 整片刷（首次）
H:\arduino\data\packages\esp32\tools\esptool_py\5.3.1\esptool.exe --chip esp32p4 -p COM5 -b 460800 ^
  --before default_reset --after hard_reset write_flash --flash_mode qio --flash_size 32MB ^
  0x0 Final-Build\P4-CAN-Universal.zh-CN.FULLFLASH.REV3.X.merged.bin
```

上电后连它的 AP → `http://192.168.4.1` 看面板。

## 免重启（0x331）注意

- 刷完必须**手动**在面板【设置】里打开 **0x331 / TLSSC** 开关，否则免重启逻辑不工作
- 原理：缓存真帧 → 改 `byte0 = (orig & 0xC0) | 0x1B` → 车机上电/唤醒/`0x331` 静默 >15s 后，60s 窗口内 10Hz 补发（≤600 帧），车自己发回新帧立即停
- 它解决的是「被封车辆 + TLSSC 恢复」时每轮上电车机自动重启一次的问题

## 本机新增的安全门（2026-12 自加，**未上车验证**）

### 1. OTA 安装检测 → 全站 TX 暂停
- `ota_detect_pure.h`（纯状态机，可主机单测）+ `can_core.h`（`canOtaInProgress()` 并入 `setCanTxAdministrativeHold`）+ `can_runtime.h`（三条 RX 路径喂 `otaDetectObserve`）
- 监听 `0x318` byte6：`raw==2` 且 byte6 与前帧**完全相同**才计数，连续 3 帧 latch → 停所有应用 TX；连续 6 帧其它值释放
- 去抖要点（照 flipper #183）：`raw==1` 是误报源；新车上 byte6 是滚动计数器（按 2 步进、始终奇），只匹配单值会卡死，必须比对"与前帧完全一致"
- `0x318` 具体在哪条总线未实车确认 → observer 挂在三条 RX 路径上，幂等、开销可忽略

### 2. AP-First 门（opt-in，默认关）
- `fsd_settings.h`：`fsdSettingsApFirst`（持久化 bit `0x200`）；开启后 FSD `0x3FD` MUX0 注入推迟到 `DAS_autopilotState` 进入 AP 且新鲜之后
- 目的：缓解 2026.14+ 的 preflight（检测到注入激活就阻止 AP 进入）
- **只接进了 FSD 可视化这一路**，TLSSC(bit38/39) 与 R79(mux1) 尚未接入——语义更微妙，等实车抓帧确认 AP 状态编码后再扩
- 待办：板子到货后 (a) 台架注入 `0x318`(byte6=2) 看 hold 是否置位；(b) 抓 `0x399`/`0x39B` 核对 AP 状态编码

## 其它可参考的仓库

| 仓库 | 用途 |
|---|---|
| `06066060606060/P4can-universal-unlock` | 官方上游 v3.35.3（无免重启），干净基线 |
| `VictorHall6055/P4can-universal-noreboot-plus` | 3.35.3.6：喇叭切远光、灯光、WiFi 中继+DNS 过滤、P4+C5/C6 双支持 |
| `baicyber/P4can-No-Reboot` | 免重启原始出处（闭源 bin，仅 32MB 微雪 P4-C6 rev3.2） |
| `sandey2024/P4can-unlock-more` | 微雪 P4 3×TWAI，141 项「更多功能」（多数未验证，B/C 级不可信） |
| `xiaowoniu928/p4can-zh-cn` | **P4+C5 板必看**（上游按 C6 编译，C5 上 abort） |
| `fengbihe/P4-CAN-nowifi` | 无 C6/C5、2MB Flash 的低功耗改法 |
| `Kaiser-DMr/p4can-companion` | 原生 iOS/macOS 控制台（SwiftUI） |
| `guanw666/P4can-universal-unlock-study` | 双语源码精读教材 |
