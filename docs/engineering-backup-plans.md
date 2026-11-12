# 工程预案（备用方案，等 hanchen 讨论）

本文只记备用方案，不改玩法。每一段开头标明来源：

- **代码事实**：当前分支能指到文件和行号的行为。
- **推测**：为了讨论写出的做法。还没进代码。
- **未确定**：缺数字或缺决定。本文不补猜测值。

仓库里没有「塑战场」这个名字。现有战场只有 `WaveRunner` 的车道。第 2 节把第三视角方案落在这条车道上。若塑战场是另一张地图，范围未确定。

## 0. 建议顺序

存档重建放在最前。体型、体重、蛋来源一旦写进实例，旧档的形状就变了。先定白名单和新存档键，再让抽蛋写入这些字段，最后才让战斗去读。

| 顺序 | 项 | 依赖 | 可以并行的部分 |
| --- | --- | --- | --- |
| 1 | 存档重建：新 DataStore 键、blob 里的 `schema_version`、顶层和宠物实例的显式白名单 | 无。先于任何新宠物字段 | 无 |
| 2 | 数据表落地，战斗先不读：蛋类型、体重区间、体型档、缩放与上限、稀有度特效预算 | 顺序 1 的字段名单。表内系数未确定，可以先空着 | 第三视角的最小档（只改镜头）不读这些表 |
| 3 | 战斗在固定站位上读取体型缩放 | 顺序 2 的表有了 hanchen 确认的系数和上限 | 无 |
| 4 | 巨型宠物的站位、碰撞、同屏和 Streaming | 顺序 3 的模型缩放上限。碰撞策略本身未确定 | 客户端特效分级要等特效改由客户端生成 |
| 5 | 第三视角最小档：镜头跟着角色，宠物仍站槽位，玩家不造成伤害 | 不依赖存档。依赖现有对局镜头 | 可与顺序 2 并行 |
| 6 | 第三视角中档：宠物跟随、半场跑动、手持武器，命中仍在 0.2 秒 tick 上由服务端结算 | 顺序 5 的镜头。武器若要存档，还要顺序 1。半场边界未确定 | 无 |
| 7 | 第三视角完整档：预测、动画、特效分级、Streaming | 顺序 4 和顺序 6 | 无 |

4 合 1 规则（`PetCombine.lua`、`CombineService.lua`）不在本预案的改动范围内。

## 1. 宠物数据模型

### 1.1 代码事实：现在存了什么、战斗读了什么

抽蛋只有两个池，都在 `src/ReplicatedStorage/Config/EggPools.lua`：

- `starter`（日常蛋），花费 `egg_token` 10，`flag = MVP_EGG_STARTER`（`EggPools.lua:5-38`）。
- `event_rainbow`（活动彩虹蛋），花费 40，`allows_event_qualities = true`，`flag = MVP_QUALITY_RAINBOW`（`EggPools.lua:40-59`）。该开关当前是 `false`（`FeatureFlags.lua:26`）。

池内 `entries[].weight`、品质的 `egg_weight`、元素的 `element_weights` 都是抽取权重。`EggService.hatch` 用 `Roll.weighted` 抽宠物、品质、元素（`src/Server/EggService.lua:56-131`）。保底只改权重：`rare_plus` 从第 50 抽抬到第 80 抽封顶（`EggPools.lua:21-25`，`EggService.lua:16-26`）。这些 weight 不是体重，也没有区间。

稀有度在 `src/ReplicatedStorage/Config/Rarities.lua:5-11`：`Common`、`Rare`、`Epic`、`Legendary`、`Mythic`。行上只有 `id`、`sort`、`rare_plus`。`Mythic` 没有宠物使用。稀有度参与保底带（`EggService.lua:59-61`、`134-139`），不参与伤害，也没有特效字段。

品质在 `src/ReplicatedStorage/Config/Qualities.lua`。战斗用 `stat_multiplier`：普通 1.0、闪光 1.1、金 1.25、钻 1.4、彩虹 1.55、星河 / 蜃景 1.7 且 `enabled = false`。当前打开的品质开关只有 `MVP_QUALITY_NORMAL_GOLD`（`FeatureFlags.lua:11`）。闪光、钻、彩虹的开关是 `false`。

伤害起点在 `src/Server/CombatPipeline.lua:77`：`base_atk * LEVEL_GROWTH_MULT^(level-1)`，然后乘品质、元素、活动、外观、宝石和肉鸽。没有体型乘数。射程读 `attack_range`（`CombatPipeline.lua:21-40`）。近战忽略 `range_add`，并且不超过 `MELEE_RANGE_CAP = 10`（`CombatPipeline.lua:19`、`27-31`）。

宠物模板没有血量字段（`Pets.lua` 的 `PetTemplate`，`Pets.lua:19-42`）。对局里扣血的是敌人 `hp` 和基地 `session.baseHp`。基地 160 在 `Constants.lua:32`，一局只赋一次（`WaveRunner.lua:882-883`）。

对局模型是服务端锚定的方块，不碰撞：

- `part` 把 `Anchored = true`、`CanCollide = false`（`WaveRunner.lua:71-77`）。
- 宠物方块固定 `Vector3.new(3, 3.5, 3)`，站在槽位 x、`PET_Z = -18`（`WaveRunner.lua:93`、`446-461`）。
- 四格间距 `SLOT_SPACING = 7`。满编时内槽 x 为 ±3.5，外槽 x 为 ±10.5（`WaveRunner.lua:244-255`）。
- 车道方块 `Vector3.new(36, 1, 100)`（`WaveRunner.lua:432`）。
- 小兵方块 `2.6`，Boss 方块 `6, 7, 6`（`WaveRunner.lua:558`）。
- 命中用脚本里的 x / z，不用零件位置：`WaveRunner.inReach`（`WaveRunner.lua:311-312`）。

特效也在服务端，没有分级，没有粒子发射器。每次命中生成 1 个弹体 Part、2 个 Attachment、1 条 `Trail`（`Lifetime = 0.28`），飞行结束后再生成 1 个 `HitFlash` 球，0.15 秒后销毁（`WaveRunner.lua:685-735`）。AoE 对射程内每只敌人各打一套。同屏模型数没有上限。`StreamingEnabled` 在 `src/` 和 `default.project.json` 里都没有设置。线上地点开没开 Streaming，未确定。

存档键是 `CutePetsVsBrainrot_Profile_v1`（`src/Server/ProfileService.lua:22`）。`pack` 只写出这些顶层键（`ProfileService.lua:30-42`）：`coins`、`egg_tokens`、`vip`、`pets`、`formation`、`materials`、`gems`、`pity`、`seq`、`stats`。`log` 不进存档。blob 里没有 `schema_version`。`Types.schema_version = 1` 只写在模块上（`src/ReplicatedStorage/Shared/Types.lua:8`），`pack` 不读它。

