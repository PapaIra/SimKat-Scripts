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
-- 👒 ACCESSORIES SERVICE — SERVICE KATEGORI UNTUK KAMAR PAS V2
--    ModuleScript di ServerScriptService.Services
--
--    Port 1:1 dari LogicAccessories r15 + PERBAIKAN WINGS MENUMPUK.
--
--    PRINSIP HYBRID:
--      • Hat, Neck, Shoulder, Front, Waist → slot-based (timpa)
--      • Rambut (Hair) → MENUMPUK (seperti V1)
--      • WINGS (BackAccessory "wing") → MENUMPUK (perbaikan V2)
--
--    🆕 PERUBAHAN V2:
--      Di V1, wings memakai jalur slot-based (acc:BackAttachment), sehingga
--      wings baru saling menggantikan. Gejala: coba 2 wings, yang kedua
--      menghapus yang pertama.
--
--      Di V2, wings memakai slot UNIK (acc:wing_<assetId>_<attachment>)
--      supaya BISA MENUMPUK.
-- =============================================================================

local ServiceBase = require(script.Parent.ServiceBase)

local AccessoriesService = {}
AccessoriesService.VERSI = "v2.0-sprint3b"

setmetatable(AccessoriesService, { __index = ServiceBase })
AccessoriesService.__index = AccessoriesService


local KATEGORI = "Kotak_Accessories"

-- =============================================================================
-- 🔎 DETEKSI AKSESORI YANG PERLU KELONGGARAN (menumpuk)
-- =============================================================================
local function apakahRambut(objek)
	if not objek:IsA("Accessory") then return false end

	if objek.AccessoryType == Enum.AccessoryType.Hair then
		return true
	end

	local handle = objek:FindFirstChild("Handle")
	local att = handle and handle:FindFirstChildOfClass("Attachment")
	if att and att.Name == "HairAttachment" then
		return true
	end

	return false
end

local function apakahWings(objek)
	if not objek:IsA("Accessory") then return false end

	-- Cek AccessoryType Back
	if objek.AccessoryType ~= Enum.AccessoryType.Back then
		return false
	end

	-- Cek nama mengandung "wing"
	local nama = string.lower(objek.Name or "")
	if string.find(nama, "wing", 1, true) then
		return true
	end

	-- Cek attachment bernama "Wing*"
	local handle = objek:FindFirstChild("Handle")
	local att = handle and handle:FindFirstChildOfClass("Attachment")
	if att then
		local namaAtt = string.lower(att.Name or "")
		if string.find(namaAtt, "wing", 1, true) then
			return true
		end
	end

	return false
end

-- =============================================================================
-- 🏗️ KONSTRUKTOR
-- =============================================================================
function AccessoriesService.new(deps)
	local self = ServiceBase.new("AccessoriesService", deps)
	self.kategori = KATEGORI
	return setmetatable(self, AccessoriesService)
end

-- =============================================================================
-- ⚙️ INIT
-- =============================================================================
function AccessoriesService:init()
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

	self:log("info", "AccessoriesService siap (port dari LogicAccessories r15 + wings menumpuk)")
end

