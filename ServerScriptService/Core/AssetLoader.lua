-- =============================================================================
-- 📦 ASSET LOADER — PEMUAT ASET + CACHE UNTUK KAMAR PAS V2
--    ModuleScript di ServerScriptService.Core
-- =============================================================================
--
--  TANGGUNG JAWAB
--    Memuat aset fisik (Accessory/Shirt/Pants/ShirtGraphic) dari Catalog,
--    dengan cache bundle supaya tidak memuat ulang ID yang sama.
--
--  KEUNTUNGAN vs V1
--    - V1: cache `bongkarBundle` tanpa batas → potensi memory leak
--    - V2: cache dengan max size + TTL (time-to-live)
--    - Logging via Logger (bukan print langsung)
--    - Bisa di-clear untuk testing
--
--  JENIS ASET
--    "Accessory"     → Instance Accessory (bisa lebih dari satu → array)
--    "Makeup"        → Instance Decal (aset tipe 88/89/90), dipasang di Head
--    "Shirt"         → Instance Shirt
--    "Pants"         → Instance Pants
--    "ShirtGraphic"  → Instance ShirtGraphic
--    "Otomatis"      → pakaian klasik dulu, lalu aksesori
--
--  FALLBACK BUNDLE
--    Kalau ID yang diterima ternyata ID BUNDLE (bukan aset), LoadAsset
--    TIDAK BISA memuatnya. Alih-alih menyerah, bundle dibongkar lewat
--    GetBundleDetailsAsync dan aset di dalamnya dimuat satu per satu.
--
--  CARA PAKAI
--    local AssetLoader = require(...Core.AssetLoader)
--    AssetLoader.init({ Logger = Logger })
--
--    local aset = AssetLoader.muat(123456, "Accessory")
--    if type(aset) == "table" then
--        for _, objek in ipairs(aset) do ... end
--    elseif aset then
--        -- satu objek
--    end
--
--  API PUBLIK
--    AssetLoader.init(deps)
--    AssetLoader.muat(assetId, jenisAset)     → Instance | { Instance } | nil
--    AssetLoader.clearCache()
--    AssetLoader.getCacheStats()              → { size, maxSize, hits, misses }
--    AssetLoader.setMaxCache(n)
--    AssetLoader.setTTL(detik)
-- =============================================================================

local AssetService  = game:GetService("AssetService")
local InsertService = game:GetService("InsertService")

local AssetLoader = {}

-- =============================================================================
-- 🔗 DEPENDENSI
-- =============================================================================
local Logger = nil

-- =============================================================================
-- ⚙️ KONFIGURASI
-- =============================================================================
local config = {
	maxCache = 100,        -- maksimum entri resep bundle
	ttl      = 3600,       -- detik; 1 jam
}

-- =============================================================================
-- 🗃️ STATE PRIVATE
-- =============================================================================
-- cache[tostring(id)] = { resep = { idAnak, ... }, waktu = os.clock() }
local cache = {}

local stat = {
	hits   = 0,
	misses = 0,
	evicted = 0,
}

-- =============================================================================
-- 🔧 INTERNAL: Validasi cache
-- =============================================================================
local function cacheValid(entri)
	if not entri then return false end
	if (os.clock() - entri.waktu) > config.ttl then
		return false
	end
	return true
end

local function bersihkanCacheKadaluarsa()
	local jumlahBersih = 0
	for k, entri in pairs(cache) do
		if not cacheValid(entri) then
			cache[k] = nil
			jumlahBersih = jumlahBersih + 1
		end
	end
	return jumlahBersih
end

local function evictKalauPenuh()
	local n = 0
	for _ in pairs(cache) do n = n + 1 end
	if n < config.maxCache then return end

	-- Buang entri terlama (FIFO sederhana)
	local terlama, kunciTerlama = math.huge, nil
	for k, entri in pairs(cache) do
		if entri.waktu < terlama then
			terlama = entri.waktu
			kunciTerlama = k
		end
	end
	if kunciTerlama then
		cache[kunciTerlama] = nil
		stat.evicted = stat.evicted + 1
	end
end

-- =============================================================================
-- 🔧 INTERNAL: Klon semua anak dengan kelas tertentu
-- =============================================================================
local function klonSemuaAnak(modelAset, kelas)
	local hasil = {}
	for _, anak in ipairs(modelAset:GetChildren()) do
		if anak:IsA(kelas) then
			table.insert(hasil, anak:Clone())
		end
	end
	return hasil
