# 运行时数据（给策划重算波次）

行号对应当前 PR #6 分支上接入 v2 波次之后的代码。下面的数字是用 Lune 直接 `require` 当前 Config / Shared / WaveRunner / CombatPipeline 打出来的，不是手抄估算。每一项后面是来源文件和行号。表里没有的字段写「未确定」，不补猜测。

坐标都是相对本局原点的。本局原点在 `src/Server/WaveRunner.lua:425-426`：`slotSerial` 先加 1，再取 `(slotSerial * 220, 0, 300)`。第一局原点是 `(220, 0, 300)`。下面的 x / z 要再加到这个原点上，才是世界坐标。

## 1. 敌人

来源：`src/ReplicatedStorage/Config/Enemies.lua`。没有「精英 / 小兵」这种类型字段。现有分类是 `element`、`tag`、`is_boss`。

`move_speed` 的单位是格/秒（studs/s）。用法在 `src/Server/WaveRunner.lua:566`：`speed = template.move_speed`，然后 `src/Server/WaveRunner.lua:607`：

`enemy.z -= enemy.speed * tick * enemy.slowMul`

`tick` 是 `constants.MATCH_TICK`，`src/ReplicatedStorage/Shared/Constants.lua:33` 为 `0.2`，在 `src/Server/WaveRunner.lua:513` 读出。`slowMul` 初始为 1（`WaveRunner.lua:570`）。代码里没有 `×4`。注释写在 `WaveRunner.lua:553-554`。

每一拍末尾 `task.wait(tick)`（`WaveRunner.lua:768`）。若这次等待正好是 0.2 秒，则每秒大约移动 `move_speed` 格，并且只改 z、不改 x（`WaveRunner.lua:607-609`）。`task.wait` 在设备上是否等于墙钟，未确定。

减速时长用的是墙钟：`enemy.slowUntil = os.clock() + attack.hit.slow_time`（`WaveRunner.lua:671`），到期检查在 `WaveRunner.lua:604-606`。Lune 把整局瞬间跑完时，这段墙钟对不上战斗拍。

「攻击」在表里是 `base_damage`。它不造成弹道伤害。漏到基地时在 `WaveRunner.lua:612` 扣：

`leak = max(1, enemy.damage - (session.mods.thorns or 0))`

`enemy.damage` 来自 `base_damage`（`WaveRunner.lua:567`），不随波次放大。没拿到荆棘卡时 `thorns` 为 0，下表每只怪的漏怪伤害等于 `base_damage`。荆棘卡是 `src/ReplicatedStorage/Config/RogueCards.lua:86-89`，`thorns = 4`，加进 `session.mods` 的位置是 `WaveRunner.lua:341-348`。

| id | 名字 | 元素 | tag | is_boss | base_hp | move_speed（格/秒） | base_damage（漏怪攻击） | 行号 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| br_sprout_lump | 芽团 | grass | Tanky | false | 42 | 7 | 5 | Enemies.lua:14-17 |
| br_moss_blob | 苔藓团 | grass | Lucky | false | 36 | 6.5 | 4 | Enemies.lua:27-30 |
| br_puddle_hop | 水坑跳 | water | Chill | false | 40 | 9 | 5 | Enemies.lua:40-43 |
| br_bubble_drum | 泡泡鼓 | water | Noisy | false | 48 | 6 | 6 | Enemies.lua:53-56 |
| br_cinder_tot | 灰烬团 | fire | Spicy | false | 46 | 8 | 6 | Enemies.lua:66-69 |
| br_pepper_roll | 辣椒滚 | fire | Spicy | false | 32 | 12 | 4 | Enemies.lua:79-82 |
| br_static_puff | 静电蓬 | electric | Speedy | false | 38 | 11 | 5 | Enemies.lua:92-95 |
| br_zap_mite | 电螨 | electric | Speedy | false | 28 | 13 | 3 | Enemies.lua:105-108 |
| br_mud_skip | 泥跳 | grass | Tanky | false | 64 | 5 | 7 | Enemies.lua:118-121 |
| br_kiln_king | 窑王 | fire | Spicy | true | 480 | 4.5 | 14 | Enemies.lua:131-134 |

## 2. 出生点到基地的路程

敌人只沿 z 减小。漏怪线是 `LEAK_Z = -46`（`WaveRunner.lua:95`），判定是 `enemy.z <= LEAK_Z`（`WaveRunner.lua:611`）。

出生点（本局局部坐标，y 不参与移动）：

- x：`WaveRunner.enemyLaneX`，`WaveRunner.lua:297-299`，`((spawned % 3) - 1) * 5`，循环 0、5、-5。
- z：`WaveRunner.enemySpawnZ`，`WaveRunner.lua:301-303`，`22 + (spawned % 4) * 2`。

