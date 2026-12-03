# k70-ios26-kconfig

Redmi K70 (vermeer / SM8550) 的 ABK 自定义内核配置模块。

## 用途

在 ABK 编译 Android 内核时注入调试配置，使 Android 侧具备**读取物理内存**的能力。

这不是为了日常使用，是为了 **iOS 移植项目的崩溃取证**：XNU 内核在早期启动阶段崩溃后，Android 恢复正常运行，需要从残留的 DRAM 中读回 XNU 写下的日志/标记。

## 启用哪些配置

| 配置 | 作用 |
|---|---|
| `CONFIG_DEVMEM=y` | 生成 `/dev/mem`，可读任意物理地址 |
| `CONFIG_STRICT_DEVMEM=n` | 解除限制（否则只能读 IO 区，读不到 RAM） |
| `CONFIG_IO_STRICT_DEVMEM=n` | 同上 |
| `CONFIG_PROC_KCORE=y` | 生成 `/proc/kcore`，备用入口 |
| `CONFIG_DEBUG_FS=y` | 生成 `/sys/kernel/debug/` |
| `CONFIG_ARM64_PTDUMP_DEBUGFS=y` | 生成 `kernel_page_tables`，查 VA→PA 映射 |
| `CONFIG_MEMBLOCK_DEBUG=y` | 生成 `memblock/reserved`，查物理保留区 |
| `CONFIG_ARCH_KEEP_MEMBLOCK=y` | 保留 memblock 信息供 debugfs 读取 |

## 在 ABK 里怎么用

ABK 工作流的 `custom_external_module` 输入填：

```
https://github.com/zhangfan0721/k70-ios26-kconfig;before_build
```

多个模块用 `|` 分隔，例如：

```
https://github.com/zhangfan0721/k70-ios26-kconfig;before_build|https://github.com/user/other;after_patch
```

## 刷入后验证

```sh
# 1. 确认节点存在
adb shell 'su -c "ls -l /dev/mem /proc/kcore"'

# 2. 读物理地址（示例：XNU 内核窗口起始）
adb shell 'su -c "dd if=/dev/mem bs=4096 skip=$((0x880004000/4096)) count=1 2>/dev/null | od -A x -t x1z | head"'

# 3. 看内核页表
adb shell 'su -c "cat /sys/kernel/debug/kernel_page_tables" | head -60'

# 4. 看物理保留区（找空闲 page）
adb shell 'su -c "cat /sys/kernel/debug/memblock/reserved" | head -40'

# 5. 看内存区
adb shell 'su -c "cat /sys/kernel/debug/memblock/memory" | head -40'
```

## 安全提示

- `/dev/mem` 可读写任意物理地址，**误写会导致系统崩溃或变砖**。
- 读操作相对安全，写操作务必先确认目标区间是 reserved 且无人使用。
- 本模块只负责开配置，不包含任何读写逻辑。

## 回滚

不想要这些能力时，把 ABK 的 `custom_external_module` 留空重新编译即可，内核恢复原厂配置。

## 许可

仅用于本机调试与自用移植项目。
