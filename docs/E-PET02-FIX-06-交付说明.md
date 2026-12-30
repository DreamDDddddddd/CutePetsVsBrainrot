# E-PET02-FIX-06 交付说明

- 分支：`cursor/pet02-cc0-place-3cc3`
- 草稿 PR14，未合并
- 本说明只记录源码改动和单测。B01–B16 官方 Studio Play 全部未验。

## 新包

- 仓库：`build/CutePetsVsBrainrot-pet02-cc0-sample-fix06.rbxlx`
- 副本：`/opt/cursor/artifacts/CutePetsVsBrainrot-pet02-cc0-sample-fix06.rbxlx`
- 字节：`2117608`
- sha256：`4d21c14b2723d3ca27a669da0eef9da249e5661e2ae997892b620a93dcf4fd5a`
- Rojo 7.7.1

## 唯一修复：N09

只改 1 个运行脚本：`src/Client/Pet02Cc0Texture.client.lua`。其余 96 个运行脚本逐字节不变。

1. `inWorkspace(host)`（L35–L37）统一为 `host ~= nil and host:IsDescendantOf(Workspace) == true`。`bindHost`、初始 `GetTagged` 扫描、`hostBound`、`wakeWaiters`、`armScheduler`、`hostAlive` 都用这一口径。
2. `bindHost` 增加 `AncestryChanged`（约 L445–L450）：祖先脱离 Workspace 时立刻 `unbindHost`，清连接、`hostGen`、视觉和等待引用。冷却调度若发现已绑定宿主已不在 Workspace，同样解绑。宿主重新进入 Workspace 时由 `Workspace.DescendantAdded` 再绑定。
3. 单测覆盖：B 的 Folder 在初始扫描让出期间整体脱离 Workspace（`B.Parent` 仍是该 Folder 且标签保留），扫描恢复和冷却调度后都不建连、不写 `hostGen`；已绑定宿主的 Folder 脱离时自动解绑清零。

P2（N10–N12）与 A09/A10 未改。

## 测试

- `bash scripts/check.sh`
- 全部 `lune run tests/*.luau`
