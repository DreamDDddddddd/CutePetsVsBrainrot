# E-PET02-FIX-05 交付说明

- 分支：`cursor/pet02-cc0-place-3cc3`
- 草稿 PR14，未合并
- 本说明只记录源码改动和单测。B01–B16 官方 Studio Play 全部未验。

## 新包

- 仓库：`build/CutePetsVsBrainrot-pet02-cc0-sample-fix05.rbxlx`
- 副本：`/opt/cursor/artifacts/CutePetsVsBrainrot-pet02-cc0-sample-fix05.rbxlx`
- 字节：`2117272`
- sha256：`98d9e35a7f5822c42af7afa4d6837a0bc986e29a386c3dfe2a53e9b813dbaf67`
- Rojo 7.7.1

## 唯一修复：N09

只改 1 个运行脚本：`src/Client/Pet02Cc0Texture.client.lua`。其余 96 个运行脚本逐字节不变。

1. `bindHost`（约 L386–L389）新建连接前校验 `host ~= nil and host.Parent ~= nil and CollectionService:HasTag(host, HOST_TAG)`。不满足则直接返回，不建连接，不写 `hostConns` / `hostGen`。
2. 初始 `CollectionService:GetTagged(HOST_TAG)` 扫描（约 L450–L453）去掉 `hostConns[host] == nil or hostBound(host)` 短路，改为同样校验 `Parent` 与 `HOST_TAG` 后再 `bindHost`。
3. 单测覆盖：初始快照中“已解绑、仍持标签、`Parent == nil`”的脱离宿主，以及直接传入 `bindHost`，均不新建连接、不写回 `hostConns` / `hostGen`。

P2（N10–N12）与 A09/A10 未改。

## 测试

- `bash scripts/check.sh`
- 全部 `lune run tests/*.luau`
