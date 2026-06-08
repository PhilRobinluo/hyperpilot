# HyperPilot 立项说明

## 一句话

HyperPilot 是一个免费开源的 macOS 快捷键增强器，先把 Caps Lock Hyper 层、方向导航、选择移动和鼠标辅助操作做成可配置的菜单栏 App。

## 背景

用户希望摆脱对收费快捷键工具的依赖，保留自己长期使用的 Caps Lock/Hyper 操作习惯，并且未来可以继续自定义、产品化和开源。

## 首版范围

- macOS 菜单栏常驻服务
- Caps Lock 作为 Hyper 模式键
- Hyper 导航层默认映射
- Option 鼠标移动和点击映射
- JSON 配置文件
- 辅助功能和 Input Monitoring 权限诊断
- 可重复运行的真实输入自测

## 当前验收

2026-06-08 已在本机完成实测：

- `/Applications/HyperPilot.app` 单实例运行
- Accessibility 和 Input Monitoring 已授权
- `script/self_test.sh` 通过
- 日志读回 `监听已启动`
- 日志读回 `执行：command+control+option+shift+f`
- 日志读回 `Hyper 开启`、`执行：hyper+f`、`Hyper 关闭`

## 边界

当前版本采用普通 Event Tap 路线，不安装 DriverKit/System Extension。`Caps Lock` 默认使用 toggle 模式；如果要做到 Karabiner 那种更底层、更稳定的按住式 Hyper，后续需要继续研究 HID/DriverKit 方案。
