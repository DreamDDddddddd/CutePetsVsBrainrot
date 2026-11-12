# MVP 宠物表来源

- 入库副本：`design/tables/MVP-pets.csv`
- 策划交接 CSV：`uploads/MVP-pets-___6201.csv`
- 策划说明：`uploads/MVP-pets-___1b99.md`

`pet_id`（`pet_01` … `pet_08`）保持不变。中文名写入 `Pets.lua` 的 `display_name`。
稀有度、定位、默认元素、基础数值与表一致。

`pet_09` … `pet_36` 是软上线容量占位，`enabled = false`，不进蛋池。

## 射程列（2026-10-17）

按 `pet_id` 从策划表 `MVP-pets-射程列-给工程.csv` 补了 `range_class` 和 `attack_range`。`pet_01` … `pet_08` 两边都有，没有多出或缺少的 id。`base_range` 留在表里。运行时出手距离读 `attack_range`，不再读 `base_range`。成长参数读 `MVP-成长公式-给工程.csv`。

2026-10-17 策划确认近战放内侧槽：`pet_01` 和 `pet_05` 的 `attack_range` 从 8 改为 9，近战校验仍是 6–10。`base_range` 没改。槽位 x=±3.5 / ±10.5 在 `WaveRunner` 里，不在这张表。

## 升级成本

`design/tables/MVP-upgrade-costs.csv` 是策划表的副本。升到第 n 级的金币是表里的 `cost_gold`，和 `300 × 1.30^(n-2)` 取整到 10 一致，Lv1 为 0。`LEVEL_COST_FACTOR` 是从表里反推的 1.30，不是旧的线性 12。等级上限仍读成长表的 `max_level`。攻击倍率列不参与战斗，战斗仍用成长公式。

## 成长公式

`design/tables/MVP-成长公式-给工程.csv` 是策划表 `MVP-成长公式-给工程.csv` 的副本。攻击按 `base_atk * 1.18^(level-1)` 从 1 级算到 10 级，金品质倍率是 1.25。

## 波次 v3

`design/tables/MVP-waves-v3.csv` 是测试 `sim_v3_verified` 的候选，占位，等 Studio 实测。运行时写在 `Waves.lua` 的 `hp_mult`、`minion_count_mult`。第 1–3 波血量 ×1.0 / 1.5 / 2.0，第 4 波 ×5.0，第 5 波 ×6.5，都叠在 `1+(wave-1)×0.08` 上。杂兵数量倍率保持 ×1。方案 B 直接改写入数：第 4 波灰烬团 4、辣椒滚 4，第 5 波静电蓬 4、电螨 6。第 6–10 波不在这张表里。出怪间隔按波分段（节奏 B'）：`Constants.spawnIntervalFor(wave)`，w1–3=1.0、w4+=1.2。v2 表还留在 `MVP-waves-v2.csv`。
