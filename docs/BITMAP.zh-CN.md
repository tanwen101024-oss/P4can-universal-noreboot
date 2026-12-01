# Tesla CAN 位映射对照表（P4-CAN 本地参考）

> 来源：`hypery11/flipper-tesla-fsd`（GPL-3.0）的 `README.md`、`fsd_logic/fsd_handler.c`、`HARDWARE.md`，
> 与本地 `P4can-universal-noreboot` 代码逐条核对。
> 用途：改功能时查"这个位到底是什么"，避免黑盒试错。
>
> **位编号规则**：`bit N = byte[N>>3] 的第 (N&7) 位`（小端、LSB-first）。
> 例：`bit47 = byte5 bit7`，`bit38 = byte4 bit6`。

---

## A. `0x3FD` UI_autopilotControl（CHASSIS / Party）

### mux0（`buffer[0] & 0x07 == 0`）

| 位 | 字段 | 含义 | 我们的实现 | 状态 |
|---|---|---|---|---|
| 38 | `UI_trafficLightAndStopSignControl`（推断名） | **TLSSC 显式使能**，与 `0x331` 改写配对才可靠 | `vehicle_logic.h:3907` 段（bit38/39 组合） | ✅ 已实现 |
| 39 | `UI_fsdContinueOnGreenWithCIPV` | **跟车过绿灯**无需拨杆确认 | 同上一段，与 38 一起置位 | ✅ 已实现（绑定 TLSSC） |
| 46 | `UI_enableFullSelfDriving` | **FSD 可视化主开关**（非订阅授权） | `fsd_settings.h` / `FSD_SETTINGS.md` | ✅ 已实现（实验，会 block AP） |
| 49–50 | FSD 速度档位 | 车自己的 profile，默认透传 | 未改（推荐保持透传） | — |
| byte3 `>>1 &0x3F` − 30 | 跟车距离原始值 | ×5 得到车速偏移百分比（0–100） | 未改 | — |

### mux1（`== 1`）

| 位 | 字段 | 含义 | 我们的实现 | 状态 |
|---|---|---|---|---|
| 18 | R79 相关（社区称"模式 1 仅智能召唤"） | 面板选项：STOCK / FORCE_0 | `r79_fixed_policy_pure.h`（`R79_BIT18_*`） | ✅ 已实现（默认 STOCK） |
| 19 | **EU AP restriction** | 欧盟 AP 限制位，解锁要**清 0** | `vehicle_logic.h:17` 注释"bit19 固定 0" | ⚠️ 语义已明确：这是 EU 限制位，对中国车无意义 |
| 40–42 | `UI_apmv3Branch` | AP 分支/层级（Live/Stage/Dev/Stage2/EAP/Demo） | 未实现 | 可选，实验性、非持久 |
| 45 | `UI_showLaneGraph` | 车道可视化（非 FSD 层级也显示） | 未实现 | 可选 |
| 46 | `UI_enhancedAutopilot` | EAP 使能位 | 未实现 | 需订阅，不建议 |
| 47 | **`UI_summonEnable` 召唤开关** | Summon 使能（EU 解锁组合：清 19 + 置 47） | 仅 R79 固定策略里置 1 | ⚠️ 中国区法规不开放，无实际意义 |
| 48 | `UI_enableCabinCameraTelemetry` | 座舱摄像头遥测 | 未改 | 可关（隐私，见备注） |
| 50 | `UI_autopilotTelemetryInChina` | **中国区 AP 遥测上传开关** | 未改 | 值得研究（合规相关） |

### mux2（`== 2`）

| 位 | 字段 | 含义 | 状态 |
|---|---|---|---|
| 6–13 | FSD 最大车速偏移 | 车自己管理，建议透传 | — |
| 60–62 | 速度档位（Chill/Normal/Hurry） | 透传 | — |

---

## B. `0x3F8` UI_driverAssistControl（VH / Vehicle）

