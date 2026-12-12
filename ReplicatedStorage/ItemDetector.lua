-- =============================================================================
-- 🔍 ITEM DETECTOR — SEMUA ITEM DARI KARAKTER (V2)
--    ModuleScript di ReplicatedStorage
--
--    Port 1:1 dari ItemDetector r19 dengan adaptasi V2:
--      • Log via ClientLogger (fallback warn kalau belum init)
--      • API PUBLIK IDENTIK dengan V1
-- =============================================================================
--
--  PERUBAHAN r20 (perbaikan panel aktif — lihat catatan di
--  deteksiAksesoriKarakter):
--    1. Entri PALSU "snapshot kepala" (itemId "karakter_*", harga 0,
--       thumbnail AvatarHeadShot) tidak dibuat lagi.
--    2. Aksesori yang sama tidak lagi terdaftar dua kali.
--
--  PERUBAHAN r20b (penyebab utama "snapshot bagian tubuh" di panel):
--    3. ID aset aksesori tidak lagi dibaca mentah dari MeshId. Handle
--       sebuah Accessory adalah MeshPart yang MeshId-nya menunjuk ke aset
--       MESH (AssetTypeId 4, mis. "RenderMesh"), BUKAN ke aset aksesori.
--       Akibatnya panel menampilkan mesh bagian tubuh dengan harga 0
--       sebagai ganti properti asli pemain.
--       → idAksesoriSah() menyaring kandidat: hanya AssetTypeId aksesori
--         (Hat/Hair/Face/Neck/Shoulder/Front/Back/Waist) yang diterima.
--    4. Daftar aksesori deskripsi (GetAccessories(true)) dicoba LEBIH DULU
--       daripada objek fisik, karena itulah sumber ID aset yang sah.
-- =============================================================================
--
--  CATATAN PORTING
--    Perilaku PERSIS sama dengan r19. Semua logika dipertahankan:
--      • opsi.hanyaFisik (r19)
--      • pakaian klasik dari deskripsi (r15)
--      • nama tipe aksesori seragam (r13)
--      • deteksiBodyPart / deteksiAksesoriKarakter / deteksiPakaianFisik
--      • alamatGambar / dapatkanInfoItem dengan cache
-- =============================================================================

local MarketplaceService = game:GetService("MarketplaceService")
local Players           = game:GetService("Players")

local ItemDetector = {}
local cacheInfo = {}

-- =============================================================================
-- 🔗 DEPENDENSI (opsional)
-- =============================================================================
local ClientLogger = nil

function ItemDetector.init(deps)
	deps = deps or {}
	ClientLogger = deps.ClientLogger
	if ClientLogger then
		ClientLogger.info("ItemDetector", "Diinisialisasi")
	end
	return true
end

local function logWarn(...)
	if ClientLogger then
		ClientLogger.warn("ItemDetector", ...)
	else
		warn("[ItemDetector]", ...)
	end
end

-- =============================================================================
-- 📋 FORMAT ITEM
-- =============================================================================
local function formatItem(itemId, nama, harga, gambar, kategori, tipe, sumber, extra)
	local item = {
		itemId   = itemId,
		nama     = nama or "Item",
		harga    = harga or 0,
		gambar   = gambar or "",
		kategori = kategori or "Body",
		tipe     = tipe or "Asset",
		sumber   = sumber or "Bawaan",
	}
	if extra then
		for k, v in pairs(extra) do
			item[k] = v
		end
	end
	return item
end

-- =============================================================================
-- 🏷️ NAMA TIPE AKSESORI (SERAGAM)
-- =============================================================================
local function namaTipe(raw)
	if raw == nil then return nil end
	if typeof(raw) == "EnumItem" then
		local nama = raw.Name
		if nama == "Unknown" then return nil end
		return nama
	end
	local teks = tostring(raw)
	return (teks:gsub("^Enum%.AccessoryType%.", ""))
end
ItemDetector.namaTipe = namaTipe

