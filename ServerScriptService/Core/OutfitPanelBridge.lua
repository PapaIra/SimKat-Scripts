-- ServerScriptService/Core/OutfitPanelBridge (ModuleScript)
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local OutfitPanelBridge = {}
local Logger = nil
local remotePanel = nil

function OutfitPanelBridge.init(deps)
	deps = deps or {}
	Logger = deps.Logger

	remotePanel = ReplicatedStorage:FindFirstChild("OutfitPanelUpdate")
	if not remotePanel then
		remotePanel = Instance.new("RemoteEvent")
		remotePanel.Name = "OutfitPanelUpdate"
		remotePanel.Parent = ReplicatedStorage
		if Logger then Logger.info("OutfitPanelBridge", "RemoteEvent dibuat") end
	end
	if Logger then Logger.info("OutfitPanelBridge", "Diinisialisasi") end
	return remotePanel ~= nil
end

function OutfitPanelBridge.kirim(pemain, payload)
	if not remotePanel then return false end
	local ok = pcall(function() remotePanel:FireClient(pemain, payload) end)
	return ok
end

function OutfitPanelBridge.daftar(pemain, daftar)
	return OutfitPanelBridge.kirim(pemain, { aksi = "Daftar", daftar = daftar })
end

function OutfitPanelBridge.sukses(pemain, operasi, id)
	return OutfitPanelBridge.kirim(pemain, {
		aksi = "Sukses", operasi = operasi, id = id,
	})
end

function OutfitPanelBridge.gagal(pemain, operasi, id, pesan)
	return OutfitPanelBridge.kirim(pemain, {
		aksi = "Gagal", operasi = operasi, id = id,
		pesan = pesan or "Operasi gagal",
	})
end

OutfitPanelBridge.VERSI = "v3.0-fase1c"
return OutfitPanelBridge
