-- =============================================================================
-- 📷 KAMERA FOKUS — MURNI BERDASAR TIPE ASET (v5.1, format kamera spherical)
--    ModuleScript di ReplicatedStorage.CoreClient
--
--  SATU JALUR, TANPA kategori/subId:
--
--      item ──► tipe asli dari Roblox ──► preset kamera
--
--   • Aset   : AssetTypeId dari MarketplaceService:GetProductInfo (di-cache).
--              Kalau jaringan gagal, cadangannya nama tipe di item.Aset.
--   • Bundle : Enum.BundleType dari AssetService:GetBundleDetailsAsync;
--              untuk "BodyParts" dilihat isi bundle (kepala saja → wajah).
--   • Tidak dikenali → preset "default" (seluruh badan).
--
--  PEMAKAIAN
--      KameraFokus.setup(cam, item)
--      item = tabel katalog { Id = ..., Tipe = "Asset"|"Bundle", Aset = "..." }
--      Field opsional: AssetTypeId (angka) → melewati panggilan jaringan.
--
--  CATATAN: setup() boleh YIELD pada pertama kali item dilihat (panggilan
--  jaringan). Hasilnya di-cache, jadi pemanggilan berikutnya instan. Pemanggil
--  harus memeriksa token/generation sesudahnya.
-- =============================================================================
local MarketplaceService = game:GetService("MarketplaceService")
local AssetService       = game:GetService("AssetService")

local KameraFokus = {}
KameraFokus.VERSI = "v5.1-spherical"

local DEBUG = false          -- true → cetak fokus terpilih + sumbernya
local GESER_ATAS_PX = 10

-- =============================================================================
-- 🎥 PRESET KAMERA
-- =============================================================================
-- FORMAT TUNGGAL (spherical) — kamera mengorbit `target`:
--   target   Vector3  titik yang dilihat (tinggi fokus = target.Y)
--   jarak    number   jarak kamera ke target (stud). Makin besar = makin jauh
--   azimuth  derajat  0 = dari depan karakter, 90 = dari kanan karakter,
--                     180 = dari belakang, -90 = dari kiri
--   elevasi  derajat  0 = sejajar, + = kamera di atas (menunduk),
--                     - = kamera di bawah (mendongak)
--   fov      derajat  makin kecil = zoom makin dekat
-- Karakter default Roblox: pivot di origin, kepala di Y≈1.7, kaki di Y≈-3
-- =============================================================================
local KONFIG = {
	default = { target = Vector3.new(0, 0.25, 0), jarak = 3.5, azimuth = 0, elevasi = 0, fov = 102 },
	dada = { target = Vector3.new(0, 1.17, 0), jarak = 2.14, azimuth = 0, elevasi = 0, fov = 70 },
	kepala = { target = Vector3.new(0, 1.8, 0), jarak = 1.6, azimuth = 0, elevasi = 0, fov = 55 },
	wajah = { target = Vector3.new(0, 1.2, -1), jarak = 1.825, azimuth = 0, elevasi = 9.46, fov = 55 },
	pinggang = { target = Vector3.new(0, 0.7, 0), jarak = 2.8, azimuth = 0, elevasi = 0, fov = 78 },
	punggung = { target = Vector3.new(0, 1, 0), jarak = 2.8, azimuth = 180, elevasi = 0, fov = 72 },
	kaki = { target = Vector3.new(0, -1.8, 0), jarak = 2.4, azimuth = 0, elevasi = 0, fov = 75 },
}