-- =============================================================================
-- 🖼️ ALAMAT GAMBAR
-- =============================================================================
function ItemDetector.alamatGambar(itemId, tipe)
	itemId = tonumber(itemId) or 0
	tipe = tipe or "Asset"

	if tipe == "Bundle" or tipe == "BundleOutfit" then
		return string.format("rbxthumb://type=BundleThumbnail&id=%d&w=420&h=420", itemId)
	elseif tipe == "AvatarHeadShot" then
		return string.format("rbxthumb://type=AvatarHeadShot&id=%d&w=150&h=150", itemId)
	elseif tipe == "Avatar" then
		return string.format("rbxthumb://type=Avatar&id=%d&w=420&h=420", itemId)
	else
		return string.format("rbxthumb://type=Asset&id=%d&w=420&h=420", itemId)
	end
end

-- =============================================================================
-- 📛 INFO ITEM (dengan cache)
-- =============================================================================
function ItemDetector.dapatkanInfoItem(itemId, tipe)
	if not itemId then return nil end
	itemId = tonumber(itemId)
	if not itemId or itemId <= 0 then return nil end
	tipe = tipe or "Asset"

	local cacheKey = tipe .. "_" .. itemId
	if cacheInfo[cacheKey] then
		return cacheInfo[cacheKey]
	end

	local infoType = (tipe == "Bundle") and Enum.InfoType.Bundle or Enum.InfoType.Asset

	local sukses, info = pcall(function()
		return MarketplaceService:GetProductInfo(itemId, infoType)
	end)

	if sukses and info then
		local data = {
			nama = info.Name or "Unknown Item",
			harga = info.PriceInRobux or 0,
			gambar = ItemDetector.alamatGambar(itemId, tipe),
			isOffsale = (info.IsForSale == false),
			assetTypeId = info.AssetTypeId,
		}
		cacheInfo[cacheKey] = data
		return data
	end

	return nil
end

-- =============================================================================
-- 🏷️ SLOT OBJEK FISIK
-- =============================================================================
function ItemDetector.slotObjekFisik(objek)
	if objek:IsA("Accessory") then
		local handle = objek:FindFirstChild("Handle")
		local att = handle and handle:FindFirstChildOfClass("Attachment")
		if att then
			return "acc:" .. att.Name
		end
		local tipe = namaTipe(objek.AccessoryType)
		if tipe then
			return "acc:" .. tipe
		end
		return "acc:" .. objek.Name
	elseif objek:IsA("Shirt") then
		return "cloth:Shirt"
	elseif objek:IsA("Pants") then
		return "cloth:Pants"
	elseif objek:IsA("ShirtGraphic") then
		return "cloth:ShirtGraphic"
	end
	return nil
end

-- =============================================================================
-- 📋 DAFTAR SLOT
-- =============================================================================
local LIST_SLOT = {
	{ prop = "Shirt",             kat = "Kotak_Clothing",    nama = "Shirt",          slot = "Shirt",         slotKunci = "cloth:Shirt" },
	{ prop = "Pants",             kat = "Kotak_Clothing",    nama = "Pants",          slot = "Pants",         slotKunci = "cloth:Pants" },
	{ prop = "GraphicTShirt",     kat = "Kotak_Clothing",    nama = "T-Shirt",        slot = "ShirtGraphic",  slotKunci = "cloth:ShirtGraphic" },

	{ prop = "HairAccessory",     kat = "Kotak_Hair",        nama = "Hair",           accType = "Hair" },
	{ prop = "HatAccessory",      kat = "Kotak_Accessories", nama = "Hat",            accType = "Hat" },
	{ prop = "FaceAccessory",     kat = "Kotak_Faces",       nama = "Face Accessory", accType = "Face" },
	-- Catatan: EyebrowAccessory / EyelashAccessory TIDAK dideteksi dari
	-- deskripsi, karena HumanoidDescription build ini tidak punya kedua
	-- properti itu (diuji: "not a valid member"). Bulu mata & alis terpasang
	-- sebagai Accessory fisik, jadi terbaca lewat deteksiAksesoriKarakter.
	{ prop = "NeckAccessory",     kat = "Kotak_Accessories", nama = "Neck",           accType = "Neck" },
	{ prop = "ShouldersAccessory",kat = "Kotak_Accessories", nama = "Shoulder",       accType = "Shoulder" },
	{ prop = "FrontAccessory",    kat = "Kotak_Accessories", nama = "Front",          accType = "Front" },
	{ prop = "BackAccessory",     kat = "Kotak_Accessories", nama = "Back",           accType = "Back" },
	{ prop = "WaistAccessory",    kat = "Kotak_Accessories", nama = "Waist",          accType = "Waist" },

	{ prop = "Face",              kat = "Kotak_Faces",       nama = "Face",           slot = "Face",          slotKunci = "desc:Face" },
}

