-- =============================================================================
-- CATATAN VERSI - panel aktif bersih 2026-12-01
--
--   - Daftar bawaanDibuang yang dikirim ke klien kini DIGABUNG dari state
--     dan REKAMAN. Saat rejoin state kosong, jadi sebelumnya klien menerima
--     daftar kosong dan item bawaan muncul lagi.
--   - setBawaanDibuang() membuang entri "Bawaan" yang sudah terlanjur ada
--     di panel (urutan pesan tidak lagi menentukan hasil).
--   - Sisa kepala yang dibersihkan kini memperbarui rekaman (item Try tidak
--     hidup lagi setelah rejoin).
-- =============================================================================
-- =============================================================================
-- CATATAN VERSI - Take Off bawaan persisten 2026-12-01
--
-- Take Off item bawaan sekarang PERSISTEN melintasi respawn DAN rejoin:
--   - Penanda bawaanDibuang dicatat walau penghapusan fisik gagal.
--   - Rekaman menolkan properti itu dan menyimpan daftarnya.
--   - Saat menerapkan rekaman, properti dipaksa nol.
--   - Klien memblokir entri "Bawaan" untuk properti yang bertanda.
--   - Reset mengosongkan penanda (satu-satunya jalan pemulihan).
-- =============================================================================
-- =============================================================================
-- 🗃️ KATALOG STATE — STATE TERPUSAT UNTUK KATALOG (V2)
--    ModuleScript di ReplicatedStorage
--
--    Port 1:1 dari KatalogState r19 dengan adaptasi V2:
--      • Log via ClientLogger (fallback print kalau belum init)
--      • API PUBLIK IDENTIK dengan V1 (semua fungsi dipertahankan)
--      • Script UI V1 (SkripPanelItemAktif, SkripItemBawaan, SkripClone,
--        SkripKotakDialog) tetap bisa require dan pakai tanpa perubahan
-- =============================================================================
--
--  CATATAN PORTING
--    Perilaku PERSIS sama dengan r19. Yang berubah hanya:
--      1. print/warn → ClientLogger (opsional, via init)
--      2. Komentar header diperbarui
--
--    SEMUA logika r19 dipertahankan:
--      • kunci Blocky hasil Take Off (setBlockyTakeOff)
--      • kunci string seragam (kunciId)
--      • turunan bundle (tambahTurunan)
--      • arah tabrakan "*" tidak simetris (itemBertabrakan)
--      • "Head" dikecualikan dari PROP_BATANG_TUBUH
--      • setItemAktifOptimis dengan tenggang waktu
--      • sapuSemua / sapuBersih / tandaiDihilangkan
-- =============================================================================

local KatalogState = {}

-- =============================================================================
-- 🔗 DEPENDENSI (opsional — untuk logging via ClientLogger)
-- =============================================================================
local ClientLogger = nil

function KatalogState.init(deps)
	deps = deps or {}
	ClientLogger = deps.ClientLogger
	if ClientLogger then
		ClientLogger.info("KatalogState", "Diinisialisasi")
	end
	return true
end

-- =============================================================================
-- 🔧 HELPER LOG
-- =============================================================================
local function log(level, ...)
	if ClientLogger then
		ClientLogger[level]("KatalogState", ...)
	else
		if level == "warn" or level == "error" then
			warn("[KatalogState]", ...)
		else
			print("[KatalogState]", ...)
		end
	end
end

-- =============================================================================
-- 📊 STATE PRIVATE
-- =============================================================================
local InventarisCobaPemain = {}
local dataItemPerId        = {}

-- 🧾 Bawaan yang sudah di-Take Off (per PROPERti, mis. "Shirt"/"Pants").
--    Dikirim server setelah Take Off dan saat rejoin. Selama properti ada di
--    sini, entri "Bawaan" untuk properti itu TIDAK boleh masuk panel — kalau
--    tidak, item baseline yang sudah dilepas muncul lagi setiap rejoin.
--    Reset mengosongkannya.
local BawaanDibuang = {}
local ItemAktifKategori    = {}

-- =============================================================================
-- 🧱 KUNCI "TUBUH BLOCKY HASIL TAKE OFF"
-- =============================================================================
local blokirBawaanBlocky = false