`spawned` 从 1 起，在同一波里连续加（`WaveRunner.lua:549`）。下面 8 个点是对这两个函数的直接调用结果。路程 = 出生 z − (−46)，因为 x 不变，实际走过的是这段 z。

| 本波第几只 | 出生 (x, z) | 漏怪线 (x 不变, z) | 沿 z 的路程（格） |
| --- | --- | --- | --- |
| 1 | (0, 24) | (0, -46) | 70 |
| 2 | (5, 26) | (5, -46) | 72 |
| 3 | (-5, 28) | (-5, -46) | 74 |
| 4 | (0, 22) | (0, -46) | 68 |
| 5 | (5, 24) | (5, -46) | 70 |
| 6 | (-5, 26) | (-5, -46) | 72 |
| 7 | (0, 28) | (0, -46) | 74 |
| 8 | (5, 22) | (5, -46) | 68 |

第 9 只起重复这 8 拍。没有单独的「车道长度」字段。四种出生 z 对应的路程是 68、70、72、74 格。

车道模型 `WaveRunner.lua:432` 的尺寸是 `(36, 1, 100)`，中心在局部 `(0, 0, 0)`，视觉上大约覆盖 z = -50 到 50。这不是漏怪距离。基地模型 `WaveRunner.lua:433` 中心在局部 `(0, 3, -46)`，尺寸 `(12, 6, 4)`。漏怪用的是 z = -46 这条线，不是模型近端面。

宠物站在 `PET_Z = -18`（`WaveRunner.lua:93`）。这是宠物的 z，不是敌人的终点。

## 3. 波次

地图 `map_01`（草地关隘），`src/ReplicatedStorage/Config/Waves.lua:6-12`，运行时取 `WaveRunner.lua:415` 的 `bundle.waves.byId.map_01`。

第 1–5 波的 `hp_mult`、`minion_count_mult` 来自 `design/tables/MVP-waves-v3.csv`（测试 `sim_v3_verified` 的候选）。这组倍率是占位，等 Studio 实测后再定稿。出怪间隔锁定为可配置常量 `SPAWN_INTERVAL`（`Constants.lua:35`），当前值 0.8。表里的 `count` 就是写入数量。方案 B 把杂兵数量倍率保持为 1，第 4、5 波直接改写入数。运行时仍经过 `WaveRunner.minionCount`（`WaveRunner.lua:128-138`，调用在 `WaveRunner.lua:507`）：非 Boss 为 `floor(count * mult + 0.5)`，小于 1 则改为 1；Boss 用写入数量，不乘。倍率是 1 且写入数是整数时，结果等于写入数。第 6–10 波没有这两个字段，`minionCount` 把缺省倍率当 1。

出怪间隔是常量 `SPAWN_INTERVAL = 0.8` 秒（`Constants.lua:34-35`）。拍数是 `WaveRunner.spawnIntervalTicks`：`ceil(间隔 / MATCH_TICK)`（`WaveRunner.lua:111-119`）。0.8 / 0.2 = 4，`ceil` 后仍是 4 拍。时钟在 `WaveRunner.advanceSpawnClock`（`WaveRunner.lua:122-126`），战斗循环里调用（`WaveRunner.lua:593-596`）。队列非空才走时钟。第一拍 `ticksUntilSpawn` 从 0 开始，所以第一只在该波第一拍出生，下一只隔 4 拍。这段间隔没有 `task.wait`。每波开始前仍有一次 `task.wait(0.45)`（`WaveRunner.lua:501`），第 1 波也等。这 0.45 秒不是表字段。拍末的 `task.wait(tick)`（`WaveRunner.lua:768`）是战斗拍，不是出怪间隔。`task.wait` 的墙钟是否精确，未确定。`DEBUG_WAVE_TIMING` 打开时，每波打一行墙钟摘要；一局里最先打完的连续 3 波再各打一行每拍 `os.clock` 差值，并带第 1 只怪的出生时刻（`WaveRunner.formatWaveTicksDebug`）。

v2 说明写的是全部波 0.8 秒/只。CSV 只有第 1–5 波，这五行都是 0.8。常量是全局的，所以第 6–10 波也是 0.8 秒/只。CSV 没有和这五行冲突的另一列。