local LIST_BODY_PART = {
	{ prop = "Head",     nama = "Head" },
	{ prop = "Torso",    nama = "Torso" },
	{ prop = "LeftArm",  nama = "Left Arm" },
	{ prop = "RightArm", nama = "Right Arm" },
	{ prop = "LeftLeg",  nama = "Left Leg" },
	{ prop = "RightLeg", nama = "Right Leg" },
}

-- =============================================================================
-- 🔧 AMBIL PROPERTI DENGAN AMAN
-- =============================================================================
local function ambilProp(desc, nama)
	-- 🛡️ desc BISA nil.
	--    Sejak cadangan avatar Roblox dicabut, deskripsi bisa benar-benar nil
	--    (mis. karakter belum selesai dimuat, atau sengaja tidak terbaca).
	--    Tanpa penjagaan ini, desc[nama] melempar
	--    "attempt to index nil with 'Pants'" — dan pcall tidak menolong karena
	--    nilainya sudah nil SEBELUM dipanggil.
	if desc == nil then return nil end

	local sukses, nilai = pcall(function()
		return desc[nama]
	end)
	if sukses then return nilai end
	return nil
end

-- =============================================================================
-- 🔧 TERIMA DUA BENTUK ARGUMEN
-- =============================================================================
local function keDeskripsi(arg1, player)
	if typeof(arg1) == "Instance" and arg1:IsA("HumanoidDescription") then
		return arg1
	end

	local karakter = arg1
	local humanoid = karakter and karakter:FindFirstChildOfClass("Humanoid")
	if humanoid then
		local sukses, d = pcall(function()
			return humanoid:GetAppliedDescription()
		end)
		if sukses and d then return d end
	end

	-- ⛔ TIDAK ADA cadangan avatar Roblox di sini.
	--
	--    Dulu, kalau deskripsi karakter tidak terbaca, fungsi ini jatuh ke
	--    Players:GetHumanoidDescriptionFromUserId() — deskripsi avatar ASLI.
	--    Akibatnya barang bawaan yang sudah di-Take Off (deskripsi karakter
	--    sudah bersih) DITEMUKAN LAGI lewat jalur cadangan itu, lalu masuk
	--    panel sebagai item basi.
	--
	--    Sumber kebenaran harus KARAKTER YANG SEKARANG, bukan avatar asli.
	return nil
end

-- =============================================================================
-- 📋 DETEKSI DARI HUMANOIDDESCRIPTION
-- =============================================================================
function ItemDetector.deteksiDariDescription(arg1, player)
	local hasil = {}
	local desc = keDeskripsi(arg1, player)
	if not desc then return hasil end

	for _, slotData in ipairs(LIST_SLOT) do
		local nilaiProp = ambilProp(desc, slotData.prop)
		if nilaiProp and nilaiProp ~= "" and nilaiProp ~= 0 then
			local idStrings = string.split(tostring(nilaiProp), ",")
			for _, rawId in ipairs(idStrings) do
				local idAngka = tonumber(rawId)
				if idAngka and idAngka > 0 then
					local infoAPI = ItemDetector.dapatkanInfoItem(idAngka, "Asset")
					local namaFinal = infoAPI and infoAPI.nama
						or (slotData.nama .. " (ID: " .. idAngka .. ")")

					local tipeAcc = namaTipe(slotData.accType)
					local slotKunci = slotData.slotKunci
						or (tipeAcc and ("acc:" .. tipeAcc))

					local extra = {
						slot = slotData.slot or tipeAcc,
						slotKunci = slotKunci,
						accessoryType = tipeAcc,
						tipeAksesori = tipeAcc ~= nil,
						propertiDesc = slotData.prop,
					}

					table.insert(hasil, formatItem(
						idAngka,
						namaFinal,
						infoAPI and infoAPI.harga or 0,
						ItemDetector.alamatGambar(idAngka, "Asset"),
						slotData.kat,
						"Asset",
						"Bawaan",
						extra
						))
				end
			end
		end
	end

	return hasil
end