-- =============================================================================
-- 🎯 KONSTANTA PUBLIK
-- =============================================================================
KatalogState.KategoriGantiTotal = {
	["Kotak_Faces"]      = true,
	["Kotak_Animations"] = true,
}

-- =============================================================================
-- 📡 SINYAL
-- =============================================================================
KatalogState.StateChanged = Instance.new("BindableEvent")

-- =============================================================================
-- 🧱 KENDALI KUNCI "TUBUH BLOCKY HASIL TAKE OFF"
-- =============================================================================
function KatalogState.setBlockyTakeOff(aktif)
	local baru = aktif == true
	if blokirBawaanBlocky ~= baru then
		blokirBawaanBlocky = baru
		log("info", "Kunci Blocky hasil Take Off:", tostring(baru))
	end
	return blokirBawaanBlocky
end

function KatalogState.apakahBlockyTakeOff()
	return blokirBawaanBlocky
end

-- =============================================================================
-- 🔑 KUNCI SERAGAM
-- =============================================================================
local function kunciId(itemId)
	if itemId == nil then return nil end
	return tostring(itemId)
end
KatalogState.kunciId = kunciId

-- =============================================================================
-- 🔍 API PUBLIK
-- =============================================================================
function KatalogState.apakahItemAktif(itemId)
	local k = kunciId(itemId)
	if not k then return false end
	return InventarisCobaPemain[k] == true
end

local function kunciSlot(data)
	if not data then return nil end
	return data.slotKunci or data.slot
end

local function buangItem(itemId)
	local k = kunciId(itemId)
	if not k then return end
	InventarisCobaPemain[k] = nil
	dataItemPerId[k] = nil
end

local function tambahTurunan(daftar, kunciInduk)
	if not kunciInduk then return end
	for k, data in pairs(dataItemPerId) do
		if data.induk == kunciInduk then
			daftar[k] = true
		end
	end
end

-- =============================================================================
-- 🔎 PROPERTI DESKRIPSI DARI SLOT
-- =============================================================================
local function propertiDariSlot(slotKunci)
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

local function slotBertabrakan(slotA, slotB)
	local a = propertiDariSlot(slotA)
	local b = propertiDariSlot(slotB)
	if next(a) == nil or next(b) == nil then return false end
	if a["*"] or b["*"] then return true end
	for nama in pairs(a) do
		if b[nama] then return true end
	end
	return false
end

local function tambahPropertiDariTeks(kumpulan, teks)
	if type(teks) ~= "string" or teks == "" then return end

	if teks == "*" or teks == "tubuh" then
		kumpulan["*"] = true
		return
	end

	local bersih = string.gsub(teks, "^desc:", "")
	for nama in string.gmatch(bersih, "[^+]+") do
		kumpulan[nama] = true
	end
end

local function propertiDiklaimOlehTry()
	local kumpulan = {}
	for _, data in pairs(dataItemPerId) do
		local set = propertiDariSlot(kunciSlot(data))
		for nama in pairs(set) do
			kumpulan[nama] = true
		end
		tambahPropertiDariTeks(kumpulan, data.propertiDesc)
	end
	return kumpulan
end

local function propertiSatuItem(data)
	local set = propertiDariSlot(kunciSlot(data))
	if data then
		tambahPropertiDariTeks(set, data.propertiDesc)
	end
	return set
end

local PROP_BAGIAN_TUBUH = {
	Head = true, Torso = true, LeftArm = true, RightArm = true,
	LeftLeg = true, RightLeg = true,
}

local PROP_BATANG_TUBUH = {
	Torso = true, LeftArm = true, RightArm = true,
	LeftLeg = true, RightLeg = true,
}

local function itemBertabrakan(dataA, dataB)
	local a = propertiSatuItem(dataA)
	local b = propertiSatuItem(dataB)
	if next(a) == nil or next(b) == nil then return false end

	local aTurunan = (dataA ~= nil and dataA.turunan == true)
	local bTurunan = (dataB ~= nil and dataB.turunan == true)

	-- Induk (bundle Full Body) selalu menang atas turunannya.
	if bTurunan and a["*"] then return false end
	if aTurunan and b["*"] then return true end

	if a["*"] and b["*"] then return true end

	if a["*"] then
		for nama in pairs(b) do
			if PROP_BATANG_TUBUH[nama] then return true end
		end
		return false
	end

	if b["*"] then
		for nama in pairs(a) do
			if PROP_BAGIAN_TUBUH[nama] then return true end
		end
		return false
	end

	for nama in pairs(a) do
		if b[nama] then return true end
	end
	return false