| 波 | 表行 | hp_mult | 数量× | 写入数量 | 运行时数量 |
| --- | --- | --- | --- | --- | --- |
| 1 | Waves.lua:13-19 | 1.0 | 1 | 芽团 ×5 | 芽团 ×5 |
| 2 | Waves.lua:20-29 | 1.5 | 1 | 芽团 ×3，苔藓团 ×3 | 同写入 |
| 3 | Waves.lua:30-36 | 2.0 | 1 | 水坑跳 ×6 | 同写入 |
| 4 | Waves.lua:37-46 | 5.0 | 1 | 灰烬团 ×4，辣椒滚 ×4 | 同写入 |
| 5 | Waves.lua:47-56 | 6.5 | 1 | 静电蓬 ×4，电螨 ×6 | 同写入 |
| 6 | Waves.lua:57-64 | 无字段，按 1 | 无字段，按 1 | 泡泡鼓 ×3，水坑跳 ×3 | 同写入 |
| 7 | Waves.lua:65-73 | 无字段，按 1 | 无字段，按 1 | 泥跳 ×2，灰烬团 ×3，芽团 ×3 | 同写入 |
| 8 | Waves.lua:74-81 | 无字段，按 1 | 无字段，按 1 | 辣椒滚 ×5，静电蓬 ×3 | 同写入 |
| 9 | Waves.lua:82-90 | 无字段，按 1 | 无字段，按 1 | 泡泡鼓 ×3，泥跳 ×2，电螨 ×4 | 同写入 |
| 10 | Waves.lua:91-98 | 无字段，按 1 | 无字段，按 1 | 窑王 ×1，灰烬团 ×3 | 同写入（窑王是 Boss，本来就不乘） |

`wave.boss` 不参与血量。血量看的是敌人模板的 `is_boss`。第 10 波的灰烬团 `is_boss` 为 false，仍走普通系数，而且没有 v2 的额外 `hp_mult`。

## 4. 敌人血量的波次系数

位置：`WaveRunner.enemyHp`，`src/Server/WaveRunner.lua:141-148`。出怪时调用在 `WaveRunner.lua:555`。

```
scale = 若 is_boss 则为 1，否则 1 + (waveIndex - 1) * 0.08
若 is_boss：hp = base_hp * scale
否则：hp = base_hp * scale * (hp_mult 或 1)
```

Boss 模板（目前只有窑王）任何波都是 `base_hp * 1`，不乘 `hp_mult`。v2 表没有 Boss 行，也没有写 Boss 要改。普通怪先乘原来的 0.08 系数，再乘该波的 `hp_mult`。第 6–10 波没有 `hp_mult`，额外倍率是 1，只剩 0.08 系数。这个乘积没有收成配置里的整数。CSV 的 `adjusted_total_hp` 是四舍五入后的整数（例如第 2 波按上面公式相加是 379.08，表上是 379；第 3 波是 556.8，表上是 557）。运行时保留浮点乘积，不改去贴那个整数。

## 5. 基地

- 基地血量上限和开局血量都是 `BASE_HP = 160`：`src/ReplicatedStorage/Shared/Constants.lua:32`，赋给本局在 `WaveRunner.lua:882-883`。
- 这 160 跨波累计。`baseHp` 只在 `WaveRunner.start` 里设一次（`WaveRunner.lua:882`）。波循环开头不把它设回 160，只在已经 ≤ 0 时停掉后面的波（`WaveRunner.lua:493`）。漏怪在 `WaveRunner.lua:613` 从同一份 `session.baseHp` 里减。棉花羊回血和补墙卡也改这份血（`WaveRunner.lua:759`、`346`）。
- 每只漏怪扣除 `max(1, base_damage - thorns)`，`WaveRunner.lua:612-613`。没荆棘时等于上表的 `base_damage`（当前每种怪的 `base_damage` 都 ≥ 3，所以下限 1 不会先触发）。
- 荆棘来自卡牌时为 4，见第 1 节。没拿到卡时是 0。

## 6. 宠物：攻击、射程、攻速

可上场的是 pet_01..pet_08。`base_atk` 和 `base_cooldown` 在 `src/ReplicatedStorage/Config/Pets.lua`。`attack_range` 和 `range_class` 由 `design/tables/MVP-pets.csv` 盖上去，覆盖代码在 `src/ReplicatedStorage/Shared/DesignTables.lua:260-265`。战斗读的是 `attack_range`（`src/Server/CombatPipeline.lua:22`），不读 `base_range`。

下表的 `attack_range` / `range_class` 是加载后的值，和 CSV 第 2–9 行一致。`base_cooldown` 与 CSV 的 `base_cooldown` 列相同。