`pack` 把 `pets` 整表写入，不按字段过滤。读取时只要求 `pets` 是 table（`ProfileService.lua:98`）。所以宠物实例上多出来的键会跟着存回去；顶层多出来的键会被 `pack` 丢掉。`Types.petInstanceFields`（`Types.lua:9-22`）是契约名单，不是存档过滤器。

`ProfileFactory.addPet` 实际写下的实例字段（`ProfileFactory.lua:32-43`）：`instance_id`、`pet_id`、`quality_mutation`、`element_mutation`、`event_traits`（空数组）、`equip_slots`（空表）、`sockets`（空表）、`fusion_generation`（0）、`level`、`xp`（0）。之后 `FuseService` 会写 `fusion_id`。`secondary_element` 在契约里，创建时不写。孵出时不记录来自哪个蛋池。

`formation` 是实例 id 列表，由 `SquadPlan.tryField` 写入（`SquadPlan.lua:190`），编队人数上限 `SQUAD_SIZE = 4`（`Constants.lua:31`）。

`StarterPlayer.CharacterWalkSpeed` 在 `default.project.json` 里是 16。对局只在开场把角色传送到原点 + `(0, 6, 24)`（`WaveRunner.lua:464-471`）。之后没有每拍拉回，也没有改 `WalkSpeed`、没有关操作。角色不进攻击者列表。

### 1.2 推测：数据驱动字段

系数、区间端点、上限数值全部未确定。先把字段名定下来，避免和现有的抽取权重撞名。

配置（不进玩家存档，进 Config 或设计表）：

| 表 | 字段 | 作用 |
| --- | --- | --- |
| 现有 `EggPools` 加行 | `id`、`cost`、`entries`、`flag` | 新蛋类型是新的一行，抽蛋代码继续走 `EggService.hatch`，不按蛋名字写分支 |
| `SizeBands`（新） | `id`、`sort`、`body_weight_min`、`body_weight_max` | 体重区间。字段名用 `body_weight`，和 `entries.weight`、`egg_weight` 分开 |
| `SizeTiers`（新） | `id`、`sort`、`band_id`、`damage_mult`、`range_mult`、`hp_mult`、`fx_grade` | 体型档。第 4 节把它收成 4 档称号，并拆掉单一的 `model_scale` |
| `SizeCaps`（新，一行） | `damage_mult_max`、`range_mult_max`、`hp_mult_max`、`model_scale_max`、`apply_melee_cap_after_scale` | 上限。近战现有上限 10 是在 `attackRange` 末尾。缩放乘在这个上限之前还是之后，未确定 |
| `RarityFx`（新） | `rarity`、`fx_id`、`trail`、`flash`、`particle_rate`、`max_particles` | 稀有度特效。稀有度仍读模板 `Pets.rarity`，不复制到实例上 |

缩放公式的形状未确定，二选一，都放在表里，不写进 `CombatPipeline` 的常数：

- 分档：该档的 `damage_mult` / `range_mult` / `hp_mult` 直接乘。档内体重不再细分。
- 连续：`clamp(1 + k * (body_weight - w0), mult_min, mult_max)`。`k`、`w0`、两端都未确定。

建议先用分档。连续公式只有在「同一档里体重还要影响数值」被确认之后再加列。

插入点建议是 `CombatPipeline.compose` 里单独一步，名字 `size`，乘在 `base_atk * growth^(level-1)` 之后。它和品质、元素分开记，避免以后按品质名写分支。射程建议在 `attackRange` 里乘 `range_mult`，并显式决定还受不受近战 10 的限制。

「血量」乘到哪里，未确定。宠物没有血量字段。两个候选都还没被选：

- 宠物自己的可被攻击生命。这是新系统，现有 tick 不打宠物。
- 对基地 160 的加成。现有基地血是本局一份，不按宠物分。

在选定之前，`hp_mult` 只留在表里，战斗不读。

孵化时掷出的、以后改表也不该重算的值，才进存档。算出来的伤害、射程、最终血量不进存档。

### 1.3 推测：存档白名单

新存档键建议为 `CutePetsVsBrainrot_Profile_v2`。v1 键保留，不在读取时改写。v1 要不要把金币和宠物抄进 v2、抄进来的旧宠物用哪一档默认体型，未确定。默认体型未确定，所以不要在本预案里写一个数字。

blob 顶层增加 `schema_version`。`pack` 和 `hydrate` 都按白名单拷贝。不在名单里的顶层键丢掉，不在名单里的宠物键丢掉。这和今天「宠物整表原样写入」不同，所以要先于新字段上线。

顶层白名单沿用现有 `pack` 的键，加上 `schema_version`：`schema_version`、`coins`、`egg_tokens`、`vip`、`pets`、`formation`、`materials`、`gems`、`pity`、`seq`、`stats`。

宠物实例白名单：

| 字段 | 现在 | 预案 |
| --- | --- | --- |
| `instance_id`、`pet_id`、`quality_mutation`、`element_mutation`、`level`、`xp` | 已写 | 保留 |
| `event_traits`、`equip_slots`、`sockets`、`fusion_generation`、`fusion_id`、`secondary_element` | 契约里有；后两个按需出现 | 保留 |
| `egg_pool_id` | 不存。孵出后看不出来自哪个池 | 新增。只有蛋类型会影响永久结果时才需要；若结果已经全部落在 `pet_id` / 品质 / 元素上，可以不存。未确定 |
| `body_weight` | 无 | 不新增。第 6 节改存整数 `weight_u`，不存千克浮点 |
| `size_table_version` | 无 | 新增。掷称号时用的 `QualityWeightRates` 版本 |
| `weight_title_id` | 无 | 新增。第 4 节。四档称号之一，由 `weight_u` 查表得到后写入，战斗不重算 |
| `weight_u` | 无 | 新增。第 6 节。整数。1 表示一个量子（建议 0.01 kg） |

第 6 节用整数 `weight_u` 查表得到 `weight_title_id`，两份都写入。不存千克浮点。同一 `size_table_version` 下，改缩放不会改已掷定的称号。

稀有度、特效档、`model_scale`、三项乘数都不进实例。它们由 `pet_id` 的模板稀有度和体型表推出。

材料、宝石、`pity`、`stats` 的内部形状这次不动。`formation` 仍是实例 id 列表。

### 1.4 推测：巨型宠物的站位、碰撞、性能

碰撞三案，未选：

