# HyperPilot

HyperPilot 是一个免费的 macOS 菜单栏快捷键增强器，用 Swift/AppKit 实现。

它的目标不是一次性完整复制 Karabiner-Elements，而是先用一个轻量、可读、可自定义的本机 App 执行最常用的效率键盘层。当前推荐与 Karabiner-Elements 协同使用：Karabiner 负责把 `Caps Lock` 变成 Hyper 组合键，HyperPilot 负责执行具体动作。

项目主页：https://luolaoshi.club/hyperpilot

- 识别 `Command+Control+Option+Shift` 作为 Hyper 层
- `Hyper + F/S/E/D` 控制方向
- `Hyper + J/L/K/I` 做选择移动
- 菜单栏启用/停用、重载配置、打开配置文件
- 菜单栏配置面板，可编辑启用状态、Hyper 键模式和绑定规则
- 菜单栏启用/停用会同步保存到配置文件，重载或重启后保持一致

## 当前状态

- 已实现 macOS 菜单栏常驻 App。
- 已实现 JSON 配置文件。
- 已实现基础配置面板，支持新增、删除、保存、重载快捷键绑定。
- 已实现键盘 Event Tap 和鼠标事件模拟。
- 已实现诊断脚本和真实输入自测脚本。
- 当前默认不直接接管 `Caps Lock`，避免触发系统大写锁定或 Hyper toggle 误触发。
- `Option + ...` 鼠标移动层不再默认启用，可按需在配置中自行添加。

## 系统要求

- macOS 14 或更新版本
- Xcode Command Line Tools
- Swift 6 工具链

## 配置文件

首次启动会生成：

```text
~/.config/hyperpilot/config.json
```

配置示例：

```json
{
  "enabled": true,
  "hyperKey": "none",
  "hyperMode": "disabled",
  "bindings": [
    {
      "trigger": "hyper+f",
      "action": { "type": "key", "key": "right_arrow" }
    }
  ]
}
```

`hyperMode` 当前支持：

- `disabled`：默认模式，不直接监听某个 Hyper 键，只识别 Karabiner 发出的四修饰键 Hyper 组合。
- `hold`：保留给后续非 Caps Lock 的按住式 Hyper 键。
- `toggle`：兼容旧配置，不推荐使用；`caps_lock + toggle` 会被安全禁用，避免误触发和大写锁定问题。

## 构建和运行

一键安装成本机服务：

```bash
./script/install_service.sh
```

它会：

- 构建并测试 HyperPilot
- 安装到 `/Applications/HyperPilot.app`
- 写入 `~/Library/LaunchAgents/club.luolaoshi.hyperpilot.plist`
- 启动当前 App
- 后续登录自动启动

安装后需要在 macOS 系统设置中授予：

- Privacy & Security -> Accessibility
- Privacy & Security -> Input Monitoring

诊断日志还会检查 `PostEvent` 权限；它通常随 Accessibility 授权生效，用于让 HyperPilot 发送方向键等模拟输入。

诊断：

```bash
./script/diagnose.sh
```

真实输入自测：

```bash
./script/self_test.sh
```

它会临时切到安全的 Karabiner 协同配置，启动已安装的 `/Applications/HyperPilot.app` 自测入口，模拟一条路径：

- 当前配置里的全部 `Hyper + ...` 绑定，对应 `Command+Control+Option+Shift+...`

然后检查 `~/.config/hyperpilot/status.log` 是否出现执行记录。
自测结束后会恢复原配置，并按原运行状态收尾。

卸载：

```bash
./script/uninstall_service.sh
```

开发期构建和运行：

```bash
./script/build_and_run.sh --verify
```

授权完成后，日常启动尽量不要重新构建，使用：

```bash
./script/open_existing_app.sh
```

原因：macOS 的辅助功能/Input Monitoring 权限和 App 签名、路径有关。开发期每次重新构建都可能让系统把它当成一个新程序，从而需要重新授权。

如果第一次使用没有权限，请点菜单栏 `HP`：

```text
请求辅助功能权限
```

然后在系统设置里授予 HyperPilot 辅助功能/Input Monitoring 相关权限。

如果授权后仍显示“监听失败”，建议在系统设置里把 HyperPilot 从辅助功能/Input Monitoring 列表中删除，再重新添加这个路径：

```text
/Applications/HyperPilot.app
```

运行状态日志：

```text
~/.config/hyperpilot/status.log
```

## 回滚

退出菜单栏 App 即可。它不会修改 Karabiner 或 Keyboard Maestro 配置。

如需完全移除：

```bash
./script/uninstall_service.sh
```

用户配置仍会保留在 `~/.config/hyperpilot/`，方便之后恢复。

## 路线图

- 图形化配置面板
- 更安全的 Caps Lock 接管方案
- 导入 Karabiner/Keyboard Maestro 配置
- 更好的菜单栏状态与诊断信息
- DMG 打包和正式签名

## License

MIT
