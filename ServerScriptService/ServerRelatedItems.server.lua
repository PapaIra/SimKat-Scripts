-- =============================================================================
-- 🔗 SERVER RELATED ITEMS — RELATED & RECOMMENDED UNTUK PANEL SEE ITEMS (v9.1)
--    Script di ServerScriptService
-- =============================================================================
--
--  TUGAS
--    Menjawab RemoteFunction "RemoteAmbilRelated" dari panel See Items.
--    Balasannya: (daftarRelated, daftarRecommended, pesanGalat)
--
--  ── v9.1 ────────────────────────────────────────────────────────────────────
--  GetProductInfo untuk sebagian Bundle tidak memberi Creator (log: "Kreator
--  dari API: 0 nil nil" → Related kosong). Cadangannya sekarang
--  AvatarEditorService:GetItemDetailsAsync (CreatorTargetId/Name/Type), lalu
--  CreatorTargetId dari data kartu sebagai cadangan terakhir (hanya ID).
--
--  ── CATATAN PERUBAHAN v9 (item BUNDLE) ──────────────────────────────────────
--
--  0. 🔴 Item Bundle datang dengan Aset = nil (Bundle tidak punya AssetType),
--     sehingga balasannya selalu "Enum tidak dikenal: nil" dan Related /
--     Recommended kosong. Sekarang jenis item ditentukan oleh tentukanJenis():
--     Aset → JenisBundle → tanya Roblox (BundleType / AssetTypeId, di-cache).
--     getAssetEnum() mendahulukan Enum.BundleType untuk Bundle — nama
--     "DynamicHead" ada di KEDUA enum, jadi tanpa petunjuk Tipe hasilnya salah.
--     formatItem() untuk Bundle mengisi JenisBundle (bukan Aset = "Item").
--
--  ── CATATAN PERUBAHAN v7 (Tugas 8-11-26, Tahap 1) ──────────────────────────
--
--  1. 🆕 RELATED = SATU MODEL, BUKAN SEKADAR SATU KREATOR.
--     Acuan yang diminta: pengelompokan rapi seperti
--         Cute Anime Girl Hair w/ Moon Clips (White&Black)  ← yang dilihat
--         Cute Anime Girl Hair w/ Moon Clips (Beige)
--         Cute Anime Girl Hair w/ Moon Clips (White&Blue)   …
--     Jadi Related disaring dengan NAMA DASAR:
--       Tier 1 : nama tanpa isi tanda kurung, tanda baca dirapikan
--                ("... w/Moon Clips" dan "... w/ Moon Clips" dianggap sama).
--       Tier 2 : kalau Tier 1 belum cukup, kata warna/ukuran dibuang dulu
--                ("... (Black)" vs "... (White)" tetap satu kelompok), tetapi
--                kata model ("short", "long", "wolfcut", "ponytail", …) TIDAK
--                pernah dibuang — model berbeda tidak ikut tercampur.
--     Kedua tier tetap dibatasi KREATOR SAMA dan JENIS ASET SAMA.
--
--  2. 🆕 RECOMMENDED SELALU BERBEDA DARI RELATED.
--     Dulu Recommended diawali dengan menyalin seluruh isi Related sehingga
--     kedua baris identik. Sekarang Recommended dibangun dari daftar kreator
--     TANPA item yang sudah tampil di Related, baru ditambah kata kunci kalau
--     masih kurang dari 12.
--
--  3. 🆕 PENCARIAN MODEL LEBIH TAJAM.
--     Related memakai pencarian kreator + kata kunci model (mis. "moon clips").
--     Pencarian tambahan hanya dijalankan kalau daftar kreator belum
--     menemukan cukup varian — hemat kuota SearchCatalogAsync.
--
--  ── CATATAN PERBAIKAN v6 (tetap berlaku) ───────────────────────────────────
--
--  4. 🔴 `params.Limit = 12` membuat SearchCatalogAsync SELALU membalas
--     HTTP 400. Limit hanya menerima 10, 28, 30, 60, atau 120. Sekarang 120,
--     lalu dipotong ke 12 di sisi pemanggil.
--
--  5. 🔴 Kreator grup tidak terbaca lewat CreatorId + Group (selalu 0 item) —
--     grup harus dicari lewat CreatorName. Catatan: `info.Creator.CreatorType`
--     dari GetProductInfo datang sebagai STRING, bukan EnumItem.
--
--  6. 🔴 Kata kunci dulu diambil dengan `string.split(nama, " ")` sehingga
--     tanda baca ikut terbawa ("(Black)" → kueri "(Black) Wolfcut").
--
--  ── CATATAN LAMA ───────────────────────────────────────────────────────────
--    - Kreator selalu di-resolve di server (MarketplaceService:GetProductInfo),
--      tidak pernah dipercaya dari client.
--    - Ada gerbang jeda antar pencarian supaya kuota SearchCatalogAsync aman.
-- =============================================================================

local ReplicatedStorage   = game:GetService("ReplicatedStorage")
local AvatarEditorService = game:GetService("AvatarEditorService")
local MarketplaceService  = game:GetService("MarketplaceService")
local AssetService        = game:GetService("AssetService")

local RemoteAmbilRelated = ReplicatedStorage:WaitForChild("RemoteAmbilRelated")

-- =============================================================================
-- ⚙️ KONSTANTA
-- =============================================================================
-- Limit HANYA boleh 10, 28, 30, 60, atau 120. Nilai lain → HTTP 400.
local BATAS_PENCARIAN = 120
-- 12 item = 2 baris x 6 kolom (mengikuti UIGridLayout FillDirectionMaxCells=6)
local MAKS_ITEM = 12

local JEDA_MINIMAL = 0.8
local terakhirCari = 0

local function jedaPencarian()
	local selisih = os.clock() - terakhirCari
	if selisih < JEDA_MINIMAL then task.wait(JEDA_MINIMAL - selisih) end
	terakhirCari = os.clock()
end

-- =============================================================================
-- 🔎 ENUM ASET
-- =============================================================================
-- Untuk Bundle: HANYA Enum.BundleType (nama "DynamicHead" ada di kedua enum).
local function getAssetEnum(asetString, tipe)
	if not asetString or asetString == "" then return nil, nil end
	local function coba(enumTipe)
		local ok, val = pcall(function() return enumTipe[asetString] end)
		if ok and val then return val end
		return nil
	end
	if tipe == "Bundle" then
		local v = coba(Enum.BundleType)
		if v then return v, "bundle" end
		return nil, nil
	end
	local v = coba(Enum.AvatarAssetType)
	if v then return v, "asset" end
	v = coba(Enum.BundleType)
	if v then return v, "bundle" end
	return nil, nil
end

-- =============================================================================
-- 🏷️ JENIS ITEM (nama Enum) — Bundle: BundleType, aset: AssetType
--    Aset → JenisBundle → tanya Roblox (di-cache). Boleh yield.
-- =============================================================================
local cacheJenis = {}

local function namaEnum(nilai)
	if typeof(nilai) == "EnumItem" then return nilai.Name end
	if type(nilai) == "string" and nilai ~= "" then
		return (nilai:gsub("^Enum%.%w+%.", ""))
	end
	return nil
end

local function tentukanJenis(item)
	local adaBundle = (item.Tipe == "Bundle")
	if not adaBundle and item.Aset and item.Aset ~= "" and item.Aset ~= "Item" then
		return item.Aset
	end
	if adaBundle and item.JenisBundle and item.JenisBundle ~= "" then
		return item.JenisBundle
	end
	if not item.Id then return nil end

	local kunci = (adaBundle and "B" or "A") .. tostring(item.Id)
	if cacheJenis[kunci] then return cacheJenis[kunci] end

	local nama = nil
	if adaBundle then
		local ok, det = pcall(function() return AssetService:GetBundleDetailsAsync(item.Id) end)
		if ok and det then nama = namaEnum(det.BundleType) end
	else
		local ok, info = pcall(function()
			return MarketplaceService:GetProductInfo(item.Id, Enum.InfoType.Asset)
		end)
		local idTipe = ok and info and tonumber(info.AssetTypeId)
		if idTipe then
			for _, e in ipairs(Enum.AvatarAssetType:GetEnumItems()) do
				if e.Value == idTipe then nama = e.Name; break end
			end
		end
	end

	if nama then cacheJenis[kunci] = nama end
	return nama
end

-- =============================================================================
-- 🧠 PERBENDAHARAAN KATA
-- =============================================================================

-- Kata sambung / kata yang tidak membawa arti model.
local KATA_ABAIKAN = {
	["the"]=true,["a"]=true,["an"]=true,["with"]=true,["and"]=true,["for"]=true,
	["of"]=true,["in"]=true,["on"]=true,["by"]=true,["w"]=true,["no"]=true,
	["accessory"]=true,["item"]=true,
}

-- Kata warna / ukuran / variasi. Dibuang HANYA saat mencocokkan model
-- (Tier 2), supaya "(Black)" dan "(White)" bisa satu kelompok.
-- SENGAJA tidak memuat "short", "long", "male", "female", "boy", "girl":
-- kata-kata itu penanda MODEL, bukan varian — ikut dibuang berarti rambut
-- pendek bisa tercampur rambut panjang, dan itu justru yang dilarang.
local KATA_VARIASI = {
	["black"]=true,["white"]=true,["red"]=true,["blue"]=true,["green"]=true,
	["yellow"]=true,["pink"]=true,["purple"]=true,["orange"]=true,["brown"]=true,
	["gray"]=true,["grey"]=true,["silver"]=true,["gold"]=true,["golden"]=true,
	["cyan"]=true,["teal"]=true,["mint"]=true,["lavender"]=true,["peach"]=true,
	["cream"]=true,["ivory"]=true,["rose"]=true,["magenta"]=true,
	["turquoise"]=true,["navy"]=true,["maroon"]=true,["olive"]=true,
	["coral"]=true,["aqua"]=true,["blonde"]=true,["blond"]=true,["beige"]=true,
	["milktea"]=true,["milky"]=true,["chocolate"]=true,["caramel"]=true,
	["ginger"]=true,["ash"]=true,["charcoal"]=true,["ebony"]=true,
	["platinum"]=true,["honey"]=true,["copper"]=true,["violet"]=true,
	["indigo"]=true,["lime"]=true,["emerald"]=true,["ruby"]=true,
	["sapphire"]=true,["pearl"]=true,["tan"]=true,["khaki"]=true,
	["mustard"]=true,["dark"]=true,["light"]=true,["pastel"]=true,
	["neon"]=true,["ombre"]=true,["rainbow"]=true,["multicolor"]=true,
	["colorful"]=true,["colourful"]=true,["matte"]=true,["glossy"]=true,
}

-- =============================================================================
-- 🔤 NAMA DASAR & DASAR MODEL
-- =============================================================================

-- Normalisasi ringan: huruf kecil, buang isi tanda kurung, rapikan tanda baca
-- dan spasi di sekitar "/", "&", "-".
--   "Cute Anime Girl Hair w/ Moon Clips (White&Black)"
--   "Cute Anime Girl Hair w/Moon Clips (Beige)"
-- keduanya menjadi "cute anime girl hair w/moon clips".
local function normalisasi(teks)
	local t = string.lower(teks or "")
	t = t:gsub("%b()", " ")          -- buang "(White&Black)"
	t = t:gsub("%b[]", " ")          -- buang "[Rare]" kalau ada
	t = t:gsub("[^%w%s/&%-]", " ")   -- sisa tanda baca → spasi
	t = t:gsub("%s*([/&%-])%s*", "%1")
	t = t:gsub("%s+", " ")
	t = t:gsub("^%s+", ""):gsub("%s+$", "")
	return t
end

-- Nama dasar = kunci Tier 1.
local function namaDasar(nama)
	return normalisasi(nama)
end

-- Dasar model = nama dasar tanpa kata warna/ukuran → kunci Tier 2.
-- Mengembalikan "" kalau hasilnya terlalu pendek (tidak cukup yakin).
local function dasarModel(nama)
	local kata = {}
	for potong in string.gmatch(normalisasi(nama), "[^%s]+") do
		for bagian in string.gmatch(potong, "[%w]+") do
			if not KATA_VARIASI[bagian] and not KATA_ABAIKAN[bagian]
				and not tonumber(bagian) then
				table.insert(kata, bagian)
			end
		end
	end
	if #kata < 2 then return "" end
	return table.concat(kata, " ")
end

-- =============================================================================
-- 🔑 KATA KUNCI MODEL (untuk pencarian tajam di Related)
--    Diambil dari nama DASAR, bukan nama mentah, supaya variasi warna di dalam
--    tanda kurung tidak ikut mempersempit pencarian.
-- =============================================================================
local function kataKunciModel(nama)
	local kata = {}
	for potong in string.gmatch(namaDasar(nama), "[^%s]+") do
		for bagian in string.gmatch(potong, "[%w]+") do
			if #bagian >= 3 and not KATA_ABAIKAN[bagian]
				and not KATA_VARIASI[bagian] and not tonumber(bagian) then
				table.insert(kata, bagian)
			end
		end
	end
	-- 🆕 v8 — JANGAN dipotong 5 kata lagi. Hasil uji 8-11-26 di Studio:
	--    kreator "cosmicfall" + HairAccessory, dihitung yang nama dasarnya sama
	--      "cute anime girl hair moon"       → hanya  3 varian dari 120 hasil
	--      "cute anime girl hair moon clips" →      58 varian dari 120 hasil
	--      "moon clips"                      →      42 varian dari 120 hasil
	--    Justru kata yang LEBIH LENGKAP membuat peringkat Relevance jauh lebih
	--    tajam. Karena itu batasnya dinaikkan ke 8 kata.
	local ambil = {}
	for i = 1, math.min(#kata, 8) do ambil[i] = kata[i] end
	if #ambil == 0 then return nil end
	return table.concat(ambil, " ")
end

-- =============================================================================
-- 🔑 KATA KUNCI INTI MODEL (cadangan kedua)
--    Ambil 2 kata TERAKHIR yang khas dari nama dasar, mis. "moon clips".
--    Dipakai kalau pencarian lengkap di atas belum mengumpulkan cukup varian.
-- =============================================================================
local function kataKunciInti(nama)
	local kata = {}
	for potong in string.gmatch(namaDasar(nama), "[^%s]+") do
		for bagian in string.gmatch(potong, "[%w]+") do
			if #bagian >= 4 and not KATA_ABAIKAN[bagian]
				and not KATA_VARIASI[bagian] and not tonumber(bagian) then
				table.insert(kata, bagian)
			end
		end
	end
	if #kata < 2 then return nil end
	local n = #kata
	return kata[n - 1] .. " " .. kata[n]
end

-- Kata kunci cadangan untuk Recommended (dari nama mentah, seperti v6).
local function ambilKeyword(nama)
	if not nama or nama == "" then return nil end
	local kandidat = {}
	for kata in string.gmatch(nama, "[%w]+") do
		local lower = string.lower(kata)
		if #kata >= 3 and not tonumber(kata) and not KATA_ABAIKAN[lower] then
			table.insert(kandidat, kata)
		end
	end
	table.sort(kandidat, function(a, b) return #a > #b end)
	if #kandidat >= 2 then return kandidat[1] .. " " .. kandidat[2]
	elseif #kandidat == 1 then return kandidat[1] end
	return nil
end

-- =============================================================================
-- 🔎 PENCARIAN KATALOG
--    filterParams:
--      keyword      = string (opsional) → mode kata kunci
--      creatorId    = number  (kreator perorangan)
--      creatorName  = string  (kreator grup — CreatorId + Group selalu 0)
--      creatorType  = "user" | "group"
--      enumValue    = EnumItem
--      enumType     = "asset" | "bundle"
-- =============================================================================
local function cariDiKatalog(filterParams)
	local params = CatalogSearchParams.new()
	params.CategoryFilter = Enum.CatalogCategoryFilter.None
	params.IncludeOffSale = false
	params.Limit = BATAS_PENCARIAN
	params.BundleTypes = {}
	params.AssetTypes = {}

	-- Urutan "paling relevan" dipakai untuk kedua mode. Khusus pencarian
	-- kreator, urutan "terbaru" didominasi unggahan musiman bernama sama
	-- (contoh nyata: 12 item pertama semuanya bernama "Christmas") sehingga
	-- baris Related terlihat rusak walau datanya benar.
	params.SortType = Enum.CatalogSortType.Relevance
	if filterParams.keyword and filterParams.keyword ~= "" then
		params.SearchKeyword = filterParams.keyword
	end

	if filterParams.creatorName and filterParams.creatorName ~= "" then
		params.CreatorName = filterParams.creatorName
		local ct = (filterParams.creatorType == "group")
			and Enum.CreatorTypeFilter.Group
			or Enum.CreatorTypeFilter.User
		pcall(function() params.CreatorType = ct end)
	elseif filterParams.creatorId and filterParams.creatorId > 0 then
		params.CreatorId = filterParams.creatorId
		pcall(function() params.CreatorType = Enum.CreatorTypeFilter.User end)
	end

	if filterParams.enumValue then
		if filterParams.enumType == "asset" then
			params.AssetTypes = { filterParams.enumValue }
		else
			params.BundleTypes = { filterParams.enumValue }
		end
	end

	local pesanTerakhir = ""
	for attempt = 1, 3 do
		jedaPencarian()
		print(string.format("[ServerRelated] ▶ SEARCH %d | Kreator:%s/%s | Kw:%s | Enum:%s",
			attempt, tostring(filterParams.creatorId), tostring(filterParams.creatorName),
			tostring(filterParams.keyword), tostring(filterParams.enumValue)))
		local ok, halaman = pcall(function() return AvatarEditorService:SearchCatalogAsync(params) end)
		if ok and halaman then
			local items = halaman:GetCurrentPage()
			print("[ServerRelated] ✓", #items, "item")
			return items, nil
		else
			pesanTerakhir = tostring(halaman)
			warn("[ServerRelated] ⚠️ Attempt", attempt, "gagal:", pesanTerakhir)
			task.wait(1.5)
		end
	end
	return {}, pesanTerakhir
end

-- =============================================================================
-- 📦 FORMAT ITEM
-- =============================================================================
local function formatItem(item)
	local tipe, asetName, jenisBundle = "Asset", "Item", nil
	pcall(function()
		if item.ItemType and string.find(tostring(item.ItemType), "Bundle") then tipe = "Bundle" end
	end)
	if tipe == "Bundle" then
		-- Bundle tidak punya AssetType. Jenisnya BundleType (bisa nil di sini;
		-- SeeItems / handler di bawah akan menanyakannya ke Roblox saat dibuka).
		asetName = nil
		pcall(function() jenisBundle = namaEnum(item.BundleType) end)
	else
		pcall(function()
			if item.AssetType then
				asetName = tostring(item.AssetType):gsub("Enum.AvatarAssetType.",""):gsub("Enum.BundleType.","")
			end
		end)
	end
	return { Id=item.Id, Nama=item.Name, Harga=item.Price or 0, Tipe=tipe, Aset=asetName,
		JenisBundle=jenisBundle, Kreator=item.CreatorTargetId or 0 }
end

-- =============================================================================
-- 🧑‍🎨 RESOLUSI KREATOR (server-side, jangan percaya client)
--    Mengembalikan: creatorId, creatorName, creatorType ("user"/"group")
-- =============================================================================
local function jenisKreatorDari(nilai)
	local teks = (typeof(nilai) == "EnumItem") and nilai.Name or tostring(nilai)
	if string.find(string.lower(teks), "group", 1, true) then return "group" end
	return "user"
end

local function ambilKreatorItem(itemId, tipe)
	local infoType = (tipe == "Bundle") and Enum.InfoType.Bundle or Enum.InfoType.Asset

	-- 1) GetProductInfo
	local ok, info = pcall(function() return MarketplaceService:GetProductInfo(itemId, infoType) end)
	if ok and info and type(info.Creator) == "table" and (tonumber(info.Creator.Id) or 0) > 0 then
		return tonumber(info.Creator.Id), info.Creator.Name, jenisKreatorDari(info.Creator.CreatorType)
	end
	print("[ServerRelated] GetProductInfo tanpa Creator:", itemId, "-", ok and "Creator kosong" or tostring(info))

	-- 2) GetItemDetailsAsync (CreatorTargetId / CreatorName / CreatorType)
	local jenisItem = (tipe == "Bundle") and Enum.AvatarItemType.Bundle or Enum.AvatarItemType.Asset
	local ok2, det = pcall(function() return AvatarEditorService:GetItemDetailsAsync(itemId, jenisItem) end)
	if ok2 and det and (tonumber(det.CreatorTargetId) or 0) > 0 then
		return tonumber(det.CreatorTargetId), det.CreatorName, jenisKreatorDari(det.CreatorType)
	end
	print("[ServerRelated] GetItemDetailsAsync tanpa kreator:", itemId, "-", ok2 and "kosong" or tostring(det))

	return 0, nil, nil
end

-- =============================================================================
-- 🔗 PEMBAWA UTAMA
-- =============================================================================
RemoteAmbilRelated.OnServerInvoke = function(player, itemUtama)
	if not itemUtama then return {}, {}, "Item nil" end
	print("[ServerRelated] ===== Item:", itemUtama.Nama, "| Aset:", itemUtama.Aset)

	local jenisItem = tentukanJenis(itemUtama)
	local enumValue, enumType = getAssetEnum(jenisItem, itemUtama.Tipe)
	if not enumValue then
		return {}, {}, "Enum tidak dikenal: " .. tostring(jenisItem) .. " (Tipe: " .. tostring(itemUtama.Tipe) .. ")"
	end
	print("[ServerRelated] Jenis:", jenisItem, "|", enumType)

	-- Kreator di-resolve di server
	local creatorId, creatorName, creatorType = 0, nil, nil
	if itemUtama.Id then
		creatorId, creatorName, creatorType = ambilKreatorItem(itemUtama.Id, itemUtama.Tipe)
		if (creatorId or 0) <= 0 and tonumber(itemUtama.Kreator) and tonumber(itemUtama.Kreator) > 0 then
			creatorId, creatorType = tonumber(itemUtama.Kreator), "user" -- cadangan terakhir (tanpa nama)
			print("[ServerRelated] Kreator dari data kartu:", creatorId)
		end
		print("[ServerRelated] Kreator dari API:", creatorId, tostring(creatorName), tostring(creatorType))
	end

	-- Parameter kreator: ID untuk perorangan, NAMA untuk grup
	local adaKreator = false
	local paramKreator = { enumValue = enumValue, enumType = enumType }
	if creatorType == "group" and creatorName and creatorName ~= "" then
		paramKreator.creatorName = creatorName
		paramKreator.creatorType = "group"
		adaKreator = true
	elseif creatorId > 0 then
		paramKreator.creatorId = creatorId
		adaKreator = true
	end

	-- Item yang sedang dilihat tidak boleh muncul lagi
	local terpakai = {}
	if itemUtama.Id then terpakai[tostring(itemUtama.Id)] = true end

	local dasarUtama = namaDasar(itemUtama.Nama)
	local modelUtama = dasarModel(itemUtama.Nama)
	print("[ServerRelated] Dasar:", dasarUtama, "| Model:", modelUtama)

	-- =====================================================================
	-- 0. AMBIL DAFTAR KREATOR (dipakai Related DAN Recommended)
	-- =====================================================================
	local itemsKreator = {}
	if adaKreator then
		itemsKreator = cariDiKatalog(paramKreator)
	else
		print("[ServerRelated] ⚠️ Kreator tidak tersedia, Related & Recommended kreator dilewati.")
	end

	-- =====================================================================
	-- 1. RELATED — SATU MODEL, KREATOR SAMA, MAKSIMAL 12
	-- =====================================================================
	local related   = {}
	local idRelated = {}
	local kandidatTier1, kandidatTier2 = {}, {}

	local sudahKandidat = {}

	local function kelompokkan(items)
		for _, item in ipairs(items) do
			local kunci = tostring(item.Id)
			if not terpakai[kunci] and not sudahKandidat[kunci] then
				local dasar = namaDasar(item.Name)
				if dasar == dasarUtama then
					sudahKandidat[kunci] = true
					table.insert(kandidatTier1, item)
				elseif modelUtama ~= "" and dasarModel(item.Name) == modelUtama then
					sudahKandidat[kunci] = true
					table.insert(kandidatTier2, item)
				end
			end
		end
	end

	kelompokkan(itemsKreator)

	-- 🆕 v8 — Kalau daftar kreator belum menemukan varian yang cukup, cari lagi
	-- dengan kata kunci model. Dua keyword dicoba berurutan: yang lengkap dulu,
	-- baru yang inti (2 kata terakhir). Berhenti begitu varian sudah cukup.
	if adaKreator then
		local kwLengkap = kataKunciModel(itemUtama.Nama)
		local kwInti    = kataKunciInti(itemUtama.Nama)
		local sudahDicoba = {}

		for _, kw in ipairs({ kwLengkap, kwInti }) do
			if #kandidatTier1 + #kandidatTier2 >= MAKS_ITEM then break end
			if kw and kw ~= "" and not sudahDicoba[kw] then
				sudahDicoba[kw] = true
				print("[ServerRelated] Cari tambahan model:", kw)
				kelompokkan(cariDiKatalog({
					enumValue = enumValue, enumType = enumType, keyword = kw,
					creatorId = paramKreator.creatorId,
					creatorName = paramKreator.creatorName,
					creatorType = paramKreator.creatorType,
				}))
			end
		end
	end

	-- Tier 1 dulu (nama dasar persis sama), baru Tier 2 (warna divariasikan).
	-- 🆕 v8 — Di dalam satu tier, utamakan nama yang BERBEDA dulu supaya baris
	-- Related menampilkan variasi warna, bukan 4 item warna sama berturut-turut.
	-- Kalau variasi uniknya belum sampai 12, sisanya baru diisi nama kembar.
	local namaTerpakai = {}
	local kembar = {}

	local function masukkan(daftar, izinkanKembar)
		for _, item in ipairs(daftar) do
			if #related >= MAKS_ITEM then return end
			local kunci = tostring(item.Id)
			if not idRelated[kunci] and not terpakai[kunci] then
				local nama = normalisasi(item.Name)
				if izinkanKembar or not namaTerpakai[nama] then
					namaTerpakai[nama] = true
					idRelated[kunci] = true
					table.insert(related, formatItem(item))
				else
					table.insert(kembar, item)
				end
			end
		end
	end
	masukkan(kandidatTier1)
	if #related < MAKS_ITEM then masukkan(kandidatTier2) end
	if #related < MAKS_ITEM then masukkan(kembar, true) end

	-- =====================================================================
	-- 2. RECOMMENDED — SELALU BERBEDA DARI RELATED (MAKSIMAL 12)
	--    Kreator yang sama dulu, TANPA item yang sudah tampil di Related.
	-- =====================================================================
	local recommended = {}
	local function masukkanRekomendasi(items)
		for _, item in ipairs(items) do
			if #recommended >= MAKS_ITEM then return end
			local kunci = tostring(item.Id)
			if not terpakai[kunci] and not idRelated[kunci] then
				terpakai[kunci] = true
				table.insert(recommended, formatItem(item))
			end
		end
	end

	masukkanRekomendasi(itemsKreator)

	if #recommended < MAKS_ITEM then
		local keyword = ambilKeyword(itemUtama.Nama)
		print("[ServerRelated] Keyword cadangan:", tostring(keyword))
		if keyword then
			local items, err = cariDiKatalog({
				keyword = keyword, enumValue = enumValue, enumType = enumType,
			})
			if err then warn("[ServerRelated] Rec err:", err) end
			masukkanRekomendasi(items)
		end
	end

	print("[ServerRelated] ✅ Related:", #related, "| Rec:", #recommended)
	return related, recommended, nil
end

print("✅ ServerRelatedItems (v9.1) siap.")