| id | 名字 | range_class | base_atk | attack_range | base_cooldown（秒） | Pets.lua 的 base_atk / base_cooldown |
| --- | --- | --- | --- | --- | --- | --- |
| pet_01 | 棉花羊 | Melee | 8 | 9 | 1.2 | 75 / 77 |
| pet_02 | 火花狐 | Ranged | 14 | 28 | 0.9 | 96 / 98 |
| pet_03 | 泡泡鸭 | Ranged | 9 | 28 | 1.1 | 117 / 119 |
| pet_04 | 雷豆鼠 | RangedAoE | 12 | 22 | 1.0 | 138 / 140 |
| pet_05 | 蘑菇卫 | Melee | 10 | 9 | 1.3 | 159 / 161 |
| pet_06 | 蜜獾炮 | Ranged | 18 | 28 | 0.85 | 180 / 182 |
| pet_07 | 冰喵 | Ranged | 13 | 28 | 1.0 | 201 / 203 |
| pet_08 | 星云鸦 | RangedLong | 16 | 36 | 1.4 | 222 / 224 |

pet_09..pet_36 是预留行，`enabled = false`，`base_atk = 0`，`base_cooldown = 1`（`Pets.lua:237-251`）。没有战斗用的 `attack_range`。

攻速怎么用：

1. 合成时 `cooldown` 从 `pet.base_cooldown` 起（`CombatPipeline.lua:122`）。有宝石 `cooldown_mult` 就相乘（`CombatPipeline.lua:132-133`）。再乘 `rogue.cooldown_mult`，没有则为 1（`CombatPipeline.lua:189`）。
2. 出手后把这个秒数写回宠物：`WaveRunner.lua:651` `attacker.cooldown = attack.cooldown`。
3. 每拍先减 `MATCH_TICK`（0.2），剩下大于 0 就这一拍不打（`WaveRunner.lua:626-628`）。
4. 进场时的冷却是 `0.4`，不是 `base_cooldown`（`WaveRunner.lua:460`）。第一拍减到 0.2，仍大于 0；最早第二拍才可能出手。
5. 没有单独的「每秒攻击次数」字段。`task.wait(0.2)` 是否等于墙钟，未确定。实际出手间隔会向上落到 0.2 秒的倍数（0.9→1.0，0.85→1.0，1.1→1.2，1.3→1.4），因为冷却按 0.2 扣。

目标：这一拍射程内、`z` 最小（最靠近漏怪线）的敌人（`WaveRunner.lua:646-649`）。射程是欧氏距离，`WaveRunner.inReach` 在 `WaveRunner.lua:311-312`，调用在 `WaveRunner.lua:638`。冷却中不重新选目标；冷却归零后整表重选。

范围攻击打的是这一拍所有在射程内的敌人，每人用自己的伤害再乘主目标那次攻击的 `aoe_factor`（`WaveRunner.lua:743-746`）。雷豆鼠的 `aoe_factor` 是 0.72（`Pets.lua:143`）。不是目标周围固定的 ±6 格方框。穿透打主目标起的前 `pierce_count` 个，伤害用主目标那次攻击的伤害（`WaveRunner.lua:747-751`）。蜜獾炮 `pierce_count` 是 3（`Pets.lua:185`）。

## 7. 成长公式

表：`design/tables/MVP-成长公式-给工程.csv` 第 2–4 行。

| param | value | 行 |
| --- | --- | --- |
| level_growth_mult | 1.18 | 第 2 行 |
| gold_mult | 1.25 | 第 3 行 |
| max_level | 10 | 第 4 行 |

读入：`DesignTables.growth`，`src/ReplicatedStorage/Shared/DesignTables.lua:209-238`。接到常量：`Constants.lua:28-29` 的 `LEVEL_GROWTH_MULT`、`GOLD_MULT`，`Constants.lua:24` 的 `MAX_LEVEL`。

战斗里的等级攻击（`CombatPipeline.lua:77`）：

`damage = pet.base_atk * (LEVEL_GROWTH_MULT ^ (level - 1))`

也就是 `base_atk * 1.18^(level-1)`。Gold 的 1.25 是品质倍率，在这行之后乘上，不是写进这个指数。升级花费表里的 `atk_mult_normal` / `atk_mult_gold` 列没有参与这行计算。

## 8. 槽位坐标

4 人横排。间距 `SLOT_SPACING = 7`，宠物 z 是 `PET_Z = -18`（`WaveRunner.lua:93-94`）。

x 的公式是 `WaveRunner.petSlotX`（`WaveRunner.lua:244-245`）：

`(index - (squadCount + 1) / 2) * 7`

4 人时 index 1..4 的 x 是 -10.5、-3.5、3.5、10.5。内槽是 index 2 和 3，外槽是 index 1 和 4：

- 内槽 x：-3.5 和 3.5。`WaveRunner.innerSlotXs`，`WaveRunner.lua:249-251`。
- 外槽 x：-10.5 和 10.5。`WaveRunner.outerSlotXs`，`WaveRunner.lua:253-255`。

分配在 `WaveRunner.assignSlotXs`（`WaveRunner.lua:262-295`），开局调用在 `WaveRunner.lua:442`。近战按小队顺序占内槽。远程先占两个外槽，内槽有空再占剩下的内槽。第三只近战在这里会报错；编队不会把第三只近战送进来。

