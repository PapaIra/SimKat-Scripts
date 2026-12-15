-- =============================================================================
-- CATATAN VERSI - putaran 2026-11-30 (lanjutan)
--
-- Perubahan pada putaran ini:
--   - pasang() mengembalikan daftar item yang TERSINGKIR dari slotnya.
--   - pulihkanSemua: slot yang sudah terisi sisa bundle dilewati (sepatu tidak lagi sebelah).
-- =============================================================================
-- =============================================================================
-- CATATAN VERSI - sesi perbaikan 2026-11-28 s/d 2026-11-30
-- Konstanta versi modul: v2.0-sprint2b (tidak diubah)
--
-- Perubahan sesi ini:
--   - AssetLoader disimpan dari deps (sudah terdaftar resmi di Bootstrap).
--   - selaraskanAksesori(): sumber kebenaran tunggal, objek fisik dipaksa sama dengan deskripsi.
--   - pulihkanCadangan(): memulihkan profil dari cadangan lewat pulihkanSemua yang sudah teruji.
-- =============================================================================
-- 🔧 PHYSICAL INSTALLER — PEMASANG OBJEK FISIK UNTUK KAMAR PAS V2
--    ModuleScript di ServerScriptService.Core
-- =============================================================================
--
--  TANGGUNG JAWAB
--    Memasang/melepas objek fisik (Accessory/Shirt/Pants/ShirtGraphic) ke
--    karakter, termasuk:
--      - Singkirkan penghuni slot lama (escrow)
--      - Tandai objek baru (DariKamarPas)
--      - Simpan template untuk dipasang ulang
--      - Pulihkan objek fisik setelah ApplyDescription
--
--  KEUNTUNGAN vs V1
--    - V1: statePerPemain[pemain] diakses langsung
--    - V2: lewat PlayerStateStore.get(pemain)
--    - V1: semua di UtilKamarPas (God Object)
--    - V2: modul khusus physical install
--
--  ATURAN PENTING
--    AddAccessory MENOLAK aksesori bertipe Unknown → pulihkanTipeAksesori()
--    HARUS dipanggil sebelum AddAccessory.
--    AddAccessory return nil (baik berhasil/gagal) → cek Parent untuk tahu.
--
--  CARA PAKAI
--    local PhysicalInstaller = require(...Core.PhysicalInstaller)
--    PhysicalInstaller.init({ Logger=..., PlayerStateStore=..., SlotResolver=... })
--
--    PhysicalInstaller.pasang(pemain, karakter, kunci, kategori, objek, "Accessory", dataItem)
--    PhysicalInstaller.catatSaja(pemain, karakter, kunci, kategori, slotKey, objek, dataItem)
--    PhysicalInstaller.pulihkanSemua(pemain, karakter)
--    PhysicalInstaller.lepas(pemain, karakter, kunci)
--
--  API PUBLIK
--    PhysicalInstaller.init(deps)
--    PhysicalInstaller.pasang(pemain, karakter, kunci, kategori, objek, jenisAset, dataItem)
--    PhysicalInstaller.catatSaja(pemain, karakter, kunci, kategori, slotKey, objek, dataItem)
--    PhysicalInstaller.pulihkanSemua(pemain, karakter)
--    PhysicalInstaller.lepas(pemain, karakter, kunci)
--    PhysicalInstaller.singkirkanPenghuni(state, karakter, slotKey)
--    PhysicalInstaller.pulihkanTipeAksesori(objek)
--    PhysicalInstaller.buatTemplate(objek)
--    PhysicalInstaller.klonDariTemplate(state, slotKey)
-- =============================================================================

local PhysicalInstaller = {}

-- =============================================================================
-- 🔗 DEPENDENSI
-- =============================================================================
local Logger = nil
local EventBus = nil
local PlayerStateStore = nil
local SlotResolver = nil
local AssetLoader = nil

-- =============================================================================
-- 🔧 HELPER: Kunci aman (string)
-- =============================================================================
local function kunciAman(kunci)
	return tostring(kunci)
end

