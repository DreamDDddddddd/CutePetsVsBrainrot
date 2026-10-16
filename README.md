# Hero Fuse Defense / 英雄融合防守

原创 Roblox 波次塔防的可玩 MVP 骨架（Rojo + Luau）。没有成品美术，防守单位和敌人都是色块。抽蛋、掉落、融合、四合一、VIP 只在服务端结算。

Playable MVP skeleton for an original Roblox lane defense. Pets and enemies are colored Parts. Eggs, drops, fusion, 4-in-1 combine, and VIP are server-authoritative.

## 打开 / Open with Rojo

工具链钉在 **Rojo 7.7.1**（`rokit.toml` 与 `aftman.toml` 同一条 pin）。[Rokit](https://github.com/rojo-rbx/rokit) 是 Aftman 的后续；两条都能装：

```bash
rokit install          # or: aftman install
rojo serve
```

Studio 装 Rojo 插件后 Connect。同步完成就能在 Workspace 里看到大厅：草地、出生点、牌子、八只色块雕像，以及 `ReplicatedStorage/Remotes/StartMatch`。按 Play（Solo）才会跑 HUD 和战斗。

不走实时同步时：

```bash
rojo build default.project.json -o build/HeroFuseDefense.rbxlx
```

用 Studio 打开生成的 rbxlx。规则测试（需要 [Luau CLI](https://github.com/luau-lang/luau)，不进 Roblox 运行时）：

```bash
luau tests/mvp_slice.luau
```

没有 Wally 依赖。等真的要第三方库时再加 `wally.toml`。

## 试玩 / What Play does

进游戏有一只 3 级普通棉花羊、80 金币、80 蛋币、12 份宝石胚料。

- **开始防守**：1 张图 `map_01`（草地关隘）10 波。宠物自动攻击，击杀走掉落表。每 4 次击杀弹出三选一。
- **抽日常蛋**：10 蛋币。概率是假的但写在表里。50 抽后 Rare+ 权重上升，第 80 抽把 Common 权重降到 0。
- **升级**：花费 `12 × 当前等级` 金币，满级 5。
- **四只满级合成金**：同 `pet_id`、同元素、满级、品相 Normal（Shiny 规则在表里，开关是关的）。
- **融合**：消耗一只带 Spicy / Chill / Speedy 标签的捕获素材。二次融合关着。
- **宝石**：胚料合成数值石或形态石，镶到头 / 身 / 爪。散射和弹跳互斥。
- **工作室按钮**（只在 Studio）：领取 VIP、发 4 只满级火花狐用来试合成。正式服会拒绝。

VIP Gamepass id 目前是 `0`。填上真实 id 之前，正式服不会发货。`MarketplaceService.ProcessReceipt` 对未知开发者商品返回 `NotProcessedYet`，VIP 走 Gamepass，不走收据。

存档会尝试 `HeroFuseDefense_Profile_v1`。地点还没发布、或没开 Studio API Access 时，自动退回本局内存，游戏仍能玩。

## 目录 / Layout

| 路径 | Roblox | 作用 |
| --- | --- | --- |
| `src/ReplicatedStorage/Config` | `ReplicatedStorage/Config` | 数据表 |
| `src/ReplicatedStorage/Shared` | `ReplicatedStorage/Shared` | 校验、档案、界面数据包 |
| `src/Server` | `ServerScriptService/Server` | 权威系统 |
| `src/Client` | `StarterPlayerScripts/Client` | 大厅 HUD |

服务端代码放在 `ServerScriptService`，不放进 `ReplicatedStorage`。客户端只发意图（抽哪池、融哪只、镶哪颗），不报稀有度或伤害。

系统：`WaveRunner`、`CombatPipeline`（底板 → 品相 → 元素 → 衣服 → 宝石 → 形态 → 融合）、`EggService`、`DropService`（含捕获）、`FuseService`、`CombineService`、`GemService`、`MarketplaceStub`。

## MVP 开关 / Feature flags

一行要同时满足 `enabled ~= false`，以及 `flag == nil` 或 `FeatureFlags[flag] == true`，才会进运行时。战斗不写 `if quality == "Rainbow"`，倍率只读 `Qualities` 表。

| 开关 | 现在 | 含义 |
| --- | --- | --- |
| `MVP_PETS` `MVP_EGGS` `MVP_EGG_STARTER` | 开 | 8 只可玩宠 + 日常蛋。`pet_09`…`pet_36` 在表里但 `enabled = false` |
| `MVP_QUALITY_NORMAL_GOLD` `MVP_COMBINE_GOLD` | 开 | 抽蛋 Normal/Gold，4 合 1 到金 |
| `MVP_ELEMENTS_MAIN4` | 开 | 火水草电。策划 8 宠表四系都有，所以不是只开 3 系 |
| `MVP_GEMS` `MVP_GEM_MORPHS` | 开 | 数值石 + 散射/弹跳 |
| `MVP_FUSE_SINGLE` `MVP_DROPS` `MVP_CAPTURE` `MVP_WAVES` `MVP_ROGUE` | 开 | 单次融合、掉落、捕获、10 波、三选一 |
| `MVP_VIP` | 开 | 接线存在；id 仍是 0 |
| `MVP_QUALITY_SHINY` `MVP_QUALITY_DIAMOND` `MVP_QUALITY_RAINBOW` | 关 | 闪光 / 钻 / 彩虹 |
| `MVP_COMBINE_DIAMOND` `MVP_FUSE_SECOND` `MVP_FUSE_CODEX` | 关 | 钻合成、二次融合、图鉴加成 |
| `MVP_ELEMENTS_LIGHT_DARK` `MVP_DUAL_ELEMENT` | 关 | 光暗、副元素。实例上的 `secondary_element` 保持空 |
| `MVP_GEM_SETS` `MVP_GEM_REROLL` | 关 | 套装、洗练 |
| `MVP_COSMETICS` `MVP_COSMETIC_STATS` | 关 | 衣服。`event_traits` 数组恒为空 |
| `MVP_WORLD_EVENTS` `MVP_SEASON` `MVP_SOCIAL` `MVP_TRADE` | 关 | 环境事件、赛季、展示岛、交易 |
| `MVP_PASS_SPEED` `MVP_PASS_EXTRA_FUSE` | 关 | 加速、额外融合位，只有商品行 |

以后要开某个系统：先把对应 `MVP_*` 设为 `true`。占位行（`pet_09+`、Galaxy、未启用的形态石）还要把该行 `enabled` 改成 `true` 并填完字段。

`pets.sixMonthCapacity = 80` 是 id 上限约定（`pet_%02d`），`pet_37` 起不预生成空行。

## 宠物数据来源 / Pet table source

8 只可玩宠写在 `src/ReplicatedStorage/Config/Pets.lua`。`pet_id` 未改。

- 入库副本：`design/tables/MVP-pets.csv`
- 策划交接 CSV：`uploads/MVP-pets-___6201.csv`
- 策划说明：`uploads/MVP-pets-___1b99.md`
- 来源说明：`design/tables/SOURCE.md`

中文名在 `display_name`（棉花羊、火花狐、泡泡鸭、雷豆鼠、蘑菇卫、蜜獾炮、冰喵、星云鸦）。稀有度、定位、默认元素、攻/射程/冷却与表一致。

## 制作人资源清单 / Resource checklist

hanchen 按这个顺序补。工程不接受私服包，也不接受别的体验的 asset id。色块会一直用到你交模型为止。

1. **体验和地点。** 建 Roblox Experience 和 Place，把 universe id、place id 发回来。要存档时，在 Game Settings 打开 Studio Access to API Services，并至少发布一次地点。
2. **VIP Gamepass。** 创建通行证，把数字 id 填进 `src/ReplicatedStorage/Config/Products.lua` 的 `vip.roblox_gamepass_id`（现在是 `0`）。表里的 `price_hint_robux = 249` 只是设计提示，不是已上架价格。
3. **后续商品（开关仍关着，先别做）。** 加速通行证、额外融合位、蛋币开发者商品。同文件留了行。id 仍是 0 时不要打开对应开关。
4. **宠物。** 先做 `pet_01`…`pet_08`：网格、绑定、待机/攻击/受击、图标。之后填 `pet_09`…`pet_36`，填完把 `enabled` 设为 `true`。不要改 `pet_id`。
5. **敌人。** `src/ReplicatedStorage/Config/Enemies.lua` 里每个 `br_*`：能认的剪影、受击、元素色。可捕获的是带 `capture_id` 的那几只。
6. **特效。** 替换这些占位 id，不要先买素材包：各宠物 `base_projectile`、`morph_split`、`morph_bounce`、`vfx_fuse_spicy` / `vfx_fuse_chill` / `vfx_fuse_speedy`，以及普通/金品相光效。闪光、钻、彩虹先不做。
7. **界面。** 抽蛋演出、稀有度闪光、波次横幅、图标。现在的 HUD 是代码画的色块。
8. **声音。** 大厅、波次开始、命中、抽蛋、融合、基地受击、胜利、失败。`SoundService` 还是空的。
9. **商店页。** 图标、缩略图、体验标题和简介，用我们自己的名字和文案。
10. **手感数字。** 试玩之后只改表：蛋权重、保底 50–80、满级、波次血量。不必改战斗脚本。

## 攻击合成顺序 / Damage stack

`CombatPipeline` 固定为：宠物底板 → 品相倍率 × 元素克制 → 衣服微词条（关）→ 宝石数值/机制 → 形态石换弹道 → 融合被动与特效。环境事件和套装只有开关打开才乘进去。
