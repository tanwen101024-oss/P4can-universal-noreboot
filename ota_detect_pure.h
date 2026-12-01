#pragma once
#include <stdint.h>

// OTA 安装检测（0x318 GTW_carState）——纯逻辑，可在主机上单测。
//
// GTW_updateInProgress = 0x318 byte6 bits[1:0]；raw==2 表示"正在安装"，
// 此期间所有应用 TX 都应暂停，否则会干扰车机刷写。
// 关键去抖（源自 flipper-tesla-fsd fsd_ota.h，经 #183 修正）：
//   - raw==1 是误报源，只有 raw==2 才触发
//   - 新车上 byte6 是滚动计数器（按 2 步进、始终为奇），单帧匹配会因丢帧
//     卡死；因此要求 byte6 与上一帧完全相同才算"真实标志稳定"
//   - 连续 ASSERT 帧 latch 成立，连续 CLEAR 帧才释放
//
// 注意：0x318 的 byte6 也可能被 DLC<7 截断，调用方需先校验 dlc。

struct OtaDetectPure {
  bool    hold;
  uint8_t assertCount;
  uint8_t clearCount;
  bool    lastValid;
  uint8_t lastByte6;
};

static constexpr uint8_t OTA_DETECT_RAW_MASK        = 0x03u;
static constexpr uint8_t OTA_DETECT_RAW_INSTALLING  = 2u;
static constexpr uint8_t OTA_DETECT_ASSERT_FRAMES   = 3u;
static constexpr uint8_t OTA_DETECT_CLEAR_FRAMES    = 6u;

// 喂入一帧 0x318 的 byte6。返回 true 表示 hold 状态发生跳变（0->1 或 1->0）。
static inline bool otaDetectObservePure(OtaDetectPure &s, uint8_t byte6) {
  const uint8_t raw = byte6 & OTA_DETECT_RAW_MASK;
  const bool repeat = s.lastValid && byte6 == s.lastByte6;
  bool changed = false;
  if (raw == OTA_DETECT_RAW_INSTALLING && repeat) {
    if (s.assertCount < 255u) s.assertCount++;
    s.clearCount = 0u;
    if (s.assertCount >= OTA_DETECT_ASSERT_FRAMES && !s.hold) {
      s.hold = true;
      changed = true;
    }
  } else {
    if (s.clearCount < 255u) s.clearCount++;
    s.assertCount = 0u;
    if (s.clearCount >= OTA_DETECT_CLEAR_FRAMES && s.hold) {
      s.hold = false;
      changed = true;
    }
  }
  s.lastByte6 = byte6;
  s.lastValid = true;
  return changed;
}