-- =============================================================================
-- 🦵 DETEKSI BAGIAN TUBUH
-- =============================================================================
function ItemDetector.deteksiBodyPart(arg1, player)
	local hasil = {}
	local desc = keDeskripsi(arg1, player)
	if not desc then return hasil end

	for _, partData in ipairs(LIST_BODY_PART) do
		local assetId = tonumber(ambilProp(desc, partData.prop))

		if assetId and assetId > 0 then
			local infoAPI = ItemDetector.dapatkanInfoItem(assetId, "Asset")
			local namaItem = infoAPI and infoAPI.nama or (partData.nama .. " Asset")

			table.insert(hasil, formatItem(
				assetId,
				namaItem,
				infoAPI and infoAPI.harga or 0,
				ItemDetector.alamatGambar(assetId, "Asset"),
				"Kotak_Body",
				"BodyPart",
				"Bawaan",
				{
					slot = partData.prop,
					slotKunci = "desc:" .. partData.prop,
					propertiDesc = partData.prop,
				}
				))
		end
	end

	return hasil
end

-- =============================================================================
-- 🎩 DETEKSI AKSESORI FISIK (cadangan)
--
--  🔧 PERBAIKAN r20 — ENTRI PALSU "SNAPSHOT KEPALA" TIDAK DIBUAT LAGI.
--
--  Gejala yang diperbaiki (panel aktif):
--    Satu item muncul DUA kali — satu dengan nama + harga (entri asli dari
--    deskripsi), satu lagi hanya nama tanpa harga (entri cadangan ini).
--
--  Penyebabnya: kalau MeshId handle tidak menghasilkan ID aset, versi lama
--  membuat entri PALSU dengan
--      itemId  = "karakter_acc:..."      (ID palsu, bukan angka)
--      harga   = 0                       → tampil sebagai "Free"
--      gambar  = AvatarHeadShot pemain   → snapshot kepala karakter
--  Entri palsu itu lolos penyaringan ganda karena slotKunci-nya memakai nama
--  Attachment ("acc:HairAttachment"), sedangkan entri deskripsi memakai nama
--  tipe ("acc:Hair") — jadi keduanya tidak pernah dianggap sama.
--
--  Akibat lanjutannya: Take Off pada entri palsu mengirim ID string ke server.
--  BawaanRemover.hapus() tidak bisa men-`tonumber` ID itu, sehingga aset tidak
--  dicocokkan dan objek fisiknya tidak dititipkan (escrow) untuk Reset —
--  itulah sebabnya "Take Off kepala → Reset → tidak kembali ke bentuk asal".
--
--  Sekarang ID aset diambil dari sumber yang sah (deskripsi lebih dulu,
--  lalu objek fisik yang terbukti aksesori). Kalau tetap tidak ketemu, entri
--  DILEWATI — sama seperti pola deteksiPakaianFisik di bawah. Panel tidak boleh
--  menampilkan mesh/snapshot bagian tubuh sebagai pengganti properti asli.
-- =============================================================================

-- 🔧 Tipe aset yang SAH sebagai aksesori (bukan mesh / model).
--
--  ⚠️ INI KUNCI MASALAHNYA. Handle sebuah Accessory menyimpan MESH id, BUKAN
--  asset id aksesori. Contoh nyata pada karakter uji:
--      Handle [MeshPart] MeshId=rbxassetid://85946660380230
--        → GetProductInfo: AssetTypeId=4  ("RenderMesh")   ← MESH, bukan aksesori
--      asset aksesori sebenarnya = 119532990775153
--        → GetProductInfo: AssetTypeId=41 ("Short Wolfcut & Beret W/ Face (Black)")
--  Karena itu membaca MeshId sebagai itemId membuat panel menampilkan mesh
--  bagian tubuh ("RenderMesh", harga 0) sebagai ganti properti asli pemain —
--  persis gejala "snapshot bagian tubuh karakter" yang dilaporkan.
local TIPE_ASET_AKSESORI = {
	[8]  = true,  -- Hat
	[41] = true,  -- Hair
	[42] = true,  -- Face
	[43] = true,  -- Neck
	[44] = true,  -- Shoulder
	[45] = true,  -- Front
	[46] = true,  -- Back
	[47] = true,  -- Waist
	[64] = true, [65] = true, [66] = true, [67] = true, [68] = true,
	[69] = true, [70] = true, [71] = true, [72] = true, [76] = true, [77] = true,
}