- A. 继续锚定、不碰撞。方块按 `model_scale` 放大，命中仍用槽位 x / z 和 `attack_range`。视觉可以重叠，判定不跟零件走。
- B. 判定盒和视觉缩放分开，仍然锚定。判定盒上限单独一列，未确定。
- C. 取消锚定，改物理碰撞。这和现在「脚本写 `part.Position`、命中读 x / z」冲突，放到第 2 节完整档，不进数据阶段。

站位事实：间距 7，宠物方块宽 3。`model_scale * 3` 大于 7 时，相邻宠物的方块会叠在一起。内槽到外槽的中心距也是 7。车道宽 36。缩放上限要同时看间距和车道宽。具体上限未确定。近战只能站内槽这条规则（`assignSlotXs`，`WaveRunner.lua:262-294`）在宠物离开槽位之前仍然有效。

同屏：一局一个文件夹 `Match_<UserId>`，原点按 `slotSerial * 220` 排开（`WaveRunner.lua:425-429`）。本局宠物最多 4 个方块，加上本局还活着的敌人方块。活着的敌人数没有上限字段。另一名玩家的车道在约 220 格外。特效数量等于命中次数：AoE 一次出手可以给射程内每只敌人各一套弹体和闪光。

Streaming：代码不设置 `Workspace.StreamingEnabled`。命中不读零件，零件被流式卸掉不会停掉现有结算，只会少看到模型。若以后客户端用零件位置瞄准，这条就不再成立。预案是对局文件夹用 `ModelStreamingMode.Persistent`，战斗状态留在服务端数字上。地点是否已经打开 Streaming，未确定，讨论前要在 Studio 看一次 `Workspace.StreamingEnabled`。

客户端特效分级现在做不到：弹体和闪光都由服务端建在对局文件夹里，没有按玩家分档。分级要等特效改到客户端生成。档位建议四档：`off`、`low`、`mid`、`high`，每档一行，列 `max_bolts`、`trail`、`flash`、`particle_rate`。数字未确定。稀有度表的 `fx_grade` 是该宠物想用的档，客户端设置是本机允许的最高档，取更低的那一档。

## 2. 玩家第三视角参战

### 2.1 代码事实：和 0.2 秒 tick 的距离

- 模拟步长 `MATCH_TICK = 0.2`（`Constants.lua:33`）。敌人移动、冷却、命中、出怪都在这个循环里，循环末尾 `task.wait(tick)`（`WaveRunner.lua:768`）。出怪间隔按 `ceil(SPAWN_INTERVAL / MATCH_TICK)` 计拍，不用 `task.wait` 当间隔（`WaveRunner.lua:111-119`、`514`）。
- 对局镜头是 `Scriptable`，从 `focus + (0, 52, 38)` 看向 `focus + (0, 2, 0)`（`Lobby.client.lua:355-368`）。对局结束才把 `Scriptable` 设回 `Custom`。
- 宠物坐标在开场写入后，x 和 z 不再改（`WaveRunner.lua:454-461`）。宠物不跟随角色。
- 命中已经在服务端：`inReach` 比较双方 x / z 和射程。客户端没有上报伤害的远程事件。现有远程是开局、编队、抽蛋、升级、合成、融合、宝石、肉鸽三选一和状态推送（`default.project.json` 的 `Remotes`）。
- 角色开场传送一次，之后不参与攻击者列表。`CharacterWalkSpeed` 为 16，对局不读取它。

### 2.2 推测：服务端权威和防作弊

客户端只上报意图：移动方向、瞄准点、是否开火。服务端每拍做这些事，并丢弃客户端带来的伤害数字、命中列表和坐标终值：

- 位移不超过本拍允许的距离。允许距离未确定。现成的 16 格/秒只是地点里的步行速度，对局还没用它。
- 坐标夹在车道半场里。半场的 z 边界未确定。车道零件相对原点的 z 大约覆盖中心两侧各 50 格；宠物线在 z = -18，漏怪线在 z = -46，出怪 z 从 22 起。
- 开火受武器冷却约束。冷却和现有宠物一样，每拍减 `MATCH_TICK`，剩余大于 0 就不开火。间隔用拍数，不用 `task.wait`。
- 命中用服务端坐标调用现有 `inReach`。射程来自武器配置，不来自客户端。
- 武器伤害走 `CombatPipeline.compose` 的同一种步骤记录，不在客户端算。

防作弊的验收是：改客户端上报的伤害、坐标或「已经命中」列表，服务端结算不变。具体作弊步骤不写进本文。

### 2.3 推测：三个工作量档

档位按要动的代码面分，不按日历。

**最小。** 只改对局镜头，让它跟在角色后方。宠物仍站 ±3.5 / ±10.5，仍不移动。玩家不造成伤害。0.2 秒循环不改。涉及 `Lobby.client.lua` 的 `applyCamera`。镜头偏移未确定。Lune 看不到镜头。验收是 Studio：开局后镜头在角色后侧，结束对局后回到大厅镜头；同一套波次在 Lune 里的漏血和清场与改镜头之前一致。

**中。** 仍是一条 0.2 秒循环。每拍开始时服务端按意图更新角色坐标和每只宠物的跟随坐标，再跑现有的冷却和 `inReach`。宠物跟随的拴绳长度未确定。半场跑动用上一节的夹取。手持武器是攻击者列表里的额外一条，模板用新的数据行（伤害、射程、冷却、命中模式都未确定），不写死在 `WaveRunner` 里。

相对现在的改动面：

- `WaveRunner` 的战斗循环增加角色坐标和跟随坐标的更新，以及一名武器攻击者。`task.wait(MATCH_TICK)` 仍在循环末尾，每拍一次。
- 新增一个意图远程。状态推送里增加服务端确认过的角色坐标，客户端镜头读这份坐标。
- 夹取、跟随、武器冷却做成纯函数，让 Lune 能测，不依赖 `Vector3` 和角色零件。
- 固定槽位的测试（内槽 ±3.5、外槽 ±10.5、第三只近战不上场）仍然描述开场编队。宠物开始跟随之后，这组坐标不再是整场位置。验收要分开写：编队规则仍限制谁上场；位置不再断言整场停在槽位上。

**完整。** 在中档之上增加客户端预测和对账、武器和宠物动画、特效改由客户端按分级生成、巨型宠物的碰撞案 C、以及 Streaming。模拟拍仍建议保持 0.2 秒。表现帧和模拟拍分开，避免再引入一套和 `MATCH_TICK` 并行的 `task.wait` 间隔。减速现在用 `os.clock`（`WaveRunner.lua:671`），和模拟拍已经是两套钟；完整档不要再加第三套。

### 2.4 推测：风险和验收

