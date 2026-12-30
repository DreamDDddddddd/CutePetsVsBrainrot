# E-PET02-FIX-03 交付说明

- 分支：`cursor/pet02-cc0-place-3cc3`
- 草稿 PR14，未合并
- 本说明只记录源码改动和单测。B01–B16 官方 Studio Play 全部未验。

## 新包

- 仓库：`build/CutePetsVsBrainrot-pet02-cc0-sample-fix03.rbxlx`
- 副本：`/opt/cursor/artifacts/CutePetsVsBrainrot-pet02-cc0-sample-fix03.rbxlx`
- 字节：`2115257`
- sha256：`26f4aaca2a49756fa953f7d2851dfc95cbf58cdd63fb147b42b63c44c184eb92`
- Rojo 7.7.1

## 11 项

1. N05 / A05：`ClientAssets` 增加 mesh/color 等待队列。加载完成或失败后唤醒等待宿主。冷却结束后调度器重试仍存活且未显露的宿主。
2. A01 / N06：异步返回先检查 `owns(host, visual, gen)`，再挂贴图或改透明度。失效时只销毁本次 `thisVisual`。
3. N03：`commitPaint` / `failPaint` 在视觉已释放后拒绝写回。失败路径销毁未挂上的中间对象。
4. A02：`PlaceMath.combatVisualX` 按脚底半宽把 1.8 倍内侧狐狸视觉中心收进 Spawn，脚底不再越出 X=±4。
5. A07：镜头改为 `(0,22,62)` 看 `(0,2,34)`。单测投影完整 Lane 四角、Base 八角和防线。
6. N07：`hostConns` 保证同一宿主只绑定一次；标签移除时断开连接并清掉代次与视觉表。
7. A06：宿主 `ChildAdded` 补对齐晚到名牌；退出覆盖恢复原先 `StudsOffset` / `StudsOffsetWorldSpace`。客户端晚到 Highlight 改挂视觉狐。
8. A08：抽蛋超时和迟到失败写 `clientHint` 前检查 `inCombat()`。
9. N08：开战失败时恢复 `previousCombatLog`，重复开战被拒绝不会清空当前局日志。

已过项 N01、N02、A03、A04、N04 保持原修复路径。

## 测试

- `bash scripts/check.sh`
- 全部 `lune run tests/*.luau`
