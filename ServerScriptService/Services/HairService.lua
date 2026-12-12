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
-- 🦱 HAIR SERVICE — SERVICE KATEGORI UNTUK KAMAR PAS V2
--    ModuleScript di ServerScriptService.Services
--
--    Port 1:1 dari LogicHair r15.
--
--    PRINSIP: RAMBUT MENUMPUK TANPA BATAS
--      - Setiap Try rambut → TAMBAHAN, bukan pengganti
--      - Rambut lama TETAP di karakter
--      - Rambut baru nempel di atasnya
--
--    CARA KERJA:
--      Langsung humanoid:AddAccessory() — TANPA cek slot.
--      TIDAK lewat PhysicalInstaller.pasang() karena fungsi itu
--      menyingkirkan aksesori lama di slot yang sama.
--
--    TRACKING:
--      - catatFisikSaja() untuk registrasi (reversibel via Take Off)
--      - Slot panel UNIK per assetId → "acc:hair_<assetId>"
-- =============================================================================

local ServiceBase = require(script.Parent.ServiceBase)

local HairService = {}
HairService.VERSI = "v2.0-sprint3b"

setmetatable(HairService, { __index = ServiceBase })
HairService.__index = HairService


local KATEGORI = "Kotak_Hair"

-- =============================================================================
-- 🏗️ KONSTRUKTOR
-- =============================================================================
function HairService.new(deps)
	local self = ServiceBase.new("HairService", deps)
	self.kategori = KATEGORI
	return setmetatable(self, HairService)
end

-- =============================================================================
-- ⚙️ INIT
-- =============================================================================
function HairService:init()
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

	self:log("info", "HairService siap (port dari LogicHair r15 — menumpuk)")
end

-- =============================================================================
-- 🎯 APPLY — port dari LogicHair.terapkan
-- =============================================================================
function HairService:apply(pemain, karakter, assetId, dataItem)
	local kunci = tostring(assetId)

	local humanoid = karakter:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		self:log("warn", "Humanoid tidak ada")
		return false
	end

	-- 1. Muat aset
	local AssetLoad = self:AssetLoader()
	local objekBaru = AssetLoad.muat(assetId, "Accessory")
	if not objekBaru then
		self:log("warn", "Gagal memuat aset:", assetId)
		return false
	end

	-- 2. Handle array (multi-aksesori)
	local daftar = (type(objekBaru) == "table") and objekBaru or { objekBaru }
	local PhysInst = self:PhysicalInstaller()
	local SlotRes = self:SlotResolver()

	local berhasil = 0
	local slotPertama = nil

	for i, objek in ipairs(daftar) do
		if objek and objek:IsA("Accessory") then
			-- 3. Tandai objek
			PhysInst.tandai(objek, kunci)

			-- 4. ✅ PULIHKAN TIPE AKSESORI sebelum AddAccessory
			--    AddAccessory MENOLAK aksesori bertipe Unknown
			PhysInst.pulihkanTipeAksesori(objek)

			-- 5. ✅ LANGSUNG AddAccessory — tanpa cek slot, tanpa singkirkan
			local suksesAdd, err = pcall(function()
				humanoid:AddAccessory(objek)
			end)

			if not suksesAdd then
				self:log("warn", "AddAccessory error:", err)
				objek:Destroy()
			elseif objek.Parent ~= karakter then
				self:log("warn", "AddAccessory tidak menempelkan:", objek.Name)
				objek:Destroy()
			else
				berhasil = berhasil + 1

				-- 6. Slot panel UNIK per rambut — supaya tidak saling mengganti
				local attName = SlotRes.namaAttachment(objek) or objek.Name
				-- Kalau multi, tambahkan indeks supaya unik
				local suffix = (#daftar > 1) and ("_" .. tostring(i)) or ""
				local slotUnik = "acc:hair_" .. kunci .. "_" .. attName .. suffix
				slotPertama = slotPertama or slotUnik

				-- 7. ✅ CATAT ke registry (reversibel via Take Off)
				local tercatat = PhysInst.catatSaja(
					pemain, karakter, kunci, KATEGORI, slotUnik, objek, dataItem
				)
				if not tercatat then
					self:log("warn", "Gagal mencatat item", assetId,
						"— Take Off tidak akan menemukannya")
				end
			end
		end
	end

	if berhasil == 0 then
		self:log("warn", "Tidak ada rambut yang berhasil dipasang:", assetId)
		return false
	end

	self:log("debug", "Item", assetId, "dipasang (menumpuk) |", berhasil, "objek")
	self:kirimPanel(pemain, "Pasang", assetId, dataItem, slotPertama)
	return true
end

-- =============================================================================
-- 🗑️ REMOVE — port dari LogicHair.lepas
-- =============================================================================
function HairService:remove(pemain, karakter, assetId, dataItem)
	local kunci = tostring(assetId)

	-- 1. ✅ REGISTRY DULU (bukan Destroy dulu!)
	local DescMgr = self:DescriptionManager()
	local berhasil = false
	if DescMgr and type(DescMgr.lepasKunciLengkap) == "function" then
		berhasil = DescMgr.lepasKunciLengkap(pemain, karakter, kunci)
	else
		local PhysInst = self:PhysicalInstaller()
		berhasil = PhysInst.lepas(pemain, karakter, kunci)
	end

	-- 2. Cadangan: objek fisik by attribute
	if not berhasil then
		local jumlahDihapus = 0
		for _, o in ipairs(karakter:GetChildren()) do
			if o:IsA("Accessory") then
				local idAttr = o:GetAttribute("KamarPasAssetId")
				if idAttr and tostring(idAttr) == kunci then
					o:Destroy()
					jumlahDihapus = jumlahDihapus + 1
				end
			end
		end

		if jumlahDihapus == 0 then
			-- ⚠️ JANGAN langsung return. Kalau objek fisiknya tidak ketemu,
			-- panel dan rekaman tetap harus dibersihkan — kalau tidak, item
			-- yang sudah di-Take Off tetap tampil di Panel Item Aktif
			-- (gejala: "Hair masih ada di panel padahal sudah dilepas").
			self:log("warn", "Item", assetId,
				"tidak ada secara fisik — panel & rekaman tetap dibersihkan")
			if DescMgr and type(DescMgr.hapusCatatanTanpaRestore) == "function" then
				pcall(function() DescMgr.hapusCatatanTanpaRestore(pemain, kunci) end)
			end
		else
			-- Catatan sisa dibersihkan tanpa restore
			if DescMgr and type(DescMgr.hapusCatatanTanpaRestore) == "function" then
				DescMgr.hapusCatatanTanpaRestore(pemain, kunci)
			end
			self:log("debug", "Item dilepas lewat atribut:", assetId,
				"| jumlah:", jumlahDihapus)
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

return HairService