-- ReplicatedStorage/OutfitState (ModuleScript)
local OutfitState = {}
OutfitState.VERSI = "v3.0-fase1c"

local aktif = {}
local terhapus = {}
local mode = "active"       -- "active" | "trash"
local loaded = false
local sibuk = false
local sedangPakai = nil

OutfitState.Changed = Instance.new("BindableEvent")
OutfitState.Changed.Name = "OutfitStateChanged"

function OutfitState.setDaftar(struct)
	if type(struct) ~= "table" then return end
	aktif = struct.aktif or {}
	terhapus = struct.terhapus or {}
	loaded = true
	OutfitState.Changed:Fire()
end

function OutfitState.getAktif() return aktif end
function OutfitState.getTerhapus() return terhapus end
function OutfitState.getMode() return mode end
function OutfitState.isLoaded() return loaded end
function OutfitState.isSibuk() return sibuk end
function OutfitState.getSedangPakai() return sedangPakai end

function OutfitState.setMode(m)
	if mode == m then return end
	mode = m
	OutfitState.Changed:Fire()
end

function OutfitState.setSibuk(bool)
	if sibuk == bool then return end
	sibuk = bool
	OutfitState.Changed:Fire()
end

function OutfitState.setSedangPakai(id)
	if sedangPakai == id then return end
	sedangPakai = id
	OutfitState.Changed:Fire()
end

function OutfitState.countAktif() return #aktif end
function OutfitState.countTerhapus() return #terhapus end

return OutfitState