-- =============================================================================
-- 🩹 API: Pulihkan Tipe Aksesori dari Attachment
--    AddAccessory MENOLAK aksesori bertipe Unknown. Aset dari LoadAsset
--    sering tiba Unknown, padahal attachment-nya jelas.
-- =============================================================================
function PhysicalInstaller.pulihkanTipeAksesori(objek)
	if not objek or not objek:IsA("Accessory") then return end

	local tipeSekarang = objek.AccessoryType
	if tipeSekarang and tipeSekarang ~= Enum.AccessoryType.Unknown then
		return
	end

	local handle = objek:FindFirstChild("Handle")
	local att = handle and handle:FindFirstChildOfClass("Attachment")
	if not att then return end

	local tipeBaru = SlotResolver.PETA_ATTACHMENT_KE_TIPE[att.Name]
	if not tipeBaru then return end

	local sukses = pcall(function()
		objek.AccessoryType = tipeBaru
	end)
	if sukses and Logger then
		Logger.debug("PhysicalInstaller", "Tipe aksesori dipulihkan:",
			att.Name, "→", tipeBaru.Name)
	end
end

-- =============================================================================
-- 🏷️ API: Tandai Objek Sebagai Milik KamarPas
-- =============================================================================
local function tandai(klon, assetId)
	if not klon then return end
	klon:SetAttribute("DariKamarPas", true)
	klon:SetAttribute("KamarPasAssetId", tostring(assetId))
end
PhysicalInstaller.tandai = tandai

-- =============================================================================
-- 🧊 API: Buat Template Objek
--    Cetakan disimpan supaya pulihkanSemua bisa klon tanpa InsertService.
-- =============================================================================
function PhysicalInstaller.buatTemplate(objek)
	if not objek then return nil end
	local archivableAsli = objek.Archivable
	local sukses, klon = pcall(function()
		objek.Archivable = true
		local k = objek:Clone()
		objek.Archivable = archivableAsli
		return k
	end)
	if sukses and klon then
		klon.Archivable = true
		return klon
	end
	return nil
end

function PhysicalInstaller.klonDariTemplate(state, slotKey)
	local cetakan = state.template[slotKey]
	if not cetakan then return nil end
	local sukses, klon = pcall(function()
		return cetakan:Clone()
	end)
	if sukses and klon then
		klon.Archivable = true
		return klon
	end
	return nil
end

-- =============================================================================
-- 🧹 API: Singkirkan Penghuni Asli di Slot
--    Objek disimpan (Parent = nil), BUKAN di-Destroy, supaya bisa dipasang
--    kembali saat item Try dilepas.
-- =============================================================================
function PhysicalInstaller.singkirkanPenghuni(state, karakter, slotKey)
	local daftar = state.fisikAsli[slotKey]
	if not daftar then
		daftar = {}
		state.fisikAsli[slotKey] = daftar
	end

	for _, anak in ipairs(karakter:GetChildren()) do
		if not anak:GetAttribute("DariKamarPas") then
			local slotAnak = SlotResolver.slotDariObjek(anak)
			if slotAnak == slotKey and anak.Parent == karakter then
				anak.Parent = nil
				table.insert(daftar, anak)
			end
		end
	end
end

-- =============================================================================
-- ⚙️ API: Inisialisasi
-- =============================================================================
function PhysicalInstaller.init(deps)
	deps = deps or {}
	Logger = deps.Logger
	EventBus = deps.EventBus
	PlayerStateStore = deps.PlayerStateStore
	SlotResolver = deps.SlotResolver
	AssetLoader = deps.AssetLoader

	if Logger then
		Logger.info("PhysicalInstaller", "Diinisialisasi")
	end
	return true
end

