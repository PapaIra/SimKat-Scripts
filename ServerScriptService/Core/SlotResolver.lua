-- =============================================================================
-- 🏷️ SLOT RESOLVER — RESOLUSI SLOT UNTUK KAMAR PAS V2
--    ModuleScript di ServerScriptService.Core
-- =============================================================================
--
--  TANGGUNG JAWAB
--    Satu-satunya tempat yang tahu bagaimana menentukan "slot" dari sebuah
--    objek/deskripsi. Stateless — tidak ada state module-level.
--
--  KEUNTUNGAN vs V1
--    - V1: fungsi slot tersebar di UtilKamarPas (state + logic)
--    - V2: modul khusus, stateless, mudah dites
--    - Bisa di-mock (return nilai palsu untuk test)
--
--  KONSEP SLOT
--    Slot = identifier unik yang menentukan "posisi" sebuah item di karakter.
--    Dua item dengan slot yang sama berarti saling menggantikan.
--
--  JENIS SLOT
--    "acc:HairAttachment"     → aksesori rambut
--    "acc:HatAttachment"      → aksesori topi
--    "cloth:Shirt"            → kaus (pakaian klasik)
--    "cloth:Pants"            → celana (pakaian klasik)
--    "cloth:ShirtGraphic"     → T-shirt (pakaian klasik)
--    "desc:Head"              → properti deskripsi Head
--    "desc:LeftArm+RightArm"  → beberapa properti deskripsi
--    "desc:tubuh"             → seluruh properti deskripsi (Full Body)
--
--  CARA PAKAI
--    local SlotResolver = require(...Core.SlotResolver)
--    local slot = SlotResolver.slotDariObjek(accessory)
--    -- → "acc:HairAttachment"
--
--  API PUBLIK
--    SlotResolver.slotAksesori(objek)          → "acc:..." | nil
--    SlotResolver.slotPakaianKlasik(objek)     → "cloth:..." | nil
--    SlotResolver.slotDariObjek(objek)         → "acc:..." | "cloth:..." | nil
--    SlotResolver.slotDeskripsi(prop)          → "desc:..."
--    SlotResolver.namaAttachment(objek)        → "HairAttachment" | nil
--    SlotResolver.apakahAsetKaki(objek)        → boolean
--    SlotResolver.propertiDariSlot(slotKey)    → { Head = true, ... }
--    SlotResolver.slotBertabrakan(a, b)        → boolean
--    SlotResolver.PETA_ATTACHMENT_KE_TIPE      → tabel (read-only)
-- =============================================================================

local SlotResolver = {}

-- =============================================================================
-- 📋 PETA ATTACHMENT → TIPE AKSESORI
--    Dipakai oleh pulihkanTipeAksesori() di PhysicalInstaller.
-- =============================================================================
SlotResolver.PETA_ATTACHMENT_KE_TIPE = {
	HatAttachment         = Enum.AccessoryType.Hat,
	HairAttachment        = Enum.AccessoryType.Hair,
	FaceFrontAttachment   = Enum.AccessoryType.Face,
	FaceCenterAttachment  = Enum.AccessoryType.Face,
	NeckAttachment        = Enum.AccessoryType.Neck,
	ShoulderAttachment    = Enum.AccessoryType.Shoulder,
	FrontAttachment       = Enum.AccessoryType.Front,
	BackAttachment        = Enum.AccessoryType.Back,
	WaistCenterAttachment = Enum.AccessoryType.Waist,
	WaistFrontAttachment  = Enum.AccessoryType.Waist,
	WaistBackAttachment   = Enum.AccessoryType.Waist,
	LeftFootAttachment    = Enum.AccessoryType.LeftShoe,
	RightFootAttachment   = Enum.AccessoryType.RightShoe,
	EyebrowAttachment     = Enum.AccessoryType.Eyebrow,
	EyelashAttachment     = Enum.AccessoryType.Eyelash,
}

-- =============================================================================
-- 🏷️ SLOT AKSESORI
--    Kunci slot aksesori memakai nama ATTACHMENT, karena itulah cara Roblox
--    menentukan dua aksesori saling menempati slot yang sama.
--
--    Contoh: semua rambut memakai "HairAttachment" → pasang rambut baru
--    otomatis menggantikan rambut lama, tanpa menyentuh topi.
-- =============================================================================
function SlotResolver.slotAksesori(objek)
	if not objek or not objek:IsA("Accessory") then return nil end

	local handle = objek:FindFirstChild("Handle")
	local att = handle and handle:FindFirstChildOfClass("Attachment")
	if att then
		return "acc:" .. att.Name
	end

	local tipe = objek.AccessoryType
	if tipe and tipe.Name ~= "Unknown" then
		return "acc:" .. tipe.Name
	end

	return "acc:" .. objek.Name