| 风险 | 出现在哪一档 | 验收 |
| --- | --- | --- |
| 镜头改了，波次数值却变了 | 最小档就该证明它不变 | Lune 波次验收与改镜头前同一张表 |
| 角色在俯视镜头下已经能走动，和「站桩对局」的印象不一致 | 现状。代码没有锁移动 | Studio 看开局后角色能否离开传送点。结果未确定，要实测 |
| 跟随之后近战内槽规则还在，但位置已经不在 ±3.5 | 中档 | 编队测试仍限制上场近战 ≤ 2；位置测试改为拴绳和半场夹取 |
| 客户端报伤害或报命中 | 中档及以后 | 篡改意图包后，服务端伤害和命中列表不变 |
| 武器伤害让第 1–3 波或第 4–5 波漏血离开现有验收带 | 中档，一旦武器真的造成伤害 | 先把武器伤害配成 0 跑通夹取和跟随，再单独开一行验收。不把现有波次验收线挪过去 |
| 巨型缩放和跟随拴绳叠在一起，模型重叠或射出车道 | 顺序 4 加中档 | 用 `model_scale_max` 和车道宽 36、间距 7 做断言。上限数字未确定之前只断言「缩放后的宽度不超过表里的上限」 |
| 特效仍由服务端生成，客户端分级无效 | 在完整档把特效移走之前 | 数一拍里服务端创建的 `Trail` 数。分级上线后，服务端创建数应为 0，客户端不超过该档 `max_bolts` |
| Streaming 卸掉零件后，若命中改读零件位置，会打空 | 只有命中改读零件时 | 保持命中读服务端 x / z。卸掉零件时结算仍发生 |
| 存档先于白名单写入 `body_weight` | 顺序写反时 | v2 键的 `pack` 拒绝名单外的宠物键；v1 键不被写入 |

中档和完整档的手感、动画、特效是否看得见，Lune 不能证明，要 Studio。Lune 能证明的是夹取、跟随距离、冷却拍数、服务端命中和不读客户端伤害。

## 3. 依赖小结

- 存档重建依赖现有 `pack` / `hydrate` / `Types.petInstanceFields` 的差距。它不依赖体型系数。
- 体型表依赖白名单里已经有 `body_weight` 和 `size_table_version`。
- 战斗读缩放依赖体型表的系数和上限已确认，并依赖「血量乘到哪里」已选定。
- 巨型碰撞案 A / B 依赖模型缩放上限。案 C 依赖第三视角完整档。
- 客户端特效分级依赖特效离开服务端。稀有度特效表可以先写，分级晚于它。
- 第三视角最小档只依赖现有 `applyCamera`，可以和数据表并行。
- 第三视角中档依赖最小档的镜头，以及一个新的意图远程。武器若永久存在，还依赖存档白名单。半场边界、拴绳、武器数值都未确定。
- 第三视角完整档依赖中档的服务端坐标，以及巨型宠物那一节的 Streaming 决定。
- 第 4 节的展示缩放和战场缩放分成两张表，依赖白名单里的 `weight_title_id`。战场缩放上限先于战斗读取缩放。
- 彩虹碎片是 `materials` 里的新材料 id，沿用现有材料存档。合成彩虹会改 `quality_mutation`，并在同一处重掷称号。概率披露读和掷骰同一张表，排在开关打开之前。

## 4. hanchen 的新要求

这一节覆盖第 1.2 节里「一张 `SizeTiers` 加一列 `model_scale`」和「小、中、大、巨大、巨型」五档。下面以这一节为准。数值仍由策划定，本文不填。

### 4.1 代码事实：展示、战场、品质、掉落现在各是一条路

大厅宠物列表是文字按钮，没有三维模型。一行文字是名字、品质、元素、等级（`Lobby.client.lua:447-455`）。对局宠物是服务端方块，尺寸写死 `Vector3.new(3, 3.5, 3)`（`WaveRunner.lua:446-450`）。两处都没有缩放字段，所以展示尺寸和战场尺寸现在无从分开。

品质 `Diamond`、`Rainbow` 的 `from_egg` 都是 `false`，`from_event_egg` 是 `true`（`Qualities.lua:40-60`）。日常蛋 `allows_event_qualities = false`（`EggPools.lua:20`），活动彩虹蛋才允许这两档，而且 `MVP_QUALITY_DIAMOND`、`MVP_QUALITY_RAINBOW` 都是 `false`（`FeatureFlags.lua:25-26`）。四合一只有到金、到钻两条；到钻的开关 `MVP_COMBINE_DIAMOND` 是 `false`（`PetCombine.lua:17-28`，`FeatureFlags.lua:27`）。没有「到彩虹」的合成规则。

击杀掉落走 `LootTables` 的 `rolls`：每条独立 `chance`，数量是 `[min, max]` 的整数（`LootTables.lua:1-3`，`DropService.lua:19-49`）。材料进 `profile.materials` 的堆叠（`DropService.lua:71-78`，`ProfileFactory.lua:84-98`）。通关只加金币和蛋币（`WaveRunner.lua:818-820`），不加材料。`BrainrotDrops` 是给校验用的摘要，`ValidateConfig` 会核对应敌人有没有掉落行。

客户端能看到的概率只有日常蛋保底进度：`保底 pulls/ceiling`（`Lobby.client.lua:379`，数据来自 `StateView.lua:160-164`）。品质权重、宠物权重、掉落 `chance` 都不下发。`EggPools.lua:2-3` 的注释写明赔率是写死的，但界面没有把那些权重列出来。保底改的是宠物稀有度权重（`EggService.lua:16-26`），不改品质的 `egg_weight`。

### 4.2 推测：展示缩放和战场缩放分成两张表

四档称号见 4.3。两张表都按称号 id 各一行，不共用一个缩放数。

| 表 | 字段 | 谁读 |
| --- | --- | --- |
| `DisplayScale` | `title_id`、`sort`、`model_scale` | 展示。大厅现在没有模型，读这张表的界面未确定 |
| `BattleScale` | `title_id`、`sort`、`model_scale` | 只给 `WaveRunner` 的宠物方块。命中仍用 x / z 和 `attack_range`，不读方块尺寸 |

战场另有一行上限 `BattleScaleCaps`：`scale_cap`、`max_width_studs`、`max_height_studs`。三个数都未确定。服务端用的战场倍率是 `min(BattleScale.model_scale, scale_cap)`，再乘现在的 `3, 3.5, 3`。`max_width_studs` 用来挡住视角：结果宽度和高度不得超过这行。车道宽 36、槽距 7 是现成的重叠参照（`WaveRunner.lua:94`、`432`），上限是否必须小于槽距，未确定。展示表没有这行上限，展示可以比战场更大。

