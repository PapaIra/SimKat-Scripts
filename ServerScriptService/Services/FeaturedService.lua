-- =============================================================================
-- ⭐ FEATURED SERVICE — SERVICE KATEGORI UNTUK KAMAR PAS V2
--    ModuleScript di ServerScriptService.Services
--
--    Port 1:1 dari LogicFeatured r15.
--
--    Kategori "All Items" menampung campuran: pakaian klasik, aksesori,
--    dan bundle. Semua diserahkan ke PhysicalInstaller lewat jalur fisik
--    yang seragam.
--
--    BUNDLE → delegasi ke BodyService (cross-service call)
-- =============================================================================

local ServiceBase = require(script.Parent.ServiceBase)

local MarketplaceService = game:GetService("MarketplaceService")

local FeaturedService = {}
FeaturedService.VERSI = "v2.0-sprint3c"

-- ✅ METATABLE BERANTAI: class warisi ServiceBase, instance warisi class
setmetatable(FeaturedService, { __index = ServiceBase })
FeaturedService.__index = FeaturedService

local KATEGORI = "Kotak_All_Items"

-- =============================================================================
-- 🎯 HELPER: Tentukan jenis aset dari Instance
-- =============================================================================
local function tentukanJenisAset(objek)
	if objek:IsA("Shirt") then return "Shirt" end
	if objek:IsA("Pants") then return "Pants" end
	if objek:IsA("ShirtGraphic") then return "ShirtGraphic" end
	if objek:IsA("Accessory") then return "Accessory" end
	return "Accessory"
end

-- =============================================================================
-- 🏗️ KONSTRUKTOR
-- =============================================================================
function FeaturedService.new(deps)
	local self = ServiceBase.new("FeaturedService", deps)
	self.kategori = KATEGORI
	return setmetatable(self, FeaturedService)
end

-- =============================================================================
-- ⚙️ INIT
-- =============================================================================
function FeaturedService:init()
	ServiceBase.init(self)

	local depsWajib = {
		"Logger", "EventBus", "PlayerStateStore", "SlotResolver",
		"AssetLoader", "PhysicalInstaller", "PanelBridge", "CoreRegistry",
	}
	for _, namaDep in ipairs(depsWajib) do
		if not self.deps[namaDep] then
			self:log("warn", "Dependensi tidak ada:", namaDep)
		end
	end

	self:log("info", "FeaturedService siap (port dari LogicFeatured r15)")
end