end

-- =============================================================================
-- 🧍 APAKAH ADA FULL BODY TRY AKTIF?
-- =============================================================================
function KatalogState.punyaFullBodyTry()
	for _, data in pairs(dataItemPerId) do
		if data.sumber ~= "Dihilangkan" then
			local prop = data.propertiDesc
			if prop == "*" or prop == "tubuh" then
				return true
			end
			local set = propertiDariSlot(kunciSlot(data))
			if set["*"] then
				return true
			end
		end
	end
	return false
end

function KatalogState.setItemAktif(itemId, data)
	local k = kunciId(itemId)
	if not k then return end

	local akanDibuang = {}
	for idLain, dataLain in pairs(dataItemPerId) do
		if idLain ~= k then
			local slotLain = kunciSlot(dataLain)
			local slotBaru = kunciSlot(data)
			if (slotBaru and slotLain == slotBaru)
				or slotBertabrakan(slotLain, slotBaru)
				or itemBertabrakan(dataLain, data) then
				table.insert(akanDibuang, idLain)
			end
		end
	end

	local akanDibuangSet = {}
	for _, idLain in ipairs(akanDibuang) do
		akanDibuangSet[idLain] = true
		tambahTurunan(akanDibuangSet, idLain)
	end

	for idLain in pairs(akanDibuangSet) do
		buangItem(idLain)
	end

	InventarisCobaPemain[k] = true
	if data then
		local lama = dataItemPerId[k]
		if lama then
			for namaField, nilai in pairs(data) do
				if nilai ~= nil then
					lama[namaField] = nilai
				end
			end
			lama.menunggu = nil
			dataItemPerId[k] = lama
		else
			data.menunggu = nil
			dataItemPerId[k] = data
		end
	end
	KatalogState.StateChanged:Fire()
end

-- =============================================================================
-- ⏳ TAMBAH OPTIMISTIS + TENGGANG WAKTU
-- =============================================================================
local BATAS_TUNGGU = 4

function KatalogState.setItemAktifOptimis(itemId, data)
	local k = kunciId(itemId)
	if not k then return end

	if data then
		data.menunggu = true
	end

	KatalogState.setItemAktif(itemId, data)

	local entri = dataItemPerId[k]
	if entri then
		entri.menunggu = true
	end

	task.delay(BATAS_TUNGGU, function()
		local sekarang = dataItemPerId[k]
		if sekarang and sekarang.menunggu then
			log("warn", "Server tidak mengonfirmasi item", k,
				"— entri optimistis dibuang dari panel")
			buangItem(k)
			KatalogState.StateChanged:Fire()
		end
	end)
end

function KatalogState.hapusItemAktif(itemId)
	local k = kunciId(itemId)
	if not k then return end

	local data = dataItemPerId[k]
	buangItem(k)

	local turunan = {}
	tambahTurunan(turunan, k)
	for kt in pairs(turunan) do
		buangItem(kt)
	end

	if data and data.kategori and ItemAktifKategori[data.kategori] == k then
		ItemAktifKategori[data.kategori] = nil
	end

	if data and data.sumber == "Bawaan" then
		KatalogState.tandaiDihilangkan(k, data.slotKunci or data.slot, data.accessoryType)
	end

	KatalogState.StateChanged:Fire()
end

-- =============================================================================
-- 🧹 BUANG DARI PANEL TANPA MENANDAI "DIHILANGKAN"
-- =============================================================================
function KatalogState.buangPaksa(itemId)
	local k = kunciId(itemId)
	if not k then return false end

	local data = dataItemPerId[k]
	if not data then return false end

	buangItem(k)

	local turunan = {}
	tambahTurunan(turunan, k)
	for kt in pairs(turunan) do
		buangItem(kt)
	end

	if data.kategori and ItemAktifKategori[data.kategori] == k then
		ItemAktifKategori[data.kategori] = nil
	end
	return true
end

function KatalogState.getItemData(itemId)
	local k = kunciId(itemId)
	if not k then return nil end
	return dataItemPerId[k]