v2 说明里外槽写成 ±10，那是当时文档还没给坐标时的假设。代码是 ±10.5。这不是 CSV 数字冲突。

## 9. 元素克制在运行时生效

生效。结算不看开关，直接乘进伤害。

1. `CombatPipeline` 里的 `relation`（`src/Server/CombatPipeline.lua:43-61`）读 `elements.relations`：攻击方等于防守方用 `same`；攻击方的 `beats` 含防守方用 `advantage`；攻击方的 `beaten_by` 含防守方用 `disadvantage`；否则 `neutral`。缺元素 id 也是 `neutral`。
2. 倍率表在 `src/ReplicatedStorage/Config/Elements.lua:99-104`：`advantage = 1.25`，`disadvantage = 0.8`，`same = 0.9`，`neutral = 1.0`。
3. 克制环写在 `Elements.lua:1-4`，并落在各行的 `beats` / `beaten_by`：火克草（`Elements.lua:12`），草克电（`Elements.lua:34`），电克水（`Elements.lua:45`），水克火（`Elements.lua:23`）。
4. `damage *= elementMult` 在 `CombatPipeline.lua:89-95`。副元素只在 `secondary_element ~= nil` 且 `MVP_DUAL_ELEMENT` 打开时参与平均。这个开关是 `false`（`FeatureFlags.lua:29`）。主元素这条乘法没有再问 `MVP_ELEMENTS_MAIN4`。该开关是 `true`（`FeatureFlags.lua:13`），但 `relation` 不调用 `Gate.row`。
5. 进战斗的路径：`CombatPipeline.forInstance` 把 `bundle.elements` 和 `targetElement` 传给 `compose`（`CombatPipeline.lua:251-282`）。`WaveRunner.lua:633` 调用 `deps.combat(..., enemy.element, ...)`。`src/Server/Net.lua:145` 把 `deps.combat` 设成 `CombatPipeline.forInstance`。敌人元素是模板上的 `element`（`WaveRunner.lua:563`）。宠物元素是实例的 `element_mutation`（`CombatPipeline.lua:89`）。

v2 说明里的「±25%」和运行时不完全一样：优势是 1.25，劣势是 0.8 而不是 0.75，同元素是 0.9。

Lune 用火花狐（火，`pet_02`，`element_default`）对电 / 草 / 水 / 火各打一次，伤害比是 1 / 1.25 / 0.8 / 0.9。这是 `CombatPipeline.compose` 的返回值，不是假设。

## 10. Lune 对第 1–5 波的验收模拟

脚本：`tests/wave_v2_accept.luau`。配队用 v2 说明里沿用的典型配队（普通品质，无宝石、无 Rogue）。这个脚本每波把基地单独设成 160，和运行时跨波累计不一样（第 5 节）。漏血是各次 `base_damage` 之和，不把回血减回去。漏怪只数是越过漏怪线的敌人数。清场秒数是战斗拍数 × 0.2，不含波前 0.45 秒。血量倍率是 v3 候选，数量是方案 B 的写入数。验收线仍是第 1–3 波漏血 0，第 4、5 波漏血 10–30，且漏怪只数不超过该波出生数的 70%。

这次跑出来的数：

| 波 | 漏血 | 漏怪只数 | 清场（游戏秒） | 结束时基地 |
| --- | --- | --- | --- | --- |
| 1 | 0 | 0/5（0%） | 9.8 | 160 |
| 2 | 0 | 0/6（0%） | 12.6 | 160 |
| 3 | 0 | 0/6（0%） | 8.8 | 160 |
| 4 | 24 | 5/8（62.5%） | 11.6 | 136 |
| 5 | 23 | 7/10（70.0%） | 13.0 | 137 |

第 1–3 波漏血 0。第 4 波漏血 24，漏怪 5/8。第 5 波漏血 23，漏怪 7/10，正好 70%。清场第 1、2 波 ≥ 5 秒，第 3–5 波 ≥ 8 秒。这张表是每波单独从 160 开的。运行时血量跨波累计，第 4 波结束若漏 24，第 5 波会从 136 接着扣。仓库里没有 `sim_v3_verified` 的逐波漏血原文。Lune 这一轮仍把范围攻击当成射程内全部敌人，穿透 3 个，元素按第 9 节乘，减速关掉。

这一轮 Lune 做不到、所以没写进上表的：

