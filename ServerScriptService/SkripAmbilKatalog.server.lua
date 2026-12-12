-- =============================================================================
-- 🖥️ SKRIP AMBIL KATALOG — SERVER-SIDE SEARCH + INFINITE SCROLL (r15)
--    Script di ServerScriptService
-- =============================================================================
--
--  PERUBAHAN r15
--
--  A. 💄 KATEGORI MAKE UP — ALIRAN KATA KUNCI.
--     Hasil CatalogSearch melaporkan SEMUA aset make up sebagai
--     FaceAccessory, jadi sub-kategori Make Up tidak bisa dipisah dengan
--     assetTypes. Solusinya dua lapis:
--        • saringNama  → pola nama pada item (lihat cocokSaring()),
--        • kataKunciCari → DAFTAR kata kunci yang dicari BERURUTAN.
--
--     Sub-kategori seperti "Lips" butuh lebih dari satu kata kunci
--     (lips / lipstick / lipgloss). r14 hanya mendukung satu kata kunci
--     statis atau satu pilihan acak, jadi ditambahkan ALIRAN:
--        halaman pertama  → kata kunci ke-1,
--        "Lanjut"         → habiskan halaman kata kunci itu,
--        lalu             → pindah ke kata kunci berikutnya.
--     Hasilnya digabung & didedupe per item, sehingga satu item yang
--     cocok dengan dua kata kunci tetap muncul sekali.
--
--  B. ⏱️ JEDA ANTAR PENCARIAN (jedaPencarian).
--     SearchCatalogAsync punya kuota. Saat diuji, rentetan pencarian
--     tanpa jeda membuat server membalas "HTTP 400" dan pencarian
--     berikutnya ikut gagal sampai sesi Play diulang. Semua pencarian
--     sekarang melewati satu gerbang jeda agar tidak menabrak kuota.
--
--  C. Kategori Make Up ditambahkan ke KATEGORI_KE_ASSET supaya menu
--     "All" tetap punya filter kalau sub-kategorinya tidak menentukan.
--
--  PERUBAHAN r14 (perbaikan hasil tes F5)
--
--  1. 🔴 BUNDLE + ASET DICARI SEKALIGUS — INI BUG UTAMA r13.
--     buildParams() memakai rantai if/elseif, dan cabang bundleTypes
--     MENULIS `params.AssetTypes = {}`. Jadi begitu sebuah sub-kategori
--     punya bundleTypes, assetTypes-nya SELALU dibuang.
--
--     Akibatnya permintaan "scroller sampel animasi memuat paket animasi
--     (thumbnail siluet) BERCAMPUR aset animasi tunggal (thumbnail 3D)"
--     tidak akan pernah terpenuhi — SubKategoriData r14 sudah mengirim
--     keduanya, tetapi keduanya tidak pernah sampai ke CatalogSearchParams.
--
--     Sekarang bundleTypes dan assetTypes diteruskan BERSAMAAN, dan
--     pencarian punya rantai cadangan kalau platform menolak kombinasi itu.
--
--  2. 🔴 TIPE DIAMBIL PER-ITEM, BUKAN SATU UNTUK SELURUH HALAMAN.
--     r13 menyimpan SATU nilai `tipe` untuk seluruh hasil pencarian
--     ("Bundle" atau "Asset"), lalu menempelkannya ke semua item.
--     Begitu satu pencarian memuat dua jenis sekaligus, separuh item akan
--     salah jenis — dan SkripClone memakai Tipe itu untuk memilih thumbnail:
--         "Bundle" → BundleThumbnail (SILUET 2D)
--         lainnya  → Asset (thumbnail 3D)
--     Jadi item paket animasi bisa tampil berthumbnail 3D dan sebaliknya.
--
--     Sekarang tipe dibaca dari CatalogSearchResult.ItemType untuk SETIAP
--     item, dengan cadangan dari BundleType / AssetType item itu, lalu
--     barulah dari filter yang dipakai.
--
--     ⚠️ FORMAT PENTING (dokumentasi Roblox "Item Details Response"):
--        ItemType, AssetType, dan BundleType semuanya STRING —
--        ItemType = "Asset" / "Bundle" (sesuai Enum.AvatarItemType),
--        AssetType = "Hat", BundleType = "BodyParts", dst.
--        Perbandingan harus lewat TEKS, bukan EnumItem. Nilai EnumItem tetap
--        ditangani lewat teksTipe() kalau build-nya mengembalikan bentuk itu.
--
--  3. CADANGAN BERTINGKAT UNTUK PENCARIAN GABUNGAN.
--     Roblox bisa menolak pencarian yang memakai BundleTypes dan AssetTypes
--     sekaligus (kombinasi ini tidak selalu didukung). Kalau gagal atau
--     kosong, urutan percobaannya:
--         1) gabungan (bundle + aset)
--         2) bundle saja
--         3) aset saja
--         4) aset saja + IncludeOffSale = true
--     Hasilnya: scroller tidak pernah kosong, dan paket animasi tetap
--     muncul walau aset tunggalnya tidak tersedia.
--
--  4. KATEGORI BODY "All" IKUT MEMUAT ASET BAGIAN TUBUH.
--     r13 memetakan Kotak_Body → Bundle saja (BodyParts + DynamicHead),
--     sehingga item kepala/wajah berbentuk ASET tidak pernah muncul di
--     menu All. Sekarang Kotak_Body punya pemetaan GABUNGAN.
--
--  5. CADANGAN "FullBodies" YANG TIDAK PERNAH TERPAKAI DIPERBAIKI.
--     r13 memeriksa `subId == "FullBodies"`, padahal sub-kategori itu tidak
--     ada di SubKategoriData. Cabangnya adalah kode mati. Sekarang cadangan
--     IncludeOffSale dijalankan untuk SETIAP sub-kategori Kotak_Body yang
--     hasilnya kosong — bukan hanya untuk satu id yang tidak pernah ada.
--
--  6. PERBAIKAN KECIL:
--     • tick() → os.clock()  (tick() sudah deprecated di Roblox)
--     • math.randomseed → Random.new()  (tidak lagi mengubah state global)
--     • Daftar enum disaring: enum yang tidak ada di build Roblox ini
--       menghasilkan nil, dan nil di dalam daftar filter membuat
--       CatalogSearchParams melempar error.
--       Contoh nyata: Enum.BundleType.DynamicHeadAvatar SUDAH DIHAPUS dari
--       enum (dulu BundleTypeId = 5), jadi menyebutnya di daftar filter akan
--       membuat SELURUH pencarian kategori itu gagal.
--     • SearchCatalog() → SearchCatalogAsync() (yang lama deprecated),
--       dengan SearchCatalog sebagai cadangan untuk build lama.
--     • Kata kunci duplikat dibuang otomatis dari kataKunciList.
--     • Hasil didedupe per Id (satu aset bisa muncul di dua jalur filter).
--     • sortType dipetakan secara umum, bukan hanya "RecentlyCreated".
--
--  BATASAN PLATFORM YANG TIDAK BISA DIPERBAIKI DARI SINI (sudah dilaporkan
--  di forum Roblox, jadi bukan bug skrip ini):
--     • Pencarian dengan SANGAT BANYAK BundleTypes sekaligus bisa ditolak
--       dengan HTTP 400 (Bad Request). Karena itu daftar bundle di sini
--       sengaja spesifik, bukan Enum.BundleType:GetEnumItems().
--     • Tanpa SearchKeyword, sebagian jenis aset tidak dihormati dan hasil
--       bisa bercampur jenis. Rantai cadangan meredam gejalanya.
--
--  PERBAIKAN SEBELUMNYA (tetap berlaku):
--    - Hidden Gems DINAMIS — `kataKunciList` (array random, cegah duplikat).
--    - Mode "Lanjut" TIDAK panggil buildParams → cegah keyword ke-reset.
--    - Cleanup state per pemain saat PlayerRemoving.
--    - Sub-kategori bundle menang atas kategori (Shoes di Clothing).
-- =============================================================================

local ReplicatedStorage   = game:GetService("ReplicatedStorage")
local Players             = game:GetService("Players")
local AvatarEditorService = game:GetService("AvatarEditorService")

