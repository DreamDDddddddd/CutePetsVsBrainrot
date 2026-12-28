--!strict
-- Build an EditableMesh from the baked OBJ tables (per-corner UV + normals).

local BuildMesh = {}

function BuildMesh.createEditableMesh(assetService: any, meshData: any): any
	local editableMesh = assetService:CreateEditableMesh()
	if editableMesh == nil then
		error("CreateEditableMesh returned nil (memory budget?)")
	end

	local vertexIds = table.create(meshData.vertexCount)
	local vertices = meshData.vertices
	for i = 1, meshData.vertexCount do
		local o = (i - 1) * 3
		vertexIds[i] = editableMesh:AddVertex(Vector3.new(vertices[o + 1], vertices[o + 2], vertices[o + 3]))
	end

	local uvIds = table.create(meshData.uvCount)
	local uvs = meshData.uvs
	for i = 1, meshData.uvCount do
		local o = (i - 1) * 2
		uvIds[i] = editableMesh:AddUV(Vector2.new(uvs[o + 1], uvs[o + 2]))
	end

	local normalIds = table.create(meshData.normalCount)
	local normals = meshData.normals
	for i = 1, meshData.normalCount do
		local o = (i - 1) * 3
		normalIds[i] = editableMesh:AddNormal(Vector3.new(normals[o + 1], normals[o + 2], normals[o + 3]))
	end

	local faces = meshData.faces
	for f = 1, meshData.faceCount do
		local o = (f - 1) * 9
		-- Packed per corner: vi, ti, ni
		local v1 = vertexIds[faces[o + 1]]
		local v2 = vertexIds[faces[o + 4]]
		local v3 = vertexIds[faces[o + 7]]
		local faceId = editableMesh:AddTriangle(v1, v2, v3)
		editableMesh:SetFaceUVs(faceId, {
			uvIds[faces[o + 2]],
			uvIds[faces[o + 5]],
			uvIds[faces[o + 8]],
		})
		editableMesh:SetFaceNormals(faceId, {
			normalIds[faces[o + 3]],
			normalIds[faces[o + 6]],
			normalIds[faces[o + 9]],
		})
	end

	return editableMesh
end

function BuildMesh.createMeshPart(assetService: any, editableMesh: any): any
	local meshPart = assetService:CreateMeshPartAsync(Content.fromObject(editableMesh), {
		CollisionFidelity = Enum.CollisionFidelity.Box,
	})
	meshPart.Name = "Pet02Cc0Fox"
	meshPart.Anchored = true
	meshPart.CanCollide = false
	meshPart.CanQuery = false
	meshPart.CanTouch = false
	meshPart.CastShadow = true
	meshPart.Color = Color3.new(1, 1, 1)
	meshPart.Material = Enum.Material.SmoothPlastic
	pcall(function()
		meshPart.DoubleSided = true
	end)
	meshPart:SetAttribute("Pet02Cc0", true)
	return meshPart
end

-- Place so the mesh feet sit on groundY. CreateMeshPartAsync centers the bounds.
function BuildMesh.placeOnGround(meshPart: any, x: number, groundY: number, z: number, yawDegrees: number?)
	local size = meshPart.Size
	local yaw = math.rad(yawDegrees or 0)
	meshPart.CFrame = CFrame.new(x, groundY + size.Y * 0.5, z) * CFrame.Angles(0, yaw, 0)
end

return BuildMesh