- Studio 里的画面、弹道是否看得见。伤害在进入射程的那一拍结算，弹道是表现（`WaveRunner.lua:96-98`）。
- 减速。时长是 `os.clock()`。模拟把 `slowMul` 固定为 1。第 4 波典型配队有冰喵（`Pets.lua:206`，`slow_mul = 0.45`）。关掉减速会让怪更快。上表的漏血是在减速关闭时跑出来的。
- 完整的 `WaveRunner.run`。Lune 没有 `Vector3` / `Instance`，开局线程会在建零件时停住。上表用的是同一套槽位、血量、出怪时钟和 `CombatPipeline.compose`。
- 第 6–10 波。v2 表没有这几波的典型配队，也没有重算倍率。
- 荆棘、宝石、Rogue、三选一。典型配队模拟里这些都是空的。这三项在运行时怎么进伤害，见第 11 节。

## 11. 宠物命中模式

这一节只写当前代码会执行的结算。`skill_placeholder` 是文案，战斗不读它。默认命中字段在 `Pets.lua:44-60`：`aoe_factor = 1`，`pierce_count = 1`，`summon_factor = 0`，`support_heal = 0`，`slow_mul = 1`，`slow_time = 0`，`tank_bonus = 0`。单只宠物只覆盖写出来的那几项。

出手分派在 `WaveRunner.lua:743-756`。射程内的敌人先按 z 从小到大排序（`WaveRunner.lua:646-649`）。主目标是排第一的那只。射程判定是宠物到敌人的欧氏距离 ≤ 这次攻击的 `range`（`WaveRunner.lua:311-312`、`638`）。`range` 来自 `attack_range`（`CombatPipeline.lua:21-22`）。没有第二套「目标周围固定半径」。

| id | 名字 | mode | 表行 | 穿透字段 | AoE 系数 | 这一拍实际打谁 |
| --- | --- | --- | --- | --- | --- | --- |
| pet_01 | 棉花羊 | support | Pets.lua:80 | 1（默认） | 1（默认） | 只打主目标 |
| pet_02 | 火花狐 | single | Pets.lua:101 | 1 | 1 | 只打主目标 |
| pet_03 | 泡泡鸭 | slow | Pets.lua:122 | 1 | 1 | 只打主目标，并给这只上减速 |
| pet_04 | 雷豆鼠 | aoe | Pets.lua:143 | 1 | 0.72 | 射程内每一只，每人伤害 ×0.72 |
| pet_05 | 蘑菇卫 | tank | Pets.lua:164 | 1 | 1 | 只打主目标，伤害再 ×1.08 |
| pet_06 | 蜜獾炮 | pierce | Pets.lua:185 | 3 | 1 | 射程内 z 最小的前 3 只（不够 3 只就全打） |
| pet_07 | 冰喵 | slow | Pets.lua:206 | 1 | 1 | 只打主目标，并给这只上减速 |
| pet_08 | 星云鸦 | summon | Pets.lua:227 | 1 | 1 | 只打主目标；主目标还活着就再打一次，第二次 ×0.45 |

雷豆鼠的 AoE 是射程内全中。选择半径就是它的 `attack_range`。加载后这个值是 22（`DesignTables.lua:260-265`，第 6 节的表）。系数 0.72 写在 `Pets.lua:143`。结算时系数取主目标那次攻击的 `aoe_factor`，每人的伤害用该人自己的 `damage`（`WaveRunner.lua:743-746`）。所以 AoE 里每个目标按自己的元素结算，再乘这一个 0.72。

穿透用主目标那次攻击的 `damage` 打前 `pierce_count` 个（`WaveRunner.lua:747-751`）。蜜獾炮是 3。被穿透的后面几只不再按自己的元素重算，用的是主目标的伤害（含主目标的元素倍率）。

### 特效有没有进战斗

减速，生效。泡泡鸭 `slow_mul = 0.55`、`slow_time = 1.5`（`Pets.lua:122`）。冰喵 `slow_mul = 0.45`、`slow_time = 1.8`（`Pets.lua:206`）。打中时若 `slow_mul < 1`，把这两项写到这只敌人上（`WaveRunner.lua:670-671`）。移动用 `enemy.z -= speed * tick * slowMul`（`WaveRunner.lua:607`）。`slowUntil` 到期后 `slowMul` 回到 1（`WaveRunner.lua:604-606`）。时长是 `os.clock()` 的秒。移动和冷却按 0.2 拍走。`task.wait(0.2)` 是否等于这 0.2 秒墙钟，未确定。减速写在攻击之后，所以从下一拍的移动开始生效。`slow` 模式走单体分支，只减速主目标。

穿透，生效。蜜獾炮 `pierce_count = 3`（`Pets.lua:185`），分派见上。没有单独的穿透距离；能打到的前提仍是欧氏射程。

