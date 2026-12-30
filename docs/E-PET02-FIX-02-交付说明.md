# E-PET02-FIX-02 交付说明

- 日期：2026-12-30
- 分支：`cursor/pet02-cc0-place-3cc3`
- 提交：`d8fb05f0aa14699333edeeca7d0a1ddf86f048f1`
- 草稿 PR：https://cursor.com/codebase/hanchen-ding/CutePetsVsBrainrot/pull/14 （保持 draft，未合并）
- 结论：复验退回的 11 项已在同一分支一次修完。A03 朝向保持。A09 / A10 未动。这不是 Studio Play 通过。B01–B16 全部未验。

## 新包

| 项 | 值 |
|---|---|
| 仓库路径 | `build/CutePetsVsBrainrot-pet02-cc0-sample-fix02.rbxlx` |
| 产物副本 | `/opt/cursor/artifacts/CutePetsVsBrainrot-pet02-cc0-sample-fix02.rbxlx` |
| 字节 | `2108007` |
| sha256 | `4261be6b6f5b4f46720da3dd609f8d5d7ef995d4e6e2245a6bac84be2dd06208` |
| 构建 | Rojo 7.7.1 |

## 11 项

### N01 挂图状态绑定视觉实例
- 源码：`src/Client/Pet02Cc0Texture.client.lua` `paint` / `destroyVisual`；`ClientAssets.releasePaint`
- 改动：挂图键改为视觉实例本身，销毁时释放记录。不再用 `GetFullName()`。
- 单测：新视觉实例不得继承另一实例的 paint ready；释放后 `paintCount == 0`。

### A01 异步完成后复核宿主
- 源码：`Pet02Cc0Texture.client.lua` `hostAlive`（约 33 行）及 `syncHost` 异步返回后的复核（约 208、225、230 行）
- 改动：建网格、挂图后检查宿主仍在、仍 Active、仍带标签、代次未变。宿主用实例对象而不是路径名。
- 单测：客户端源码含 `hostAlive`，不含 `GetFullName`。

### A05 失败冷却恢复
- 源码：`src/ReplicatedStorage/Pet02Cc0/ClientAssets.lua` `COOLDOWN = 2`，`beginMesh` / `beginColor` / `beginPaint`
- 改动：三次失败后进入冷却，冷却结束可再试。等待共享贴图不消耗单只狐狸的挂图次数。客户端失败后 `task.delay` 再同步。
- 单测：exhausted 后冷却结束 `beginPaint` 再次返回 start。

### N02 未就绪不显露
- 源码：`Pet02Cc0Texture.client.lua` 克隆后先 `Transparency = 1` 并定位，贴图成功后再设 0。
- 单测：客户端源码含未就绪隐藏。

### A02 出生台贴地
- 源码：`PlaceMath.supportY`（约 33 行）；`Pet02Cc0Place.server.lua` 战斗位调用（约 122 行）
- 改动：战斗且 X∈[-4,4]、Z∈[14,22] 用 Spawn 顶面 1.5，其余用 0.5。雕像和展示位仍为 0.5。
- 单测：内侧 ±3.5 为 1.5，外侧 10.5 为 0.5，三档缩放下脚底等于支撑面。

### A07 视锥构图
- 源码：`PlaceMath.inFrustum`（约 105 行）；镜头 `CAMERA_Y/Z = 18/60`，看向 `LOOK_Y/Z = 3/32`；`Lobby.client.lua` 约 1219 行
- 改动：按垂直 FOV 70°、16:9 做透视投影。旧镜头 `(0,18,56)->(0,3,14)` 仍判定基地中心出锥。
- 单测：基地中心/顶/左右、防线、宠物线、内侧宠、主车道、来敌点都在视锥内。

### A04 开战即时隐藏与标记清理
- 源码：`Pet02Cc0Place.server.lua` `DescendantAdded`（约 147 行）；`HostVis.releaseHost`
- 改动：`pet_02` 战斗部件一出现就隐藏。覆盖结束无论是否在战斗都清 `Pet02Cc0HostHidden`；战斗中透明度仍保持隐藏，回大厅再恢复。
- 单测：战斗中 release 清标记且保持透明；回大厅后透明度恢复 0。

### A06 尺寸、名牌、挂点
- 源码：`DisplayBaseService` 写 `PetScale`（约 322 行）；`WaveRunner` 写 `PetScale`（约 680 行）；名牌 `StudsOffsetWorldSpace`（Place 约 35 行）；客户端把 `SizeSilhouette` 的 Adornee 改到视觉狐（约 180 行）
- 改动：缩放读目标比例，不采样弹出动画中的即时 Size。名牌用世界偏移。小体型轮廓跟视觉狐。
- 单测：源码含 PetScale 与 SizeSilhouette。

### N03 回收与事件驱动
- 源码：标签移除时 `destroyVisual` 释放 paint；客户端改属性/位置变化监听，不再 `RenderStepped` 全量同步。
- 单测：释放后 paint 记录为 0；客户端源码不含 RenderStepped。

### A08 顶部蛋池提示
- 源码：`Lobby.client.lua` 开战清 `clientHint`（约 683 行）；战斗 render 忽略并清空 `clientHint`（约 1406 行）
- 单测：源码含 LOOK-F11 与 `clientHint = nil`。

### N04 战斗日志不误滤、不跨局
- 源码：`SceneLog.lua` 按真实战斗文案匹配；`ProfileFactory.beginCombatLog` / `pushCombatLog`；`Net.lua` 开战前清空本局日志（约 279 行）；客户端战斗栏读 `state.combatLog`（约 1704 行）
- 改动：保留「草地关隘开始。」「验证关开始：」「近战位…」「重踏 命中/未命中」等。本局 `combatLog` 不带上局记录。`profile.log` 仍是字符串数组。
- 单测：上述真实战斗行全部识别为战斗行；大厅引导不是战斗行；战斗视图只显示本局 combatLog。

## A03
战斗 yaw 90 朝 -Z，大厅 yaw -90 朝 +Z。未改。

## 测试
- `bash scripts/check.sh` → PASS overall
- 全部 `lune run tests/*.luau` → 通过
- `lune run tests/pet02_cc0_place.luau` → PASS

## B 类
B01–B16 官方 Studio Play 全部未验。单测和静态检查不能写成 Studio Play 通过。无离线预览冒充游戏内画面。