-- =============================================================================
-- 🗂️ TIPE → FOKUS
--    id    = AssetTypeId Roblox (boleh nil)
--    nama  = nama di Enum.AvatarAssetType / Enum.BundleType (boleh nil)
--    fokus = nama preset di KONFIG
--    Ubah kolom `fokus` untuk mengganti framing sebuah tipe.
-- =============================================================================
local TIPE_ASET = {
	-- Aksesori kepala / wajah
	{ id = 8,  nama = "Hat",                 fokus = "kepala" },
	{ id = 42, nama = "FaceAccessory",       fokus = "kepala" },
	{ id = 57, nama = "EarAccessory",        fokus = "kepala" },
	{ id = 58, nama = "EyeAccessory",        fokus = "kepala" },
	{ id = 76, nama = "EyebrowAccessory",    fokus = "kepala" },
	{ id = 77, nama = "EyelashAccessory",    fokus = "kepala" },

	-- Make up (ID mengikuti TIPE_MAKEUP di PreviewBuilder)
	{ id = 88, nama = nil,                   fokus = "kepala" },
	{ id = 89, nama = nil,                   fokus = "kepala" },
	{ id = 90, nama = nil,                   fokus = "kepala" },

	-- Rambut
	{ id = 41, nama = "HairAccessory",       fokus = "dada" },

	-- Leher / bahu / depan
	{ id = 43, nama = "NeckAccessory",       fokus = "dada" },
	{ id = 44, nama = "ShoulderAccessory",   fokus = "dada" },
	{ id = 45, nama = "FrontAccessory",      fokus = "dada" },

	-- Punggung & pinggang
	{ id = 46, nama = "BackAccessory",       fokus = "punggung" },
	{ id = 47, nama = "WaistAccessory",      fokus = "pinggang" },

	-- Pakaian atasan
	{ id = 2,  nama = "TShirt",              fokus = "pinggang" },
	{ id = 11, nama = "Shirt",               fokus = "pinggang" },
	{ id = 64, nama = "TShirtAccessory",     fokus = "pinggang" },
	{ id = 65, nama = "ShirtAccessory",      fokus = "pinggang" },
	{ id = 67, nama = "JacketAccessory",     fokus = "pinggang" },
	{ id = 68, nama = "SweaterAccessory",    fokus = "pinggang" },

	-- Pakaian bawahan & sepatu
	{ id = 12, nama = "Pants",               fokus = "kaki" },
	{ id = 66, nama = "PantsAccessory",      fokus = "kaki" },
	{ id = 69, nama = "ShortsAccessory",     fokus = "kaki" },
	{ id = 72, nama = "DressSkirtAccessory", fokus = "kaki" },
	{ id = 70, nama = "LeftShoeAccessory",   fokus = "kaki" },
	{ id = 71, nama = "RightShoeAccessory",  fokus = "kaki" },

	-- Bagian tubuh
	{ id = 17, nama = "Head",                fokus = "kepala" },
	{ id = 79, nama = "DynamicHead",         fokus = "wajah" },   -- juga BundleType.DynamicHead
	{ id = 18, nama = "Face",                fokus = "wajah" },
	{ id = 27, nama = "Torso",               fokus = "default" },
	{ id = 28, nama = "RightArm",            fokus = "default" },
	{ id = 29, nama = "LeftArm",             fokus = "default" },
	{ id = 30, nama = "LeftLeg",             fokus = "kaki" },
	{ id = 31, nama = "RightLeg",            fokus = "kaki" },

	-- Animasi (kamera animasi sebenarnya diatur Preview3DSeeItems)
	{ id = 24, nama = "Animation",           fokus = "default" },
	{ id = 48, nama = "ClimbAnimation",      fokus = "default" },
	{ id = 49, nama = "DeathAnimation",      fokus = "default" },
	{ id = 50, nama = "FallAnimation",       fokus = "default" },
	{ id = 51, nama = "IdleAnimation",       fokus = "default" },
	{ id = 52, nama = "JumpAnimation",       fokus = "default" },
	{ id = 53, nama = "RunAnimation",        fokus = "default" },
	{ id = 54, nama = "SwimAnimation",       fokus = "default" },
	{ id = 55, nama = "WalkAnimation",       fokus = "default" },
	{ id = 56, nama = "PoseAnimation",       fokus = "default" },
	{ id = 61, nama = "EmoteAnimation",      fokus = "default" },
	{ id = 78, nama = "MoodAnimation",       fokus = "default" },

	-- Tipe BUNDLE (Enum.BundleType). "BodyParts" sengaja TIDAK didaftarkan:
	-- fokusnya ditentukan dari isi bundle (lihat fokusBundle).
	{ nama = "DynamicHeadAvatar", fokus = "default" },
	{ nama = "Animations",        fokus = "default" },
	{ nama = "Shoes",             fokus = "kaki" },
}

