#!/usr/bin/env bash
# 编译 P4-CAN Universal (noreboot) 固件：32MB Flash / app5M 分区。
# 用法: ./build-p4.sh [postv3|prev3]     默认 postv3（V3.x 硅片），prev3 用于 V1.x
set -euo pipefail

VARIANT="${1:-postv3}"
case "$VARIANT" in
  postv3) REV="REV3.X" ;;
  prev3)  REV="REV1.X" ;;
  *) echo "usage: $0 [postv3|prev3]" >&2; exit 2 ;;
esac

CLI="${ARDUINO_CLI:-arduino-cli}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# arduino-cli / python 是原生 Windows 程序，MSYS 的 /h/... 路径不会被转换，必须用 H:/... 形式
WIN="$(cygpath -m "$ROOT")"
OUT="$WIN/Final-Build"
# FSZ=32 (默认, app5M_fat24M_32MB) 或 FSZ=16 (16MB 板, app3M_fat9M_16MB)
if [ "${FSZ:-32}" = "16" ]; then
  FSTAG=".16MB"
  OPTS="FlashSize=16M,PartitionScheme=app3M_fat9M_16MB,PSRAM=enabled,USBMode=hwcdc,CDCOnBoot=cdc,FlashMode=qio"
else
  FSTAG=".32MB"
  OPTS="FlashSize=32M,PartitionScheme=app5M_fat24M_32MB,PSRAM=enabled,USBMode=hwcdc,CDCOnBoot=cdc,FlashMode=qio"
fi
FQBN="esp32:esp32:esp32p4:ChipVariant=$VARIANT,$OPTS"

mkdir -p "$OUT"
echo "== chip variant: $VARIANT ($REV) =="
echo "== fqbn: $FQBN =="

build_one() {
  local lang="$1" sketch="$2" suffix="$3"
  local bp="$OUT/build-$lang-$VARIANT" fw="$OUT/fw-$lang-$VARIANT"
  echo "== [$lang] compile =="
  "$CLI" compile -b "$FQBN" --build-path "$bp" --output-dir "$fw" "$sketch"
  local otabin merged
  otabin=$(ls "$fw"/*.ino.bin | head -1)
  merged=$(ls "$fw"/*.ino.merged.bin | head -1)
  cp "$otabin" "$OUT/P4-CAN-Universal$suffix.OTA.$REV$FSTAG.bin"
  cp "$merged" "$OUT/P4-CAN-Universal$suffix.FULLFLASH.$REV$FSTAG.merged.bin"
  echo "   -> P4-CAN-Universal$suffix.OTA.$REV$FSTAG.bin"
}

build_one en "$WIN" ""
SKETCH_ZH=$(python3 "$WIN/tools/prepare_chinese_build.py" --project "$WIN" \
  --destination "$OUT/work-zh-$VARIANT" --output-root "$OUT" | tail -1)
build_one zh "$SKETCH_ZH" ".zh-CN"

echo
echo "产物:"
ls -la "$OUT"/*.bin
