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
-- 😊 FACES SERVICE — SERVICE KATEGORI UNTUK KAMAR PAS V2
--    ModuleScript di ServerScriptService.Services
--
--    Port 1:1 dari LogicFaces r15.
--
--    Wajah baru menggantikan wajah lama (slot "acc:FaceFrontAttachment"),
--    sementara alis (Eyebrow) dan bulu mata (Eyelash) tetap dipertahankan —
--    itu keputusan desain yang sudah matang di V1.
--
--    BUNDLE → delegasi ke BodyService (cross-service call)
-- =============================================================================

local ServiceBase = require(script.Parent.ServiceBase)

local FacesService = {}
FacesService.VERSI = "v2.0-sprint3b"

setmetatable(FacesService, { __index = ServiceBase })
FacesService.__index = FacesService

local KATEGORI = "Kotak_Faces"

-- FacesService melayani LEBIH DARI SATU kategori: "Faces" dan "Make Up"
-- (bulu mata, alis, lipstik, blush — semuanya aksesori wajah fisik).
-- Label kartu di panel diambil dari payload, bukan dipaku ke Kotak_Faces,
-- supaya item Make Up tidak muncul seolah-olah item Faces.
local KATEGORI_DIIZINKAN = {
	["Kotak_Faces"]     = true,
	["Kotak_MakeUp"]    = true,
	["Kotak_All_Items"] = true,
}

local function kategoriDari(dataItem)
	if dataItem and type(dataItem.kategori) == "string"
		and KATEGORI_DIIZINKAN[dataItem.kategori] then
		return dataItem.kategori
	end
	return KATEGORI
end

-- ServiceBase:kirimPanel() selalu memakai self.kategori (Kotak_Faces), jadi
-- item Make Up akan berlabel Faces di panel. Helper ini mengirim langsung
-- lewat PanelBridge dengan kategori asli item.
local function kirimPanelKategori(self, pemain, aksi, assetId, dataItem, slotKey)
	local PanelBridge = self.deps.PanelBridge
	if not PanelBridge then
		return self:kirimPanel(pemain, aksi, assetId, dataItem, slotKey)
	end

	return PanelBridge.kirim(pemain, aksi, kategoriDari(dataItem), assetId, dataItem, slotKey)
end

