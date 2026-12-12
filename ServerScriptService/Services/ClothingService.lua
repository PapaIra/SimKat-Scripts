-- =============================================================================
-- CATATAN VERSI - Take Off bersih 2026-12-01
--
-- Perubahan:
--   - Rekaman AvatarTerakhir disimpan di akhir remove() (modul di-require
--     langsung: service terdaftar tanpa daftar deps).
--   - Tidak ada lagi 'return false' yang memotong alur saat objek fisik
--     tidak ditemukan: panel & rekaman tetap dibersihkan.
-- =============================================================================
-- =============================================================================
-- 👕 CLOTHING SERVICE — SERVICE KATEGORI UNTUK KAMAR PAS V2
--    ModuleScript di ServerScriptService.Services
--
--    Port 1:1 dari LogicClothing r15.
--
--    PRINSIP:
--      - Shirt, Pants, ShirtGraphic (2D) → TIMPA (Roblox cuma boleh 1 per tipe)
--      - Accessory (Jacket, Sweater, Shorts, Dress) → MENUMPUK
--
--    SEMUA lewat PhysicalInstaller.pasang() — reversibel:
--      - Penghuni slot lama disingkirkan (escrow), bukan di-Destroy
--      - Template disimpan supaya tahan ApplyDescription
--      - Registry tercatat, sehingga Take Off & Reset bekerja
--
--    BUNDLE → delegasi ke BodyService (cross-service call)
-- =============================================================================

local ServiceBase = require(script.Parent.ServiceBase)

local ClothingService = {}
ClothingService.VERSI = "v2.0-sprint3b"

setmetatable(ClothingService, { __index = ServiceBase })
ClothingService.__index = ClothingService


local KATEGORI = "Kotak_Clothing"

-- =============================================================================
-- 🎯 HELPER: Tentukan jenis aset dari Instance yang dimuat
-- =============================================================================
local function tentukanJenisAset(objek)
	if objek:IsA("Shirt") then return "Shirt" end
	if objek:IsA("Pants") then return "Pants" end
	if objek:IsA("ShirtGraphic") then return "ShirtGraphic" end
	if objek:IsA("Accessory") then return "Accessory" end
	return "Accessory"  -- fallback
end

-- =============================================================================
-- 🏗️ KONSTRUKTOR
-- =============================================================================
function ClothingService.new(deps)
	local self = ServiceBase.new("ClothingService", deps)
	self.kategori = KATEGORI
	return setmetatable(self, ClothingService)
end

-- =============================================================================
-- ⚙️ INIT
-- =============================================================================
function ClothingService:init()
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

	self:log("info", "ClothingService siap (port dari LogicClothing r15)")
end

-- =============================================================================
-- 🎯 APPLY — port dari LogicClothing.terapkan
-- =============================================================================
function ClothingService:apply(pemain, karakter, assetId, dataItem)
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
	local humanoid = karakter:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		self:log("warn", "Humanoid tidak ada")
		return false
	end

	-- 2. Muat aset (handle multi-aksesori + bundle fallback)
	local AssetLoad = self:AssetLoader()
	local objekBaru = AssetLoad.muat(assetId, "Otomatis")
	if not objekBaru then
		self:log("warn", "Gagal memuat aset:", assetId)
		return false
	end

	local daftar = (type(objekBaru) == "table") and objekBaru or { objekBaru }
	local PhysInst = self:PhysicalInstaller()

	local berhasil = 0
	local slotPertama = nil

	-- 3. SEMUA objek lewat PhysicalInstaller.pasang()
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
		self:log("warn", "Tidak ada item yang berhasil dipasang:", assetId)
		return false
	end

	self:log("debug", "Item", assetId, "dipasang |", berhasil,
		"objek | slot:", tostring(slotPertama))

	self:kirimPanel(pemain, "Pasang", assetId, dataItem, slotPertama)
	return true
end

-- =============================================================================
-- 🗑️ REMOVE — port dari LogicClothing.lepas
-- =============================================================================
function ClothingService:remove(pemain, karakter, assetId, dataItem)
	local kunci = tostring(assetId)
	local DescMgr = self:DescriptionManager()
	local PhysInst = self:PhysicalInstaller()

	-- Jalur utama: registry (mengembalikan penghuni asli slot)
	local berhasil = false
	if DescMgr and type(DescMgr.lepasKunciLengkap) == "function" then
		berhasil = DescMgr.lepasKunciLengkap(pemain, karakter, kunci)
	else
		-- Fallback: lepas fisik saja
		berhasil = PhysInst.lepas(pemain, karakter, kunci)
	end

	if not berhasil then
		-- Cadangan: cari objek fisik by attribute (item dari versi lama)
		local ditemukan = false
		for _, o in ipairs(karakter:GetChildren()) do
			if o:GetAttribute("DariKamarPas")
				and o:GetAttribute("KamarPasAssetId") == kunci
				and (o:IsA("Shirt") or o:IsA("Pants") or o:IsA("ShirtGraphic") or o:IsA("Accessory")) then
				o:Destroy()
				ditemukan = true
			end
		end

		if not ditemukan then
			-- ⚠️ Jangan return: panel & rekaman tetap harus dibersihkan,
			-- kalau tidak item basi tetap tampil di Panel Item Aktif.
			self:log("warn", "Item", assetId,
				"tidak ada secara fisik — panel & rekaman tetap dibersihkan")
		else
			berhasil = true
		end
	end

	self:log("debug", "Item dilepas:", assetId)
	self:kirimPanel(pemain, "Lepas", assetId, dataItem, nil)


	-- 💾 Rekaman wajib diperbarui setelah Take Off.
	--
	--    Tanpa ini item yang sudah dilepas tetap tersimpan di rekaman lalu
	--    DIPUTAR ULANG saat rejoin — itulah "item basi muncul lagi di panel".
	--
	--    Modul AvatarTerakhir di-require LANGSUNG: service didaftarkan tanpa
	--    daftar deps ("Terdaftar: BodyService | deps:"), sehingga
	--    self.deps.AvatarTerakhir tidak pernah ada.
	local AT = nil
	local okAT, modulAT = pcall(function()
		return require(script.Parent.Parent.Core.AvatarTerakhir)
	end)
	if okAT and type(modulAT) == "table" and type(modulAT.simpan) == "function" then
		AT = modulAT
	end
	if AT then
		pcall(function()
			AT.simpan(pemain, karakter, "lepas:takeoff", dataItem, assetId)
		end)
	end

	return true
end

return ClothingService