-- Cadangan bila nama tipe belum terdaftar (cocok sebagian, huruf kecil).
-- Aturan lebih atas dicek lebih dulu.
local ATURAN_POLA = {
	{ "makeup",   "kepala"   },
	{ "eyebrow",  "kepala"   },
	{ "eyelash",  "kepala"   },
	{ "hat",      "kepala"   },
	{ "head",     "kepala"   },
	{ "face",     "kepala"   },
	{ "shoe",     "kaki"     },
	{ "pants",    "kaki"     },
	{ "shorts",   "kaki"     },
	{ "skirt",    "kaki"     },
	{ "leg",      "kaki"     },
	{ "back",     "punggung" },
	{ "waist",    "pinggang" },
	{ "shirt",    "pinggang" },
	{ "jacket",   "pinggang" },
	{ "sweater",  "pinggang" },
	{ "neck",     "dada"     },
	{ "shoulder", "dada"     },
	{ "front",    "dada"     },
	{ "hair",     "dada"     },
}

-- =============================================================================
-- 🔧 INDEKS & HELPER
-- =============================================================================
local FOKUS_PER_ID   = {}
local FOKUS_PER_NAMA = {}   -- kunci huruf kecil

local cacheFokus   = {}     -- ["A123"] / ["B123"] → { nama, sumber }
local sedangMeminta = {}    -- cegah panggilan jaringan ganda untuk item yang sama

local function daftarkanTipe(entri)
	if entri.id then FOKUS_PER_ID[entri.id] = entri.fokus end
	if entri.nama then FOKUS_PER_NAMA[string.lower(entri.nama)] = entri.fokus end
end

for _, entri in ipairs(TIPE_ASET) do
	daftarkanTipe(entri)
end

local function angkaDari(nilai)
	local angka = tonumber(nilai)
	if angka and angka > 0 then return angka end
	if type(nilai) == "string" then
		return tonumber(string.match(nilai, "%d+"))
	end
	return nil
end

-- EnumItem / "Enum.AvatarAssetType.Hat" / "Hat" / {Name="Hat"} → "Hat"
local function namaDari(nilai)
	local jenis = typeof(nilai)
	if jenis == "EnumItem" then return nilai.Name end
	if jenis == "string" then
		if nilai == "" then return nil end
		return (string.gsub(nilai, "^Enum%.%w+%.", ""))
	end
	if jenis == "table" and type(nilai.Name) == "string" then return nilai.Name end
	return nil
end

-- nama tipe → (fokus, sumber) atau nil
local function fokusDariNama(nama)
	if not nama then return nil end
	local kunci = string.lower(nama)
	if FOKUS_PER_NAMA[kunci] then
		return FOKUS_PER_NAMA[kunci], "nama"
	end
	for _, aturan in ipairs(ATURAN_POLA) do
		if string.find(kunci, aturan[1], 1, true) then
			return aturan[2], "pola"
		end
	end
	return nil
end

-- Fokus sebuah bundle: dari BundleType; "BodyParts" dari isinya.
local function fokusBundle(info)
	local nama = namaDari(info.BundleType)
	if nama and string.lower(nama) ~= "bodyparts" then
		local f = FOKUS_PER_NAMA[string.lower(nama)]
		if f then return f, "bundle-tipe" end
	end

	local adaKepala, adaLain = false, false
	for _, bagian in ipairs(info.Items or {}) do
		local n = string.lower(tostring(bagian.Name or ""))
		if string.find(n, "head", 1, true) then
			adaKepala = true
		elseif string.find(n, "torso", 1, true)
			or string.find(n, "arm", 1, true)
			or string.find(n, "leg", 1, true) then
			adaLain = true
		end
	end
	if adaKepala and not adaLain then
		return "wajah", "bundle-isi"
	end
	return "default", "bundle-isi"
end

-- Menghitung fokus (boleh yield). Mengembalikan (nama, sumber, bolehDiCache).
local function hitungFokus(item, bundle, id)
	if bundle then
		if id then
			local ok, info = pcall(function()
				return AssetService:GetBundleDetailsAsync(id)
			end)
			if ok and info then
				local f, s = fokusBundle(info)
				return f, s, true
			end
		end
		-- jaringan gagal → cadangan dari nama di item (tidak di-cache)
		local f, s = fokusDariNama(namaDari(item.BundleType) or namaDari(item.Aset))
		if f then return f, s, false end
		return "default", "default", false
	end

	-- Aset: AssetTypeId diberikan langsung, atau diminta dari Roblox
	local idTipe = tonumber(item.AssetTypeId) or tonumber(item.TipeAsetId)
	if not idTipe and id then
		local ok, info = pcall(function()
			return MarketplaceService:GetProductInfo(id, Enum.InfoType.Asset)
		end)
		if ok and info then idTipe = tonumber(info.AssetTypeId) end
	end

	if idTipe and FOKUS_PER_ID[idTipe] then
		return FOKUS_PER_ID[idTipe], "id", true
	end

	-- ID tipe tidak diketahui / belum terdaftar → coba nama tipe
	local f, s = fokusDariNama(namaDari(item.Aset) or namaDari(item.AssetType))
	if f then return f, s, idTipe ~= nil end

	return "default", "default", idTipe ~= nil