| 位 | 字段 | 含义 | 我们的实现 |
|---|---|---|---|
| 5 | `UI_dasDeveloper` | 开发者模式标志 | 未实现（有风险，不建议） |
| 13 / 48 / 49 | 导航 FSD 路线 | 基于导航的 FSD 路由（EU 区域） | 未实现 |
| 41 | **`UI_drivingSide` = RHD** | 右舵覆盖 | 未实现（中国左舵，无意义） |

> 我们代码里 `0x3F8` 主要用作 ULC 拨杆确认输入（`can_research_capture_pure.h:12`）和 VH overlay，与 FSD 位无关。

---

## C. `0x3C2`（HW4 滚轮手势）

| 位 | 字段 | 含义 |
|---|---|---|
| 12–13 | `swcRightPressed` | 右滚轮按压状态 |
| 24–29 | `swcRightScrollTicks` | 右滚轮滚动计数 |

flipper 用它做 **ScrollPress AP**（250ms 按 → 150ms 滚 → 250ms 按 → 滚），是 2026.14.x preflight 的旁路手段；**HW4 专用**，HW3 上有人报告导致紧急制动，他们已禁用。
我们目前只在 `automatic_shift/` 里把 `0x3C2` 当换挡提示信号源（`gear_hint_v12_*`），没有手势注入。

---

## D. `0x331` DAS_autopilotConfig（CHASSIS / VH）

| 位/字节 | 含义 | 我们的实现 |
|---|---|---|
| `byte0 = (orig & 0xC0) \| 0x1B` | TLSSC 解锁补丁（保高 2 位，低 6 位强制解锁值） | `tlssc_norestart.h:8` 起 |
| 整体 | `DAS_autopilot` = SELF_DRIVING | `service_settings.h:26`（写 0x331 的入口） |
| **时序** | 车机在启动时**只锁存一次** → 必须抢在启动前/唤醒后 60s 窗口内 10Hz 补发 | `tlssc_norestart.h`（我们的方案**不重启 MCU**；flipper 的 TLSSC Restore **会**触发 MCU 重启） |

---

## E. `0x7FF` GTW_carConfig（网关车型配置，8 个 mux）

| mux | 含义 |
|---|---|
| 2 | **`GTW_autopilot` 层级**（NONE / HIGHWAY / ENHANCED / SELF_DRIVING / BASIC） |
| 其他 | 车型硬件配置（HW 版本判断、性能包、区域参数等） |

flipper 的做法：先把 8 个 mux 的正常广播录下来（快照），网关一旦发出被改过的帧就**实时重放健康帧**。
**他们自己承认**：这只是"广播层掩码"，不改 NVRAM、不改服务器侧记录，**不能防封禁**（原名 Ban Shield，v2.15 已改名 GTW Config Replay）。

---

## F. 其他总线帧（我们已在用的）

| 帧 | 用途 | 我们的位置 |
|---|---|---|
| `0x370` EPAS3P | NAG 力矩回显（计数器 +1） | `can_core.h:851`（`nagRxTargetId`） |
| `0x399` | DAS 状态 / ISA 提示音（HW4） | `can_core.h:852`（`nagRxApStateId`） |
| `0x334` UI_powertrainControl | 踏板映射（Off/Chill/Standard/Performance） | `vehicle_logic.h:492`（`UI_POWERTRAIN_ID`） |
| `0x082` UI_tripPlanning | 电池预热触发 | `preheat_pure.h` |
| `0x292` / `0x33A` | BMS 电压/电流/SoC/温度 | 未接入（可作诊断面板） |
| `0x257` | 车速（仪表/性能计时可用） | `automatic_shift/gear_hint_v12_*` |
| `0x318` | **OTA 状态检测**（升级中停注入） | ❌ **我们没实现，建议补** |
| `0x313` UI_trackModeSettings | Track Mode（需 `GTW_performancePackage = PERFORMANCE`） | 未实现，**对普通双电机无效，别做** |
| `0x39B` | `DAS_autopilotState`（AP 是否已进入） | 少量引用（`can_core.h`），**AP-First 需要它** |

