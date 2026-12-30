# Antigravity 任务交接记录：文明 6 村庄奖励模组测试（VillageLab / VillageLens）

- **交接时间**：2026-12-30 08:20
- **来源对话**：[旧对话 5eb6df19-1e86-405e-b583-44a987618be7](conversation://5eb6df19-1e86-405e-b583-44a987618be7)
- **项目目录**：`C:\Users\23989\Documents\ChatGPT\cvi_mods\VillageLab`
- **已部署 MOD 目录**：`C:\Users\23989\Documents\My Games\Sid Meier's Civilization VI\Mods\VillageLens`
- **文明 6 日志目录**：`C:\Users\23989\AppData\Local\Firaxis Games\Sid Meier's Civilization VI\Logs`
- **历史来源参考**：原 GPT / Codex 工作目录即指向上述 `VillageLab` 与 `VillageLens` 目录。

---

## 一、已有成果与最新状态（截至 2026-12-30 07:09）

1. **实机 MOD 与自动试验脚本（`Mod/VillageLens`、`deploy_mixed1.py`、`Start-Range.ps1`、`Play-Mixed1.*`）**
   - 已部署至游戏 `Mods\VillageLens`（菜单显示 v0.5，含 `mixed1` 自动测试流程）。
   - `Mixed1-status.log`（2026-12-30 01:13）记录显示：此前启动器等待加载第一回合测试地图超时（30 分钟），尚未采集到完成的 `mixed1` 实机日志批次。
   - 已有历史快照：`snapshot/Rome-NoCity-6/`（6 次未建城回放验证通过）、`snapshot/Range-1731/` 及早期 `snapshot/RandCalls.csv`。

2. **RNG 校准模块（`calibration/`，2026-12-30 02:07）**
   - `calibration/rng_calibrate.py`：实现 LCG 仿射快速跳跃与 32 位逐位求逆，支持 `--same-session` 对齐同一场 `Lua.log` 与 `RandCalls.csv`。
   - `calibration/baseline_20261230.json`：历史 13,687/13,687 条同步随机记录复算通过（4 处断点）；发现 12 组连续大类→子类抽取，后续连续出现秘密结社判定（8）、遗物（1）、科技提升（1）、市政提升（1）、居民命名（1）；历史大类范围包含 `800 / 4000 / 4400 / 4800 / 5200 / 5600`。

3. **规则集奖励池测试区（`test_area/`，2026-12-30 06:23）**
   - `test_area/reward_pool.py` & `test_area/reward_catalog.json`：离线解析本机官方 Base / R&F / GS XML，输出统一奖励目录（GS 共 7 大类、24 条子类、22 正权重、16 标签）及三态资格审计（`excluded` / `candidate` / `unknown`）。
   - 提醒：当前生产 MOD 仍有临时排除商人（Trader）和战略资源（StrategicResources）的硬编码逻辑，须经实机验证后再决定替换。

4. **离线沙盘与日志审计（`Sandbox/`，2026-12-30 07:09）**
   - `Sandbox/engine.js` 已接入 `test_area/reward_catalog.json`，支持 `audit()`、`roll()`、`play()`、`search()`、`mixed()`。
   - `Sandbox/trace.js` 支持对 `Lua.log`（含 `VL|CITY`、`VL|DETOUR`、`VL|GoodyHutReward`）与 `RandCalls.csv` 做链路对齐与统计。
   - `Sandbox/check.py` 校验 Python 资格规则与 JS `engine.js` 一致性；`Sandbox/build.js` 用 `snapshot/Rome-NoCity-6/` 校验并生成单文件 `Sandbox/VillageLab.html`。

---

## 二、建议下一步推进计划（继续测试村庄奖励）

1. **回归现有离线自测（快速确认环境健康）**
   - `python -B test_area\reward_pool.py --selftest --out test_area\reward_catalog.json`
   - `python -B calibration\rng_calibrate.py --self-test --rand snapshot\RandCalls.csv`
   - `python -B Sandbox\check.py`
   - `node Sandbox\test.js` 与 `node Sandbox\trace.test.js`
   - `python -B Tests\run.py`

2. **检查当前游戏日志目录是否已有新跑出的 `Lua.log` / `RandCalls.csv`**
   - 检查 `%LOCALAPPDATA%\Firaxis Games\Sid Meier's Civilization VI\Logs` 下的最新时间戳。
   - 如已有完整 `mixed1` 批次，先复制到 `snapshot/` 下备份，再用 `mixed_report.py` 与 `calibration\rng_calibrate.py --same-session` 分析。

3. **实机对照验证（核心验收目标）**
   - 在一次性风云变幻（GS）对局中核对实际激活 `GameInfo` 的全部 24 条奖励 ID 与权重，对比 `test_area/reward_catalog.json`。
   - 跑通 `mixed1` 第一回合自动试验，以及同存档配对对照：无城 vs 建城、健康 vs 受伤单位、商路槽位、首次接触城邦、战略资源资格、战士移动/首次揭雾的真实 RNG 消耗。
   - 先记录操作前预测，再记录实际奖励与回调后种子，区分因果偏移与背景随机消耗。

4. **回填校准模型**
   - 根据实测结果更新 `Sandbox/engine.js` 的事件 RNG 偏移成本（当前 `costs` 全为 0）与 `Mod/VillageLens` 预测逻辑，去除已验证可替换的临时排除假设。