召唤，生效的是第二次伤害，没有新单位。星云鸦 `summon_factor = 0.45`（`Pets.lua:227`）。主目标挨完第一下并且还活着时，再扣 `damage * 0.45`（`WaveRunner.lua:754-756`）。第一下已经把主目标打到 0 血，就没有第二下。`src` 里没有按这个技能生成宠物或零件。`skill_placeholder` 写的是「召唤小鸦1只」（`Pets.lua:218`），战斗不读这句。

蘑菇卫 +8%，生效，加在伤害上。`tank_bonus = 0.08`（`Pets.lua:164`）。`tank_bonus > 0` 时 `damage *= (1 + tank_bonus)`（`CombatPipeline.lua:230-231`）。这行在元素、宝石、灼烧平加、肉鸽攻击加成之后。嘲讽没有结算：`base_skill` 是 `skill_taunt`（`Pets.lua:154`），`WaveRunner` 的选目标只按 z 和射程，不读嘲讽。

棉花羊回基地 4，生效。`support_heal = 4`（`Pets.lua:80`）。这一拍打出去之后 `session.baseHp = min(baseMax, baseHp + support_heal)`（`WaveRunner.lua:758-759`）。`baseMax` 只在开局设成 `BASE_HP` 160（`WaveRunner.lua:883`）。回复不会超过 160。没打到人就不回（冷却空了但射程内没人时在 `WaveRunner.lua:643-644` 直接跳过）。`skill_placeholder` 写的是「友方小幅回能」（`Pets.lua:71`），战斗不加宠物能量，加的是基地血。

### 元素克制

生效，乘进每次 `compose` 的 `damage`。关系函数 `CombatPipeline.lua:43-61`。`damage *= elementMult` 在 `CombatPipeline.lua:89-95`。数值在 `Elements.lua:99-104`：优势 1.25，劣势 0.8，同元素 0.9，其余 1.0。环是火克草、草克电、电克水、水克火（`Elements.lua:12`、`34`、`45`、`23`）。调用链：`WaveRunner.lua:633` 把 `enemy.element` 交给 `deps.combat`，`Net.lua:145` 把它接到 `CombatPipeline.forInstance`。副元素要 `MVP_DUAL_ELEMENT`，该开关是 false（`FeatureFlags.lua:29`）。主元素这行乘法不再查 `MVP_ELEMENTS_MAIN4`。

单体、减速、坦克、支援的那一下用主目标的元素。AoE 每人用自己的元素，再乘主目标的 `aoe_factor`。穿透的每一发都用主目标的伤害。

### 荆棘、肉鸽卡、宝石

本局加成从空表开始（`WaveRunner.lua:887` 的 `mods = {}`）。战斗把 `session.mods` 当作 `rogue` 传进 `compose`（`WaveRunner.lua:633`）。

荆棘生效，只减少漏怪扣血。卡是 `card_thorns`，`thorns = 4`（`RogueCards.lua:86-89`）。`applyCard` 把除冷却、金币、立即治疗以外的数值相加进 `mods`（`WaveRunner.lua:341-348`）。漏怪时 `leak = max(1, enemy.damage - thorns)`（`WaveRunner.lua:612`）。`enemy.damage` 是 `base_damage`，不随波放大。扣血最少是 1。代码不把这 4 点打回漏掉的那只怪。电螨 `base_damage` 是 3，有 4 点荆棘时漏血是 1。

肉鸽卡在击杀数是 `ROGUE_EVERY_KILLS` 的倍数时出现。这个常量是 4（`Constants.lua:36`）。`MVP_ROGUE` 为 true（`FeatureFlags.lua:20`）才发牌（`WaveRunner.lua:404-408`）。一次抽 3 张，牌组里不重复（`RoguePicker.lua:15-29`）。下一次击杀再抽时重新从全部启用卡里抽，所以同一张可以在后面的选择里再拿到。12 秒内没选就用这次抽出的第一张（`WaveRunner.lua:374-380`）。选牌时战斗循环停在 `offerRogue` 里。