local ambilKatalog    = ReplicatedStorage:WaitForChild("AmbilKatalog")
local SubKategoriData = require(ReplicatedStorage:WaitForChild("SubKategoriData"))

-- =============================================================================
-- 🎲 RANDOM — TANPA math.randomseed
--    math.randomseed mengubah state acak GLOBAL seluruh server. Modul lain
--    yang memakai math.random ikut terpengaruh. Random.new() terpisah.
-- =============================================================================
local acak = Random.new(os.clock() * 100000)

-- =============================================================================
-- 🧰 PENYARING DAFTAR ENUM
--    Enum yang tidak ada di build Roblox ini menghasilkan nil. Satu nil di
--    dalam daftar filter membuat CatalogSearchParams MELEMPAR error — jadi
--    seluruh pencarian kategori itu gagal hanya karena satu nama enum yang
--    tidak dikenal. Daftar selalu disaring dan didedupe.
-- =============================================================================
local function saring(daftar)
	local hasil = {}
	local sudah = {}
	for _, nilai in ipairs(daftar or {}) do
		if nilai ~= nil and not sudah[nilai] then
			sudah[nilai] = true
			table.insert(hasil, nilai)
		end
	end
	return hasil
end

-- =============================================================================
-- 🎲 HIDDEN GEMS DINAMIS — PILIH KATA KUNCI RANDOM (PER PEMAIN)
-- =============================================================================
local lastKeywordPerPlayer = {}  -- { [player] = { [subId] = keyword } }