-- =============================================================================
-- 🎯 APPLY — port dari LogicAccessories.terapkan + WINGS MENUMPUK
-- =============================================================================
function AccessoriesService:apply(pemain, karakter, assetId, dataItem)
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

	-- 2. Handle array
	local daftar = (type(objekBaru) == "table") and objekBaru or { objekBaru }
	local PhysInst = self:PhysicalInstaller()
	local SlotRes = self:SlotResolver()

	local berhasil = 0
	local slotPertama = nil

	for i, objek in ipairs(daftar) do
		if objek and objek:IsA("Accessory") then
			-- ✅ SEMUA aksesori memakai jalur kelonggaran (MENUMPUK).
			--    Sebelumnya hanya rambut & wings; akibatnya topi, kacamata,
			--    sepatu, dan aksesori lain saling menggantikan di slot yang
			--    sama. Sekarang setiap item mendapat slot unik sendiri
			--    (acc:special_/acc:wing_ + assetId), jadi try menumpuk tanpa
			--    kecuali — sesuai permintaan.
			local perluKelonggaran = true

			if perluKelonggaran then
				-- ✅ JALUR KELONGGARAN: langsung AddAccessory (menumpuk)
				PhysInst.tandai(objek, kunci)
				PhysInst.pulihkanTipeAksesori(objek)

				local suksesAdd, err = pcall(function()
					humanoid:AddAccessory(objek)
				end)

				if not suksesAdd then
					self:log("warn", "AddAccessory error (kelonggaran):", err)
					objek:Destroy()
				elseif objek.Parent ~= karakter then
					self:log("warn", "AddAccessory tidak menempelkan:", objek.Name)
					objek:Destroy()
				else
					berhasil = berhasil + 1

					local attName = SlotRes.namaAttachment(objek) or objek.Name
					local suffix = (#daftar > 1) and ("_" .. tostring(i)) or ""

					-- 🆕 V2: bedakan prefix slot untuk wings vs rambut
					local prefixSlot
					if apakahWings(objek) then
						prefixSlot = "acc:wing_" .. kunci .. "_" .. attName
					else
						prefixSlot = "acc:special_" .. kunci .. "_" .. attName
					end
					local slotUnik = prefixSlot .. suffix
					slotPertama = slotPertama or slotUnik

					local tercatat = PhysInst.catatSaja(
						pemain, karakter, kunci, KATEGORI, slotUnik, objek, dataItem
					)
					if not tercatat then
						self:log("warn", "Gagal mencatat item", assetId, "(kelonggaran)")
					end

					if apakahWings(objek) then
						self:log("debug", "Item", assetId, "dipasang (kelonggaran — wings menumpuk)")
					else
						self:log("debug", "Item", assetId, "dipasang (kelonggaran — menumpuk)")
					end
				end

			else
				-- ✅ JALUR NORMAL: slot-based (timpa)
				local slotKey = PhysInst.pasang(
					pemain, karakter, kunci, KATEGORI, objek, "Accessory", dataItem
				)
				if slotKey then
					berhasil = berhasil + 1
					slotPertama = slotPertama or slotKey
					self:log("debug", "Item", assetId, "dipasang (slot-based)", slotKey)
				else
					self:log("warn", "Gagal pasang (slot-based):", objek.Name)
				end
			end
		end
	end

	if berhasil == 0 then
		self:log("warn", "Tidak ada aksesori yang berhasil dipasang:", assetId)
		return false
	end

	self:kirimPanel(pemain, "Pasang", assetId, dataItem, slotPertama)
	return true
end

-- =============================================================================
-- 🗑️ REMOVE — port dari LogicAccessories.lepas
-- =============================================================================
function AccessoriesService:remove(pemain, karakter, assetId, dataItem)
	local kunci = tostring(assetId)

	-- 1. Registry dulu
	local DescMgr = self:DescriptionManager()
	local berhasil = false
	if DescMgr and type(DescMgr.lepasKunciLengkap) == "function" then
		berhasil = DescMgr.lepasKunciLengkap(pemain, karakter, kunci)
	else
		local PhysInst = self:PhysicalInstaller()
		berhasil = PhysInst.lepas(pemain, karakter, kunci)
	end

	-- 2. Sisa objek dengan atribut yang sama SELALU disapu
	--    (penting kalau ada beberapa aksesori lewat jalur berbeda)
	local ditemukan = false
	for _, o in ipairs(karakter:GetChildren()) do
		if o:GetAttribute("DariKamarPas")
			and o:GetAttribute("KamarPasAssetId") == kunci
			and o:IsA("Accessory") then
			o:Destroy()
			ditemukan = true
		end
	end

	if not berhasil and not ditemukan then
		-- ⚠️ Jangan return: panel & rekaman tetap harus dibersihkan.
		self:log("warn", "Item", assetId,
			"tidak ada secara fisik — panel & rekaman tetap dibersihkan")
	end

	if not berhasil and ditemukan then
		-- Objek dari versi lama (dipasang sebelum registry mencatat)
		if DescMgr and type(DescMgr.hapusCatatanTanpaRestore) == "function" then
			DescMgr.hapusCatatanTanpaRestore(pemain, kunci)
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

return AccessoriesService