| 卡 | stat | 行 | 战斗里实际发生的事 |
| --- | --- | --- | --- |
| 尖牙打磨 | atk_percent 0.12 | RogueCards.lua:5-8 | `damage *= (1 + atk_percent)`（`CombatPipeline.lua:188`）。多次获得会相加 |
| 轻爪 | cooldown_mult 0.9 | RogueCards.lua:14-17 | `mods` 里连乘（`WaveRunner.lua:343-344`），再乘到冷却（`CombatPipeline.lua:189`） |
| 远眺 | range_add 3 | RogueCards.lua:22-25 | 远程射程 +3（`CombatPipeline.lua:33-40`）。近战不加，并且射程不超过 10（`CombatPipeline.lua:27-31`） |
| 找破绽 | crit_chance 0.1 | RogueCards.lua:30-33 | 每次伤害乘 `(1 + crit_chance * CRIT_BONUS)`（`CombatPipeline.lua:149-150`）。`CRIT_BONUS = 0.5`（`Constants.lua:30`）。0.1 就是每下 ×1.05。没有随机判定 |
| 余烬 | burn_flat 4 | RogueCards.lua:38-41 | 加进这一下的伤害（`CombatPipeline.lua:121`、`151`）。没有按秒跳的灼烧 |
| 粘液 | slow_bonus 0.1 | RogueCards.lua:46-49 | 只改已经在减速的宠物：`slow_mul = clamp(slow_mul - slow_bonus, 0.15, 1)`（`CombatPipeline.lua:227-228`）。泡泡鸭变成 0.45，冰喵变成 0.35。不减速的宠物保持 1 |
| 溅射 | aoe_bonus 0.12 | RogueCards.lua:54-57 | 加到 `aoe_factor`（`CombatPipeline.lua:219`）。只有 `mode == "aoe"` 会乘这个系数。雷豆鼠变成 0.84 |
| 捡硬币 | coin_mult 1.25 | RogueCards.lua:62-65 | 击杀掉落的金币再乘这份倍率（`WaveRunner.lua:395-398`，`DropService.lua:54-58`）。过关和失败的固定金币只用 `deps.coinMult()`（`WaveRunner.lua:819-825`），不读 `mods.coin_mult` |
| 补墙 | base_heal 18 | RogueCards.lua:70-73 | 选中当下 `baseHp` 加 18，不超过 `baseMax`（`WaveRunner.lua:345-346`）。不进 `mods` |
| 小跟班 | summon_bonus 0.15 | RogueCards.lua:78-81 | 加到 `summon_factor`（`CombatPipeline.lua:221`）。只有星云鸦的第二下用它，0.45 变成 0.60 |
| 荆棘墙 | thorns 4 | RogueCards.lua:86-89 | 见上面的漏怪公式 |
| 融合共鸣 | fusion_atk 0.1 | RogueCards.lua:94-97 | 这只宠物有通过 `Gate.row` 的 `fusion_id` 时，加进攻击百分比（`CombatPipeline.lua:177-181`）。没融合的宠物不加 |

宝石从宠物的 `sockets` 读出，槽位是 `head` / `body` / `claw`（`Constants.lua:42`，查找在 `CombatPipeline.lua:251-264`）。`Gate.row` 要求 `enabled ~= false`，并且 `flag` 为空或对应开关为 true（`Gate.lua:9-20`）。

| 宝石 | 行 | 开关 | 镶上之后 |
| --- | --- | --- | --- |
| 白晶·锋芒 | Gems.lua:5-17 | MVP_GEMS true（FeatureFlags.lua:14），enabled true | 攻击 +8%：`damage *= (1 + atk_percent)`（`CombatPipeline.lua:130`、`148`） |
| 绿晶·轻爪 | Gems.lua:19-30 | 同上 | 冷却 ×0.9（`CombatPipeline.lua:132-133`） |
| 蓝晶·余烬 | Gems.lua:32-43 | 同上 | 这一下伤害 +3（`CombatPipeline.lua:131`、`151`）。没有持续灼烧 |
| 形态石·散射 | Gems.lua:45-56，形态 GemMorphs.lua:7-14 | MVP_GEM_MORPHS true（FeatureFlags.lua:15） | 伤害 ×0.55（`CombatPipeline.lua:159-160`）。弹道名字改成 `split_shot`。`pellets = 3` 和 `spread_deg = 18` 只写在 `GemMorphs.lua:11`，`src` 里没有别的地方读这两项，出手次数仍按宠物自己的 mode |
| 形态石·弹跳 | Gems.lua:58-69，形态 GemMorphs.lua:16-22 | 同上 | 伤害 ×0.8。`bounces = 2` 只写在 `GemMorphs.lua:20`，没有跳弹结算 |
| 形态石·贯穿 | Gems.lua:71-83，enabled false | 行被 `Gate.row` 关掉 | 不进战斗。形态行 `morph_pierce` 也是 enabled false（`GemMorphs.lua:32`） |
| 橙晶·首领 | Gems.lua:85-98，enabled false | 行被关掉 | 不进战斗。`compose` 里也没有按 `is_boss` 判断宝石攻击 |

两颗形态石同时镶上时，先遇到的那颗生效，后一颗只把 `morph_conflict` 标成 true（`CombatPipeline.lua:136-144`）。`WaveRunner` 不读 `morph_conflict`。

宝石套装不生效。`MVP_GEM_SETS` 是 false（`FeatureFlags.lua:30`），整段跳过（`CombatPipeline.lua:193`）。余烬套的 +6% 写在 `GemSets.lua:6-11`，这行到不了伤害。
