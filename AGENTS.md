# Quickshell 维护笔记

## 换环境或开新工作树

- Matugen 在仓库外生成 `~/.config/quickshell/config/colors.json`，Git 不跟踪它。[ColorService](services/ColorService.qml) 按源码相对路径读取。单独启动工作树前，先把生成的配色文件复制到该工作树的 `config/`，否则主实例配色正常，测试实例仍会报错。
- 锁屏是[独立实例](lock/shell.qml)。修改锁屏后，用 `qs list --all` 核对实际加载的入口。主 Bar 重载成功不能验证锁屏。
- NixOS 的 `check-updates` 和 `update` 由系统配置提供。系统激活可能在升级结束前重启 Quickshell，因此[升级进程](services/updates/NixUpdates.qml) 由独立的 systemd 用户服务托管。

## 容易漏掉的回归场景

- **弹窗快速重开**。关闭时要等截帧，期间重新打开同一面板可能没有子项变化信号。检查内容是否恢复可见，再用键盘切换普通面板和托盘菜单，确认焦点没有丢失。见 [PopupHost](components/PopupHost.qml)。
- **通知恢复**。用同一条带操作的通知分别验证热重载和完整重启。热重载后原生操作应仍可用，横幅不重播。完整重启后只剩历史快照，不能恢复原生操作。临时通知不应进入历史。见 [NotificationService](services/NotificationService.qml)。
- **多屏焦点**。Niri 的工作区查询返回快照。切换焦点后，新通知和音量提示应跟随新屏幕，已有横幅留在原屏幕。再移除原屏幕，检查横幅是否重新安置。见 [NiriService](services/NiriService.qml)。