-- 🔧 Terima ID hanya kalau terbukti aset AKSESORI.
local function idAksesoriSah(idAngka)
	idAngka = tonumber(idAngka)
	if not idAngka or idAngka <= 0 then return nil end

	local info = ItemDetector.dapatkanInfoItem(idAngka, "Asset")
	-- Jenis aset tidak bisa dipastikan (mis. jaringan gagal) → terima apa adanya,
	-- supaya aksesori sah tidak ikut hilang hanya karena API tidak menjawab.
	if not info or not info.assetTypeId then return idAngka end
	-- Sudah pasti BUKAN aksesori (mesh/model) → tolak.
	if not TIPE_ASET_AKSESORI[info.assetTypeId] then return nil end
	return idAngka
end

-- 🔧 Peta AccessoryType → daftar AssetId dari HumanoidDescription.
--    Ini sumber ID aset aksesori yang SAH (mis. rambut/topi berlapis bundle).
local function petaAksesoriDariDesc(desc)
	local peta = {}
	if not desc then return peta end

	local sukses, daftar = pcall(function()
		return desc:GetAccessories(true)
	end)
	if not (sukses and type(daftar) == "table") then return peta end

	for _, entri in ipairs(daftar) do
		local tipe = namaTipe(entri.AccessoryType)
		local idAngka = tonumber(entri.AssetId)
		if tipe and idAngka and idAngka > 0 then
			if not peta[tipe] then peta[tipe] = {} end
			table.insert(peta[tipe], idAngka)
		end
	end
	return peta
end

-- 🔧 ID aset dari objek fisik. Setiap kandidat WAJIB lolos idAksesoriSah(),
--    sehingga MeshId mesh tidak pernah dipakai sebagai ID aksesori.
local function idAsetDariObjek(anak)
	local kandidat = {}
	local handle = anak:FindFirstChild("Handle")
	if handle then table.insert(kandidat, handle) end
	table.insert(kandidat, anak)

	-- Atribut AssetId eksplisit paling dapat dipercaya.
	for _, objek in ipairs(kandidat) do
		local idAngka = idAksesoriSah(objek:GetAttribute("AssetId"))
		if idAngka then return idAngka end
	end

	for _, objek in ipairs(kandidat) do
		local mesh = objek:FindFirstChildOfClass("SpecialMesh")
		if mesh and mesh.MeshId and mesh.MeshId ~= "" then
			local idAngka = idAksesoriSah(string.match(mesh.MeshId, "%d+"))
			if idAngka then return idAngka end
		end
	end

	for _, objek in ipairs(kandidat) do
		if objek:IsA("MeshPart") then
			local idAngka = idAksesoriSah(string.match(tostring(objek.MeshId), "%d+"))
			if idAngka then return idAngka end
		end
	end

	return nil
end

function ItemDetector.deteksiAksesoriKarakter(karakter, player, desc)
	local hasil = {}
	if not karakter then return hasil end

	-- ⚠️ desc dipakai APA ADANYA. Jangan panggil keDeskripsi() di sini:
	--    saat mode hanyaFisik (tubuh Blocky hasil Take Off Full Body), desc
	--    sengaja nil supaya deskripsi KARAKTER AWAL tidak ikut terbaca.
	local petaDesc = petaAksesoriDariDesc(desc)
	local terpakaiDesc = {}

	for _, anak in ipairs(karakter:GetChildren()) do
		if anak:IsA("Accessory") and not anak:GetAttribute("DariKamarPas") then
			local slotKey = ItemDetector.slotObjekFisik(anak)
			local tipeAcc = namaTipe(anak.AccessoryType)

			local nama = anak.Name
			nama = nama:gsub("^Accessory %(", ""):gsub("%)$", "")

			-- 1️⃣ DESKRIPSI DULU — sumber ID aset aksesori yang sah.
			--    Dipakai lebih dulu karena properti bernama (HairAccessory, dll.)
			--    bisa kosong di deskripsi yang diterima klien, sementara
			--    GetAccessories(true) tetap memuat aset yang sebenarnya.
			local assetId
			if tipeAcc and petaDesc[tipeAcc] then
				for urutan, idAngka in ipairs(petaDesc[tipeAcc]) do
					local kunciPakai = tipeAcc .. ":" .. urutan
					if not terpakaiDesc[kunciPakai] then
						terpakaiDesc[kunciPakai] = true
						assetId = idAngka
						break
					end
				end
			end

			-- 2️⃣ Cadangan: objek fisik (hanya ID yang terbukti aksesori).
			if not assetId then
				assetId = idAsetDariObjek(anak)
			end

			-- 3️⃣ Tidak ada ID aksesori yang sah → JANGAN buat entri palsu
			if not assetId then
				logWarn("Aksesori", tostring(slotKey or nama),
					"tidak punya ID aksesori yang sah — entri dilewati",
					"(mesh/snapshot bagian tubuh tidak dipakai sebagai pengganti)")
			else
				local infoAPI = ItemDetector.dapatkanInfoItem(assetId, "Asset")

				table.insert(hasil, formatItem(
					assetId,
					(infoAPI and infoAPI.nama) or nama,
					(infoAPI and infoAPI.harga) or 0,
					ItemDetector.alamatGambar(assetId, "Asset"),
					"Kotak_Accessories",
					"Accessory",
					"Bawaan",
					{
						assetId = assetId,
						accessoryType = tipeAcc,
						slot = tipeAcc,
						slotKunci = slotKey,
						tipeAksesori = true,
						dariFisik = true,
					}
					))
			end
		end
	end

	return hasil
