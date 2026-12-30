# E-PET02-FIX-04 交付说明

- 分支：`cursor/pet02-cc0-place-3cc3`
- 草稿 PR14，未合并
- 本说明只记录源码改动和单测。B01–B16 官方 Studio Play 全部未验。

## 新包

- 仓库：`build/CutePetsVsBrainrot-pet02-cc0-sample-fix04.rbxlx`
- 副本：`/opt/cursor/artifacts/CutePetsVsBrainrot-pet02-cc0-sample-fix04.rbxlx`
- 字节：`2117244`
- sha256：`34806faf705244b322195c5ec0d44c708a9611faf707d41eb49b39d751d86d91`
- Rojo 7.7.1

## 3 项 P1

1. A06：`restoreNameplate` 只把狐狸专用 `StudsOffsetWorldSpace` 清回零，不再把保存的旧体型 `StudsOffset` 写回。展示服务已按当前宠物或空位写好的偏移得以保留。
2. A08：`StateView` 在 victory / defeat / rogue 结算时只给战斗文案。`Lobby` 在 `inCombat()` 时用 `SceneLog.combatTopHint`，大厅引导和抽蛋提示不会进战斗顶部。专属 `failHint` 仍显示。
3. N09：`syncHost`、`wakeWaiters` 和初始 `GetTagged` 扫描都要求宿主仍在 `hostConns` 且仍持有 `Pet02Cc0Host`。已解绑或已去标签的宿主不会重建 `hostGen`、连接、等待记录或视觉。

已过项与 P2（N10–N12）未改。

## 测试

- `bash scripts/check.sh`
- 全部 `lune run tests/*.luau`
