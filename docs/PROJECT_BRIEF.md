# HyperPilot 立项说明

## 一句话

HyperPilot 是一个免费开源的 macOS 快捷键增强器，先把 Karabiner 发出的 Hyper 组合键、方向导航和选择移动做成可配置的菜单栏 App。

## 背景

用户希望摆脱对收费快捷键工具的依赖，保留自己长期使用的 Caps Lock/Hyper 操作习惯，并且未来可以继续自定义、产品化和开源。当前阶段先稳定与 Karabiner-Elements 的协同，不直接替代 Karabiner。

## 首版范围

- macOS 菜单栏常驻服务
- 识别 Karabiner 发出的 `Command+Control+Option+Shift` Hyper 组合
- Hyper 导航层默认映射
- Option 鼠标移动和点击映射改为可选配置
- JSON 配置文件
- 基础配置面板，支持编辑启用状态、Hyper 键模式和所有绑定规则
- 辅助功能、Input Monitoring 和 PostEvent 权限诊断
- 可重复运行的 App bundle 真实输入自测

## 当前验收

2026-06-11 已在本机完成实测：

- `/Applications/HyperPilot.app` 单实例运行
- Accessibility、Input Monitoring 和 PostEvent 已授权
- `script/self_test.sh` 通过
- 日志读回 `监听已启动`
- 日志读回 14 条 `command+control+option+shift+...` 绑定执行
- 菜单栏启用/停用已改为持久保存 `enabled`
- 本机真实配置读回为 `enabled=true`、`hyperKey=none`、`hyperMode=disabled`

## 边界

当前版本采用普通 Event Tap 路线，不安装 DriverKit/System Extension。默认不直接接管 `Caps Lock`，避免触发系统大写锁定和 Hyper toggle 误触发；如果未来要独立替代 Karabiner，需要单独评估更安全的 Caps Lock 接管方案。
