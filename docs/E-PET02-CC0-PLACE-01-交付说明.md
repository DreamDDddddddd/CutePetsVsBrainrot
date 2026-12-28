# E-PET02-CC0-PLACE-01 交付说明

- 日期：2026-12-28
- 基线：`df2f4c4aad2f0095311b975697ad69407aa9b76d`
- 分支：`cursor/pet02-cc0-place-3cc3`
- 提交：`e0848b87fdfbe7e3e462240e9a053737e3ead32c`
- 草稿 PR：https://cursor.com/codebase/hanchen-ding/CutePetsVsBrainrot/pull/14
- 结论：独立试样包已从该基线做出。火花狐 CC0 二改按真实网格 + 1024 albedo 接入，未用方块、灰盒或旧 v6i 纯色拆分顶替。审收指出的三处“狐狸被自己藏起来”已在同一分支修好。这不是 Studio 通过，也不是合并。

## 1. 模型核对

| 项 | 结果 |
|---|---|
| 附件 zip | 已解开，含 glb / obj / mtl / 2048 albedo / 1024 albedo |
| glb sha256 | `23b9d32796651b697cb88db5f552c4a467be4be1b51e8614e638208739dbffd6`，与任务要求一致 |
| 原始文件名 | `pet_02_火花狐_cc0二改.glb`（附件内为 `pet_02_spark_fox_cc0.glb`） |
| 1024 albedo sha256 | `96495619cb8d9f56469684bcd72554f00bf493400bfd478a72d7f0085a4ca7ab` |

模型拿得到，哈希相符，因此继续做包。

## 2. 独立 rbxlx

| 项 | 值 |
|---|---|
| 构建 | Rojo 7.7.1（项目锁定版本，未改 pin） |
| 仓库内路径 | `build/CutePetsVsBrainrot-pet02-cc0-sample.rbxlx`（`*.rbxlx` 被 gitignore，不进提交） |
| 产物副本 | `/opt/cursor/artifacts/CutePetsVsBrainrot-pet02-cc0-sample.rbxlx` |
| 字节 | `2090264` |
| sha256 | `cb3e7ca8a3f0b33fdb909e7bd7bdd0ae0ec950b8054d530a3dd7b1f0e81e87fe` |

未改 `origin/main`，未覆盖正式包 `df2f4c4`，未叠 PR13。

## 3. 网格、贴图、朝向、贴地、Play

- **网格**：OBJ 7300 三角面、4286 顶点。保留逐面角 UV（每角 `vi/ti/ni`）。单材质，不按旧 v6i 拆纯色 MeshPart。
- **贴图**：使用 1024 派生 albedo。像素与 PNG 逐字节一致（调色板 + RLE 还原）。运行时由**客户端**本地建 EditableImage，再挂 SurfaceAppearance。服务端不创建 EditableImage，避免客户端棋盘格。
- **轴向**：本只 CC0 的 OBJ 实测为 **Y 向上，min Y = 0，脚底贴地，吻部朝 +X**。任务里提到的 blend/obj min Z = 0 与这只文件不符，按实际轴向处理。映射为 OBJ `(x,y,z) → Roblox (x,y,z)`，高度缩放到 3.6 stud。未做旧 v6i 的 Z-up 映射。绕序保持 OBJ 外向（顶面法线 +Y，吻部法线 +X）。
- **UV V**：OBJ 原点在左下，Roblox EditableMesh 原点在左上，烘焙时做了 `v' = 1 - v`。本地网格取样核过：翻转后是狐狸脸，不翻转则贴图错位。这不是游戏内截图。
- **贴地**：大厅地板顶面 Y = 0.5。运行时按 MeshPart 包围盒把脚底放到宿主底部。
- **是否 Play 后才生成**：**是。** Edit 模式里仍是原来的 `Statue_pet_02` 色块。Play 后服务端用 EditableMesh + `CreateMeshPartAsync` 生成狐狸网格，并藏起对应色块宿主。大厅雕像位固定放一只试样狐；展示位或开战编队里若有 `pet_02`，同样换成这只网格。默认开局是棉花羊，开战要看到狐需要先上场火花狐（工作室按钮可发）。