可读差距用整数百分，不把 1.10 放进浮点。1.10 倍阶差写成 `gap_percent = 110`。缩放仍是整数比 `scale_num / scale_den`。后一档不窄于这个阶差，当且仅当 `next_num * prev_den * 100 >= prev_num * next_den * gap_percent`。展示和战场各有自己的 `gap_percent`，具体取 110 还是别的整数，未确定。校验失败就拒绝这张表，不让战斗读一个看不出档差、或高过上限的战场缩放。

### 4.3 推测：四档称号、伤害和射程、巨型只出在钻和彩虹

称号用占位名，策划定稿时只改显示名，不改 id：

| id | 占位称号 | 巨型 |
| --- | --- | --- |
| `title_a` | 占位·甲 | 否 |
| `title_b` | 占位·乙 | 否 |
| `title_c` | 占位·丙 | 否 |
| `title_giant` | 占位·巨型 | 是 |

`WeightTitles` 每行：`id`、`sort`、`title_placeholder`、`title`（定稿前空着）、`skill_damage_mult`、`range_bonus`、`range_bonus_kind`。系数和加成的数未确定。`range_bonus_kind` 取 `add`（加上去，和肉鸽远眺的 `range_add` 同一种）或 `mult`（乘上 `attack_range`）。用哪一种，未确定。

现有伤害没有单独的「技能伤害」通道。一次攻击的数字就是 `CombatPipeline.compose` 的结果，AoE、穿透、召唤是在这上面再乘 `hit` 里的系数。预案把 `skill_damage_mult` 做成 `compose` 里单独一步 `weight_title`，乘在成长之后，和品质乘数分开。若策划后来只要它影响 AoE / 穿透 / 召唤 / 治疗、不乘主伤害，再改这一步的落点。那一步现在未确定，默认乘总伤害。射程加成落在 `attackRange` 里，近战上限 10 仍在最后生效；加成乘在上限之前还是之后，沿用第 1.2 节的未确定项。

`QualityWeightRates` 每个品质、每个称号一行：`quality_id`、`title_id`、`weight`。权重未确定。服务端在品质已经确定之后调用现有的 `Roll.weighted`（`src/ReplicatedStorage/Shared/Roll.lua`），不新写一套随机。抽到的 `title_id` 写入宠物实例的 `weight_title_id`，并记下 `size_table_version`。战斗只读这个 id，不按品质再掷。

校验把「只有钻和彩虹能出巨型」写成表规则：

- `title_giant` 的 `weight` 只允许出现在 `quality_id` 为 `Diamond` 或 `Rainbow` 的行上。其他品质这一行必须是 0 或缺行，缺行当 0。
- 每个会出宠物的品质，在 `title_a`、`title_b`、`title_c` 里至少有一行 `weight > 0`。否则普通品质会无称号可掷。
- 钻和彩虹的巨型权重可以是 0。0 表示这套表暂时不出巨型，等策划填数。

品质会在抽蛋之外被写上。代码里到钻的路径是四只满级金合成（开关关闭）。彩虹没有合成路径。第 4.4 节的碎片合成也会把品质写成彩虹。所以掷称号的函数只有一个，所有写下 `quality_mutation` 的地方都调用它：`EggService.hatch`、`CombineService` 成功、碎片合成成功。合成时是保持原称号，还是按新品质重掷，未确定。若合成不重掷，四合一得到的钻和碎片合成的彩虹都不会变成巨型，因为它们不是抽蛋掷出来的钻或彩虹。建议在品质发生变化时按新品质重掷，这样「钻和彩虹才有巨型概率」覆盖每一条得到这两种品质的路径。重掷之前的称号不保留。

### 4.4 推测：概率披露覆盖同一张表

披露不用第二份数字。服务端用 `QualityWeightRates`、`Qualities.egg_weight` 和 `EggPools` 现算一份 `odds`，经 `StateView` 推给客户端。客户端只显示，不自己乘。`QualityWeightRates` 还没进代码。金品质的现成概率是 `egg_weight`，见第 4.7 节，不由这张预案表决定。

每个蛋池各一份，因为日常蛋排除钻和彩虹，活动蛋在开关打开后才放行。某一档被 `Gate` 关掉时，披露里删掉它，掷骰也跳过它。

对每个池、每个还能出的品质，披露三列：

- 该品质在这个池里的权重占比。过滤条件和 `EggService.hatch` 相同：`Gate.row`、`egg_weight > 0`、`from_egg` 或活动池的 `from_event_egg`。
- 该品质下四个称号的权重占比。巨型在非钻、非彩虹上显示为 0。
- 联合概率：先出这个品质、再出巨型。池子的巨型概率等于各品质占比乘上该品质的巨型占比之后相加。钻和彩虹没进这个池时，这一项是 0。

保底不进入称号概率。现有保底只改宠物稀有度权重。披露文案写明：保底进度不改变称号权重。若策划以后让保底也抬巨型，要改 `EggService.adjustWeight` 的同一条路径，并让披露改用「当前保底抽数下」的权重，而不是另写一个公式。

碎片掉落的 `chance` 用同一份 `odds`，按掉落来源逐条列出，来源就是 `LootTables` 里 `id = mat_rainbow_shard` 的那些 `rolls`。合成消耗的碎片数量不是概率，披露旁边单独显示配方表里的 `count`。合成彩虹时若按 4.3 重掷称号，披露写明：合成当时按彩虹行重掷，巨型占比等于彩虹行的巨型权重占比。

### 4.5 推测：彩虹碎片的掉落、合成和存档

材料新增一行，id 用 `mat_rainbow_shard`，显示名等策划定。它走现有材料堆叠，`kind = "mat"`。`pack` 已经保存整个 `materials`，所以不必为碎片再加顶层键。数量、显示名进第 1.3 节的材料堆叠，不进宠物实例。

掉落不加专用分支。在 `LootTables` 的 `rolls` 里加 `kind = "item"`、`id = "mat_rainbow_shard"`，`chance`、`min`、`max` 未确定。`DropService.roll` 会按现有规则掷。`BrainrotDrops` 的摘要要一起加，否则 `ValidateConfig` 对不上。

「关卡掉落」落在哪一张表，未确定。现在没有按波次掉落的表。两条都能接上现有掷骰：

- 写在某些敌人的 `loot_<enemy_id>` 上，击杀时掉。这和宝石胚料相同。
- 新建 `source_kind = "match"` 的一张表，在通关时由现在加金币的位置调用 `DropService.roll`。失败是否也掷，未确定。

配方单独一张 `RainbowCraft`，不写进 `PetCombine`。四合一规则不动。

