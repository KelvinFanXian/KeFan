# KeFan 本机验证（2026-12-10）

## 来源与环境

- 官方基线：MacFanPro `v0.2.3.68`，提交 `32284c6f5fdab11c85066631055b06806710f265`
- KeFan 构建版本：`0.2.3.68.1`
- 机器：MacBookPro18,3，Apple M1 Pro，arm64，macOS 26.6.2，Xcode 27.2
- 本机应用：`/Applications/KeFan.app`；后台服务：`/Library/PrivilegedHelperTools/com.xianfan.kefan`

## 自动化与包检查

- `bash Scripts/test.sh --all-configurations`：Debug 185 项、Release 185 项通过；断开服务连接测试 300 次请求通过；安装器隔离测试 17 项、镜像测试 7 项通过。
- `bash Scripts/check-localization-package.sh .build/release`：通过。
- `.app` 代码签名校验、DMG SHA-256 校验和 `git diff --check`：通过。

## 界面与真实硬件

设置窗口通过键盘输入并保存了测试档位（左 3600、右 3400 RPM），菜单栏出现该档位。点击菜单档位后，CLI `status` 读到：

| 风扇 | 目标 | 实测 | 模式 |
| --- | ---: | ---: | --- |
| 左 | 3600 RPM | 3604 RPM | 手动 |
| 右 | 3400 RPM | 3401 RPM | 手动 |

读取验证也得到实际温度：SMC 传感器 `TCDX` 54.3°C、`TCMb` 63.5°C。测试档位已清除。最后复核时左风扇 2315 RPM、右风扇 2499 RPM，均为 `auto`；KeFan 后台服务状态 `owner: none`。

原先运行的 Macs Fan Control 程序在测试后未能通过系统应用搜索或常用安装目录找到，故未恢复它的手动控制设置。当前保留 macOS 自动控制。
