# 村庄-手到擒来！（Civ 6 Tribal Village Predictor & Planner）

> 文明6（Sid Meier's Civilization VI，风云变幻 GS）部落村庄（Goody Hut）**直接奖励精确预测**与**本回合单位组合改命规划** MOD（内部包名 `VillageLens`）。

## 核心特性

1. **三阶段精确预测（实机 100/100 零误差）**
   - 直接读取同步随机数 `Game.GetRandomSeed()`，零副作用离线推演大类（Roll 1）、子类（Roll 2）与具体细节（Roll 3）。
   - 精确解析：**具体尤里卡 / 鼓舞名称**、**按游戏速度缩放的金币 / 信仰数值**、**最高级可见战略资源名称与数量**、圣遗物槽位、商路容量、真实城邦（自动排除蛮族与自由城市）、单位受伤治疗资格、**待晋升单位排除经验奖励**、以及 **C++ 历史权重折半四舍五入且保底 `1`** 机制。
2. **英雄时代暖金徽章 + 极简星辉微粒**
   - 采用英雄时代暖金金属圆框（`1.2×` 比例）搭配 8 颗缓慢浮动闪烁的极简星辉微粒，直接显示对应科技 / 市政 / 金币 / 信仰 / 单位的官方游戏素材图标。
3. **双页清爽操作面板（严格区分确定与概率）**
   - **第 1 页 `1/2 确定可得`**：仅列出本回合 **100% 确定可执行** 的单位组合方案（直接进村、换可达单位、原地建城、串联先踩 1~2 座其他可达村庄、非拾取单位近战 `+2` / 远程 `+1` 战斗推进），支持 **正六边形六方向提示（`左 / 右 / 左上 / 左下 / 右上 / 右下`）** 与 6 环内（含 0 行动力 1 环）单位识别。
   - **第 2 页 `2/2 移动可能`**：向右翻页查看探雾触发事件（新地标 `+1`、湖泊 / 首遇城邦 `+2` 且解锁外交池 `n+800`）或血量状态切换可能带来的额外奖励，不误导玩家把空雾平地走位当成确定改命。

---

## 实机验证数据（附完整日志与存档）

本仓库附带 **24×16 捏造地块实验靶场** 数据与 **真实对战存档** 复核记录：

| 实验项目 | 存档 / 日志位置 | 实机结果 | 覆盖范围 |
| --- | --- | --- | --- |
| **100 次跨回合连续压测（Run 2）** | `snapshot/Bench100-saved001-run2/` (`Lua.log`, `RandCalls.csv`) | **100 / 100 (100.0%)** | `saved_001` 24×16 靶场，跨 **T3 / T13 / T20 / T26 / T33 / T40** 六大速度门槛，命中 **16 种奖励子类** |
| **100 次压测初版排错对比（Run 1）** | `snapshot/Bench100-saved001-run1/` (`Lua.log`, `RandCalls.csv`) | 发现并修复 2 条 C++ 规则后复演 **51 / 51 (100.0%)** | 捕获历史权重折半 `max(1, floor(base/2^v + 0.5))` 与待升级排除经验机制 |
| **靶场混合自动化测试（Mixed1）** | `snapshot/Mixed1-saved001-run2/` (`Lua.log`, `RandCalls.csv`) | **6 / 6 (100.0%)** | 无城、原地建城、勇士移动前后对照 |
| **实战努比亚常规局验证** | `snapshot/Nubia-saved002-checks/`, `snapshot/Nubia-saved002-t6t8/` | **9 / 9 (100.0%)** | 真实地图常规局（含三阶段尤里卡/鼓舞精确名称核对） |
| **实验与实战存档包** | `snapshot/saves/` | 3 份可复现存档 | `saved_001.Civ6Save`（24×16 捏造靶场）、`saved_002.Civ6Save`（努比亚 T6 实战）、`saved_003.Civ6Save`（努比亚 T12 实战） |

### 已验证的文明 6 同步随机数（Sync RNG）核心机制

- 递推公式：`s' = (1103515245 * s + 12345) mod 2^32`，取值：`floor(floor(s' / 65536) * range / 65536)`。
- 历史大类权重折半：`effective = max(1, floor(base / 2^visits + 0.5))`（四舍五入且最小保底为 `1`，永不归零）。
- 常见动作的同步 RNG 消耗：
  - 普通可见格走位 / 揭开空白迷雾：`0`
  - 原地建城：`0`（立即解锁 `MinOneCity` 与宫殿圣遗物槽）
  - 换满血 / 受伤单位进村：`0`
  - 远程攻击：`+1`；近战攻击：`+2`
  - 先踩其他部落村庄：`+2`（常规）、`+3`（单项尤里卡 / 鼓舞 / 圣遗物 / 人口）、`+4`（双项尤里卡 / 鼓舞），开启秘密结社再 `+1`，且对应大类历史次数 `+1`
  - 探雾新发现命名地标（河 / 山 / 沙漠 / 海 / 火山）：`+1`；湖泊：`+2`；首遇城邦：`+2`（偶见 `+1`）并开放外交奖励大类（`n + 800`）

---

## 安装与使用

### 游戏内安装 MOD

1. 将 `Mod/VillageLens` 整个文件夹复制到：
   ```text
   Documents\My Games\Sid Meier's Civilization VI\Mods\VillageLens
   ```
   确认 `Mods\VillageLens\VillageLens.modinfo` 存在。
2. 进入游戏「额外内容 → 模组」，启用 **VillageLens**，读取存档或开新局即可在已发现的部落村庄上方看到英雄时代金色预测徽章。
3. 点击村庄上方徽章打开双页控制面板，第 1 页查看本回合确定方案，点右上角 `移动可能 ▶` 翻到第 2 页查看探雾事件可能奖励。

### 目录结构

- `Mod/VillageLens/`：游戏 MOD 本体（`VLMath.lua`、`VLForecast.lua`、`VillageLens.lua`、`VillageLens.xml`、`Probe.lua`、`VillageRange.lua` 等）
- `Tests/`：离线单元测试与模拟 UI/回放测试套件（`python -B Tests/run.py`、`Tests/test_alignment.py`、`Tests/rome_replay.py`）
- `Sandbox/`：离线交互沙盒推演工具
- `snapshot/`：24×16 捏造靶场实测数据、努比亚实战日志及 `saves/saved_001~003.Civ6Save` 存档

### 运行离线验证测试

```powershell
python -B Tests/run.py
python -B Tests/run.py --clock
python -B Tests/run.py --no-warrior
python -B Tests/run.py --events
python -B Tests/test_alignment.py
python -B Tests/rome_replay.py
```
