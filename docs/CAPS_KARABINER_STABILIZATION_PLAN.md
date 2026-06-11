# Caps Lock + Karabiner 协同稳定化计划

生成时间：2026-06-11

## 本轮目标

把 HyperPilot 先修成一个稳定的 Karabiner 协同执行器：

- Karabiner 继续负责把 `Caps Lock` 变成万能键组合。
- HyperPilot 不再直接接管 `Caps Lock`。
- HyperPilot 不再用 `Caps Lock toggle` 开关 Hyper 状态。
- HyperPilot 只识别 `Command + Control + Option + Shift + key` 这类 Hyper 组合。
- 默认取消 `Option + ...` 鼠标移动/点击绑定。
- 诊断脚本不要误报运行进程。

## 本轮不做

- 不卸载 Karabiner-Elements。
- 不修改 Karabiner 配置。
- 不做 `Caps Lock -> F18`。
- 不做 `hidutil` 系统键位映射。
- 不启用或恢复 HyperPilot 常驻监听，除非最后验证必须并且当前配置安全。

## 自我 LOOP

每一轮都按这个顺序走：

1. 明确目标：本轮只稳定 Karabiner 协同模式，不做大一统。
2. 最小改动：只改影响误触发的代码、默认配置、诊断和文档。
3. 本地测试：先跑 `swift test`，再跑构建。
4. 配置读回：确认用户真实配置仍是 `enabled=false`，不会突然接管键盘。
5. 运行状态读回：确认没有真实 HyperPilot App 进程，除非正在执行受控自测。
6. 风险复盘：检查是否还存在 `caps_lock` 直接触发、裸 `option+...` 默认绑定、诊断误报。
7. 达标才汇报：如果任何一项不达标，继续修；如果真实键盘测试无法自动完成，明确说明原因和下一步人工验收方式。

## 验收标准

### 代码标准

- 默认配置不再使用 `hyperMode=toggle`。
- 默认配置不再包含 `option+...` 鼠标层。
- 旧配置即使仍写着 `hyperKey=caps_lock`、`hyperMode=toggle`，HyperPilot 也不能直接接管 Caps Lock。
- Karabiner 的四修饰键组合仍能被识别成 Hyper。

### 测试标准

- `swift test` 通过。
- `swift build -c release --product HyperPilot` 通过。
- `script/self_test.sh` 通过，并读回 `PostEvent=已允许`、`监听已启动`、`执行：command+control+option+shift+f`。
- `script/self_test.sh` 退出前必须恢复原配置，且不能遗留 `--event-self-test` 进程或延迟二次自测。
- 新增测试覆盖：
  - 默认配置禁用直接 Hyper 键。
  - 默认配置不含 `option+...`。
  - 旧 Caps Lock toggle 配置被视为不安全，不能启用直接 Caps Lock。
  - Karabiner Hyper chord 仍能解析。

### 运行状态标准

- `~/.config/hyperpilot/config.json` 读回仍是 `enabled=false`。
- 没有真实运行中的 `/Applications/HyperPilot.app/Contents/MacOS/HyperPilot` 进程。
- 诊断脚本不再把 shell/git/rg 之类包含 HyperPilot 字样的命令误判成 App 运行。

### 文档标准

- README 明确当前推荐模式是 Karabiner 协同。
- 产品台账记录本轮已实现的安全修复和验证命令。

## 回滚方式

本轮不改系统键位、不改 Karabiner。真实自测会临时启动 HyperPilot 并自动恢复原配置；回滚只需要恢复代码变更或不安装新构建。

如果后续手动启用了 HyperPilot，临时止血方式仍是：

```bash
python3 - <<'PY'
import json
from pathlib import Path
p = Path.home() / ".config/hyperpilot/config.json"
data = json.loads(p.read_text())
data["enabled"] = False
p.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n")
PY
```

## 2026-06-11 恢复补记

断线恢复后发现旧版 `script/self_test.sh` 使用 `open -n` 启动 App 自测，存在 LaunchServices 异步调度导致的延迟残留：脚本可能已经返回 PASS，但临时启用配置或 `--event-self-test` 进程仍短暂存在。

已修复为直接执行已安装 App bundle 内的可执行文件：

```bash
/Applications/HyperPilot.app/Contents/MacOS/HyperPilot --event-self-test
```

复测结果：`bash -n script/self_test.sh`、`swift test`、`swift build -c release --product HyperPilot`、`./script/self_test.sh` 均通过；自测后读回 `enabled=false`、`hyperKey=none`、`hyperMode=disabled`。

## 2026-06-11 启停持久化补记

后续真实使用发现菜单栏“启用快捷键”只临时启动监听，没有把 `enabled=false` 保存为 `true`，导致事件服务仍按禁用配置放行所有按键。该交互已修复为：启用时保存 `enabled=true` 后再启动监听，停用时保存 `enabled=false` 后停止监听；当前实机配置已按用户要求切到 `enabled=true` 做真实使用验收。
