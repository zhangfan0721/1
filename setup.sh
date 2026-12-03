#!/usr/bin/env bash
# K70 iOS26 项目 — ABK 自定义配置模块
#
# 用途：在 ABK 编译 Android 内核时注入调试/取证所需的配置项。
# 目的：让 Android 侧能够读取物理内存，用于从 XNU 崩溃后残留的 DRAM 中取证。
#
# 挂载阶段：before_build（正式编译前）
# 环境变量：ABK 提供 $DEFCONFIG / $KERNEL_ROOT / $CONFIG
#
# 设计原则：
#   1. 幂等 —— 重复执行不产生重复行
#   2. 失败要响 —— 关键项没生效就 exit 1，不产出半成品内核
#   3. 只改 defconfig —— 不碰源码树

set -euo pipefail

echo "=============================================="
echo "[k70ios] ABK custom config module"
echo "[k70ios] CONFIG      = ${CONFIG:-<unset>}"
echo "[k70ios] KERNEL_ROOT = ${KERNEL_ROOT:-<unset>}"
echo "[k70ios] DEFCONFIG   = ${DEFCONFIG:-<unset>}"
echo "=============================================="

[ -n "${DEFCONFIG:-}" ] || { echo "[k70ios] FATAL: DEFCONFIG not set"; exit 1; }
[ -f "$DEFCONFIG" ]     || { echo "[k70ios] FATAL: defconfig not found: $DEFCONFIG"; exit 1; }

echo "[k70ios] --- before ---"
grep -E '^CONFIG_(DEVMEM|STRICT_DEVMEM|IO_STRICT_DEVMEM|PROC_KCORE|ARM64_PTDUMP_DEBUGFS|MEMBLOCK_DEBUG)=' "$DEFCONFIG" || echo "  (none of the targets present)"

# set_opt KEY=VALUE —— 幂等写入
set_opt() {
  local item="$1"
  local key="${item%%=*}"
  local val="$item"
  if grep -qE "^${key}=" "$DEFCONFIG"; then
    sed -i "s|^${key}=.*|${val}|" "$DEFCONFIG"
  else
    printf '%s\n' "$val" >> "$DEFCONFIG"
  fi
  echo "[k70ios]   set ${val}"
}

# ---------------------------------------------------------------------------
# 1. 物理内存读取（核心）
#    /dev/mem   —— 直接读物理地址
#    /proc/kcore —— 另一个入口，某些情况下比 /dev/mem 更稳
#    STRICT_DEVMEM 必须关，否则 /dev/mem 只能访问 IO 区，读不到 RAM
# ---------------------------------------------------------------------------
set_opt 'CONFIG_DEVMEM=y'
set_opt 'CONFIG_STRICT_DEVMEM=n'
set_opt 'CONFIG_IO_STRICT_DEVMEM=n'
set_opt 'CONFIG_PROC_KCORE=y'

# ---------------------------------------------------------------------------
# 2. 调试辅助
#    kernel_page_tables  —— 看内核页表映射，确认 VA→PA
#    memblock/reserved   —— 看哪些物理区间被保留，找空闲 page
# ---------------------------------------------------------------------------
set_opt 'CONFIG_DEBUG_FS=y'
set_opt 'CONFIG_ARM64_PTDUMP_DEBUGFS=y'
set_opt 'CONFIG_MEMBLOCK_DEBUG=y'
set_opt 'CONFIG_ARCH_KEEP_MEMBLOCK=y'

echo "[k70ios] --- after ---"
grep -nE '^CONFIG_(DEVMEM|STRICT_DEVMEM|IO_STRICT_DEVMEM|PROC_KCORE|DEBUG_FS|ARM64_PTDUMP_DEBUGFS|MEMBLOCK_DEBUG|ARCH_KEEP_MEMBLOCK)=' "$DEFCONFIG" || true

# ---------------------------------------------------------------------------
# 3. 硬校验：关键项没生效就别编了
# ---------------------------------------------------------------------------
check_on() {
  local key="$1"
  if ! grep -qE "^${key}=y$" "$DEFCONFIG"; then
    echo "[k70ios] FATAL: ${key} is not 'y' after injection"
    exit 1
  fi
}

check_off() {
  local key="$1"
  if grep -qE "^${key}=y$" "$DEFCONFIG"; then
    echo "[k70ios] FATAL: ${key} must not be 'y'"
    exit 1
  fi
}

check_on  CONFIG_DEVMEM
check_on  CONFIG_PROC_KCORE
check_on  CONFIG_DEBUG_FS
check_on  CONFIG_ARCH_KEEP_MEMBLOCK
check_off CONFIG_STRICT_DEVMEM
check_off CONFIG_IO_STRICT_DEVMEM

echo "=============================================="
echo "[k70ios] OK — physical memory access enabled"
echo "[k70ios]   /dev/mem        (read arbitrary PA)"
echo "[k70ios]   /proc/kcore     (alternative entry)"
echo "[k70ios]   /sys/kernel/debug/kernel_page_tables"
echo "[k70ios]   /sys/kernel/debug/memblock/reserved"
echo "=============================================="