| 字段 | 作用 |
| --- | --- |
| `id` | 配方 id |
| `flag` | 新开关，默认关。与 `MVP_QUALITY_RAINBOW` 同时为真才执行 |
| `material_id` | `mat_rainbow_shard` |
| `count` | 消耗数量。未确定 |
| `mode` | `retint`：改一只已有宠物的 `quality_mutation`。`create`：新建一只宠物。未确定用哪个 |
| `from_quality` | `retint` 时允许的原品质列表。未确定 |
| `to_quality` | `Rainbow` |
| `require_pet` | `retint` 为真。`create` 还要一个 `pet_id` 来源，来源未确定 |

建议用 `retint`，改原实例，不换 `instance_id`。`formation` 存的是实例 id（`SquadPlan.lua:190`），换新 id 会让这只宠物掉出编队。消耗用现有的 `ProfileFactory.consumeMaterial`。成功后把 `quality_mutation` 写成 `Rainbow`，再按 4.3 重掷 `weight_title_id`。不在实例上记「花了多少碎片」；碎片只剩堆叠里的余额。

### 4.6 依赖和顺序

1. 存档白名单先加上 `weight_title_id` 和 `size_table_version`。碎片沿用 `materials`，不另开键。
2. `WeightTitles`、`QualityWeightRates`、`DisplayScale`、`BattleScale`、`BattleScaleCaps` 落地。系数可以先空，校验先卡住「非钻、非彩虹的巨型权重必须为 0」和「两张缩放表严格递增且战场不超过上限」。
3. `StateView` 的 `odds` 用这几张表生成。开关仍关时披露里没有钻和彩虹。
4. 战斗读 `BattleScale` 和称号的伤害、射程。展示界面读 `DisplayScale`。两处不读对方的表。
5. `mat_rainbow_shard` 进材料和 `LootTables`。掉在敌人身上还是通关，等策划指定来源后再填 `chance`。
6. `RainbowCraft` 在碎片能进存档之后再做。它调用同一个掷称号函数。

第 2 步可以和第 2 节的镜头最小档并行。第 4 步依赖第 1.2 节里「血量乘到哪里」的决定；在那之前 `hp_mult` 仍不读。

### 4.7 代码事实：抽蛋的「金」对所有宠物是同一次独立投掷

`QualityWeightRates` 不在仓库里。它只出现在本文件第 4.3 节，用来在品质已经掷完之后掷称号。它不参与金品质。

金的权重写在品质表，不写在宠物上。`Pets.lua` 没有 `egg_weight`。`EggPools` 的 `entries` 只有 `pet_id` 和 `weight`（`EggPools.lua:26-35`），那是种类权重：pet_01–03 为 300，pet_04–05 为 140，pet_06–07 为 60，pet_08 为 20。

`EggService.hatch` 分两段掷，中间不把结果交回去：

1. 先掷宠物。权重是 `entry.weight`，保底按该宠物模板的稀有度是否 `rare_plus` 去乘（`EggService.lua:54-70`，`adjustWeight` 在 `EggService.lua:16-26`）。这段不读品质。
2. 再掷品质。候选来自整张 `qualities.list`，条件是 `Gate.row`、`egg_weight > 0`，以及 `from_egg`（活动池再放行 `from_event_egg`）（`EggService.lua:75-89`）。这段不读 `picked.pet`、不读稀有度、不读种类权重。

所以在同一个蛋池、同一组开关、同一次保底计数下，每种宠物的金概率相同。保底会改变各种类的相对权重，不会改变品质权重。种类和品质是前后两次 `Roll.weighted`（`Roll.lua:5-27`），品质的分布不依赖前一次掷中谁。随机源是 `Random:NextNumber()`（`Net.lua:65`、`216-217`），取值区间是 `[0, 1)`。

当前开关下进日常蛋的只有普通和金。两者的 `flag` 都是 `MVP_QUALITY_NORMAL_GOLD`，该开关为 `true`（`FeatureFlags.lua:11`）。

| 品质 | `egg_weight` | 当前是否入池 | 位置 |
| --- | --- | --- | --- |
| 普通 | 92 | 入池。`from_egg = true` | `Qualities.lua:11-15` |
| 闪光 | 12 | 不入池。`MVP_QUALITY_SHINY = false` | `Qualities.lua:22`，`FeatureFlags.lua:24` |
| 金 | 8 | 入池。`from_egg = true` | `Qualities.lua:33-37` |
| 钻 | 1 | 不入池。开关关，且 `from_egg = false` | `Qualities.lua:44-47`，`FeatureFlags.lua:25` |
| 彩虹 | 1 | 不入池。开关关，且 `from_egg = false` | `Qualities.lua:55-58`，`FeatureFlags.lua:26` |

入池权重合计 `92 + 8 = 100`。`Roll.weighted` 用 `rng() * total` 落在累计权重上（`Roll.lua:16-24`）。金占其中 8，占比 `8/100 = 0.08`。策划写的 8% 就是这个当前占比。日常蛋 `allows_event_qualities = false`（`EggPools.lua:20`），活动彩虹蛋整池被 `MVP_QUALITY_RAINBOW` 挡住（`EggPools.lua:58`，`FeatureFlags.lua:26`），所以现在没有第二个占比。

同一张表在开关打开后会变分母，权重 8 本身不变：

- 只打开闪光：入池 92 + 12 + 8 = 112，金为 `8/112`。
- 日常蛋再打开钻、彩虹：这两档 `from_egg = false`，日常蛋仍不放行，金仍是 `8/112`。
- 活动池打开且钻、彩虹开关打开：再加钻 1、彩虹 1，合计 114，金为 `8/114`。

这三行是按现有过滤条件算出来的，不是现在的运行结果。现在的运行结果是 `8/100`。

## 5. 三个代码事实

### 5.1 近战 `attack_range` 是 9，CSV 覆盖进战斗

当前 `design/tables/MVP-pets.csv` 里两只近战都是 9，不是 8：

| 行 | id | `base_range` | `range_class` | `attack_range` |
| --- | --- | --- | --- | --- |
| 第 2 行 | pet_01 棉花羊 | 12 | Melee | 9 |
| 第 6 行 | pet_05 蘑菇卫 | 8 | Melee | 9 |

`Pets.lua` 不写 `attack_range`。棉花羊的 `base_range = 12`（`Pets.lua:76`），蘑菇卫的 `base_range = 8`（`Pets.lua:160`）。模块末尾调用 `DesignTables.overlayPets`（`Pets.lua:276`）。覆盖把 CSV 的两列写上实例：`pet.range_class = className`，`pet.attack_range = tonumber(row.attack_range)`（`DesignTables.lua:260-265`）。注释写明 `base_range` 不在这里用（`DesignTables.lua:4`）。