end

local function daftarKelas(modelAset)
	local nama = {}
	for _, anak in ipairs(modelAset:GetChildren()) do
		table.insert(nama, anak.ClassName)
	end
	if #nama == 0 then
		return "(kosong)"
	end
	return table.concat(nama, ", ")
end

-- =============================================================================
-- 🔧 INTERNAL: Muat aset mentah (satu ID, tanpa cache)
-- =============================================================================
local function muatAsetMentah(assetId, jenisAset, diam)
	local idAngka = tonumber(assetId)
	if not idAngka or idAngka <= 0 then return nil end

	local sukses, modelAset = pcall(function()
		return InsertService:LoadAsset(idAngka)
	end)

	-- =========================================================================
	-- 🩹 CADANGAN BUNDLE
	-- =========================================================================
	if not (sukses and modelAset) then
		local suksesInfo, info = pcall(function()
			return AssetService:GetBundleDetailsAsync(idAngka)
		end)

		if not (suksesInfo and info and info.Items) then
			if Logger then
				Logger.warn("AssetLoader", "Gagal memuat aset:", assetId,
					"| alasan:", tostring(modelAset))
			end
			return nil
		end

		if Logger then
			Logger.info("AssetLoader", "ID", assetId, "ternyata BUNDLE (",
				tostring(info.BundleType and info.BundleType.Name),
				") — aset di dalamnya dimuat satu per satu")
		end

		local daftarIsi = {}
		for _, item in ipairs(info.Items) do
			if item.Type == "Asset" and item.Id then
				local isi = muatAsetMentah(item.Id, jenisAset, diam)
				if isi then
					if type(isi) == "table" then
						for _, o in ipairs(isi) do
							table.insert(daftarIsi, o)
						end
					else
						table.insert(daftarIsi, isi)
					end
				end
			end
		end

		if #daftarIsi == 0 then
			if Logger then
				Logger.warn("AssetLoader", "Bundle", assetId,
					"tidak menghasilkan aset yang bisa dipasang")
			end
			return nil
		end

		return (#daftarIsi == 1) and daftarIsi[1] or daftarIsi
	end

	local hasil

	if jenisAset == "Accessory" then
		local daftar = klonSemuaAnak(modelAset, "Accessory")
		if #daftar == 0 then
			if Logger and not diam then
				Logger.warn("AssetLoader", "Aset", assetId,
					"tidak berisi Accessory. Kelas anak yang ada:",
					daftarKelas(modelAset))
			end
			modelAset:Destroy()
			return nil
		end
		hasil = (#daftar == 1) and daftar[1] or daftar

	elseif jenisAset == "Makeup" then
		-- 🆕 Aset makeup (FaceMakeup/LipMakeup/EyeMakeup, tipe 88/89/90)
		--    BUKAN Accessory: isinya satu Decal bertekstur (mis. "Lips_01").
		--    Decal itulah yang ditempel ke Head oleh FacesService.
		local target = modelAset:FindFirstChildWhichIsA("Decal", true)
		if not target then
			if Logger and not diam then
				Logger.warn("AssetLoader", "Aset", assetId,
					"tidak berisi Decal makeup. Kelas anak yang ada:",
					daftarKelas(modelAset))
			end
			modelAset:Destroy()
			return nil
		end
		hasil = target:Clone()

	elseif jenisAset == "Shirt" or jenisAset == "Pants" or jenisAset == "ShirtGraphic" then
		-- ✓ FIX (b): Cari secara rekursif — aset boleh punya bagian jenis ini
		--     tersarang di dalam Model/Folder di dalam model aset.
		local target = modelAset:FindFirstChildWhichIsA(jenisAset, true)
		if not target then
			if Logger then
				Logger.warn("AssetLoader", "Aset", assetId, "tidak berisi", jenisAset)
			end
			modelAset:Destroy()
			return nil
		end
		hasil = target:Clone()

	else
		-- ✓ FIX (b) Lanjutan: Cari secara rekursif — aset klasik bisa punya
		--     bagian Shirt/Pants/ShirtGraphic tersarang di dalam Model di dalam model aset.
		local target = modelAset:FindFirstChildWhichIsA("Shirt", true)
			or modelAset:FindFirstChildWhichIsA("Pants", true)
			or modelAset:FindFirstChildWhichIsA("ShirtGraphic", true)

		if target then
			hasil = target:Clone()
		else
			local daftar = klonSemuaAnak(modelAset, "Accessory")
			if #daftar == 0 then
				if Logger then
					Logger.warn("AssetLoader", "Aset", assetId,
						"tidak berisi apa pun yang dikenal. Kelas anak:",
						daftarKelas(modelAset))
				end
				modelAset:Destroy()
				return nil
			end
			hasil = (#daftar == 1) and daftar[1] or daftar
		end
	end

	modelAset:Destroy()
	return hasil
end

-- =============================================================================
-- ⚙️ API: Inisialisasi
-- =============================================================================
function AssetLoader.init(deps)
	deps = deps or {}
	Logger = deps.Logger

	if Logger then
		Logger.info("AssetLoader", "Diinisialisasi | maxCache:", config.maxCache,
			"| ttl:", config.ttl, "detik")
	end
	return true
end

-- =============================================================================
-- 📦 API: Muat
--    Nilai balik selalu SALINAN BARU, jadi pemanggil bebas memindahkannya.
-- =============================================================================
function AssetLoader.muat(assetId, jenisAset, diam)
	local idAngka = tonumber(assetId)
	if not idAngka or idAngka <= 0 then return nil end

	local kunciCache = tostring(idAngka)
	local entri = cache[kunciCache]

	-- Cek cache
	if entri and cacheValid(entri) then
		stat.hits = stat.hits + 1

		-- Muat ulang dari resep (bukan klon instan — InsertService
		-- mengembalikan salinan baru tiap panggilan)
		local salinan = {}
		for _, idAnak in ipairs(entri.resep) do
			local isi = muatAsetMentah(idAnak, jenisAset, diam)
			if isi then
				if type(isi) == "table" then
					for _, o in ipairs(isi) do table.insert(salinan, o) end
				else
					table.insert(salinan, isi)
				end
			end
		end
		if #salinan > 0 then
			return (#salinan == 1) and salinan[1] or salinan
		end
		-- Resep tidak valid lagi, buang
		cache[kunciCache] = nil
	end

	-- Cache miss
	stat.misses = stat.misses + 1

	local hasil = muatAsetMentah(assetId, jenisAset, diam)

	-- Kalau yang dimuat ternyata bundle, catat resepnya
	if hasil == nil then
		local suksesInfo, info = pcall(function()
			return AssetService:GetBundleDetailsAsync(idAngka)
		end)
		if suksesInfo and info and info.Items then
			local resep = {}
			for _, item in ipairs(info.Items) do
				if item.Type == "Asset" and item.Id then
					table.insert(resep, item.Id)
				end
			end
			if #resep > 0 then
				evictKalauPenuh()
				cache[kunciCache] = {
					resep = resep,
					waktu = os.clock(),
				}
			end
		end
	end

	return hasil
end

-- =============================================================================
-- 🧹 API: Cache Management
-- =============================================================================
function AssetLoader.clearCache()
	local n = 0
	for _ in pairs(cache) do n = n + 1 end
	cache = {}
	stat.hits = 0
	stat.misses = 0
	stat.evicted = 0
	if Logger then
		Logger.info("AssetLoader", "Cache dibersihkan —", n, "entri dibuang")
	end
	return n
end

function AssetLoader.getCacheStats()
	local n = 0
	for _ in pairs(cache) do n = n + 1 end
	return {
		size    = n,
		maxSize = config.maxCache,
		hits    = stat.hits,
		misses  = stat.misses,
		evicted = stat.evicted,
	}
end

function AssetLoader.setMaxCache(n)
	if type(n) ~= "number" or n <= 0 then return false end
	config.maxCache = n
	if Logger then
		Logger.info("AssetLoader", "maxCache diubah jadi:", n)
	end
	return true
end

function AssetLoader.setTTL(detik)
	if type(detik) ~= "number" or detik <= 0 then return false end
	config.ttl = detik
	if Logger then
		Logger.info("AssetLoader", "TTL diubah jadi:", detik, "detik")
	end
	return true
end

function AssetLoader.bersihkanKadaluarsa()
	local n = bersihkanCacheKadaluarsa()
	if Logger and n > 0 then
		Logger.info("AssetLoader", "Bersihkan kadaluarsa —", n, "entri")
	end
	return n
end

-- =============================================================================
-- 🏷️ PENANDA VERSI
-- =============================================================================
AssetLoader.VERSI = "v2.0-sprint2a"

return AssetLoader