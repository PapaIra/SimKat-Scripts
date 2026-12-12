-- =============================================================================
-- 🧬 DESCRIPTION MANAGER — KELOLA HUMANOIDDESCRIPTION UNTUK KAMAR PAS V2
--    ModuleScript di ServerScriptService.Core
-- =============================================================================
--
--  TANGGUNG JAWAB
--    Semua operasi yang menyentuh HumanoidDescription:
--      - pasangDeskripsi (pasang properti + apply)
--      - catatDeskripsiSaja (catat tanpa apply)
--      - lepasDeskripsiSaja (lepas properti saja)
--      - gantiTotal (apply seluruh deskripsi baru — untuk Full Body)
--
--  KEUNTUNGAN vs V1
--    - V1: semua di UtilKamarPas (God Object)
--    - V2: 1 modul khusus description
--    - Rekaman "tepat sebelum dipasang" (r18) jadi jelas & terpusat
--
--  KONSEP KUNCI: "REKAMAN ASAL"
--    Sebelum menimpa properti, catat nilai & pemilik sebelumnya ke
--    catatan.asal[prop] = { nilai, pemilik }. Dipakai saat Take Off untuk
--    mengembalikan "keadaan tepat sebelum dipasang" — bukan selalu garis dasar.
--
--  CARA PAKAI
--    local DescriptionManager = require(...Core.DescriptionManager)
--    DescriptionManager.init({ Logger=..., PlayerStateStore=..., ... })
--
--    DescriptionManager.pasang(pemain, karakter, kunci, kategori, perubahan)
--    DescriptionManager.catatSaja(pemain, karakter, kunci, kategori, { "Head" }, dataItem, 0)
--    DescriptionManager.lepasSaja(pemain, karakter, kunci)
--    DescriptionManager.gantiTotal(pemain, karakter, kunci, kategori, descBundle, dataItem)
--
--  API PUBLIK
--    DescriptionManager.init(deps)
--    DescriptionManager.pasang(pemain, karakter, kunci, kategori, perubahan, langsungTerapkan)
--    DescriptionManager.catatSaja(pemain, karakter, kunci, kategori, daftarProp, dataItem, nilaiAsal)
--    DescriptionManager.lepasSaja(pemain, karakter, kunci)
--    DescriptionManager.gantiTotal(pemain, karakter, kunci, kategori, descBundle, dataItem)
--    DescriptionManager.hapusSemuaCatatan(pemain, karakter, tanpaRestore)
--    DescriptionManager.hapusCatatanTanpaRestore(pemain, kunci)
-- =============================================================================

local DescriptionManager = {}

-- =============================================================================
-- 🔗 DEPENDENSI
-- =============================================================================
local Logger = nil
local EventBus = nil
local PlayerStateStore = nil
local SlotResolver = nil
local BaselineManager = nil
local PhysicalInstaller = nil

-- =============================================================================
-- 🔧 HELPER
-- =============================================================================
local function kunciAman(kunci)
	return tostring(kunci)
end

local function bacaProp(desc, prop)
	local sukses, nilai = pcall(function()
		return desc[prop]
	end)
	if sukses then return nilai end
	return nil
end

-- =============================================================================
-- ⚙️ API: Inisialisasi
-- =============================================================================
function DescriptionManager.init(deps)
	deps = deps or {}
	Logger = deps.Logger
	EventBus = deps.EventBus
	PlayerStateStore = deps.PlayerStateStore
	SlotResolver = deps.SlotResolver
	BaselineManager = deps.BaselineManager
	PhysicalInstaller = deps.PhysicalInstaller

	if Logger then
		Logger.info("DescriptionManager", "Diinisialisasi")
	end
	return true
end

-- =============================================================================
-- 🔧 INTERNAL: Catatan baru / ambil yang ada
-- =============================================================================
local function catatanBaru(state, kunci, kategori, jenisAset, dataItem)
	local kunciStr = kunciAman(kunci)
	local catatan = state.item[kunciStr]
	if not catatan then
		catatan = {
			kunci     = kunci,
			assetId   = tonumber(kunci) or kunci,
			kategori  = kategori,
			jenisAset = jenisAset,
			slotFisik = {},
			properti  = {},
			dataItem  = dataItem,
		}
		state.item[kunciStr] = catatan
		table.insert(state.urutan, kunci)
	else
		catatan.kategori = kategori or catatan.kategori
		if dataItem then catatan.dataItem = dataItem end
	end
	return catatan