end

function KatalogState.getSemuaItemAktif()
	return InventarisCobaPemain
end

function KatalogState.getDataItemPerId()
	return dataItemPerId
end

function KatalogState.getItemAktifKategori(kategori)
	return ItemAktifKategori[kategori]
end

function KatalogState.setItemAktifKategori(kategori, itemId)
	ItemAktifKategori[kategori] = kunciId(itemId)
end

function KatalogState.hapusItemAktifKategori(kategori)
	ItemAktifKategori[kategori] = nil
end

-- =============================================================================
-- 🚫 ITEM BAWAAN YANG SENGAJA DIHILANGKAN
-- =============================================================================
function KatalogState.tandaiDihilangkan(itemId, slotKunci, accessoryType)
	local function tandai(kunci)
		if kunci == nil then return end
		dataItemPerId["dihilangkan:" .. tostring(kunci)] = { sumber = "Dihilangkan" }
	end

	tandai("id:" .. tostring(itemId))
	if slotKunci then tandai("slot:" .. tostring(slotKunci)) end
	if accessoryType then tandai("acc:" .. tostring(accessoryType)) end
end

function KatalogState.apakahDihilangkan(item)
	if not item then return false end

	local kandidat = { "id:" .. tostring(item.itemId) }
	if item.slotKunci then table.insert(kandidat, "slot:" .. tostring(item.slotKunci)) end
	if item.accessoryType then table.insert(kandidat, "acc:" .. tostring(item.accessoryType)) end

	for _, kunci in ipairs(kandidat) do
		local catatan = dataItemPerId["dihilangkan:" .. kunci]
		if catatan and catatan.sumber == "Dihilangkan" then
			return true
		end
	end
	return false
end

-- =============================================================================
-- 🧹 SAPU SEMUA ITEM TRY
-- =============================================================================
function KatalogState.sapuSemua()
	local jumlah = 0
	local akanBuang = {}

	KatalogState.setBlockyTakeOff(false)

	for k, data in pairs(dataItemPerId) do
		if data.sumber ~= "Dihilangkan" then
			table.insert(akanBuang, k)
		end
	end

	for _, k in ipairs(akanBuang) do
		InventarisCobaPemain[k] = nil
		dataItemPerId[k] = nil
		jumlah = jumlah + 1
	end

	for k in pairs(ItemAktifKategori) do
		ItemAktifKategori[k] = nil
	end

	log("info", "SapuSemua — dibuang:", jumlah, "entri")
	KatalogState.StateChanged:Fire()
	return jumlah
end

-- =============================================================================
-- 👕 DETEKSI ULANG ITEM BAWAAN
-- =============================================================================
function KatalogState.pasangBawaan(daftar)
	local jumlahBuang = 0
	local akanBuang = {}
	for k, data in pairs(dataItemPerId) do
		if data.sumber == "Bawaan" then
			table.insert(akanBuang, k)
		end
	end
	for _, k in ipairs(akanBuang) do
		buangItem(k)
		jumlahBuang = jumlahBuang + 1
	end

	local propertiDiklaim = propertiDiklaimOlehTry()
	local adaFullBody = KatalogState.punyaFullBodyTry()

	-- 🧾 Bawaan yang sudah di-Take Off tidak boleh masuk lagi.
	local adaBawaanDibuang = next(BawaanDibuang) ~= nil
	local function terblokir(item)
		if not adaBawaanDibuang then return false end
		local prop = item and item.propertiDesc
		if type(prop) == "string" and BawaanDibuang[prop] then return true end
		local slotBaru = kunciSlot(item)
		if type(slotBaru) == "string" then
			local bersih = slotBaru:gsub("^desc:", ""):gsub("^cloth:", "")
			if BawaanDibuang[bersih] then return true end
		end
		return false
	end

	local jumlahIsi = 0
	local jumlahLewat = 0
	for _, item in ipairs(daftar or {}) do
		local k = kunciId(item.itemId)
		if k ~= nil and not InventarisCobaPemain[k] then
			local slotBaru = kunciSlot(item)
			local bentrok = false

			if KatalogState.apakahDihilangkan(item) then
				bentrok = true
			end

			-- 🧾 Bawaan yang sudah di-Take Off tidak dimunculkan lagi.
			if not bentrok and terblokir(item) then
				bentrok = true
			end

			if not bentrok and slotBaru then
				for _, dataLain in pairs(dataItemPerId) do
					if kunciSlot(dataLain) == slotBaru then
						bentrok = true
						break
					end
				end
			end

			local prop = item.propertiDesc
			if not bentrok and prop then
				if propertiDiklaim["*"] or propertiDiklaim[prop] then
					bentrok = true
				end
			end

			if not bentrok and adaFullBody then
				local propBagian = item.propertiDesc
					or string.match(tostring(slotBaru or ""), "^desc:(.+)$")
				if propBagian and string.match(propBagian,
					"^(Head|Torso|LeftArm|RightArm|LeftLeg|RightLeg)$") then
					bentrok = true
				end
			end

			if bentrok then
				jumlahLewat = jumlahLewat + 1
			else
				InventarisCobaPemain[k] = true
				dataItemPerId[k] = item
				jumlahIsi = jumlahIsi + 1
			end
		end
	end

	log("info", "Bawaan diperbarui — dibuang:", jumlahBuang,
		"diisi:", jumlahIsi, "dilewati (dipegang Try):", jumlahLewat)
	KatalogState.StateChanged:Fire()