end

-- (nama fokus, sumber) untuk sebuah item. Boleh yield pada panggilan pertama.
local function fokusUntukItem(item)
	if type(item) ~= "table" then return "default", "default" end

	local bundle = (item.Tipe == "Bundle")
	local id = angkaDari(item.Id)
	local kunci = id and ((bundle and "B" or "A") .. tostring(id)) or nil

	if kunci then
		local tersimpan = cacheFokus[kunci]
		if tersimpan then return tersimpan.nama, tersimpan.sumber end

		-- item yang sama sedang diminta pemanggil lain → tunggu hasilnya
		if sedangMeminta[kunci] then
			local tenggat = os.clock() + 5
			while sedangMeminta[kunci] and os.clock() < tenggat do
				task.wait(0.03)
			end
			tersimpan = cacheFokus[kunci]
			if tersimpan then return tersimpan.nama, tersimpan.sumber end
		end
		sedangMeminta[kunci] = true
	end

	local ok, nama, sumber, boleh = pcall(hitungFokus, item, bundle, id)
	if kunci then sedangMeminta[kunci] = nil end

	if not ok then
		return "default", "default"
	end
	if kunci and boleh then
		cacheFokus[kunci] = { nama = nama, sumber = sumber }
	end
	return nama, sumber
end

local function geserKeAtas(konfig, px, tinggiPx)
	if not (px and px ~= 0 and tinggiPx and tinggiPx > 0) then return konfig end
	if konfig.jarak <= 0 then return konfig end

	local tinggiDunia = 2 * konfig.jarak * math.tan(math.rad(konfig.fov) / 2)
	local geser = (px / tinggiPx) * tinggiDunia

	local baru = table.clone(konfig)
	baru.target = konfig.target - Vector3.new(0, geser, 0)
	return baru
end

-- spherical → CFrame (azimuth 0 = kamera di sisi depan karakter, yaitu −Z)
local function hitungCFrame(k)
	local az, el = math.rad(k.azimuth), math.rad(k.elevasi)
	local arah = Vector3.new(
		math.sin(az) * math.cos(el),
		math.sin(el),
		-math.cos(az) * math.cos(el)
	)
	return CFrame.new(k.target + arah * k.jarak, k.target)
end

-- Validasi format tunggal. Mengembalikan konfig bersih, atau nil + pesan.
local function validasiPreset(k)
	if type(k) ~= "table" then return nil, "konfig harus tabel" end
	if k.posisi ~= nil then
		return nil, "format lama (posisi) tidak didukung; pakai target/jarak/azimuth/elevasi/fov"
	end
	if typeof(k.target) ~= "Vector3" then return nil, "target harus Vector3" end
	for _, f in ipairs({ "jarak", "azimuth", "elevasi", "fov" }) do
		if type(k[f]) ~= "number" then return nil, f .. " harus angka" end
	end
	if k.jarak <= 0 then return nil, "jarak harus > 0" end
	if k.fov <= 0 or k.fov >= 120 then return nil, "fov harus di antara 0 dan 120" end
	return { target = k.target, jarak = k.jarak, azimuth = k.azimuth, elevasi = k.elevasi, fov = k.fov }
end

-- Cek seluruh preset bawaan saat dimuat
for nama, k in pairs(KONFIG) do
	local bersih, pesan = validasiPreset(k)
	if bersih then KONFIG[nama] = bersih
	else warn("[KameraFokus] Preset '" .. nama .. "' tidak valid: " .. tostring(pesan)); KONFIG[nama] = nil end
end
if not KONFIG.default then error("[KameraFokus] preset 'default' wajib ada dan valid") end

-- =============================================================================
-- 🎥 API
-- =============================================================================