end

-- =============================================================================
-- 🔗 INTERNAL: Lepaskan kepemilikan properti dari pemilik lama
-- =============================================================================
local function lepaskanKepemilikan(state, slotKey, kunciBaru)
	local pemilik = state.slot[slotKey]
	if not pemilik or kunciAman(pemilik) == kunciAman(kunciBaru) then return end

	local catatanPemilik = state.item[kunciAman(pemilik)]
	if catatanPemilik and catatanPemilik.properti then
		local prop = string.match(slotKey, "^desc:(.+)$")
		if prop then
			catatanPemilik.properti[prop] = nil
		end
	end
end

-- =============================================================================
-- 📝 API: Pasang Deskripsi (perubahan = { prop = nilai })
-- =============================================================================
function DescriptionManager.pasang(pemain, karakter, kunci, kategori, perubahan, langsungTerapkan)
	local humanoid = karakter:FindFirstChildOfClass("Humanoid")
	if not humanoid then return false end

	-- Wajib sebelum perubahan apa pun
	BaselineManager.catatGarisDasar(pemain, karakter)

	local sukses, desc = pcall(function()
		return humanoid:GetAppliedDescription()
	end)
	if not (sukses and desc) then
		if Logger then
			Logger.warn("DescriptionManager", "Gagal ambil deskripsi")
		end
		return false
	end

	local state = PlayerStateStore.get(pemain)
	local catatan = catatanBaru(state, kunci, kategori, "Deskripsi", nil)

	for prop, nilaiBaru in pairs(perubahan) do
		local slotKey = SlotResolver.slotDeskripsi(prop)

		-- 📌 Rekam nilai & pemilik SEBELUM ditimpa (perbaikan r18)
		if catatan.properti[prop] ~= true then
			if catatan.asal == nil then catatan.asal = {} end
			catatan.asal[prop] = {
				nilai   = bacaProp(desc, prop),
				pemilik = state.slot[slotKey],
			}
		end

		local ok = pcall(function()
			desc[prop] = nilaiBaru
		end)
		if ok then
			lepaskanKepemilikan(state, slotKey, kunci)
			catatan.properti[prop] = true
			state.slot[slotKey] = kunci
		elseif Logger then
			Logger.warn("DescriptionManager", "Properti deskripsi tidak dikenal:", prop)
		end
	end

	-- 🔁 PENGAMAN: dua properti animasi TIDAK BOLEH memakai ID yang sama.
	--    ApplyDescription MENOLAK deskripsi seperti itu dan SELURUH pemasangan
	--    gagal (kasus nyata: WalkAnimation = RunAnimation pada satu paket).
	--
	--    AnimationsService sudah memilih kandidat yang unik; ini lapis kedua,
	--    supaya jalur lain — mis. Take Off yang memulihkan beberapa slot
	--    sekaligus — tidak ikut pecah. Properti yang duplikat dikembalikan ke
	--    nilai sebelum pemasangan ini dan catatannya dibatalkan.
	local PROP_ANIMASI = {
		"IdleAnimation", "WalkAnimation", "RunAnimation",
		"JumpAnimation", "FallAnimation", "ClimbAnimation", "SwimAnimation",
	}

	local idAnimasiTerpakai = {}
	local kembalikan = {}

	for _, prop in ipairs(PROP_ANIMASI) do
		local idProp = bacaProp(desc, prop)
		if idProp and idProp ~= 0 then
			if idAnimasiTerpakai[idProp] then
				local asal = catatan.asal and catatan.asal[prop]
				local nilaiAsal = (asal and asal.nilai) or 0
				pcall(function()
					desc[prop] = nilaiAsal
				end)
				kembalikan[prop] = idAnimasiTerpakai[idProp]
				catatan.properti[prop] = nil

				local slotKey = SlotResolver.slotDeskripsi(prop)
				if state.slot[slotKey] == kunci then
					state.slot[slotKey] = asal and asal.pemilik or nil
				end
			else
				idAnimasiTerpakai[idProp] = prop
			end
		end
	end

	if next(kembalikan) then
		if Logger then
			local rincian = {}
			for prop, propAsal in pairs(kembalikan) do
				table.insert(rincian, prop .. " (id sama dengan " .. propAsal .. ")")
			end
			Logger.warn("DescriptionManager",
				"Properti dikembalikan karena ID animasi duplikat:",
				table.concat(rincian, ", "))
		end
	end

	local suksesApply, err = pcall(function()
		humanoid:ApplyDescription(desc)
	end)
	if not suksesApply then
		if Logger then
			Logger.warn("DescriptionManager", "ApplyDescription gagal:", err)
		end
		return false
	end

	-- ApplyDescription membuang aksesori fisik → pulihkan
	if langsungTerapkan ~= false then
		PhysicalInstaller.pulihkanSemua(pemain, karakter)
	end

	return true