end

-- =============================================================================
-- 👕 SLOT PAKAIAN KLASIK
-- =============================================================================
function SlotResolver.slotPakaianKlasik(objek)
	if not objek then return nil end
	if objek:IsA("Shirt") then return "cloth:Shirt" end
	if objek:IsA("Pants") then return "cloth:Pants" end
	if objek:IsA("ShirtGraphic") then return "cloth:ShirtGraphic" end
	return nil
end

-- =============================================================================
-- 🏷️ SLOT DARI OBJEK (gabungan)
-- =============================================================================
function SlotResolver.slotDariObjek(objek)
	return SlotResolver.slotAksesori(objek) or SlotResolver.slotPakaianKlasik(objek)
end

-- =============================================================================
-- 🧬 SLOT DESKRIPSI
--    prop bisa string tunggal ("Head") atau gabungan ("Head+Torso").
-- =============================================================================
function SlotResolver.slotDeskripsi(prop)
	if type(prop) ~= "string" or prop == "" then
		return nil
	end
	return "desc:" .. prop
end

-- =============================================================================
-- 🦶 NAMA ATTACHMENT
-- =============================================================================
function SlotResolver.namaAttachment(objek)
	if not objek or not objek:IsA("Accessory") then return nil end
	local handle = objek:FindFirstChild("Handle")
	local att = handle and handle:FindFirstChildOfClass("Attachment")
	return att and att.Name or nil
end

-- =============================================================================
-- 🦶 APAKAH OBJEK INI ASET KAKI?
--    Dipakai untuk mengenali aset sepatu walaupun bundle-nya dilaporkan
--    bertipe lain oleh Roblox.
-- =============================================================================
function SlotResolver.apakahAsetKaki(objek)
	local nama = SlotResolver.namaAttachment(objek)
	if not nama then return false end
	return nama == "LeftFootAttachment" or nama == "RightFootAttachment"
end

-- =============================================================================
-- 🔎 PROPERTI DARI SLOT
--    "desc:Head"              → { Head = true }
--    "desc:LeftArm+RightArm"  → { LeftArm = true, RightArm = true }
--    "desc:tubuh"             → { ["*"] = true }
-- =============================================================================
function SlotResolver.propertiDariSlot(slotKunci)
	local hasil = {}
	if type(slotKunci) ~= "string" then
		return hasil
	end

	-- Normalisasi acc:Hair <-> acc:HairAttachment (kunci alias yang sama).
	--    Setelah dinormalisasi, keduanya mengembalikan properti yang sama:
	--    HairAttachment = true. Slot aksesori lain (acc:Hat dst.) tetap
	--    mengembalikan set kosong seperti sebelumnya.
	if string.sub(slotKunci, 1, 4) == "acc:" then
		local aksesori = string.sub(slotKunci, 5)
		if aksesori == "Hair" then
			aksesori = "HairAttachment"
		end
		if aksesori == "HairAttachment" then
			hasil[aksesori] = true
		end
		return hasil
	end

	if string.sub(slotKunci, 1, 5) ~= "desc:" then
		return hasil
	end

	local daftar = string.sub(slotKunci, 6)
	if daftar == "tubuh" then
		hasil["*"] = true
		return hasil
	end

	for nama in string.gmatch(daftar, "[^+]+") do
		hasil[nama] = true
	end
	return hasil
end

-- =============================================================================
-- ⚔️ APAKAH DUA SLOT BERTABRAKAN?
--    Dua slot bertabrakan kalau keduanya memperebutkan properti deskripsi
--    yang sama. Slot aksesori & pakaian klasik TIDAK pernah bertabrakan
--    dengan slot deskripsi (beda namespace).
-- =============================================================================
function SlotResolver.slotBertabrakan(slotA, slotB)
	local a = SlotResolver.propertiDariSlot(slotA)
	local b = SlotResolver.propertiDariSlot(slotB)
	if next(a) == nil or next(b) == nil then return false end
	if a["*"] or b["*"] then return true end
	for nama in pairs(a) do
		if b[nama] then return true end
	end
	return false
end

-- =============================================================================
-- 🏷️ PENANDA VERSI
-- =============================================================================
SlotResolver.VERSI = "v2.0-sprint2a"

return SlotResolver