战斗读覆盖后的 `attack_range`（`CombatPipeline.lua:22`）。近战不接受 `range_add`；大于 10 时收到 10，否则原样返回（`CombatPipeline.lua:27-31`，`MELEE_RANGE_CAP = 10` 在第 19 行）。9 不大于 10，所以出手距离是 9。

仓库里「从 8 改成 9」只出现在 `design/tables/SOURCE.md:16`，是这次改表的说明。当前 CSV 和覆盖后的运行值都是 9。8 仍在的是蘑菇卫的 `base_range`，战斗不读它。

### 5.2 车道：一份 36×1×100 的零件，没有 120×12

每个对局创建一个名为 `Lane` 的零件，尺寸 `Vector3.new(36, 1, 100)`，位置是本局原点 + `(0, 0, 0)`（`WaveRunner.lua:432`）。原点是 `(slotSerial * 220, 0, 300)`（`WaveRunner.lua:425-426`）。代码没有写死同时存在几条车道：每开一局加一条，局与局在世界 x 上相距 220。

零件以 `Position` 为中心，`Size` 是全尺寸。由此局部范围是 x 从 -18 到 18，z 从 -50 到 50，y 从 -0.5 到 0.5。代码里没有把 -18、50 写成常数。

敌人不沿这个盒子的边走。出生 x 是 `((spawned % 3) - 1) * 5`（`WaveRunner.lua:297-299`），循环 0、5、-5。出生 z 是 `22 + (spawned % 4) * 2`（`WaveRunner.lua:301-303`）。`spawned` 从 1 起每次加 1（`WaveRunner.lua:549`）。之后只改 z（`WaveRunner.lua:607`），x 保持出生值。漏怪线是 `LEAK_Z = -46`（`WaveRunner.lua:95`），判定 `enemy.z <= -46`（`WaveRunner.lua:611`）。

沿 z 到这条线的距离是出生 z 减 −46：

| 本波第几只 | 出生 (x, z) | 到 z = -46 的 z 距离 |
| --- | --- | --- |
| 1 | (0, 24) | 70 |
| 2 | (5, 26) | 72 |
| 3 | (-5, 28) | 74 |
| 4 | (0, 22) | 68 |

第 5 只起按这个表循环。代码没有「车道条数」或「每条长度」字段，也没有把这三个 x 叫做三条车道。移动是每拍减去一段，漏怪时 z 可以小于 -46。代码不记录越过多少，所以「正好停在 -46」代码中未见。

基地零件尺寸是 `(12, 6, 4)`，中心在局部 `(0, 3, -46)`（`WaveRunner.lua:433`）。这是模型，不是路程。

全仓库没有 120×12 的车道尺寸。`120` 只出现在名字牌的 `UDim2.fromOffset(120, 28)`（`WaveRunner.lua:55`）和一处颜色（`Lobby.client.lua:17`）。策划口径 120×12 在代码中未见。

### 5.3 基地血量跨波累计

`BASE_HP = 160`（`Constants.lua:32`）。一局只在 `WaveRunner.start` 里赋一次：`baseHp` 和 `baseMax` 都等于这 160（`WaveRunner.lua:882-883`）。波循环在 `WaveRunner.lua:492-493`，开头不把血设回 160，只在 `session.baseHp <= 0` 时停掉后面的波。漏怪从这份血里扣（`WaveRunner.lua:612-613`）。补墙加血在 `WaveRunner.lua:346`，棉花羊加血在 `WaveRunner.lua:759`，都改同一份，并且不超过 `baseMax`。

新开一局会再走进 `start`，那时重新设为 160。同一局里跨波不重置。代码中未见每波开始把基地血写回 160 的赋值。

## 6. 推测：整数 `weight_u` 查表定阶

**代码事实。** 现在没有体重，也没有体型阶。`Pets.lua`、`EggPools.lua`、`ProfileFactory.addPet` 都不写重量。日常蛋的品质投掷在第 4.7 节，和下面的阶无关。`Random:NextNumber()` 是浮点（`Net.lua:216-217`）。`Roll.weighted` 用 `rng() * total`（`Roll.lua:16`）。这条浮点路径如果拿去和千克边界比大小，边界两侧会因舍入跨档。代码里还没有这条比较，所以「日常蛋已经会出阶 ≥ 3」代码中未见。

**推测。** 体重只存整数 `weight_u`。量子写在表常数里，建议 `1 weight_u = 0.01 kg`，也就是 1 kg = 100。量子未定稿，改量子必须换 `size_table_version`。服务端用 `Random:NextInteger` 直接掷 `weight_u`，不先掷千克再除、也不做 `floor(kg / 0.01 + 0.5)`。

阶就是第 4.3 节的四档，`sort` 从 1 起：

| sort | id | 占位称号 | 日常蛋 |
| --- | --- | --- | --- |
| 1 | `title_a` | 占位·甲 | 可以 |
| 2 | `title_b` | 占位·乙 | 可以 |
| 3 | `title_c` | 占位·丙 | 不可以 |
| 4 | `title_giant` | 占位·巨型 | 不可以 |

`WeightBands` 每行：`title_id`、`sort`、`min_u`、`max_u`。两端都是整数，区间闭区间。查表是唯一一行满足 `min_u ≤ weight_u ≤ max_u`。没有第二行时校验失败，不另取邻近档。

日常蛋只从 sort 1 和 2 的并集里掷。设这两档覆盖的最大整数是 `daily_max_u`，第 3 档的下界是 `tier3_min_u`。校验要求 `daily_max_u + 1 ≤ tier3_min_u`，两档之间不共用边界。这样日常蛋的整数结果进不了阶 ≥ 3。钻、彩虹仍按第 4.3 节才有资格掷巨型；阶 3 能否出现在钻、彩虹以外，未确定。日常蛋这一条不依赖品质。

存档白名单在第 1.3 节：`weight_u`、`weight_title_id`、`size_table_version`。不存 `body_weight`。读档时用该版本的 `WeightBands` 再查一次，查到的称号必须等于 `weight_title_id`。版本表不在了，就拒绝这只宠物进战斗，不临时指定一档。

校验规则：

1. `weight_u` 是整数且 ≥ 1。
2. 每一档 `min_u`、`max_u` 是整数，且 `min_u ≤ max_u`。
3. 四档区间两两不相交，并且从全局最小到全局最大没有空隙。空隙里的整数会无法定阶。
4. 日常蛋能掷出的每一个整数都落在 sort 1 或 2。`daily_max_u < tier3_min_u`。
5. sort ≥ 3 在日常蛋的权重表里权重为 0。缺行当 0。
6. 定阶函数只做整数比较。出现除法、`tonumber` 之后的小数比较，或 `floor(x + 0.5)`，校验失败。
7. 同一 `size_table_version` 下，同一个 `weight_u` 只能查出一个 `title_id`。