end

-- =============================================================================
-- 📝 API: Catat Deskripsi Saja (tanpa ApplyDescription)
--    nilaiAsal (opsional, perbaikan r19):
--      Nilai pengembalian saat Take Off. Kalau nil, catatan.asal tidak
--      ditulis → Take Off jatuh ke garis dasar (perilaku lama).
-- =============================================================================
function DescriptionManager.catatSaja(pemain, karakter, kunci, kategori, daftarProp, dataItem, nilaiAsal)
	BaselineManager.catatGarisDasar(pemain, karakter)

	local state = PlayerStateStore.get(pemain)
	local catatan = catatanBaru(state, kunci, kategori, "Deskripsi", dataItem)

	for _, prop in ipairs(daftarProp) do
		local slotKey = SlotResolver.slotDeskripsi(prop)

		if nilaiAsal ~= nil and catatan.properti[prop] ~= true then
			if catatan.asal == nil then catatan.asal = {} end
			catatan.asal[prop] = {
				nilai   = nilaiAsal,
				pemilik = state.slot[slotKey],
			}
		end

		lepaskanKepemilikan(state, slotKey, kunci)
		catatan.properti[prop] = true
		state.slot[slotKey] = kunci
	end
	return true
end

-- =============================================================================
-- 🗑️ API: Lepas Deskripsi Saja
--    Nilai pengembalian dari catatan.asal (r18) atau garis dasar (cadangan).
-- =============================================================================
function DescriptionManager.lepasSaja(pemain, karakter, kunci)
	local state = PlayerStateStore.peek(pemain)
	if not state then return false end

	local catatan = state.item[kunciAman(kunci)]
	if not catatan or not catatan.properti or next(catatan.properti) == nil then
		return false
	end

	local humanoid = karakter:FindFirstChildOfClass("Humanoid")
	if not humanoid then return false end

	local sukses, desc = pcall(function()
		return humanoid:GetAppliedDescription()
	end)
	if not (sukses and desc) then return false end

	local adaPerubahan = false
	local asal = catatan.asal or {}
	local garisDasar = BaselineManager.ambilGarisDasar(pemain)

	for prop in pairs(catatan.properti) do
		local slotKey = SlotResolver.slotDeskripsi(prop)

		-- Urutan sumber nilai pengembalian (r18):
		--   1. catatan.asal[prop].nilai
		--   2. garis dasar
		--   3. 0 (fallback)
		local rekaman = asal[prop]
		local pakaiRekaman = (rekaman ~= nil and rekaman.nilai ~= nil)

		local nilaiAsli = nil
		if pakaiRekaman then
			nilaiAsli = rekaman.nilai
		elseif garisDasar then
			nilaiAsli = bacaProp(garisDasar, prop)
		end
		if nilaiAsli == nil then
			nilaiAsli = 0
		end

		local ok = pcall(function()
			desc[prop] = nilaiAsli
		end)
		if ok then adaPerubahan = true end

		-- Kembalikan kepemilikan ke pemegang sebelumnya
		local pemilikLama = pakaiRekaman and rekaman.pemilik or nil
		local catatanLama = pemilikLama and state.item[kunciAman(pemilikLama)] or nil
		if catatanLama then
			if catatanLama.properti == nil then catatanLama.properti = {} end
			catatanLama.properti[prop] = true
			state.slot[slotKey] = pemilikLama
		else
			state.slot[slotKey] = nil
		end
	end
	catatan.properti = {}
	catatan.asal = nil

	if adaPerubahan then
		local suksesApply, err = pcall(function()
			humanoid:ApplyDescription(desc)
		end)
		if not suksesApply then
			if Logger then
				Logger.warn("DescriptionManager", "ApplyDescription (pulih) gagal:", err)
			end
			return false
		end
		PhysicalInstaller.pulihkanSemua(pemain, karakter)
	end

	return true