## 4. 审收三处隐藏问题

规则抽到 `src/ReplicatedStorage/Pet02Cc0/HostVis.lua`，`tests/pet02_cc0_place.luau` 覆盖这三处。

1. **狐狸被设成全透明。** `ensureFox()` 藏起方块宿主后，狐狸 `Transparency` 固定为 0，不再读取已经被写成 1 的宿主透明度。
2. **展示位下一拍删掉狐狸。** `syncDisplaySlots()` 改为看 `PetId == "pet_02"`、当前不在战斗、以及 `LobbyTransparency` 记下的原本是否显示。不再看已经被隐藏的当前 `Transparency`。
3. **`hideHost` 覆盖 `LobbyTransparency`。** 只有该属性还不存在时，才记下隐藏前的原透明度。已有恢复值不会被改成 1。战斗中大厅狐狸仍销毁隐藏；回大厅后雕像位试样狐应重新出现。

## 5. 叠字与开战镜头

同一分支已修，未改玩法规则，未改 HUD 顶栏。

### 5.1 大厅底部巨大 “Cute Pets vs”

- 源码核对：`src/Server/Bootstrap.server.lua` 的 `dressSign()` 在 `Workspace.Lobby.Sign` 前后面挂 `SurfaceGui` + `TextLabel`，原文案 `Cute Pets vs Brainrot`，原先 `TextScaled = true`。
- `default.project.json` 里 Sign 为 Size `[22, 8, 1]`、Position `[0, 6, -28]`。TextScaled 会把字撑满这块 22×8 的世界招牌，相机扫到草地时就像巨大叠字。
- HUD 顶栏在 `src/Client/Lobby.client.lua`，`TextSize = 18`，这次没改。
- 本分支：招牌改为 `TextScaled = false`、`TextSize = 56`、`TextWrapped = true`。

### 5.2 开战镜头过远

- 源码核对：`applyCamera()` 在 match 有 focus 时，原先相机在 `focus + 52Y / + 38Z`，看向 `focus + 2Y`。focus 为 `(0,0,0)`，宠物站在 `PET_Z = 18`，所以旧镜头大约六十 stud 外，单位很小。
- 先前备忘里的 `+28Y / +22Z` 会把相机放到宠物线前面（宠在 z=18），这次没有采用。
- 本分支：相机改为 `focus + 20Y / + 38Z`，看向 `focus + 3Y / + 8Z`。仍留在宠物线后方，高度降低，单位应更大。Studio 里是否够清楚，未验。

## 6. 锁死数值与范围

未改：4 合 1 `ANY_LEVEL`、洗练 600 / 首购相关、`pet_01` Lv3→Lv4 升级 510、战报经济。未做 B 星辉巡游。未合并任何 PR。草稿 PR 14 保持草稿。

## 7. 预览

官方 Studio：**未验。** 本环境没有 Roblox Studio，也没有可用的本地 Roblox 编辑器。

因此没有游戏内正面 / 侧面 / 四分之三 / 大厅或战斗截图。没有用 Blender 或本地软件光栅图冒充游戏内画面。

本地做过网格 + UV + albedo 取样，只用于确认烘焙后是带贴图的狐狸，不是交付预览。

## 8. 未验项

- 官方 Studio 打开 rbxlx 并 Play
- Play 后大厅是否出现站立、贴地、朝 +X 的贴图狐
- 客户端 SurfaceAppearance 是否不再棋盘格
- 开战镜头收近后是否能看清单位
- 招牌小字在 Studio 相机下是否不再巨大叠字
- 回大厅后雕像试样狐是否重新可见（逻辑已按 LobbyTransparency 修，Studio 未跑）
- EditableMesh / EditableImage 内存与权限（需 Studio 实际 Play）
- 不是 Studio 通过，不是合并

## 9. 打开方式

用 Studio 打开上述 rbxlx，按 Play（Solo）。狐狸网格在 Play 后生成。看贴图需要客户端脚本跑起来。