-- =============================================================================
-- 🎯 APPLY — port dari LogicFeatured.terapkan
-- =============================================================================
function FeaturedService:apply(pemain, karakter, assetId, dataItem)
	-- 1. Bundle → delegasi ke BodyService
	if dataItem and dataItem.tipe == "Bundle" then
		local BodySvc = self:service("BodyService")
		if BodySvc then
			return BodySvc:apply(pemain, karakter, assetId, dataItem)
		end
		self:log("warn", "BodyService tidak tersedia untuk bundle:", assetId)
		return false
	end

	local kunci = tostring(assetId)

	-- 2b. Aset EMOTE (EmoteAnimation) → DIMAINKAN, bukan dipasang fisik.
	--     Emote berbentuk Model berisi satu "Animation", jadi jalur "Otomatis"
	--     selalu gagal untuknya ("tidak berisi apa pun yang dikenal").
	--     Jenisnya sudah dikirim client lewat dataItem.asetType, jadi tidak
	--     perlu panggilan HTTP tambahan untuk kasus normal.
	if dataItem and dataItem.asetType == "EmoteAnimation" then
		local AnimSvc = self:service("AnimationsService")
		if AnimSvc then
			self:log("debug", "Aset emote — dialihkan ke AnimationsService:", assetId)
			return AnimSvc:apply(pemain, karakter, assetId, dataItem)
		end
	end

	-- 2. Muat aset (Otomatis → coba pakaian klasik dulu, lalu aksesori)
	local AssetLoad = self:AssetLoader()
	local objekBaru = AssetLoad.muat(assetId, "Otomatis")
	if not objekBaru then
		-- Cadangan untuk client lama yang belum mengirim asetType: periksa
		-- jenis aset sekali, lalu alihkan kalau ternyata emote.
		local okInfo, info = pcall(function()
			return MarketplaceService:GetProductInfo(tonumber(assetId), Enum.InfoType.Asset)
		end)
		if okInfo and info and info.AssetTypeId == 61 then
			local AnimSvc = self:service("AnimationsService")
			if AnimSvc then
				self:log("debug", "Aset emote (lewat cadangan) — dialihkan:", assetId)
				return AnimSvc:apply(pemain, karakter, assetId, dataItem)
			end
		end
		self:log("warn", "Gagal memuat aset:", assetId)
		return false
	end

	-- 3. Handle array (multi-aset)
	local daftar = (type(objekBaru) == "table") and objekBaru or { objekBaru }
	local PhysInst = self:PhysicalInstaller()

	local berhasil = 0
	local slotPertama = nil

	-- 4. Semua lewat PhysicalInstaller.pasang() — reversible
	for _, objek in ipairs(daftar) do
		local jenisAset = tentukanJenisAset(objek)

		local slotKey = PhysInst.pasang(
			pemain, karakter, kunci, KATEGORI, objek, jenisAset, dataItem
		)
		if slotKey then
			berhasil = berhasil + 1
			slotPertama = slotPertama or slotKey
		end
	end

	if berhasil == 0 then
		self:log("warn", "Gagal memasang item:", assetId)
		return false
	end

	self:log("debug", "Item", assetId, "dipasang |", berhasil,
		"objek | slot:", tostring(slotPertama))
	self:kirimPanel(pemain, "Pasang", assetId, dataItem, slotPertama)
	return true
end

-- =============================================================================
-- 🗑️ REMOVE — port dari LogicFeatured.lepas
-- =============================================================================
function FeaturedService:remove(pemain, karakter, assetId, dataItem)
	local kunci = tostring(assetId)

	-- 🕺 EMOTE: tidak punya objek fisik maupun slot deskripsi, jadi jalur di
	--    bawah SELALU gagal untuknya. Serahkan ke AnimationsService supaya
	--    emote yang sedang berjalan dihentikan dan panel ikut bersih.
	if dataItem and dataItem.asetType == "EmoteAnimation" then
		local AnimSvc = self:service("AnimationsService")
		if AnimSvc and type(AnimSvc.remove) == "function" then
			self:log("debug", "Lepas emote — dialihkan ke AnimationsService:", assetId)
			return AnimSvc.remove(pemain, karakter, assetId, dataItem)
		end
	end

	local DescMgr = self:DescriptionManager()
	local berhasil = false
	if DescMgr and type(DescMgr.lepasKunciLengkap) == "function" then
		berhasil = DescMgr.lepasKunciLengkap(pemain, karakter, kunci)
	else
		local PhysInst = self:PhysicalInstaller()
		berhasil = PhysInst.lepas(pemain, karakter, kunci)
	end

	-- Cadangan: cari objek fisik by attribute
	if not berhasil then
		local ditemukan = false
		for _, o in ipairs(karakter:GetChildren()) do
			if o:GetAttribute("DariKamarPas")
				and o:GetAttribute("KamarPasAssetId") == kunci
				and (o:IsA("Shirt") or o:IsA("Pants")
					or o:IsA("ShirtGraphic") or o:IsA("Accessory")) then
				o:Destroy()
				ditemukan = true
			end
		end

		if not ditemukan then
			self:log("warn", "Item", assetId, "tidak ada di karakter — dilewati")
			return false
		end
		berhasil = true
	end

	self:log("debug", "Item dilepas:", assetId)
	self:kirimPanel(pemain, "Lepas", assetId, dataItem, nil)
	return true
end

return FeaturedService