end

-- =============================================================================
-- 🔄 API: Ganti Deskripsi Total (untuk Full Body)
-- =============================================================================
function DescriptionManager.gantiTotal(pemain, karakter, kunci, kategori, descBundle, dataItem)
	local humanoid = karakter:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		if Logger then
			Logger.warn("DescriptionManager", "gantiTotal: Humanoid tidak ada")
		end
		return false
	end

	-- 1. Catat garis dasar SEBELUM apa pun berubah
	BaselineManager.catatGarisDasar(pemain, karakter)

	-- 2. Buang seluruh catatan Try lama tanpa restore
	local jumlahDibuang = DescriptionManager.hapusSemuaCatatan(pemain, karakter, true)
	if jumlahDibuang > 0 and Logger then
		Logger.info("DescriptionManager", "Ganti total — catatan lama dibuang:",
			jumlahDibuang)
	end

	-- 3. Buang objek fisik LAMA yang bukan buatan KamarPas
	local jumlahFisik = 0
	for _, o in ipairs(karakter:GetChildren()) do
		if not o:GetAttribute("DariKamarPas")
			and (o:IsA("Accessory") or o:IsA("Shirt")
				or o:IsA("Pants") or o:IsA("ShirtGraphic")) then
			o:Destroy()
			jumlahFisik = jumlahFisik + 1
		end
	end
	if jumlahFisik > 0 and Logger then
		Logger.info("DescriptionManager", "Ganti total — objek fisik lama dibuang:",
			jumlahFisik)
	end

	-- 4. Catat bundle baru
	local state = PlayerStateStore.get(pemain)
	local catatan = catatanBaru(state, kunci, kategori, "Bundle", dataItem)
	catatan.jenisAset = "Bundle"

	-- 5. APPLY TOTAL
	local suksesApply, err = pcall(function()
		humanoid:ApplyDescription(descBundle)
	end)
	if not suksesApply then
		if Logger then
			Logger.warn("DescriptionManager", "gantiTotal: ApplyDescription gagal:", err)
		end
		return false
	end

	-- 6. Pasang kembali item fisik yang masih tercatat
	PhysicalInstaller.pulihkanSemua(pemain, karakter)

	return true
end

-- =============================================================================
-- 🧹 API: Hapus Semua Catatan Item Try
-- =============================================================================
function DescriptionManager.hapusSemuaCatatan(pemain, karakter, tanpaRestore)
	local state = PlayerStateStore.peek(pemain)
	if not state then return 0 end

	local daftarKunci = {}
	for kunci in pairs(state.item) do
		table.insert(daftarKunci, kunci)
	end

	local jumlah = 0
	for _, kunciStr in ipairs(daftarKunci) do
		if state.item[kunciStr] then
			if tanpaRestore then
				DescriptionManager.hapusCatatanTanpaRestore(pemain, kunciStr)
			else
				DescriptionManager.lepasKunciLengkap(pemain, karakter, kunciStr)
			end
			jumlah = jumlah + 1
		end
	end
	return jumlah
end