各档的 `min_u` / `max_u` 数值未确定。

## 7. 推测：按 36×100 和现有槽位重算战场缩放预算

### 7.1 代码事实：槽位、方块、车道

满编四格是固定的，不随上场人数改用更紧的公式。`assignSlotXs` 只用四格那组 x（`WaveRunner.lua:249-255`）：内槽 ±3.5，外槽 ±10.5。相邻中心距是 `SLOT_SPACING = 7`（`WaveRunner.lua:94`、`244-246`）。两只内槽之间也是 7。两只外槽之间是 21。

宠物方块是 `Vector3.new(3, 3.5, 3)`，中心在 `(x, 2.4, PET_Z)`，`PET_Z = -18`（`WaveRunner.lua:93`、`446-450`）。半宽、半深是 1.5，半高是 1.75。未缩放时底面在 `2.4 - 1.75 = 0.65`。

车道零件 `(36, 1, 100)`，中心在局部原点（`WaveRunner.lua:432`）。水平范围是 x ∈ [-18, 18]，z ∈ [-50, 50]。零件顶面在 y = 0.5。命中不读这个盒子。

缩放后的半宽写成 `1.5 × s`，s 是 `BattleScale.model_scale`。下面的临界值都由这些数相减得到。代码里没有 s，所以「某一阶已经重叠」代码中未见。

### 7.2 代码事实可以推出的临界缩放

相邻两只中心距 7。宽度是 `3 × s`。同阶两只边缘相切时 `3s = 7`，即 `s = 7/3`。`s > 7/3` 时这两只的方块重叠。不同阶则是 `s_a + s_b > 14/3` 时重叠。内槽加相邻外槽、以及两只内槽，都走这条 7 格。只上两只外槽时中心距 21，要 `s > 7` 才重叠，比 7 格松。

超出车道水平范围：

| 位置 | 临界 | 超过之后 |
| --- | --- | --- |
| 外槽 x = ±10.5 | `10.5 + 1.5s > 18`，即 `s > 5` | x 方向走出 [-18, 18] |
| 内槽 x = ±3.5 | `3.5 + 1.5s > 18`，即 `s > 29/3` | 内槽也走出车道宽 |
| 全体 z = -18 | `18 + 1.5s > 50`，即 `s > 64/3` | z 方向走出 [-50, 50] |

方块中心 y 固定在 2.4 时，底面碰到车道顶面是 `2.4 - 1.75s = 0.5`，即 `s = 38/35`。`s > 38/35` 时方块插进车道零件。`CanCollide` 仍是 false（`WaveRunner.lua:75`），这是模型相交，不是物理碰撞。

约束从紧到松：先是底面插入车道（`s > 38/35`），然后是相邻重叠（`s > 7/3`），然后才是外槽走出车道宽（`s > 5`）。z 向走出车道最晚。

### 7.3 推测：上限建议

战场缩放每一档都用整数比 `scale_num / scale_den` 保存，比较用交叉相乘：`3 × scale_num > 7 × scale_den` 就是重叠。不把 `7/3` 收成 2.33。

建议 `BattleScaleCaps.scale_cap = 7/3`，存成整数比 `7/3`，不写成 2.33。四只都取到这个上限时，相邻方块边缘相切，不重叠，外槽也还在 x = ±18 里面（因为 `7/3 < 5`）。要留一条缝的话上限必须更小，缝的格数未确定。阶差 1.10 用整数百分 110，比较式见第 4.2 节，不使用浮点 1.10。

这个上限大于 `38/35`。中心 y 若仍固定在 2.4，每一档只要 s > 38/35 就会插进车道零件。建议放大时把中心抬到 `0.65 + 1.75s`，让底面留在现在的 0.65。抬高是摆放改动，还没进代码。

各阶的 s 未确定。在写出数字之前只能按上面的不等式归类，不能指定「丙档会重叠」。校验先拒绝任何一档 `s > 7/3`。展示缩放在 `DisplayScale`，不受这条战场上限约束。

第 6 节的阶 3、阶 4 即使日常蛋掷不出，钻或彩虹仍可能和别的宠物一起站在 7 格间距上，所以上限对四档一起生效，不只限制日常蛋。

## 8. 代码事实：升级费用取整、近战判距和 10 的上限

费用公式没有改。运行时每个等级的金币来自 `design/tables/MVP-upgrade-costs.csv` 的 `cost_gold`。加载时 `DesignTables.upgrade` 用 `roundTo10` 核对这列（`DesignTables.lua:274-276`、`324-326`）：

`roundTo10(value) = floor(value / 10 + 0.5) * 10`

核对式是 `roundTo10(300 * F^(level - 2))`，`F` 在 1.25 到 1.35 里按 0.01 扫描，唯一能对上整张表的是 1.30（`DesignTables.lua:320-336`）。对上之后，战斗和升级读的是表里的整数，不再现算（`DesignTables.lua:353-358`，`Constants.lua:25-26`）。`floor(x + 0.5)` 对正数是四舍五入，一半进位。

升到该级的费用（CSV 第 2–11 行，`cost_gold`）和累计（`cum_gold`）：

| 升到 | 费用 | 累计 |
| --- | --- | --- |
| 1 | 0 | 0 |
| 2 | 300 | 300 |
| 3 | 390 | 690 |
| 4 | 510 | 1200 |
| 5 | 660 | 1860 |
| 6 | 860 | 2720 |
| 7 | 1110 | 3830 |
| 8 | 1450 | 5280 |
| 9 | 1880 | 7160 |
| 10 | 2450 | 9610 |

2 级到 10 级的费用相加是 9610，和累计列、以及 9,610 相同。四只各自升到 10 级是 `9610 × 4 = 38440`，和 38,440 相同。

近战判距是 x-z 平面上的欧氏距离，不是只比 z。`WaveRunner.inReach` 用 `dx^2 + dz^2 <= reach^2`（`WaveRunner.lua:305-312`）。调用在 `WaveRunner.lua:638`。y 不参与。

10 的上限不是 `math.clamp`。近战写成 `if reach > 10 then return 10 else return reach`（`CombatPipeline.lua:27-31`，上限常数在第 19 行）。`9.9 > 10` 为假，所以 9.9 原样返回，上限不触发。等于 10 也不触发。只有严格大于 10 才收到 10。当前两只近战的 `attack_range` 是 9，不是 9.9。