-- Terapkan sebuah preset ke kamera (sinkron, tidak yield).
function KameraFokus.terapkan(cam, namaFokus)
	if not cam then return end

	local konfig = KONFIG[namaFokus]
	if not konfig then
		warn("[KameraFokus] Preset tidak ada:", tostring(namaFokus), "→ pakai default")
		namaFokus = "default"
		konfig = KONFIG.default
	end

	local induk = cam.Parent
	local tinggiPx = (induk and induk:IsA("GuiObject")) and induk.AbsoluteSize.Y or 156

	if namaFokus == "default" then
		konfig = geserKeAtas(konfig, GESER_ATAS_PX, tinggiPx)
	end

	cam.FieldOfView = konfig.fov
	cam.CFrame = hitungCFrame(konfig)
end

local sudahWarnSignatur = false

-- Penentuan fokus + penerapan ke kamera. BISA YIELD pada panggilan pertama
-- untuk sebuah item (panggilan jaringan, lalu di-cache).
function KameraFokus.setup(cam, item)
	if not cam then return end

	if type(item) ~= "table" then
		if not sudahWarnSignatur then
			sudahWarnSignatur = true
			warn("[KameraFokus] v5: pakai KameraFokus.setup(cam, item) — argumen kedua harus tabel item. "
				.. "Pemanggil lama (cam, kategori, subId) memakai preset default.")
		end
		KameraFokus.terapkan(cam, "default")
		return "default", "default"
	end

	local nama, sumber = fokusUntukItem(item)
	KameraFokus.terapkan(cam, nama)

	if DEBUG then
		print(string.format("[KameraFokus] fokus=%s | sumber=%s | item=%s (%s) | Aset=%s",
			nama, sumber, tostring(item.Id), tostring(item.Tipe), tostring(item.Aset)))
	end
	return nama, sumber
end

-- Hanya menentukan fokus (untuk debug / prefetch). Boleh yield.
function KameraFokus.fokusUntukItem(item)
	return fokusUntukItem(item)
end

-- Ganti fokus sebuah tipe saat runtime.
--   KameraFokus.aturFokusTipe("HairAccessory", "kepala")
--   KameraFokus.aturFokusTipe(41, "kepala")
function KameraFokus.aturFokusTipe(tipe, namaFokus)
	if not KONFIG[namaFokus] then
		warn("[KameraFokus] aturFokusTipe: preset tidak ada:", tostring(namaFokus))
		return false
	end
	local id, nama
	if type(tipe) == "number" then
		id = tipe
	else
		nama = namaDari(tipe)
	end
	if not id and not nama then
		warn("[KameraFokus] aturFokusTipe: tipe tidak valid")
		return false
	end
	daftarkanTipe({ id = id, nama = nama, fokus = namaFokus })
	cacheFokus = {}
	return true
end

-- Tambah / ganti preset kamera (format tunggal spherical).
--   KameraFokus.daftarkanPreset("topi", {
--       target = Vector3.new(0, 1.9, 0), jarak = 2.0,
--       azimuth = 0, elevasi = 15, fov = 50,
--   })
function KameraFokus.daftarkanPreset(nama, konfig)
	if type(nama) ~= "string" or nama == "" then return false end
	local bersih, pesan = validasiPreset(konfig)
	if not bersih then
		warn("[KameraFokus] daftarkanPreset '" .. nama .. "': " .. tostring(pesan))
		return false
	end
	KONFIG[nama] = bersih
	return true
end

-- Ubah sebagian field preset yang sudah ada (untuk tuning cepat).
--   KameraFokus.ubahPreset("kepala", { elevasi = 20, jarak = 1.9 })
-- Berlaku pada preview berikutnya. Preset lama tidak berubah bila hasilnya tidak valid.
function KameraFokus.ubahPreset(nama, perubahan)
	local lama = KONFIG[nama]
	if not lama then warn("[KameraFokus] ubahPreset: preset tidak ada:", tostring(nama)); return false end
	if type(perubahan) ~= "table" then return false end
	local gabung = table.clone(lama)
	for kunci, nilai in pairs(perubahan) do gabung[kunci] = nilai end
	return KameraFokus.daftarkanPreset(nama, gabung)
end

function KameraFokus.bersihkanCache()
	cacheFokus = {}
end

-- Ekspor (debug)
KameraFokus.KONFIG = KONFIG
KameraFokus.TIPE_ASET = TIPE_ASET
KameraFokus.ATURAN_POLA = ATURAN_POLA
KameraFokus.GESER_ATAS_PX = GESER_ATAS_PX

return KameraFokus