end

-- =============================================================================
-- 👕 DETEKSI PAKAIAN KLASIK FISIK
-- =============================================================================
local PETA_PAKAIAN_FISIK = {
	Shirt        = { nama = "Shirt",   prop = "Shirt",         slot = "Shirt",        slotKunci = "cloth:Shirt",        kategori = "Kotak_Clothing", template = "ShirtTemplate" },
	Pants        = { nama = "Pants",   prop = "Pants",         slot = "Pants",        slotKunci = "cloth:Pants",        kategori = "Kotak_Clothing", template = "PantsTemplate" },
	ShirtGraphic = { nama = "T-Shirt", prop = "GraphicTShirt", slot = "ShirtGraphic", slotKunci = "cloth:ShirtGraphic", kategori = "Kotak_Clothing", template = "Graphic" },
}

local TIPE_PAKAIAN_SAH = {}
do
	for _, nama in ipairs({ "Shirt", "Pants", "TShirt" }) do
		local t = Enum.AssetType[nama]
		if t then
			TIPE_PAKAIAN_SAH[t.Value] = true
		end
	end
end

function ItemDetector.deteksiPakaianFisik(karakter, player, desc)
	local hasil = {}
	if not karakter then return hasil end

	for _, anak in ipairs(karakter:GetChildren()) do
		local peta = PETA_PAKAIAN_FISIK[anak.ClassName]
		if peta and not anak:GetAttribute("DariKamarPas") then
			local idAngka = tonumber(ambilProp(desc, peta.prop))
			local dariDeskripsi = (idAngka ~= nil and idAngka > 0)

			if not dariDeskripsi then
				idAngka = tonumber(anak:GetAttribute("AssetId"))
				dariDeskripsi = (idAngka ~= nil and idAngka > 0)
			end

			if not dariDeskripsi and peta.template then
				local teks = nil
				pcall(function()
					teks = anak[peta.template]
				end)

				if type(teks) == "string" then
					local kandidat = tonumber(string.match(teks, "%d+"))
					if kandidat and kandidat > 0 then
						local sukses, info = pcall(function()
							return MarketplaceService:GetProductInfo(kandidat, Enum.InfoType.Asset)
						end)
						if sukses and info and TIPE_PAKAIAN_SAH[info.AssetTypeId] then
							idAngka = kandidat
						else
							logWarn("Slot", peta.slot,
								"hanya punya tekstur (id", tostring(kandidat),
								") tanpa ID aset pakaian — entri dilewati")
						end
					end
				end
			end

			if idAngka and idAngka > 0 then
				local infoAPI = ItemDetector.dapatkanInfoItem(idAngka, "Asset")
				table.insert(hasil, formatItem(
					idAngka,
					(infoAPI and infoAPI.nama) or peta.nama,
					(infoAPI and infoAPI.harga) or 0,
					ItemDetector.alamatGambar(idAngka, "Asset"),
					peta.kategori,
					"Asset",
					"Bawaan",
					{
						slot = peta.slot,
						slotKunci = peta.slotKunci,
						propertiDesc = peta.slot,
						dariFisik = true,
					}
					))
			end
		end
	end

	return hasil