local function pilihKataKunci(pemain, subData)
	if not subData then return nil end

	-- Prioritas 1: kataKunciList (array) → random pick, cegah duplikat
	if subData.kataKunciList and #subData.kataKunciList > 0 then
		-- Buang kata kunci duplikat SEKALI saja. Kata kunci yang muncul dua
		-- kali membuat bobot acak jadi miring ke kata itu — bukan sekadar
		-- tidak rapi.
		local list = saring(subData.kataKunciList)

		-- saring() memakai tabel berkunci; untuk daftar teks hasilnya tetap
		-- array karena ipairs mempertahankan urutan.
		if #list == 0 then return nil end

		local listId = tostring(subData.id or "default")

		if not lastKeywordPerPlayer[pemain] then
			lastKeywordPerPlayer[pemain] = {}
		end

		local last = lastKeywordPerPlayer[pemain][listId]
		local pilihan = nil
		for _ = 1, 5 do
			pilihan = list[acak:NextInteger(1, #list)]
			if pilihan ~= last then break end
		end

		lastKeywordPerPlayer[pemain][listId] = pilihan
		return pilihan
	end

	-- Prioritas 2: kataKunci (string) → pakai langsung
	if subData.kataKunci then
		return subData.kataKunci
	end

	return nil
end

-- =============================================================================
-- 📋 MAPPING: KATEGORI → ASSET TYPES
-- =============================================================================
local KATEGORI_KE_ASSET = {
	["Kotak_Faces"]       = saring({
		Enum.AvatarAssetType.Face,
		Enum.AvatarAssetType.FaceAccessory,
	}),
	["Kotak_Hair"]        = saring({
		Enum.AvatarAssetType.HairAccessory,
	}),
	["Kotak_Accessories"] = saring({
		Enum.AvatarAssetType.Hat,
		Enum.AvatarAssetType.FaceAccessory,
		Enum.AvatarAssetType.EyebrowAccessory,
		Enum.AvatarAssetType.EyelashAccessory,
		Enum.AvatarAssetType.FrontAccessory,
		Enum.AvatarAssetType.NeckAccessory,
		Enum.AvatarAssetType.ShoulderAccessory,
		Enum.AvatarAssetType.WaistAccessory,
		Enum.AvatarAssetType.BackAccessory,
	}),
	["Kotak_Clothing"]    = saring({
		Enum.AvatarAssetType.TShirt,
		Enum.AvatarAssetType.Shirt,
		Enum.AvatarAssetType.Pants,
		Enum.AvatarAssetType.TShirtAccessory,
		Enum.AvatarAssetType.ShirtAccessory,
		Enum.AvatarAssetType.PantsAccessory,
		Enum.AvatarAssetType.JacketAccessory,
		Enum.AvatarAssetType.SweaterAccessory,
		Enum.AvatarAssetType.ShortsAccessory,
		Enum.AvatarAssetType.DressSkirtAccessory,
		Enum.AvatarAssetType.LeftShoeAccessory,
		Enum.AvatarAssetType.RightShoeAccessory,
	}),
	["Kotak_All_Items"]   = saring({
		Enum.AvatarAssetType.Shirt,
		Enum.AvatarAssetType.Pants,
		Enum.AvatarAssetType.TShirt,
		Enum.AvatarAssetType.ShirtAccessory,
		Enum.AvatarAssetType.PantsAccessory,
		Enum.AvatarAssetType.JacketAccessory,
		Enum.AvatarAssetType.SweaterAccessory,
		Enum.AvatarAssetType.ShortsAccessory,
		Enum.AvatarAssetType.DressSkirtAccessory,
		Enum.AvatarAssetType.HairAccessory,
		Enum.AvatarAssetType.FaceAccessory,
		Enum.AvatarAssetType.Hat,
		Enum.AvatarAssetType.BackAccessory,
		Enum.AvatarAssetType.ShoulderAccessory,
		Enum.AvatarAssetType.WaistAccessory,
		Enum.AvatarAssetType.NeckAccessory,
		Enum.AvatarAssetType.FrontAccessory,
		Enum.AvatarAssetType.EyebrowAccessory,
		Enum.AvatarAssetType.EyelashAccessory,
	}),
	-- 💄 Make Up: ketiga jenis aksesori wajah. Penyaringan sesungguhnya
	--    dilakukan sub-kategori lewat saringNama / kataKunciCari.
	["Kotak_MakeUp"]      = saring({
		Enum.AvatarAssetType.FaceAccessory,
		Enum.AvatarAssetType.EyebrowAccessory,
		Enum.AvatarAssetType.EyelashAccessory,
	}),
}

-- =============================================================================
-- 📋 MAPPING: KATEGORI → BUNDLE TYPES
-- =============================================================================
local KATEGORI_KE_BUNDLE = {
	["Kotak_Animations"] = saring({ Enum.BundleType.Animations }),
	["Kotak_Body"]       = saring({
		Enum.BundleType.BodyParts,
		Enum.BundleType.DynamicHead,
	}),
}

-- =============================================================================
-- 📋 MAPPING: KATEGORI → BUNDLE **DAN** ASET SEKALIGUS
--
--    Dipakai kalau sub-kategori tidak menentukan filternya sendiri.
--
--    Kotak_Body → menu "All" memuat DUA bentuk sekaligus: karakter/kepala
--    dinamis (bundle) DAN bagian tubuh tunggal (aset). r13 hanya memakai
--    bundle, sehingga item kepala/wajah berbentuk aset tidak pernah muncul
--    di menu All.
-- =============================================================================
local KATEGORI_GABUNGAN = {
	["Kotak_Body"] = {
		bundleTypes = saring({
			Enum.BundleType.BodyParts,
			Enum.BundleType.DynamicHead,
		}),
		assetTypes = saring({
			Enum.AvatarAssetType.Head,
			Enum.AvatarAssetType.Torso,
			Enum.AvatarAssetType.LeftArm,
			Enum.AvatarAssetType.RightArm,
			Enum.AvatarAssetType.LeftLeg,
			Enum.AvatarAssetType.RightLeg,
			Enum.AvatarAssetType.Face,
			Enum.AvatarAssetType.FaceAccessory,
			Enum.AvatarAssetType.DynamicHead,
		}),
	},
}

-- =============================================================================
-- 🔄 STATE PAGINATION
-- =============================================================================
--  halamanAktif[pemain][kunci] = {
--     halaman = CatalogPages,
--     filter  = { Bundle = bool, Asset = bool },  -- untuk menentukan Tipe
--     subData = tabel sub-kategori,
--  }
local halamanAktif = {}

local function kunciUnik(kategori, subId)
	return kategori .. "::" .. (subId or "All")
end

local function cariSubData(kategori, subId)
	local daftarSub = SubKategoriData[kategori] or {}
	for _, sub in ipairs(daftarSub) do
		if sub.id == subId then
			return sub
		end
	end
	return nil
end

-- =============================================================================
-- 🧩 TENTUKAN FILTER — BOLEH BUNDLE DAN ASET SEKALIGUS
--
--    Kembalian: bundleTypes, assetTypes, filter
--               filter = { Bundle = bool, Asset = bool }  (untuk Tipe cadangan)
-- =============================================================================
local function tentukanFilter(kategori, subData)
	local bundleTypes = nil
	local assetTypes  = nil

	-- 1. Sub-kategori menentukan sendiri (boleh keduanya sekaligus)
	if subData then
		if subData.bundleTypes and #subData.bundleTypes > 0 then
			bundleTypes = saring(subData.bundleTypes)
		end
		if subData.assetTypes and #subData.assetTypes > 0 then
			assetTypes = saring(subData.assetTypes)
		end
	end

	-- 2. Fallback gabungan tingkat kategori (Kotak_Body "All")
	if not bundleTypes and not assetTypes and KATEGORI_GABUNGAN[kategori] then
		local peta = KATEGORI_GABUNGAN[kategori]
		bundleTypes = peta.bundleTypes
		assetTypes  = peta.assetTypes
	end

	-- 3. Fallback bundle tingkat kategori
	if not bundleTypes and not assetTypes and KATEGORI_KE_BUNDLE[kategori] then
		bundleTypes = KATEGORI_KE_BUNDLE[kategori]
	end

	-- 4. Fallback aset tingkat kategori
	if not bundleTypes and not assetTypes and KATEGORI_KE_ASSET[kategori] then
		assetTypes = KATEGORI_KE_ASSET[kategori]
	end

	-- 5. Fallback safety: kategori tanpa mapping → All Items
	if not bundleTypes and not assetTypes then
		warn("[AmbilKatalog] Kategori " .. tostring(kategori)
			.. " tidak punya assetTypes/bundleTypes! Fallback ke All Items.")
		assetTypes = KATEGORI_KE_ASSET["Kotak_All_Items"] or {}
	end

	local filter = {
		Bundle = (bundleTypes ~= nil and #bundleTypes > 0),
		Asset  = (assetTypes ~= nil and #assetTypes > 0),
	}

	return bundleTypes, assetTypes, filter
end

-- =============================================================================
-- 🏗️ BUILD PARAMS
-- =============================================================================
local function buildParams(pemain, kategori, subId)
	local subData = cariSubData(kategori, subId)

	local params = CatalogSearchParams.new()
	params.CategoryFilter = Enum.CatalogCategoryFilter.None
	params.IncludeOffSale = false
	params.SortType = Enum.CatalogSortType.Relevance
	params.Limit = 120

	local bundleTypes, assetTypes, filter = tentukanFilter(kategori, subData)

	-- ✅ BUNDLE DAN ASET DITERUSKAN BERSAMAAN.
	--    r13 menulis `params.AssetTypes = {}` di dalam cabang bundleTypes,
	--    sehingga aset animasi tunggal SELALU terbuang begitu sub-kategorinya
	--    punya bundleTypes — dan permintaan "siluet + 3D bercampur" tidak
	--    akan pernah terpenuhi.
	params.BundleTypes = bundleTypes or {}
	params.AssetTypes  = assetTypes or {}

	-- ✅ Keyword dinamis (HiddenGems) atau statis (sub-kategori lain)
	local keyword = pilihKataKunci(pemain, subData)
	if keyword then
		params.SearchKeyword = keyword
	end

	-- ✅ Sort type — dipetakan umum, bukan hanya RecentlyCreated
	if subData and subData.sortType then
		local sort = Enum.CatalogSortType[subData.sortType]
		if sort then
			params.SortType = sort
		else
			warn("[AmbilKatalog] sortType tidak dikenal:", tostring(subData.sortType))
		end
	end

	-- ✅ Include off-sale
	--    WAJIB untuk aset animasi locomotion (idle/walk/run/jump/fall/
	--    climb/swim/mood): jenis itu selalu dijual dalam paket, jadi tanpa
	--    flag ini katalog mengembalikan kosong untuk jenis tersebut.
	if subData and subData.includeOffSale then
		params.IncludeOffSale = true
	end

	return params, subData, filter
end

-- =============================================================================
-- 🏷️ TENTUKAN TIPE SATU ITEM — BUNDLE ATAU ASET
--
--    ⚠️ INI INTI PERBAIKAN THUMBNAIL.
--       SkripClone memakai Tipe untuk memilih jenis thumbnail:
--           "Bundle" → BundleThumbnail  (SILUET 2D)
--           lainnya  → Asset            (thumbnail 3D)
--       r13 menempelkan SATU tipe ke seluruh halaman, sehingga begitu satu
--       pencarian memuat dua jenis sekaligus, separuh item salah thumbnail.
--
--    CATATAN FORMAT (dari dokumentasi Roblox, "Item Details Response"):
--       ItemType  = STRING "Asset" atau "Bundle"  (sesuai AvatarItemType)
--       AssetType = STRING, mis. "Hat"     — hanya ada kalau ItemType "Asset"
--       BundleType= STRING, mis. "BodyParts" — hanya ada kalau ItemType "Bundle"
--    Jadi perbandingannya HARUS lewat teks, bukan EnumItem.
-- =============================================================================

-- Ubah nilai apa pun menjadi teks yang bisa dibandingkan.
local function teksTipe(nilai)
	if nilai == nil then return nil end
	if type(nilai) == "string" then return nilai end
	local sukses, nama = pcall(function()
		return nilai.Name
	end)
	if sukses and type(nama) == "string" then return nama end
	return nil
end

local function tipeItem(item, filter)
	-- 1. Paling akurat: ItemType dari hasil pencarian
	local itemType = nil
	pcall(function()
		itemType = item.ItemType
	end)

	local teksItem = teksTipe(itemType)
	if teksItem then
		-- Menerima "Bundle" maupun "Enum.AvatarItemType.Bundle".
		if string.find(teksItem, "Bundle", 1, true) then return "Bundle" end
		if string.find(teksItem, "Asset", 1, true) then return "Asset" end
	end

	-- 2. Cadangan: jenis yang tercatat di item itu sendiri
	local adaBundleType = false
	local adaAssetType  = false
	pcall(function()
		adaBundleType = (teksTipe(item.BundleType) ~= nil)
		adaAssetType  = (teksTipe(item.AssetType) ~= nil)
	end)

	if adaBundleType and not adaAssetType then return "Bundle" end
	if adaAssetType and not adaBundleType then return "Asset" end

	-- 3. Cadangan terakhir: filter yang dipakai pencarian
	if filter then
		if filter.Bundle and not filter.Asset then return "Bundle" end
	end
	return "Asset"
end

-- =============================================================================
-- 🔎 SARINGAN POLA NAMA
--
--    Dipakai sub-kategori yang mendeklarasikan `saringNama` (kategori Make Up).
--    Kategori lain TIDAK terpengaruh: kalau `saringNama` tidak ada, tidak ada
--    penyaringan sama sekali.
--
--    Pola adalah Lua pattern dan diuji pada nama huruf kecil. Satu pola yang
--    cocok sudah cukup untuk meloloskan item.
-- =============================================================================
local function cocokSaring(nama, daftarPola)
	if not nama then return false end
	local teks = string.lower(tostring(nama))

	for _, pola in ipairs(daftarPola) do
		-- Pola berasal dari data, jadi dibungkus pcall: satu pola salah tulis
		-- tidak boleh menggagalkan seluruh halaman katalog.
		local sukses, ketemu = pcall(string.find, teks, pola)
		if sukses and ketemu then
			return true
		end
	end

	return false
end

-- =============================================================================
-- 🚫 JENIS ASET YANG TIDAK BISA DIPAKAI DI AVATAR
--
--    AvatarBackground (tipe 92) adalah LATAR editor avatar — bukan barang yang
--    bisa dikenakan. Katalog tetap mengembalikannya di kategori tanpa filter
--    jenis (mis. All Items), dan setiap percobaannya berakhir dengan
--    "Item tidak dapat dipasang" lalu entri optimistis panel dibuang.
--    Karena tidak mungkin dipasang di mana pun, item seperti ini dibuang di
--    sini — sekali, untuk semua kategori.
-- =============================================================================
local ASET_TAK_DIPAKAI = {
	AvatarBackground = true,
}

-- =============================================================================
-- 🚫 NAMA ASET BAGIAN TUBUH GENERIK (TANPA GAMBAR)
--
--    Katalog mengembalikan puluhan aset bagian tubuh warisan R6 yang
--    namanya hanya "torso", "leftarm", "rightleg". Semuanya offsale, TIDAK
--    punya thumbnail sama sekali, dan isinya sama: bagian tubuh Blocky.
--    Di grid mereka muncul sebagai deretan kotak kosong, dan percobaan
--    memasangnya tidak mengubah karakter.
--
--    Yang berguna adalah aset BERNAMA seperti "Elf Torso" atau
--    "Magnabot Left Arm" (bagian dari paket lama) — gambarnya ada, jadi
--    tetap dibiarkan lewat. Jadi yang dibuang hanya nama generik di bawah.
-- =============================================================================
local NAMA_BAGIAN_UMUM = {
	torso      = true,
	arm        = true,
	arms       = true,
	leg        = true,
	legs       = true,
	leftarm    = true,
	rightarm   = true,
	leftleg    = true,
	rightleg   = true,
	["left arm"]  = true,
	["right arm"] = true,
	["left leg"]  = true,
	["right leg"] = true,
}

-- =============================================================================
-- 📦 FORMAT ITEM
-- =============================================================================
local function formatItem(item, subData, filter)
	-- Buang sampel bagian tubuh generik lebih dulu: tidak ada gambar, tidak
	-- bisa dipasang, dan hanya menghasilkan kotak kosong di ItemScroller.
	local namaBersih = string.lower(tostring(item.Name or "")):match("^%s*(.-)%s*$")
	if namaBersih and NAMA_BAGIAN_UMUM[namaBersih] then
		return nil
	end
	-- Nama field harga bisa berbeda antar build; ambil yang ada.
	-- Kalau semuanya kosong, nilainya 0 dan UtilKamarPas.lengkapiDataItem()
	-- di server akan mengisinya dari MarketplaceService.
	local harga = item.Price or item.LowestPrice or item.PriceInRobux or 0

	if subData and subData.maxHarga and harga > subData.maxHarga then
		return nil
	end
	if subData and subData.minHarga and harga < subData.minHarga then
		return nil
	end

	if not item.Id then
		return nil
	end

	-- 🔹 Jenis aset yang tidak bisa dikenakan dibuang (lihat ASET_TAK_DIPAKAI).
	local jenisAset = teksTipe(item.AssetType)
	if jenisAset and ASET_TAK_DIPAKAI[jenisAset] then
		return nil
	end

	-- 🔹 Saringan pola nama (khusus sub-kategori yang mendeklarasikannya).
	if subData and subData.saringNama and #subData.saringNama > 0 then
		if not cocokSaring(item.Name, subData.saringNama) then
			return nil
		end
	end

	-- 🔹 Saringan buang: item yang namanya cocok pola terlarang dibuang.
	--    Hanya berlaku untuk sub-kategori yang mendeklarasikan `saringBuang`.
	if subData and subData.saringBuang and #subData.saringBuang > 0 then
		if cocokSaring(item.Name, subData.saringBuang) then
			return nil
		end
	end

	local tipe = tipeItem(item, filter)

	return {
		Id    = item.Id,
		Nama  = item.Name or "Item",
		Harga = harga,
		Tipe  = tipe,
		-- Dipakai sub-kategori yang membatasi jumlah item per kreator
		-- (mis. "All") supaya daftar tidak dikuasai satu toko.
		Kreator = item.CreatorTargetId,
		-- Jenis aset sebagai teks (mis. "Hat", "EmoteAnimation"). Diteruskan
		-- client lewat dataItem.asetType supaya server bisa memilih jalur
		-- pemasangan yang benar TANPA panggilan HTTP tambahan.
		Aset    = jenisAset,
		-- Bundle tidak punya AssetType, jadi Aset = nil. Jenisnya (BundleType,
		-- mis. "DynamicHead") dibawa di field TERPISAH supaya jalur pasang yang
		-- membaca Aset tidak berubah perilaku. Bisa nil kalau hasil pencarian
		-- tidak memuat BundleType; SeeItems akan menanyakannya ke Roblox.
		JenisBundle = (tipe == "Bundle") and teksTipe(item.BundleType) or nil,
	}
end

-- =============================================================================
-- 🔍 JALANKAN PENCARIAN + KUMPULKAN
--
--    SearchCatalog() sudah DEPRECATED dan digantikan SearchCatalogAsync()
--    (keduanya berperilaku sama). SearchCatalogAsync dicoba lebih dulu, lalu
--    SearchCatalog sebagai cadangan — supaya skrip tetap jalan di build lama
--    maupun baru tanpa peringatan deprecation.
-- =============================================================================
-- =============================================================================
-- ⏱️ GERBANG JEDA PENCARIAN
--
--    SearchCatalogAsync punya kuota. Saat diuji, rentetan pencarian tanpa
--    jeda membuat server membalas "HTTP 400" — dan setelah itu SEMUA
--    pencarian gagal (termasuk kategori lain) sampai sesi Play diulang.
--
--    Semua jalur pencarian lewat satu pintu ini supaya jaraknya tidak
--    pernah lebih rapat dari JEDA_MINIMAL detik. Efeknya hanya menambah
--    sedikit waktu tunggu, bukan mengubah hasil.
-- =============================================================================
local JEDA_MINIMAL = 0.6
local terakhirCari = 0

local function jedaPencarian()
	local selisih = os.clock() - terakhirCari
	if selisih < JEDA_MINIMAL then
		task.wait(JEDA_MINIMAL - selisih)
	end
	terakhirCari = os.clock()
end

local function jalankanPencarian(params)
	jedaPencarian()

	if type(AvatarEditorService.SearchCatalogAsync) == "function" then
		local sukses, halaman = pcall(function()
			return AvatarEditorService:SearchCatalogAsync(params)
		end)
		if sukses and halaman then
			return halaman
		end
		-- Jangan menyerah: coba jalur lama sebelum melaporkan gagal.
		local suksesLama, halamanLama = pcall(function()
			return AvatarEditorService:SearchCatalog(params)
		end)
		if suksesLama and halamanLama then
			return halamanLama
		end
		return nil, tostring(halaman)
	end

	local sukses, halaman = pcall(function()
		return AvatarEditorService:SearchCatalog(params)
	end)
	if not sukses or not halaman then
		return nil, tostring(halaman)
	end
	return halaman
end

local function kumpulkanData(halaman, subData, filter)
	local data = {}
	local sudahAda = {}

	for _, item in ipairs(halaman:GetCurrentPage()) do
		local formatted = formatItem(item, subData, filter)
		if formatted then
			-- Dedupe: satu aset bisa muncul lewat jalur bundle DAN aset.
			local k = tostring(formatted.Id)
			if not sudahAda[k] then
				sudahAda[k] = true
				table.insert(data, formatted)
			end
		end
	end

	return data
end

-- =============================================================================
-- 🩹 PENCARIAN DENGAN RANTAI CADANGAN
--
--    Roblox tidak selalu menerima BundleTypes dan AssetTypes sekaligus.
--    Kalau pencarian gabungan gagal atau kosong, dicoba berurutan:
--        1) apa adanya (bundle + aset)
--        2) bundle saja
--        3) aset saja
--        4) aset saja + IncludeOffSale = true
--
--    Dengan begitu scroller TIDAK PERNAH kosong, dan paket animasi tetap
--    muncul walau aset tunggalnya tidak tersedia (atau sebaliknya).
-- =============================================================================
-- =============================================================================
-- 🆕 r22 — GABUNG MERATA UNTUK DYNAMIC HEAD KOMUNITAS (Kotak_Body / Faces)
--
--    subData.kataKunciHead ada → jalankan mode ini, TIDAK lewat
--    cariDenganCadangan biasa. Langkahnya:
--      1. Pencarian luas DynamicHead → buang kreator resmi Roblox
--         (buangKreatorResmi) → maksimal maksPerKreator item per kreator,
--         supaya tidak ada toko yang mendominasi.
--      2. Satu pencarian per kata kunci (kataKunciHead) → perKataKunci item
--         per kata kunci, juga lolos filter kreator resmi.
--      3. Sisipkan bergantian daftar luas dan tiap daftar kata kunci, dengan
--         dedupe global berdasarkan Id.
--    Fallback: kalau SEMUA gagal/kosong, jatuh ke cariDenganCadangan biasa.
-- =============================================================================