-- =============================================================================
-- 🗑️ API: Lepas Kunci Lengkap (fisik + deskripsi)
-- =============================================================================
function DescriptionManager.lepasKunciLengkap(pemain, karakter, kunci)
	local state = PlayerStateStore.peek(pemain)
	if not state then return false end

	local kunciStr = kunciAman(kunci)
	if not state.item[kunciStr] then return false end

	-- Fisik dulu
	PhysicalInstaller.lepas(pemain, karakter, kunci)

	-- Deskripsi
	DescriptionManager.lepasSaja(pemain, karakter, kunci)

	-- Hapus catatan
	state.item[kunciStr] = nil
	for i, k in ipairs(state.urutan) do
		if kunciAman(k) == kunciStr then
			table.remove(state.urutan, i)
			break
		end
	end

	return true
end

-- =============================================================================
-- 🗑️ API: Hapus Catatan Tanpa Restore (Take Off → Blocky)
-- =============================================================================
function DescriptionManager.hapusCatatanTanpaRestore(pemain, kunci)
	local state = PlayerStateStore.peek(pemain)
	if not state then return false end

	local kunciStr = kunciAman(kunci)
	local catatan = state.item[kunciStr]
	if not catatan then return false end

	-- Hapus slot fisik (destroy objek tanpa restore)
	for _, slotKey in ipairs(catatan.slotFisik or {}) do
		local objek = state.objekKamarPas[slotKey]
		if objek then
			objek:Destroy()
		end
		state.objekKamarPas[slotKey] = nil
		state.slot[slotKey] = nil
		state.template[slotKey] = nil

		local daftarAsli = state.fisikAsli[slotKey]
		if daftarAsli then
			for _, asli in ipairs(daftarAsli) do
				if asli then asli:Destroy() end
			end
			state.fisikAsli[slotKey] = nil
		end
	end
	catatan.slotFisik = {}

	-- Lepaskan slot deskripsi
	for prop in pairs(catatan.properti or {}) do
		state.slot[SlotResolver.slotDeskripsi(prop)] = nil
	end
	catatan.properti = {}

	-- Hapus catatan
	state.item[kunciStr] = nil
	for i, k in ipairs(state.urutan) do
		if kunciAman(k) == kunciStr then
			table.remove(state.urutan, i)
			break
		end
	end

	if Logger then
		Logger.debug("DescriptionManager", "Catatan dihapus tanpa restore:", kunci)
	end
	return true
end

-- =============================================================================
-- 👕 API: Bawa Aset dari Karakter Sebelumnya ke Deskripsi Tujuan
--    Dipakai BodyService pada mode TUBUH (Full Body / karakter utuh).
--
--    Kenapa perlu: gantiTotal() mengganti SELURUH HumanoidDescription dengan
--    deskripsi bundle. Semua aset yang sedang dipakai pemain (baju, celana,
--    graphic t-shirt, wajah, rambut, topi, aksesori) ikut hilang — inilah sebab
--    Try sebuah karakter membuat avatar pemain jadi gundul.
--
--    Fungsi ini MENGGABUNGKAN aset itu ke deskripsi tujuan SEBELUM deskripsi
--    dipakai, jadi tetap hanya ada SATU ApplyDescription di gantiTotal.
--
--    Yang TIDAK dibawa: bagian tubuh (Head/Torso/Lengan/Kaki), warna, dan skala.
--    Kalau itu ikut dibawa, karakter yang dicoba akan hancur — tubuhnya jadi
--    milik avatar lama, bukan milik karakter Try.
--
--    Aset yang tidak dikenal build ini akan dilewati (pcall), bukan memaksa —
--    "jika ada aset tertentu tidak bisa terpasang, biarkan apa adanya".
--
--    Kembalian: (jumlahDibawa, jumlahDilewati)
-- =============================================================================

-- Aset pakai yang BUKAN aksesori — disimpan sebagai properti angka.
local PROP_ASET_ANGKA = { "Shirt", "Pants", "GraphicTShirt", "Face" }

-- Slot aksesori — disimpan sebagai properti teks (boleh berisi daftar koma).
local PROP_ASET_SLOT = {
	"HairAccessory", "HatAccessory", "FaceAccessory",
	"NeckAccessory", "ShouldersAccessory", "FrontAccessory",
	"BackAccessory", "WaistAccessory",
}