-- =============================================================================
-- 💄 MAKEUP — aset tipe 88/89/90 (FaceMakeup / LipMakeup / EyeMakeup)
--
--    Aset ini BUKAN Accessory. InsertService mengembalikan satu Decal
--    bertekstur (mis. "Lips_01" → rbxassetid://113180251663120).
--
--    Roblox sendiri memasangnya sebagai Decal bernama "MakeupDecal" di Head;
--    itu sudah diverifikasi lewat jalur resmi MakeupDescription +
--    Humanoid:ApplyDescriptionAsync. Jalur resmi TIDAK dipakai di sini karena
--    ApplyDescription mereset seluruh avatar dan membuang item yang sudah
--    dipasang fisik. Yang direplikasi hanya hasil akhirnya: klon Decal aset
--    ditempel ke Head — strukturnya identik dengan buatan engine.
--
--    Satu Head hanya memuat SATU MakeupDecal, jadi makeup baru MENGGANTIKAN
--    yang lama. Inilah yang membuat kategori ini bebas try bertumpuk.
-- =============================================================================
local SLOT_MAKEUP = "makeup:kepala"

local function kepalaDari(karakter)
	return karakter and karakter:FindFirstChild("Head")
end

local function makeupTerpasang(karakter)
	local kepala = kepalaDari(karakter)
	if not kepala then return nil end
	for _, anak in ipairs(kepala:GetChildren()) do
		if anak:IsA("Decal") and anak.Name == "MakeupDecal" then
			return anak
		end
	end
	return nil
end

function FacesService:pasangMakeup(pemain, karakter, assetId, dataItem, decalAset)
	local kunci = tostring(assetId)
	local kepala = kepalaDari(karakter)
	if not kepala then
		self:log("warn", "Kepala tidak ada — makeup", assetId, "tidak bisa dipasang")
		return false
	end

	local PhysInst = self:PhysicalInstaller()

	-- 1. Buang makeup sebelumnya (satu kepala = satu makeup)
	local lama = makeupTerpasang(karakter)
	if lama then
		local idLama = lama:GetAttribute("KamarPasAssetId")
		if idLama and tostring(idLama) ~= kunci then
			local dataLama = nil
			local Toko = self.deps.PlayerStateStore
			if Toko and type(Toko.peek) == "function" then
				local state = Toko.peek(pemain)
				local catatan = state and state.item[tostring(idLama)]
				dataLama = catatan and catatan.dataItem or nil
			end

			PhysInst.lepas(pemain, karakter, idLama)
			self:log("debug", "Makeup lama dilepas:", idLama)
			kirimPanelKategori(self, pemain, "Lepas", idLama, dataLama, nil)
		end
		if lama.Parent then
			lama:Destroy()
		end
	end

	-- 2. Tempel decal baru
	local decal = decalAset:Clone()
	decal.Name = "MakeupDecal"
	decal.Archivable = true
	decal.Parent = kepala

	PhysInst.tandai(decal, kunci)

	local tercatat = PhysInst.catatSaja(
		pemain, karakter, kunci, kategoriDari(dataItem), SLOT_MAKEUP, decal, dataItem
	)
	if not tercatat then
		self:log("warn", "Gagal mencatat makeup:", assetId)
		decal:Destroy()
		return false
	end

	self:log("debug", "Makeup", assetId, "dipasang di", SLOT_MAKEUP)
	kirimPanelKategori(self, pemain, "Pasang", assetId, dataItem, SLOT_MAKEUP)
	return true
end

-- =============================================================================
-- 🏗️ KONSTRUKTOR
-- =============================================================================
function FacesService.new(deps)
	local self = ServiceBase.new("FacesService", deps)
	self.kategori = KATEGORI
	return setmetatable(self, FacesService)
end

-- =============================================================================
-- ⚙️ INIT
-- =============================================================================
function FacesService:init()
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

	self:log("info", "FacesService siap (port dari LogicFaces r15)")
end

-- =============================================================================
-- 🎯 APPLY — port dari LogicFaces.terapkan
-- =============================================================================
function FacesService:apply(pemain, karakter, assetId, dataItem)
	-- Bundle → delegasi ke BodyService
	if dataItem and dataItem.tipe == "Bundle" then
		local BodySvc = self:service("BodyService")
		if BodySvc then
			return BodySvc:apply(pemain, karakter, assetId, dataItem)
		end
		self:log("warn", "BodyService tidak tersedia untuk bundle:", assetId)
		return false
	end

	local kunci = tostring(assetId)

	local AssetLoad = self:AssetLoader()

	-- Percobaan Accessory dibuat senyap: untuk aset makeup pasti gagal, dan
	-- kegagalannya bukan masalah (diperiksa di jalur makeup di bawah).
	local objekBaru = AssetLoad.muat(assetId, "Accessory", true)
	if not objekBaru then
		-- 🆕 Aset makeup (tipe 88/89/90) berisi Decal, bukan Accessory.
		local makeup = AssetLoad.muat(assetId, "Makeup")
		if makeup then
			return self:pasangMakeup(pemain, karakter, assetId, dataItem, makeup)
		end
		self:log("warn", "Gagal memuat aset:", assetId)
		return false
	end

	local PhysInst = self:PhysicalInstaller()
	local slotKey = PhysInst.pasang(
		pemain, karakter, kunci, kategoriDari(dataItem), objekBaru, "Accessory", dataItem
	)

	if not slotKey then
		self:log("warn", "Gagal memasang item:", assetId)
		return false
	end

	self:log("debug", "Item", assetId, "dipasang di slot", slotKey)
	kirimPanelKategori(self, pemain, "Pasang", assetId, dataItem, slotKey)
	return true
end

-- =============================================================================
-- 🗑️ REMOVE — port dari LogicFaces.lepas
-- =============================================================================
function FacesService:remove(pemain, karakter, assetId, dataItem)
	local kunci = tostring(assetId)

	local DescMgr = self:DescriptionManager()
	local berhasil = false
	if DescMgr and type(DescMgr.lepasKunciLengkap) == "function" then
		berhasil = DescMgr.lepasKunciLengkap(pemain, karakter, kunci)
	else
		local PhysInst = self:PhysicalInstaller()
		berhasil = PhysInst.lepas(pemain, karakter, kunci)
	end

	if not berhasil then
		-- Cadangan: cari objek fisik by attribute
		local ditemukan = false
		for _, o in ipairs(karakter:GetChildren()) do
			if o:GetAttribute("DariKamarPas")
				and o:GetAttribute("KamarPasAssetId") == kunci
				and o:IsA("Accessory") then
				o:Destroy()
				ditemukan = true
			end
		end

		-- 🆕 Makeup: Decal di Head, bukan Accessory
		local kepala = kepalaDari(karakter)
		if kepala then
			for _, o in ipairs(kepala:GetChildren()) do
				if o:IsA("Decal")
					and o:GetAttribute("KamarPasAssetId") == kunci then
					o:Destroy()
					ditemukan = true
				end
			end
		end

		if not ditemukan then
			-- ⚠️ Jangan return: panel & rekaman tetap harus dibersihkan.
			self:log("warn", "Item", assetId,
				"tidak ada secara fisik — panel & rekaman tetap dibersihkan")
		else
			berhasil = true
		end
	end

	self:log("debug", "Item dilepas:", assetId)
	kirimPanelKategori(self, pemain, "Lepas", assetId, dataItem, nil)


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

return FacesService