-- Deklarasi maju: cariDenganCadangan baru didefinisikan beberapa baris di bawah,
-- tetapi susunKepalaKomunitas memerlukannya sebagai fallback.
local cariDenganCadangan

-- 🆕 r22 buffer paginasi untuk hasil gabungan (per pemain per kunci)
local bufferGabungan = {}
local BATCH_PERTAMA = 120 -- item batch pertama; disamakan dengan kategori lain
local MAKS_GABUNGAN = 240 -- total maksimal item gabungan (2 batch)

-- Daftar ID kreator ofisial Roblox (hasil riset katalog 24 Nov 2026:
-- satu-satunya kreator resmi yang muncul di hasil DynamicHead adalah id 1).
local KREATOR_RESMI = {
	["1"] = true, -- "Roblox"
}

local function adalahKreatorResmi(item)
	return KREATOR_RESMI[tostring(item.CreatorTargetId)] == true
end

local function susunKepalaKomunitas(pemain, kategori, subId, subData, ambilSemua, kunci)
	local maksKreator = subData.maksPerKreator or 10
	local perKataKunci = subData.perKataKunci or 10
	local daftarKata = subData.kataKunciHead or {}

	-- ---------- 1) pencarian luas, dikelompokkan per kreator ----------
	local paramsLuas, _, filter = buildParams(pemain, kategori, subId)
	-- Pastikan keyword bawaan tidak ikut: kita mau hasil luas murni.
	paramsLuas.SearchKeyword = ""
	local perKreator = {}
	local suksesLuas = false
	local halamanLuas = jalankanPencarian(paramsLuas)
	if halamanLuas then
		suksesLuas = true
		local hitung = {}
		for _, item in ipairs(halamanLuas:GetCurrentPage()) do
			if not adalahKreatorResmi(item) then
				local cid = tostring(item.CreatorTargetId)
				if (hitung[cid] or 0) < maksKreator then
					hitung[cid] = (hitung[cid] or 0) + 1
					local f = formatItem(item, subData, filter)
					if f then
						perKreator[cid] = perKreator[cid] or {}
						table.insert(perKreator[cid], f)
					end
				end
			end
		end
	end

	-- ---------- 2) pencarian per kata kunci ----------
	local perKata = {}
	for _, kw in ipairs(daftarKata) do
		local p = CatalogSearchParams.new()
		p.CategoryFilter = Enum.CatalogCategoryFilter.None
		p.SortType = Enum.CatalogSortType.Relevance
		p.Limit = 60
		p.IncludeOffSale = true
		p.SearchKeyword = kw
		p.BundleTypes = { Enum.BundleType.DynamicHead }
		local h = jalankanPencarian(p)
		if h then
			local n = 0
			for _, item in ipairs(h:GetCurrentPage()) do
				if not adalahKreatorResmi(item) and n < perKataKunci then
					local f = formatItem(item, subData, filter)
					if f then
						n = n + 1
						perKata[kw] = perKata[kw] or {}
						table.insert(perKata[kw], f)
					end
				end
			end
		end
	end

	-- ---------- 3) sisip bergantian + dedupe ----------
	local hasil, sudahAda = {}, {}
	local hitungKreator = {}
	-- ambilSemua=true → kumpulkan semua (untuk buffer paginasi), tanpa batas 60
	local BATAS_TOTAL = ambilSemua and MAKS_GABUNGAN or 60
	local function dorong(item)
		if not item then return end
		if #hasil >= BATAS_TOTAL then return end
		local k = tostring(item.Id or "")
		if k == "" or sudahAda[k] then return end
		-- batas global per kreator: gabungan kata kunci TIDAK boleh membuat
		-- satu kreator melebihi maksKreator (mis. 5+10 = 15 seperti saat uji).
		local cid = tostring(item.Kreator or "?")
		if (hitungKreator[cid] or 0) >= maksKreator then return end
		hitungKreator[cid] = (hitungKreator[cid] or 0) + 1
		sudahAda[k] = true
		table.insert(hasil, item)
	end

	local sumber = {}
	-- (a) satu daftar per kata kunci
	local kwUrut = {}
	for kw in pairs(perKata) do table.insert(kwUrut, kw) end
	table.sort(kwUrut)
	for _, kw in ipairs(kwUrut) do table.insert(sumber, perKata[kw]) end

	-- (b) kelompok kreator: urutkan kreator terbanyak dulu, lalu satu daftar per kreator
	local kreatorUrut = {}
	for cid, daftar in pairs(perKreator) do
		table.insert(kreatorUrut, { id = cid, daftar = daftar })
	end
	table.sort(kreatorUrut, function(a, b)
		if #a.daftar ~= #b.daftar then return #a.daftar > #b.daftar end
		return a.id < b.id
	end)
	for _, k in ipairs(kreatorUrut) do table.insert(sumber, k.daftar) end


	-- 🎯 ALOKASI BERKUOTA (r22):
	--   1. Kata kunci dulu: tiap kata kunci mengisi sampai perKataKunci item.
	--   2. Sisa slot diisi kreator (round-robin antar kreator, maks maksKreator).
	local indeks = {}
	for i = 1, #sumber do indeks[i] = 1 end

	-- fase 1: kata kunci (sumber 1..#kwUrut)
	local jumlahKata = #kwUrut
	for i = 1, jumlahKata do
		local daftar = sumber[i]
		local isi = 0
		while isi < perKataKunci and indeks[i] <= #daftar and #hasil < BATAS_TOTAL do
			local sebelum = #hasil
			dorong(daftar[indeks[i]])
			indeks[i] = indeks[i] + 1
			if #hasil > sebelum then isi = isi + 1 end
		end
	end

	-- fase 2: kreator round-robin sampai BATAS_TOTAL
	local habis = false
	while #hasil < BATAS_TOTAL and not habis do
		habis = true
		for i = jumlahKata + 1, #sumber do
			if #hasil >= BATAS_TOTAL then break end
			local daftar = sumber[i]
			if indeks[i] <= #daftar then
				habis = false
				dorong(daftar[indeks[i]])
				indeks[i] = indeks[i] + 1
			end
		end
	end
	-- ---------- 4) fallback kalau semua gagal/kosong ----------
	if #hasil == 0 then
		warn("[AmbilKatalog] susunKepalaKomunitas kosong — fallback ke pencarian biasa")
		return cariDenganCadangan(pemain, kategori, subId)
	end

	if ambilSemua then
		-- simpan buffer untuk paginasi mode "Lanjut"
		bufferGabungan[pemain] = bufferGabungan[pemain] or {}
		bufferGabungan[pemain][kunci] = { daftar = hasil, posisi = 1, filter = filter, subData = subData }
		print("[AmbilKatalog] Kepala komunitas (buffer):", #hasil, "item total")
		return nil, {}, filter -- mode Baru mengirim 0 dulu; client memanggil Lanjut
	end
	print("[AmbilKatalog] Kepala komunitas:", #hasil, "item (luas:",
		suksesLuas and "ok" or "gagal", "| kata kunci:", #daftarKata, ")")
	return nil, hasil, filter -- halaman nil → mode Lanjut tidak tersedia utk gabungan
end

function cariDenganCadangan(pemain, kategori, subId)
	local subData = cariSubData(kategori, subId)

	local params, _, filter = buildParams(pemain, kategori, subId)

	local halaman, pesan = jalankanPencarian(params)
	if halaman then
		local data = kumpulkanData(halaman, subData, filter)
		if #data > 0 then
			return halaman, data, filter
		end
		print("[AmbilKatalog] Pencarian gabungan kosong — mencoba cadangan")
	else
		warn("[AmbilKatalog] Pencarian gabungan gagal:", pesan,
			"— mencoba cadangan")
	end

	-- -------------------------------------------------------------------------
	-- Cadangan 1: BUNDLE SAJA
	-- -------------------------------------------------------------------------
	local bundleTypes, assetTypes = tentukanFilter(kategori, subData)
	if bundleTypes and #bundleTypes > 0 then
		local p = CatalogSearchParams.new()
		p.CategoryFilter = Enum.CatalogCategoryFilter.None
		p.SortType = params.SortType
		p.Limit = 120
		p.IncludeOffSale = params.IncludeOffSale
		p.SearchKeyword = params.SearchKeyword
		p.BundleTypes = bundleTypes
		p.AssetTypes = {}

		local h = jalankanPencarian(p)
		if h then
			local f = { Bundle = true, Asset = false }
			local data = kumpulkanData(h, subData, f)
			if #data > 0 then
				print("[AmbilKatalog] Cadangan BUNDLE saja →", #data, "item")
				return h, data, f
			end
		end
	end

	-- -------------------------------------------------------------------------
	-- Cadangan 2: ASET SAJA
	-- -------------------------------------------------------------------------
	if assetTypes and #assetTypes > 0 then
		local p = CatalogSearchParams.new()
		p.CategoryFilter = Enum.CatalogCategoryFilter.None
		p.SortType = params.SortType
		p.Limit = 120
		p.IncludeOffSale = params.IncludeOffSale
		p.SearchKeyword = params.SearchKeyword
		p.BundleTypes = {}
		p.AssetTypes = assetTypes

		local h = jalankanPencarian(p)
		if h then
			local f = { Bundle = false, Asset = true }
			local data = kumpulkanData(h, subData, f)
			if #data > 0 then
				print("[AmbilKatalog] Cadangan ASET saja →", #data, "item")
				return h, data, f
			end
		end

		-- ---------------------------------------------------------------------
		-- Cadangan 3: ASET SAJA + IncludeOffSale
		--   Jenis aset yang SELALU dijual dalam paket (bagian tubuh,
		--   locomotion, DynamicHead) hanya muncul kalau off-sale disertakan.
		--   r13 hanya menjalankan cadangan ini untuk subId "FullBodies" yang
		--   TIDAK ADA di SubKategoriData — jadi cabangnya adalah kode mati.
		-- ---------------------------------------------------------------------
		if not p.IncludeOffSale then
			p.IncludeOffSale = true
			local h2 = jalankanPencarian(p)
			if h2 then
				local f = { Bundle = false, Asset = true }
				local data = kumpulkanData(h2, subData, f)
				if #data > 0 then
					print("[AmbilKatalog] Cadangan ASET + IncludeOffSale →",
						#data, "item")
					return h2, data, f
				end
			end
		end
	end

	-- Tidak ada yang berhasil: kembalikan halaman terakhir yang sah (kalau ada)
	-- supaya pagination tetap punya objek dan tidak error.
	if halaman then
		return halaman, {}, filter
	end
	return nil, nil, nil
end

-- =============================================================================
-- 💄 ALIRAN KATA KUNCI (Kotak_MakeUp)
--
--    Satu sub-kategori = DAFTAR kata kunci. Pencarian dijalankan berurutan,
--    hasilnya digabung & didedupe, lalu dikeluarkan 120 per halaman.
--
--    Isi state (disimpan di halamanAktif[pemain][kunci]):
--       aliran    = true            → penanda jalur ini
--       kataList  = { "lips", ... } → daftar kata kunci
--       indeks    = kata kunci yang sedang dipakai
--       halaman   = CatalogPages aktif (nil = belum ada)
--       sudah     = { [id] = true } → pencegah duplikat antar kata kunci
--       buffer    = item yang belum dikirim ke client
-- =============================================================================
local BATAS_HALAMAN  = 120
local MAKS_PERCOBAAN = 5
local JEDA_HALAMAN   = 0.25

local function buatParamsKata(subData, kata)
	local p = CatalogSearchParams.new()
	p.CategoryFilter = Enum.CatalogCategoryFilter.None
	p.IncludeOffSale = false
	p.SortType = Enum.CatalogSortType.Relevance
	p.Limit = BATAS_HALAMAN
	p.BundleTypes = {}
	p.AssetTypes = saring(subData.assetTypes or {})

	-- Kata kunci "" (teks kosong) berarti: menyapu seluruh kumpulan aset
	-- tanpa kata kunci, lalu disaring pola nama. Dipakai sub-kategori "All".
	if kata and kata ~= "" then
		p.SearchKeyword = kata
	end

	if subData.sortType then
		local sort = Enum.CatalogSortType[subData.sortType]
		if sort then p.SortType = sort end
	end
	if subData.includeOffSale then
		p.IncludeOffSale = true
	end

	return p
end

-- Awalan "item buatan Roblox": beberapa item TERBARU milik Roblox ditaruh
-- paling depan, lalu disusul item komunitas terbaru. Susunan ini meniru
-- game referensi (2-3 item Roblox dengan tema terkini, lalu komunitas).
local function isiAwalanRoblox(state)
	local jumlah = state.subData.awalanRoblox
	if not jumlah or jumlah <= 0 then return end

	local p = buatParamsKata(state.subData, "")
	p.SortType = Enum.CatalogSortType.RecentlyCreated
	p.CreatorId = 1                              -- akun resmi Roblox
	-- CreatorType WAJIB diisi: CreatorId + All dibalas HTTP 400.
	p.CreatorType = Enum.CreatorTypeFilter.User

	local halaman = jalankanPencarian(p)
	if not halaman then return end

	for _, item in ipairs(kumpulkanData(halaman, state.subData, state.filter)) do
		if #state.buffer >= jumlah then break end
		local k = tostring(item.Id)
		if not state.sudah[k] then
			state.sudah[k] = true
			table.insert(state.buffer, item)
		end
	end
end

-- Isi buffer sampai penuh, atau sampai percobaan habis (menjaga kuota).
local function isiAliran(state)
	local percobaan = 0

	while #state.buffer < BATAS_HALAMAN and percobaan < MAKS_PERCOBAAN do
		percobaan = percobaan + 1

		if not state.halaman then
			if state.indeks > #state.kataList then
				return
			end

			local params = buatParamsKata(state.subData, state.kataList[state.indeks])
			local halaman = jalankanPencarian(params)
			if halaman then
				state.halaman = halaman
			else
				state.indeks = state.indeks + 1
			end

			task.wait(JEDA_HALAMAN)
		else
			local data = kumpulkanData(state.halaman, state.subData, state.filter)
			for _, item in ipairs(data) do
				local k = tostring(item.Id)
				if not state.sudah[k] then
					local boleh = true
					local batas = state.subData.maksPerKreator
					if batas and item.Kreator then
						state.hitungKreator = state.hitungKreator or {}
						if (state.hitungKreator[item.Kreator] or 0) >= batas then
							boleh = false
						end
					end
					if boleh then
						state.sudah[k] = true
						table.insert(state.buffer, item)
						if batas and item.Kreator then
							state.hitungKreator[item.Kreator] = (state.hitungKreator[item.Kreator] or 0) + 1
						end
					end
				end
			end

			if state.halaman.IsFinished then
				state.halaman = nil
				state.indeks = state.indeks + 1
			else
				local sukses = pcall(function()
					state.halaman:AdvanceToNextPageAsync()
				end)
				if not sukses then
					-- Halaman gagal maju (mis. kuota) — pindah kata kunci
					-- supaya sub-kategori ini tidak macet selamanya.
					state.halaman = nil
					state.indeks = state.indeks + 1
				end
			end

			task.wait(JEDA_HALAMAN)
		end
	end
end

local function keluarkanBuffer(state)
	local keluar = {}

	while #keluar < BATAS_HALAMAN and #state.buffer > 0 do
		table.insert(keluar, table.remove(state.buffer, 1))
	end

	return keluar
end

local function aliranMasihAda(state)
	return #state.buffer > 0
		or state.halaman ~= nil
		or state.indeks <= #state.kataList
end

local function mulaiAliran(pemain, kunci, subData)
	local state = {
		aliran   = true,
		subData  = subData,
		-- Tanpa kataKunciCari (mis. "All") → satu aliran tanpa kata kunci,
		-- yaitu sapuan kumpulan aset + saringan pola nama.
		kataList = subData.kataKunciCari or { "" },
		indeks   = 1,
		halaman  = nil,
		sudah    = {},
		buffer   = {},
		filter   = { Bundle = false, Asset = true },
	}

	halamanAktif[pemain][kunci] = state

	isiAwalanRoblox(state)
	isiAliran(state)

	local data = keluarkanBuffer(state)
	local adaLagi = aliranMasihAda(state)

	print("[AmbilKatalog] Aliran:", #data, "item untuk", kunci,
		"| kata kunci:", tostring(state.kataList[1]),
		"| adaLagi:", adaLagi)

	return { ok = true, data = data, adaLagi = adaLagi }
end

local function lanjutAliran(pemain, kunci)
	local state = halamanAktif[pemain][kunci]
	if not state then
		return { ok = false, pesan = "Aliran belum di-init" }
	end

	if #state.buffer == 0 then
		isiAliran(state)
	end

	local data = keluarkanBuffer(state)
	local adaLagi = aliranMasihAda(state)

	print("[AmbilKatalog] Aliran lanjut:", #data, "item untuk", kunci,
		"| adaLagi:", adaLagi)

	return { ok = true, data = data, adaLagi = adaLagi }
end

-- =============================================================================
-- 🆕 r16 — MODE KREATOR (Tahap 2)
--
--    Dipakai saat teks "By <NamaCreator>" di CreatorRow diklik.
--
--    kreator = {
--       id   = angka  — CreatorTargetId,
--       nama = teks   — hanya untuk log,
--       tipe = "User" | "Group",
--       aset = "HairAccessory" | nil,
--    }
--
--    • `aset` diisi  → HANYA jenis aset itu yang diambil. Ini permintaan
--      "semua item dalam type yang sama (mis. HairAccessory)".
--    • `aset` nil    → filter kategori yang dipakai (dipakai saat kotak
--      kategori diklik di dalam mode kreator).
--    • Urutan SELALU Recently Created.
--
--    Sub-kategori sengaja TIDAK dipakai sebagai penyaring (subData = nil saat
--    mengumpulkan data): penyaring pola nama milik kategori Make Up bisa
--    menyembunyikan item kreator yang sebenarnya ada.
-- =============================================================================
local function jalankanModeKreator(pemain, kategori, subId, mode, kunci, kreator)
	-- -------------------------------------------------------------------------
	-- LANJUT — pagination memakai state yang disimpan jalur ini sendiri
	-- -------------------------------------------------------------------------
	if mode == "Lanjut" then
		local state = halamanAktif[pemain][kunci]
		if not state or not state.halaman then
			return { ok = false, pesan = "Halaman kreator belum di-init" }
		end
		if state.halaman.IsFinished then
			return { ok = true, data = {}, adaLagi = false }
		end

		local sukses = pcall(function()
			state.halaman:AdvanceToNextPageAsync()
		end)
		if not sukses then
			warn("[AmbilKatalog] Gagal lanjut halaman kreator")
			return { ok = false, pesan = "Gagal lanjut halaman" }
		end

		local data = kumpulkanData(state.halaman, nil, state.filter)
		local adaLagi = not state.halaman.IsFinished
		print("[AmbilKatalog] Kreator lanjut:", #data, "item | adaLagi:", adaLagi)
		return { ok = true, data = data, adaLagi = adaLagi }
	end

	-- -------------------------------------------------------------------------
	-- BARU
	-- -------------------------------------------------------------------------
	local params = CatalogSearchParams.new()
	params.CategoryFilter = Enum.CatalogCategoryFilter.None
	params.SortType    = Enum.CatalogSortType.RecentlyCreated
	params.Limit       = 120
	params.IncludeOffSale = false

	-- -------------------------------------------------------------------------
	-- ⚠️ KREATOR GRUP TIDAK TERBACA LEWAT CreatorId + Group — SELALU 0 ITEM.
	--    GetProductInfo melaporkan Creator.Id = ID grup (mis. 2261788576), dan
	--    memakai ID itu dengan CreatorTypeFilter.Group membalas 0 item.
	--    Grup harus dicari lewat CreatorName (ini pelajaran yang sama yang sudah
	--    dipakai ServerRelatedItems). Kreator perorangan normal lewat CreatorId.
	-- -------------------------------------------------------------------------
	local tipeTeks = string.lower(tostring(kreator.tipe))
	local grup = string.find(tipeTeks, "group", 1, true) ~= nil
	local namaKreator = tostring(kreator.nama or "")

	if grup and namaKreator ~= "" then
		params.CreatorName = namaKreator
		pcall(function() params.CreatorType = Enum.CreatorTypeFilter.Group end)
	else
		params.CreatorId = tonumber(kreator.id)
		pcall(function() params.CreatorType = Enum.CreatorTypeFilter.User end)
	end

	local filter
	if kreator.aset then
		-- Satu jenis saja ("type yang sama"). Nama bisa jenis ASET (Hat) atau
		-- jenis BUNDLE (BodyParts, Animations). Indeks Enum yang tidak ada
		-- MELEMPAR error, jadi dicoba lewat pcall. "DynamicHead" ada di KEDUA
		-- enum → keduanya dicari (aset DAN bundle).
		local tipeAset, tipeBundle = nil, nil
		pcall(function() tipeAset = Enum.AvatarAssetType[kreator.aset] end)
		pcall(function() tipeBundle = Enum.BundleType[kreator.aset] end)
		if not tipeAset and not tipeBundle then
			warn("[AmbilKatalog] Jenis kreator tidak dikenal:", tostring(kreator.aset),
				"→ pakai HairAccessory")
			tipeAset = Enum.AvatarAssetType.HairAccessory
		end
		params.AssetTypes  = saring({ tipeAset })
		params.BundleTypes = saring({ tipeBundle })
		filter = { Bundle = (tipeBundle ~= nil), Asset = (tipeAset ~= nil) }
	else
		-- Filter kategori seperti biasa, hanya dipersempit ke kreator ini.
		local bundleTypes, assetTypes, filterKat = tentukanFilter(kategori, cariSubData(kategori, subId))
		params.BundleTypes = bundleTypes or {}
		params.AssetTypes  = assetTypes or {}
		filter = filterKat
	end

	local halaman = jalankanPencarian(params)
	local data = halaman and kumpulkanData(halaman, nil, filter) or {}

	-- Kreator kecil bisa saja seluruh produknya off-sale — sekali coba lagi.
	if #data == 0 then
		params.IncludeOffSale = true
		local h2 = jalankanPencarian(params)
		if h2 then
			halaman = h2
			data = kumpulkanData(h2, nil, filter)
		end
	end

	if not halaman then
		warn("[AmbilKatalog] Pencarian kreator gagal untuk", tostring(kreator.nama))
		return { ok = false, pesan = "Search kreator gagal" }
	end

	halamanAktif[pemain][kunci] = {
		halaman = halaman,
		filter  = filter,
		subData = nil,
	}

	local adaLagi = not halaman.IsFinished
	print("[AmbilKatalog] Kreator:", #data, "item |", tostring(kreator.nama),
		"| aset:", tostring(kreator.aset), "| adaLagi:", adaLagi)

	return { ok = true, data = data, adaLagi = adaLagi }
end

-- =============================================================================
-- 📡 HANDLER
-- =============================================================================
ambilKatalog.OnServerInvoke = function(pemain, kategori, subId, mode, keyword, kreator)
	mode = mode or "Baru"
	keyword = keyword or ""
	print("[AmbilKatalog] Terima:", pemain.Name, kategori, subId, mode, keyword)

	if not kategori then
		return { ok = false, pesan = "Kategori nil" }
	end

	if not halamanAktif[pemain] then
		halamanAktif[pemain] = {}
	end

	local kunci = kunciUnik(kategori, subId)

	-- =========================================================================
	-- 🆕 r16 — JALUR MODE KREATOR
	--    Kuncinya diberi akhiran ID kreator supaya state pagination-nya tidak
	--    bertabrakan dengan state katalog biasa untuk kategori yang sama.
	-- =========================================================================
	if type(kreator) == "table" and tonumber(kreator.id) then
		return jalankanModeKreator(pemain, kategori, subId, mode,
			kunci .. "::K" .. tostring(kreator.id), kreator)
	end

	-- =========================================================================
	-- 💄 JALUR ALIRAN KATA KUNCI (kategori Make Up)
	--
	--    Sub-kategori yang mendeklarasikan kataKunciCari TIDAK memakai jalur
	--    halaman biasa, karena hasilnya gabungan beberapa pencarian.
	--
	--    Kalau pemain mengetik kata kunci sendiri di kotak pencarian,
	--    jalur lama yang dipakai — supaya pencarian manual tetap persis
	--    seperti kategori lain.
	-- =========================================================================
	if keyword == "" then
		if mode == "Baru" then
			local subDataAwal = cariSubData(kategori, subId)
			local punyaKata = subDataAwal and subDataAwal.kataKunciCari
				and #subDataAwal.kataKunciCari > 0
			local punyaSaring = subDataAwal and subDataAwal.saringNama
				and #subDataAwal.saringNama > 0
			local punyaAwalan = subDataAwal and subDataAwal.awalanRoblox
				and subDataAwal.awalanRoblox > 0

			-- Sub-kategori yang disaring pola nama juga lewat aliran: satu
			-- halaman mentah (120) bisa menyusut jadi belasan item setelah
			-- disaring, jadi halaman perlu diisi dari beberapa halaman
			-- pencarian sekaligus.
			if punyaKata or punyaSaring or punyaAwalan then
				return mulaiAliran(pemain, kunci, subDataAwal)
			end
		elseif mode == "Lanjut" then
			local stateAliran = halamanAktif[pemain][kunci]
			if stateAliran and stateAliran.aliran then
				return lanjutAliran(pemain, kunci)
			end
		end
	end

	-- =========================================================================
	-- MODE: BARU
	-- =========================================================================
	if mode == "Baru" then
		local subData = cariSubData(kategori, subId)

		-- Kata kunci dari kotak pencarian pemain mengalahkan kata kunci
		-- bawaan sub-kategori.
		local halaman, data, filter
		local adaLagiGabungan = nil
		if keyword ~= "" then
			-- buildParams dipanggil SEKALI: filter-nya dipakai untuk
			-- menentukan Tipe tiap item. Memanggilnya dua kali hanya akan
			-- memboroskan undian kata kunci Hidden Gems.
			local params, _, f = buildParams(pemain, kategori, subId)
			params.SearchKeyword = keyword
			filter = f

			halaman = jalankanPencarian(params)
			if halaman then
				data = kumpulkanData(halaman, subData, filter)
			end
		elseif subData and subData.kataKunciHead then
			-- 🆕 r22: gabung merata — Dynamic Head komunitas.
			-- 🆕 r23: kumpulkan SEMUA dulu ke buffer, kirim batch pertama;
			--    sisa diambil lewat mode "Lanjut".
			susunKepalaKomunitas(pemain, kategori, subId, subData, true, kunci)
			local buf = bufferGabungan[pemain] and bufferGabungan[pemain][kunci]
			if buf then
				local batch = {}
				local batas = math.min(BATCH_PERTAMA, #buf.daftar)
				for i = 1, batas do batch[i] = buf.daftar[i] end
				buf.posisi = batas + 1
				halaman, data, filter = nil, batch, buf.filter
				adaLagiGabungan = #buf.daftar > batas
			else
				halaman, data, filter = nil, {}, filter
			end
		else
			halaman, data, filter = cariDenganCadangan(pemain, kategori, subId)
		end

		if not halaman and not data then
			-- r22: gabungan kata kunci tidak punya halaman — tetap sah jika ada data
			warn("[AmbilKatalog] Search gagal total untuk", kunci)
			return { ok = false, pesan = "Search gagal" }
		end

		halamanAktif[pemain][kunci] = {
			halaman = halaman,
			filter  = filter,
			subData = subData,
		}

		local adaLagi = false
		if adaLagiGabungan ~= nil then
			-- r23: hasil gabungan kata kunci — paginasi dari buffer
			adaLagi = adaLagiGabungan
		elseif halaman ~= nil then
			adaLagi = not halaman.IsFinished
		end
		print("[AmbilKatalog] Baru:", #data, "item untuk", kunci,
			"| adaLagi:", adaLagi,
			"| bundle:", tostring(filter and filter.Bundle),
			"| aset:", tostring(filter and filter.Asset))

		return {
			ok = true,
			data = data,
			adaLagi = adaLagi,
		}
	end

	-- =========================================================================
	-- MODE: LANJUT
	-- ✅ JANGAN panggil buildParams (cegah keyword ke-reset)
	-- =========================================================================
	if mode == "Lanjut" then
		-- 🆕 r23: Lanjut untuk buffer gabungan (Kotak_Body/Faces)
		local buf = bufferGabungan[pemain] and bufferGabungan[pemain][kunci]
		if buf then
			if buf.posisi > #buf.daftar then
				bufferGabungan[pemain][kunci] = nil
				return { ok = true, data = {}, adaLagi = false }
			end
			local batch = {}
			local batas = math.min(buf.posisi + BATCH_PERTAMA - 1, #buf.daftar)
			for idx = buf.posisi, batas do
				table.insert(batch, buf.daftar[idx])
			end
			buf.posisi = batas + 1
			local adaLagi = buf.posisi <= #buf.daftar
			if not adaLagi then bufferGabungan[pemain][kunci] = nil end
			print("[AmbilKatalog] Lanjut (gabungan):", #batch, "item | adaLagi:", adaLagi)
			return { ok = true, data = batch, adaLagi = adaLagi }
		end
		local state = halamanAktif[pemain][kunci]
		if not state then
			return { ok = false, pesan = "Halaman belum di-init" }
		end

		local halaman = state.halaman
		if not halaman then
			return { ok = false, pesan = "Halaman tidak valid" }
		end

		if halaman.IsFinished then
			return { ok = true, data = {}, adaLagi = false }
		end

		local sukses = pcall(function()
			halaman:AdvanceToNextPageAsync()
		end)
		if not sukses then
			warn("[AmbilKatalog] Gagal lanjut halaman")
			return { ok = false, pesan = "Gagal lanjut halaman" }
		end

		-- ✅ Tipe per-item tetap benar karena filter disimpan bersama halaman.
		local data = kumpulkanData(halaman, state.subData, state.filter)

		local adaLagi = not halaman.IsFinished
		print("[AmbilKatalog] Lanjut:", #data, "item untuk", kunci,
			"| adaLagi:", adaLagi)

		return {
			ok = true,
			data = data,
			adaLagi = adaLagi,
		}
	end

	return { ok = false, pesan = "Mode tidak dikenali: " .. tostring(mode) }
end

-- =============================================================================
-- 🧹 CLEANUP
-- =============================================================================
Players.PlayerRemoving:Connect(function(pemain)
	halamanAktif[pemain] = nil
	lastKeywordPerPlayer[pemain] = nil
	bufferGabungan[pemain] = nil
end)

-- =============================================================================
-- 🏷️ PENANDA VERSI
-- =============================================================================
local VERSI_AMBILKATALOG = "r23"


print("[AmbilKatalog Server] VERSI " .. VERSI_AMBILKATALOG
	.. " siap — bundle + aset dicari sekaligus, Tipe ditentukan per item"
	.. ", Make Up memakai aliran kata kunci, mode kreator (Recently Created) aktif")