function DescriptionManager.gabungAsetAsal(descTujuan, descAsal)
	if not (descTujuan and descAsal) then return 0, 0 end

	local dibawa, dilewati = 0, 0
	local daftar = {}

	-- 1) Pakaian & wajah (properti angka)
	for _, prop in ipairs(PROP_ASET_ANGKA) do
		local okAsal, nilaiAsal = pcall(function() return descAsal[prop] end)
		if okAsal and type(nilaiAsal) == "number" and nilaiAsal > 0 then
			local okTulis = pcall(function()
				descTujuan[prop] = nilaiAsal
			end)
			if okTulis then
				dibawa = dibawa + 1
				table.insert(daftar, { prop = prop, id = nilaiAsal })
			else
				dilewati = dilewati + 1
			end
		end
	end

	-- 2) Slot aksesori (rambut, topi, kacamata, sayap, punggung, pinggang…)
	--    Dibawa lewat PROPERTI SLOT, bukan lewat SetAccessories().
	--
	--    Diuji pada avatar hidup: memulihkan aksesori lewat daftar membuat
	--    ApplyDescription() gagal dengan "common assets in different
	--    properties" sehingga karakter Try tidak terpasang sama sekali.
	--    Properti slot tidak pernah memicu galat itu.
	--
	--    Nilai slot sah berisi beberapa id dipisah koma, jadi penggabungan
	--    dilakukan per-id dengan pembuangan duplikat — inilah yang membuat
	--    rambut MENUMPUK, sesuai perilaku HairService yang sudah ada.
	-- Kumpulkan SELURUH id aksesori yang sudah dipegang deskripsi tujuan, supaya
	-- aset yang sama tidak masuk dua kali lewat jalur berbeda (properti slot
	-- vs daftar aksesori). Duplikasi lintas representasi itulah yang memicu
	-- "common assets in different properties".
	local idTujuan = {}
	local okAccTujuan, accTujuan = pcall(function()
		return descTujuan:GetAccessories(true)
	end)
	if okAccTujuan and type(accTujuan) == "table" then
		for _, entri in ipairs(accTujuan) do
			local id = tonumber(entri.AssetId)
			if id then
				idTujuan[tostring(id)] = true
			end
		end
	end

	for _, prop in ipairs(PROP_ASET_SLOT) do
		local okAsal, nilaiAsal = pcall(function() return descAsal[prop] end)
		if okAsal and type(nilaiAsal) == "string" and nilaiAsal ~= "" then
			local okTujuan, nilaiTujuan = pcall(function() return descTujuan[prop] end)

			local sudah, gabung = {}, {}
			local function masukkan(teks, lewatiBilaDiTujuan)
				if type(teks) ~= "string" then return end
				for id in string.gmatch(teks, "%d+") do
					if not sudah[id] and not (lewatiBilaDiTujuan and idTujuan[id]) then
						sudah[id] = true
						table.insert(gabung, id)
					end
				end
			end

			masukkan(okTujuan and nilaiTujuan or "", false)
			local sebelum = #gabung
			masukkan(nilaiAsal, true)
			local tambah = #gabung - sebelum

			if tambah > 0 then
				local okTulis = pcall(function()
					descTujuan[prop] = table.concat(gabung, ",")
				end)
				if okTulis then
					dibawa = dibawa + tambah
					for i = sebelum + 1, #gabung do
						table.insert(daftar, { prop = prop, id = tonumber(gabung[i]) })
					end
				else
					dilewati = dilewati + tambah
				end
			end
		end
	end

	if Logger then
		Logger.debug("DescriptionManager", "Aset dibawa ke deskripsi tujuan:",
			dibawa, "dibawa |", dilewati, "dilewati")
	end

	return dibawa, dilewati, daftar
end

-- =============================================================================
-- 🏷️ PENANDA VERSI
-- =============================================================================
DescriptionManager.VERSI = "v2.0-sprint2b"

return DescriptionManager