end

-- =============================================================================
-- 📋 DETEKSI SEMUA
-- =============================================================================
function ItemDetector.deteksiSemua(karakter, player, opsi)
	local hasil = {}
	local terpakai = {}

	-- 🛡️ karakter bisa nil (dipanggil sebelum Character siap).
	if not karakter then return hasil end

	local hanyaFisik = (opsi and opsi.hanyaFisik == true)

	local humanoid = karakter:FindFirstChildOfClass("Humanoid")
	local desc
	if humanoid and not hanyaFisik then
		local sukses, d = pcall(function()
			return humanoid:GetAppliedDescription()
		end)
		if sukses then desc = d end
	end
	if not desc and player and not hanyaFisik then
		-- ⛔ Cadangan avatar Roblox SENGAJA TIDAK DIPAKAI.
		--    Kalau deskripsi karakter tidak terbaca, lebih baik panel kosong
		--    daripada memunculkan barang bawaan yang sudah di-Take Off.
		--    (Dulu di sini ada Players:GetHumanoidDescriptionFromUserId.)
		desc = nil
	end

	local terbayangiSlot = {}
	local terbayangiTipe = {}
	for _, anak in ipairs(karakter:GetChildren()) do
		if anak:GetAttribute("DariKamarPas") then
			local slot = ItemDetector.slotObjekFisik(anak)
			if slot then
				terbayangiSlot[slot] = true
			end
			if anak:IsA("Accessory") then
				local tipe = namaTipe(anak.AccessoryType)
				if tipe then terbayangiTipe[tipe] = true end
			end
		end
	end

	local function tambah(item)
		if item.tipeAksesori then
			if item.accessoryType and terbayangiTipe[item.accessoryType] then
				return
			end
			local kunciId = "id:" .. tostring(item.itemId)
			if terpakai[kunciId] then return end
			-- 🔧 r20 — aksesori juga dikunci per TIPE. Entri dari deskripsi
			--    memakai slotKunci "acc:<Tipe>", entri fisik memakai nama
			--    Attachment ("acc:HairAttachment"). Tanpa kunci tipe, keduanya
			--    lolos dan item yang sama tampil DUA kali di panel aktif.
			if item.accessoryType then
				local kunciTipe = "acc:" .. tostring(item.accessoryType)
				if terpakai[kunciTipe] then return end
				terpakai[kunciTipe] = true
			end
			terpakai[kunciId] = true
			if item.slotKunci then
				terpakai["slot:" .. tostring(item.slotKunci)] = true
			end
			table.insert(hasil, item)
			return
		end

		if item.slotKunci then
			if not item.dariFisik and terbayangiSlot[item.slotKunci] then return end
			local kunciSlot = "slot:" .. item.slotKunci
			if terpakai[kunciSlot] then return end
			terpakai[kunciSlot] = true
			table.insert(hasil, item)
			return
		end

		local kunciId = "id:" .. tostring(item.itemId)
		if terpakai[kunciId] then return end
		terpakai[kunciId] = true
		table.insert(hasil, item)
	end

	if not hanyaFisik then
		for _, item in ipairs(ItemDetector.deteksiBodyPart(desc)) do
			tambah(item)
		end
	end

	if not hanyaFisik then
		for _, item in ipairs(ItemDetector.deteksiDariDescription(desc)) do
			tambah(item)
		end
	end

	-- 🔧 r20 — lewat tambah() supaya kunci "acc:<Tipe>" ikut berlaku.
	--    Sebelumnya jalur ini hanya memeriksa slotKunci, sehingga aksesori yang
	--    sama bisa muncul dua kali (sekali dari deskripsi, sekali dari fisik).
	for _, item in ipairs(ItemDetector.deteksiAksesoriKarakter(karakter, player, desc)) do
		tambah(item)
	end

	if not hanyaFisik then
		for _, item in ipairs(ItemDetector.deteksiPakaianFisik(karakter, player, desc)) do
			tambah(item)
		end
	end

	return hasil
end

-- =============================================================================
-- 🏷️ PENANDA VERSI
-- =============================================================================
ItemDetector.VERSI = "v2.0-sprint4d"

if ClientLogger then
	ClientLogger.info("ItemDetector", "VERSI " .. ItemDetector.VERSI .. " aktif")
end

return ItemDetector