end

-- =============================================================================
-- 🔄 RESET SEMUA — KEMBALI KE ITEM BAWAAN
-- =============================================================================
-- =============================================================================
-- 🧾 BAWAAN YANG SUDAH DI-TAKE OFF
-- =============================================================================
function KatalogState.setBawaanDibuang(daftar)
	BawaanDibuang = {}
	if type(daftar) == "table" then
		for _, prop in ipairs(daftar) do
			if type(prop) == "string" and prop ~= "" then
				BawaanDibuang[prop] = true
			end
		end
	end

	-- 🧹 BUANG entri yang SUDAH terlanjur masuk panel.
	--
	--    Dulu fungsi ini hanya menyimpan daftar. Saat rejoin, pesan
	--    BawaanDibuang tiba SEBELUM deteksi mengisi panel — jadi deteksi
	--    kemudian memasukkan lagi item bawaan itu dan penandanya tidak
	--    berpengaruh apa-apa (panel tetap memuat Y2k/y2k).
	--
	--    Sekarang setiap entri bersumber "Bawaan" yang propertinya bertanda
	--    dibuang langsung dari panel.
	if next(BawaanDibuang) ~= nil then
		local akanBuang = {}
		for k, data in pairs(dataItemPerId) do
			if data.sumber == "Bawaan" then
				local prop = data.propertiDesc
				local slotBaru = kunciSlot(data)
				local cocok = false
				if type(prop) == "string" and BawaanDibuang[prop] then cocok = true end
				if not cocok and type(slotBaru) == "string" then
					local bersih = slotBaru:gsub("^desc:", ""):gsub("^cloth:", "")
					if BawaanDibuang[bersih] then cocok = true end
				end
				if cocok then table.insert(akanBuang, k) end
			end
		end
		for _, k in ipairs(akanBuang) do buangItem(k) end
		if #akanBuang > 0 then
			log("info", "Bawaan bertanda dibuang dari panel:", #akanBuang, "entri")
		end
	end

	KatalogState.StateChanged:Fire()
end

function KatalogState.getBawaanDibuang()
	return BawaanDibuang
end

function KatalogState.resetSemua()
	log("info", "Reset semua — hapus item Try")

	-- Reset mengembalikan item bawaan: penanda pemblokiran dikosongkan.
	BawaanDibuang = {}

	KatalogState.setBlockyTakeOff(false)

	for k in pairs(InventarisCobaPemain) do
		InventarisCobaPemain[k] = nil
	end
	for k in pairs(dataItemPerId) do
		dataItemPerId[k] = nil
	end
	for k in pairs(ItemAktifKategori) do
		ItemAktifKategori[k] = nil
	end

	KatalogState.StateChanged:Fire()
end

-- =============================================================================
-- 🏷️ PENANDA VERSI
-- =============================================================================
KatalogState.VERSI = "v2.0-sprint4b"

log("info", "VERSI " .. KatalogState.VERSI
	.. " aktif (port dari r19 — kunci Blocky hasil Take Off)")

return KatalogState
