# E-PET02-FIX-01 交付说明

- 日期：2026-12-30
- 分支：`cursor/pet02-cc0-place-3cc3`
- 提交：`25b2972589bf4837869ec3b974eebccb5e19cb41`
- 草稿 PR：https://cursor.com/codebase/hanchen-ding/CutePetsVsBrainrot/pull/14 （保持 draft，未合并）
- 结论：A01–A08 已在同一分支一次修完。A09 / A10 未动。这不是 Studio Play 通过。

## 新包

| 项 | 值 |
|---|---|
| 仓库路径 | `build/CutePetsVsBrainrot-pet02-cc0-sample-fix01.rbxlx` |
| 产物副本 | `/opt/cursor/artifacts/CutePetsVsBrainrot-pet02-cc0-sample-fix01.rbxlx` |
| 字节 | `2100369` |
| sha256 | `7ac895bfa2a0b4c3d4ee50bc35476eabb2f124df6e2070c492f85c60d0b9d3ca` |
| 构建 | Rojo 7.7.1 |

## A01 客户端网格交付

- 根因：服务端 `CreateEditableMesh` + `CreateMeshPartAsync` 的运行期网格不会可靠复制到客户端；客户端只重建贴图。
- 改动：`src/Server/Pet02Cc0Place.server.lua` 只标记宿主并隐藏方块。`src/Client/Pet02Cc0Texture.client.lua` 的 `ensureMesh()` 在客户端用 `BuildMesh.createEditableMesh` 重建网格，再本地克隆视觉狐。
- 验证：`tests/pet02_cc0_place.luau` 断言服务端不再创建 EditableMesh，客户端走 BuildMesh + AlbedoRle。Studio 实机未验。

## A02 贴地

- 根因：按宿主方块底面落地。展示 scale=1 脚底约 0.8，战斗约 0.65，地面顶面是 0.5。
- 改动：`PlaceMath.GROUND_Y = 0.5`。客户端 `placeVisual` 用 `groundY + height/2`。服务端写入 `Pet02Cc0GroundY`。
- 验证：单测对 scale 0.6 / 1 / 1.8 断言脚底 Y=0.5。

## A03 战斗朝向

- 根因：模型前向 +X，放置 yaw 全是 0，战斗狐侧对来敌。
- 改动：`PlaceMath.COMBAT_YAW = 90`（朝 -Z），`LOBBY_YAW = -90`（朝大厅出生点 +Z）。`Pet02Cc0Place.syncAll` 战斗位传入 `PlaceMath.combatYaw()`。
- 验证：单测断言战斗前向为 -Z、大厅前向为 +Z。

## A04 隐藏与恢复时序

- 根因：`DisplayBaseService` 恢复透明度与狐狸脚本 0.2 秒扫描不同步；销毁视觉时不恢复宿主。
- 改动：`DisplayBaseService.applyShown` 在 `Pet02Cc0HostHidden` 时保持隐藏；`setDressHook` 在开战/回大厅/展示刷新后立刻 `syncAll`。`HostVis.restoreHost` 在覆盖结束且不在战斗时恢复方块。
- 验证：单测覆盖隐藏后仍显示狐、restoreHost 清标记。闪现频率需 Studio 看。

## A05 客户端异步与失败恢复

- 根因：无 in-flight 锁，缓存提前写入，失败只 warn。
- 改动：`ClientAssets.lua` 对 mesh / color / paint 做进行中锁，成功才提交，最多 3 次，失败 `warn` 明确原因。
- 验证：单测覆盖 wait / 失败不缓存 / 重试上限。

## A06 尺寸与挂点

- 根因：狐狸固定 3.6 高，宿主和名牌走 SizeTiers。
- 改动：客户端按 `Pet02Cc0Scale` 缩放 MeshPart；服务端 `alignNameplate` 按缩放后狐高改 Billboard 偏移。受击仍挂在逻辑宿主上，宿主尺寸本就随 SizeTiers。
- 验证：单测覆盖 scale 还原和名牌高于狐顶。

## A07 战斗镜头

- 根因：先前镜头在 `(0,20,38)` 看 `(0,3,8)`。基地在 Z=48，镜头在 Z=38，基地在镜头背后。更早的 `+52Y/+38Z` 则单位过小。
- 改动：`Lobby.client.lua` `applyCamera()` 改为相机 `(focus+18Y, focus+56Z)`，看向 `(focus+3Y, focus+14Z)`。镜头在基地后方，前方同时有基地、宠线和来敌车道。
- 验证：单测断言基地、宠物、车道都在镜头前方。构图观感需 Studio。

## A08 战斗日志隔离

- 根因：大厅引导和蛋池提示写入同一 `profile.log`，客户端整组拼进信息栏。
- 改动：`SceneLog.visibleLines` 在 combat 场景只保留战斗行。存档仍是原来的字符串日志。
- 验证：单测断言开战隐藏“棉花羊已入队”和“蛋币不够”，保留波次与清空。

## 大厅招牌叠字（A11）

- 原因：`Bootstrap.server.lua` `dressSign()` 在 22×8 的 `Lobby.Sign` 前后面挂 SurfaceGui，原文 `TextScaled=true`，字被撑满世界招牌。HUD 顶栏是另一处 18 号字，不是这次叠字来源。
- 改法：`TextScaled=false`，`TextSize=56`，`TextWrapped=true`。HUD 顶栏未改。

## 未验的 B 类 Studio 项

B01–B05 及复验报告中其余 Studio Play 项全部未跑。本环境没有官方 Studio。单测和静态检查不能写成 Studio Play 通过。无离线预览图冒充游戏内画面。

## 测试

- `bash scripts/check.sh` → PASS overall
- `tests/*.luau` 全部 `lune run` 通过
- `lune run tests/pet02_cc0_place.luau` → PASS