-- =============================================================================
-- 📦 INTERNAL: Pasang Satu Objek ke Slot
-- =============================================================================
local function pasangSatuObjek(state, karakter, pemain, kunci, kategori, dataItem, objek)
	if not objek then return nil end

	local slotKey = SlotResolver.slotDariObjek(objek)
	if not slotKey then
		if Logger then
			Logger.warn("PhysicalInstaller", "Tidak bisa tentukan slot untuk:",
				objek.Name)
		end
		objek:Destroy()
		return nil
	end

	-- Satu item per slot.
	--
	--    Mengganti pemilik slot berarti item lama DILEPAS dari state — tetapi
	--    panel klien tidak ikut tahu. Akibatnya kotak item lama tetap tampil
	--    walau karakternya sudah memakai item baru (gejala "kotak A masih ada
	--    padahal fitting room sudah berganti ke sepatu B"). Pemanggil mendapat
	--    daftar kunci yang tersingkir supaya bisa mengabari panel.
	local kunciLama = state.slot[slotKey]
	local tersingkir = nil
	if kunciLama and kunciLama ~= kunci then
		local catatanLama = state.item[kunciAman(kunciLama)]
			tersingkir = {
			kunci    = kunciLama,
			dataItem = catatanLama and catatanLama.dataItem or nil,
			kategori = catatanLama and catatanLama.kategori or nil,
			slotKey  = slotKey,
		}
		PhysicalInstaller.lepas(pemain, karakter, kunciLama)

		-- ADDED: forget the replaced record, otherwise it is saved and replayed as a ghost box.
		if catatanLama and next(catatanLama.properti or {}) == nil then
			state.item[kunciAman(kunciLama)] = nil
			for i, k in ipairs(state.urutan) do
				if kunciAman(k) == kunciAman(kunciLama) then
					table.remove(state.urutan, i)
					break
				end
			end
		end
	end

	-- Kalau item yang SAMA dipasang ulang ke slot yang sama
	if state.item[kunciAman(kunci)] and state.slot[slotKey] == kunci then
		PhysicalInstaller.lepas(pemain, karakter, kunci)
	end

	PhysicalInstaller.singkirkanPenghuni(state, karakter, slotKey)

	tandai(objek, kunci)

	-- Template disimpan SEBELUM objek dipindahkan ke karakter
	state.template[slotKey] = PhysicalInstaller.buatTemplate(objek)
		or state.template[slotKey]

	if objek:IsA("Accessory") then
		local humanoid = karakter:FindFirstChildOfClass("Humanoid")
		if not humanoid then
			objek:Destroy()
			return nil
		end

		PhysicalInstaller.pulihkanTipeAksesori(objek)

		local sukses, err = pcall(function()
			humanoid:AddAccessory(objek)
		end)

		if not sukses then
			if Logger then
				Logger.warn("PhysicalInstaller", "AddAccessory error:", tostring(err))
			end
			objek:Destroy()
			return nil
		end

		-- AddAccessory selalu return nil → cek Parent
		if objek.Parent ~= karakter then
			if Logger then
				Logger.warn("PhysicalInstaller", "AddAccessory tidak menempelkan:",
					objek.Name, "| type:", tostring(objek.AccessoryType),
					"| parent:", tostring(objek.Parent))
			end
			objek:Destroy()
			return nil
		end
	else
		objek.Parent = karakter
	end

	state.slot[slotKey] = kunci
	state.objekKamarPas[slotKey] = objek

	-- Catat/buat catatan
	local catatan = state.item[kunciAman(kunci)]
	if not catatan then
		catatan = {
			kunci         = kunci,
			assetId       = tonumber(kunci) or kunci,
			kategori      = kategori,
			jenisAset     = "Accessory",
			slotFisik     = {},
			properti      = {},
			dataItem      = dataItem,
		}
		state.item[kunciAman(kunci)] = catatan
		table.insert(state.urutan, kunci)
	end
	catatan.kategori = kategori or catatan.kategori
	catatan.dataItem = dataItem or catatan.dataItem

	-- Cegah slotKey tercatat dua kali
	local sudahTercatat = false
	for _, s in ipairs(catatan.slotFisik) do
		if s == slotKey then sudahTercatat = true break end
	end
	if not sudahTercatat then
		table.insert(catatan.slotFisik, slotKey)
	end

	return slotKey, tersingkir
end

-- =============================================================================
-- 📦 API: Pasang Objek Fisik (bisa array)
-- =============================================================================
function PhysicalInstaller.pasang(pemain, karakter, kunci, kategori, objekBaru, jenisAset, dataItem)
	if not objekBaru then return nil end

	local state = PlayerStateStore.get(pemain)
	local daftar = (type(objekBaru) == "table") and objekBaru or { objekBaru }

	local slotPertama = nil
	local jumlahBerhasil = 0
	local tersingkirSemua = {}

	for _, objek in ipairs(daftar) do
		local slotKey, tersingkir = pasangSatuObjek(
			state, karakter, pemain, kunci, kategori, dataItem, objek
		)
		if slotKey then
			jumlahBerhasil = jumlahBerhasil + 1
			if not slotPertama then
				slotPertama = slotKey
			end
		end
		if tersingkir then
			table.insert(tersingkirSemua, tersingkir)
		end
	end

	if jumlahBerhasil == 0 then
		return nil, tersingkirSemua
	end

	local catatan = state.item[kunciAman(kunci)]
	if catatan then
		catatan.kategori  = kategori or catatan.kategori
		catatan.jenisAset = jenisAset or catatan.jenisAset or "Accessory"
		catatan.dataItem  = dataItem or catatan.dataItem
	end

	-- Kembalian kedua: item yang tersingkir dari slotnya. Pemanggil memakainya
	-- untuk mengabari Panel Item Aktif supaya kotak item lama ikut hilang.
	return slotPertama, tersingkirSemua
end

-- =============================================================================
-- 📝 API: Catat Objek Fisik yang Sudah Dipasang Sendiri
--    Dipakai LogicHair & LogicAccessories yang SENGAJA menumpuk tanpa batas.
--    Mereka memanggil AddAccessory sendiri, jadi tidak boleh lewat pasang()
--    (yang menyingkirkan penghuni slot).
-- =============================================================================
function PhysicalInstaller.catatSaja(pemain, karakter, kunci, kategori, slotKey, objek, dataItem)
	if not slotKey or not objek then return false end

	-- Garis dasar harus ada untuk Reset
	if not BaselineManager then
		-- Fallback: panggil BaselineManager lewat CoreRegistry
		local CoreRegistry = require(script.Parent.CoreRegistry)
		BaselineManager = CoreRegistry.get("BaselineManager")
	end
	if BaselineManager then
		BaselineManager.catatGarisDasar(pemain, karakter)
	end

	local state = PlayerStateStore.get(pemain)

	local kunciStr = kunciAman(kunci)
	local catatan = state.item[kunciStr]
	if not catatan then
		catatan = {
			kunci     = kunci,
			assetId   = tonumber(kunci) or kunci,
			kategori  = kategori,
			jenisAset = "Accessory",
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

	state.slot[slotKey] = kunci
	state.objekKamarPas[slotKey] = objek
	state.template[slotKey] = PhysicalInstaller.buatTemplate(objek)
		or state.template[slotKey]

	local sudahTercatat = false
	for _, s in ipairs(catatan.slotFisik) do
		if s == slotKey then sudahTercatat = true break end
	end
	if not sudahTercatat then
		table.insert(catatan.slotFisik, slotKey)
	end

	return true
end

-- =============================================================================
-- ♻️ API: Pulihkan Semua Objek Fisik
--    Dipanggil setiap ApplyDescription, karena engine membuang aksesori kita.
--    Memakai TEMPLATE — tidak ada permintaan jaringan berulang.
-- =============================================================================
function PhysicalInstaller.pulihkanSemua(pemain, karakter)
	local state = PlayerStateStore.peek(pemain)
	if not state then return end

	local humanoid = karakter:FindFirstChildOfClass("Humanoid")
	if not humanoid then return end

	local urutan = table.clone(state.urutan)
	local jumlahDipulihkan = 0
	local jumlahGagal = 0

	-- 🥾 Cache muat per kunci: satu item bisa berupa BUNDLE yang berisi
	--    beberapa objek (mis. sepasang sepatu = kiri + kanan). Tanpa drainase
	--    di bawah, hanya objek pertama yang kembali dan sepatu tampak sebelah.
	local cacheMuat = {}

	-- [1] CHANGED: now receives `catatan` so it can register the object under
	--     the slot key the record actually owns.
	local function tempelkan(objekBaru, slotKey, kunci, catatan)
		if not objekBaru then return false end
		tandai(objekBaru, kunci)

		if objekBaru:IsA("Accessory") then
			PhysicalInstaller.pulihkanTipeAksesori(objekBaru)
			local suksesAcc = pcall(function()
				humanoid:AddAccessory(objekBaru)
			end)
			if not suksesAcc or objekBaru.Parent ~= karakter then
				if Logger then
					Logger.warn("PhysicalInstaller",
						"Gagal menempelkan ulang aksesori:", objekBaru.Name)
				end
				objekBaru:Destroy()
				return false
			end
		elseif objekBaru:IsA("Decal") then
			local kepalaDecal = karakter:FindFirstChild("Head")
			if kepalaDecal then
				objekBaru.Name = "MakeupDecal"
				objekBaru.Parent = kepalaDecal
			else
				objekBaru:Destroy()
				return false
			end
		else
			objekBaru.Parent = karakter
		end

		-- Register under the slot key the record actually owns. Stacking
		-- services (Hair/Accessories) use unique keys like "acc:hair_<id>_...",
		-- while slotDariObjek returns the generic attachment key. lepas()
		-- looks objects up by catatan.slotFisik, so we must store it there.
		local slotNyata = SlotResolver.slotDariObjek(objekBaru)
		local slotCatat = slotKey
		if slotNyata and table.find(catatan.slotFisik, slotNyata) then
			slotCatat = slotNyata   -- e.g. second shoe of a bundle
		end

		state.objekKamarPas[slotCatat] = objekBaru
		state.slot[slotCatat] = kunci
		return slotCatat
	end

	for _, kunci in ipairs(urutan) do
		local catatan = state.item[kunciAman(kunci)]
		if catatan and catatan.slotFisik and #catatan.slotFisik > 0 then
			-- 🩹 Slot yang sudah terisi oleh SISA BUNDLE pada proses yang sama
			--    harus dilewati.
			local diisiPass = {}

			for _, slotKey in ipairs(table.clone(catatan.slotFisik)) do
				if diisiPass[slotKey] then
					continue
				end
				-- Buang sisa objek lama
				local lama = state.objekKamarPas[slotKey]
				if lama and lama.Parent then
					lama:Destroy()
				end
				state.objekKamarPas[slotKey] = nil

				-- Sisa penghuni buatan engine
				state.fisikAsli[slotKey] = nil
				PhysicalInstaller.singkirkanPenghuni(state, karakter, slotKey)

				local objekBaru = PhysicalInstaller.klonDariTemplate(state, slotKey)

				if not objekBaru and AssetLoader then
					local kunciStr = kunciAman(kunci)
					local daftar = cacheMuat[kunciStr]

					if not daftar then
						local jenisAsetEfektif = catatan.jenisAset
						for _, kunciSlot in ipairs(catatan.slotFisik) do
							if kunciSlot and string.sub(kunciSlot, 1, 6) == "cloth:" then
								jenisAsetEfektif = "Otomatis"
								break
							end
						end
						local hasil = AssetLoader.muat(catatan.assetId, jenisAsetEfektif)
						daftar = (type(hasil) == "table") and hasil
							or ((hasil and { hasil }) or {})
						cacheMuat[kunciStr] = daftar
					end

					if #daftar > 0 then
						objekBaru = table.remove(daftar, 1)
					end
				end

				-- [2] CHANGED: use the slot returned by tempelkan()
				local slotTempel = tempelkan(objekBaru, slotKey, kunci, catatan)
				if slotTempel then
					diisiPass[slotTempel] = true
					jumlahDipulihkan = jumlahDipulihkan + 1
				end

				-- Isi bundle yang tersisa (mis. sepatu satunya) ikut ditempelkan
				local kunciStr = kunciAman(kunci)
				local sisa = cacheMuat[kunciStr]
				while type(sisa) == "table" and #sisa > 0 do
					local tambahan = table.remove(sisa, 1)
					-- [3] CHANGED: pass `catatan`
					local hasilTempel = tempelkan(tambahan, slotKey, kunci, catatan)
					if hasilTempel then
						diisiPass[hasilTempel] = true
						jumlahDipulihkan = jumlahDipulihkan + 1
					else
						if tambahan and tambahan.Parent == nil then
							tambahan:Destroy()
						end
					end
				end
			end

			-- 🔢 Prioritas 2: hitung slot yang gagal dipulihkan
			for _, slotKey in ipairs(catatan.slotFisik) do
				if not diisiPass[slotKey] then
					jumlahGagal = jumlahGagal + 1
				end
			end
		end
	end

	if jumlahDipulihkan > 0 and Logger then
		Logger.debug("PhysicalInstaller", "Dipulihkan:", jumlahDipulihkan,
			"objek fisik untuk", pemain.Name)
	end

	if jumlahGagal > 0 and Logger then
		Logger.warn("PhysicalInstaller", "Gagal memulihkan:", jumlahGagal,
			"item fisik untuk", pemain.Name)
	end
end

-- =============================================================================
-- 🗑️ API: Lepas Satu Item Fisik
-- =============================================================================
function PhysicalInstaller.lepas(pemain, karakter, kunci)
	local state = PlayerStateStore.peek(pemain)
	if not state then return false end

	local kunciStr = kunciAman(kunci)
	local catatan = state.item[kunciStr]
	if not catatan then return false end

	local humanoid = karakter:FindFirstChildOfClass("Humanoid")

	for _, slotKey in ipairs(catatan.slotFisik or {}) do
		local objek = state.objekKamarPas[slotKey]
		if objek then
			objek:Destroy()
		end
		state.objekKamarPas[slotKey] = nil
		state.slot[slotKey] = nil
		state.template[slotKey] = nil

		-- Kembalikan objek asli yang tadi disingkirkan
		local daftarAsli = state.fisikAsli[slotKey]
		if daftarAsli then
			for _, asli in ipairs(daftarAsli) do
				if asli and asli.Parent == nil then
					local slotAsli = SlotResolver.slotDariObjek(asli)
					if slotAsli then
						if asli:IsA("Accessory") and humanoid then
							PhysicalInstaller.pulihkanTipeAksesori(asli)
							pcall(function()
								humanoid:AddAccessory(asli)
							end)
						else
							asli.Parent = karakter
						end
					end
				end
			end
			state.fisikAsli[slotKey] = nil
		end
	end
	catatan.slotFisik = {}

	return true
end

-- =============================================================================
-- 🧭 SELARASKAN OBJEK FISIK DENGAN DESKRIPSI
--
--    DESKRIPSI HUMANOID ADALAH SUMBER KEBENARAN TUNGGAL.
--    Objek fisik hanyalah proyeksi darinya.
--
--    Sebelum ini ada tiga catatan yang bisa saling bertentangan — properti
--    slot (HairAccessory, HatAccessory, …), daftar aksesori di dalam deskripsi,
--    dan objek fisik yang menempel di karakter — sehingga setiap perbaikan
--    harus menambal ketiganya satu per satu. Akibat yang sudah terjadi:
--
--      • Take Off melaporkan berhasil, tetapi aset masih menempel;
--      • aksesori lain ikut hilang sehingga karakter tampak botak;
--      • ApplyDescription berikutnya ditolak karena deskripsi dan objek
--        bertentangan -> Try sesudahnya ikut macet.
--
--    Fungsi ini menutup seluruh ketidakcocokan itu:
--      (1) objek proyeksi yang id-nya TIDAK lagi tercatat di deskripsi dibuang;
--      (2) setiap aksesori yang tercatat tetapi belum berwujud dibentuk.
--
--    Aksesori KamarPas (bertanda DariKamarPas) TIDAK PERNAH disentuh: mereka
--    memang sengaja berada di luar deskripsi.
--    Objek hasil kerja engine (tanpa penanda) juga dibiarkan — id-nya tidak
--    bisa dipastikan, jadi tidak boleh dihapus berdasarkan dugaan.
--
--    Kembalian: jumlahDibentuk, jumlahDibuang
-- =============================================================================
local function idProyeksi(objek)
	local atribut = objek:GetAttribute("DariDeskripsi")
	if atribut ~= nil then
		return tonumber(atribut)
	end
	return nil
end

local function penandaKamarPas(objek)
	local nilai = objek:GetAttribute("DariKamarPas")
	return nilai ~= nil and nilai ~= false
end

function PhysicalInstaller.selaraskanAksesori(pemain, karakter)
	if not karakter then return 0, 0 end

	local humanoid = karakter:FindFirstChildOfClass("Humanoid")
	if not humanoid then return 0, 0 end

	local okDesc, desc = pcall(function()
		return humanoid:GetAppliedDescription()
	end)
	if not (okDesc and desc) then return 0, 0 end

	local okDaftar, daftar = pcall(function()
		return desc:GetAccessories(true)
	end)
	if not (okDaftar and type(daftar) == "table") then return 0, 0 end

	-- id yang diakui deskripsi, dikelompokkan per tipe (tanpa duplikat)
	local idSah = {}
	local idPerTipe, urutanTipe = {}, {}
	for _, entri in ipairs(daftar) do
		local id = tonumber(entri.AssetId)
		if id and id > 0 then
			idSah[id] = true
			local tipe = entri.AccessoryType
			if tipe then
				local daftarTipe = idPerTipe[tipe]
				if not daftarTipe then
					daftarTipe = {}
					idPerTipe[tipe] = daftarTipe
					table.insert(urutanTipe, tipe)
				end
				if not table.find(daftarTipe, id) then
					table.insert(daftarTipe, id)
				end
			end
		end
	end

	-- (1) Buang proyeksi yang tidak lagi diakui deskripsi
	local dibuang = 0
	local punya = {}
	for _, o in ipairs(karakter:GetChildren()) do
		if o:IsA("Accessory") then
			if penandaKamarPas(o) then
				-- di luar deskripsi secara sengaja: jangan dihitung, jangan disentuh
			else
				local idObjek = idProyeksi(o)
				if idObjek and not idSah[idObjek] then
					o:Destroy()
					dibuang = dibuang + 1
				else
					punya[o.AccessoryType] = (punya[o.AccessoryType] or 0) + 1
				end
			end
		end
	end

	-- (2) Bentuk aksesori yang tercatat tetapi belum berwujud
	local dibuat = 0
	if AssetLoader and type(AssetLoader.muat) == "function" then
		for _, tipe in ipairs(urutanTipe) do
			local ids = idPerTipe[tipe]
			local ada = punya[tipe] or 0

			for i = ada + 1, #ids do
				local okMuat, isi = pcall(function()
					return AssetLoader.muat(ids[i], "Accessory")
				end)

				if okMuat and isi then
					local objek = isi
					if type(isi) == "table" then objek = isi[1] end

					if objek and objek:IsA("Accessory") then
						-- Tipe WAJIB disetel: hasil muat sering bertipe Unknown,
						-- dan aksesori Unknown tidak menempel di slot yang benar.
						pcall(function() objek.AccessoryType = tipe end)
						pcall(function()
							objek:SetAttribute("DariDeskripsi", tostring(ids[i]))
						end)

						local okTempel = pcall(function()
							humanoid:AddAccessory(objek)
						end)

						if okTempel and objek.Parent == karakter then
							dibuat = dibuat + 1
							punya[tipe] = (punya[tipe] or 0) + 1
						elseif objek.Parent == nil then
							objek:Destroy()
						end
					elseif objek then
						objek:Destroy()
					end
				end
			end
		end
	end

	if Logger and (dibuang > 0 or dibuat > 0) then
		Logger.info("PhysicalInstaller", "Selaras aksesori:",
			(pemain and pemain.Name) or "?",
			"| dibuang:", dibuang, "| dibentuk:", dibuat)
	end

	return dibuat, dibuang
end

function PhysicalInstaller.pulihkanCadangan(pemain, karakter)
	if not (pemain and karakter) then return {}, 0 end
	if not karakter:FindFirstChildOfClass("Humanoid") then return {}, 0 end

	local cadangan = PlayerStateStore.ambilCadangan(pemain)
	if not cadangan then
		return {}, 0
	end

	local state = PlayerStateStore.get(pemain)
	if not state then
		return {}, 0
	end

	-- Kalau pemain sudah memasang item BARU sejak respawn, jangan ditimpa
	-- dengan catatan lama.
	for _ in pairs(state.item or {}) do
		return {}, 0
	end

	-- Kembalikan catatan ke state yang baru, lalu serahkan pembangunan objek
	-- fisik kepada pulihkanSemua() — logika yang sudah teruji, tidak diduplikasi.
	state.item     = cadangan.item
	state.slot     = cadangan.slot
	state.urutan   = cadangan.urutan
	state.template = cadangan.template

	PhysicalInstaller.pulihkanSemua(pemain, karakter)

	-- Daftar entri untuk panel: apa yang benar-benar aktif sekarang.
	local entri = {}
	local jumlah = 0
	for _, kunci in ipairs(state.urutan or {}) do
		local catatan = state.item[kunciAman(kunci)]
		if catatan then
			jumlah = jumlah + 1
			table.insert(entri, {
				kunci     = kunci,
				kategori  = catatan.kategori,
				dataItem  = catatan.dataItem,
				slotKunci = catatan.slotFisik and catatan.slotFisik[1] or nil,
			})
		end
	end

	if Logger then
		Logger.info("PhysicalInstaller", "Cadangan profil dipulihkan:",
			pemain.Name, "| item:", jumlah)
	end

	return entri, jumlah
end

-- =============================================================================
-- 🏷️ PENANDA VERSI
-- =============================================================================
PhysicalInstaller.VERSI = "v2.0-sprint2b"

-- Lazy require untuk BaselineManager (hindari circular)
local BaselineManager = nil

return PhysicalInstaller