---

## G. 时序 / 互斥经验（每条都能省一次上车白测）

| 场景 | 教训 | 对我们的动作 |
|---|---|---|
| **2026.14+ preflight** | 检测到 CAN 注入就阻止 AP/TACC 进入；注入必须在 AP 进入后（AP-First） | ⚠️ 待确认我们是否已有等效机制；若无，需监听 `0x39B` 后延迟注入 |
| **OTA 期间** | `0x318` 报"安装中"时必须停 TX，否则刷机冲突 | ❌ 建议补 |
| **自动泊车中** | 车在跑 in-car Autopark 时全部停 TX，结束再恢复 | 我们上游自己标注"FSD 可视化会 block AP 并有自动泊车报错"，同源问题 |
| **TLSSC 配对** | `0x331` 改写 + `0x3FD` mux0 bit38 同时开才可靠（单开在部分固件不生效） | ✅ 我们两者都有，需验证组合 |
| **HW 检测** | `0x398` GTW_carConfig 判 HW3/HW4；`0x398` 不在总线上时用 `0x39B/0x399/0x3FD/0x3EE` 兜底 | 我们按 profile 走，未做 HW 自动识别 |
| **NAG 必须接 Party** | `0x370` 在 Party（或 Chassis，因线束而异）；接 Vehicle(9/10) 收不到 → "nag killer 没反应" 的常见原因 | ✅ 我们三路全接，但仍要按实车核对哪路有 0x370 |

---

## H. 接线（Model 3/Y，2024 老款 Y 适用）

**X179（推荐，2021+ 3/Y，位于后排中央扶手后饰板内）**
| X179 引脚 | 总线 |
|---|---|
| 2 / 3 | Party CAN |
| 9 / 10 | Vehicle CAN |
| 13 / 14 | Chassis CAN（绿色线） |
| 1 | +12V（供电） |
| 20 | GND |

> ⚠️ **引脚→总线映射不跨年款固定**，至少存在 4 种配置。以实车线束图为准
> （Tesla Electrical Reference），或看 **Service Mode → CAN Port** 页（部分车需 Service+ 才显示）。

**OBD-II**：2020–2024 年 4 月的 Model Y **有** OBD 口（但位置在后排中控区域，需 Tesla 专用转接）；
**16 脚 = 常电 +12V**（锁车也有电，可直接给板子供电）。
2024 年 4 月后的 Juniper / 新 Highland 已改 **DoIP（以太网）**，**不能**插 CAN 诊断设备。

---

## I. 明确无效 / 别做

| 项 | 原因 |
|---|---|
| Track Mode（`0x313`） | 需 `GTW_performancePackage = PERFORMANCE`；普通双电机无效 |
| Accel Mode（`0x334` 踏板映射） | 反编译显示 Standard/Performance 踏板映射处理相同，实际由 GTW 配置决定 |
| 免订阅开 FSD | flipper README 原文：`the vehicle still needs a valid FSD entitlement from Tesla`；2026.14+ preflight + off-CAN 区域锁双重阻挡 |
| Summon EU Unlock（清 19 + 置 47） | 仅欧盟区域限制；中国法规不开放智能召唤 |
| 单路注入做 NAG | 必须 Party；接错总线等于什么都没做 |

---

## J. 风险

- **VIN 级封禁**（2026-04 起）：静默移除 TLSSC 开关，不通知、不随账号或重订阅恢复。任何 0x331/0x7FF 类注入都有触发可能。
- flipper 作者自评：**没有任何"防封禁"功能被证实有效**（6 周部署无案例）。

---

*本文档为研究/台架参考，位定义来自公开 GPL-3.0 仓库，实车行为仍需逐项验证。*
