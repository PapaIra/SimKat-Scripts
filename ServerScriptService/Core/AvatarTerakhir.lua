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
-- CATATAN VERSI - sesi perbaikan 2026-11-28 s/d 2026-11-30
-- Konstanta versi modul: v1.0 (tidak diubah)
--
-- Perubahan sesi ini:
--   - sinkronkanTampilan(): Cermin + panel diselaraskan 0,8/2,0/3,5 detik setelah karakter siap.
--   - Rekaman memuat barang KamarPas, bagian animasi, aksesori deskripsi, dan item bundle.
--   - Animasi dipulihkan lewat petaDariAnimate/tulisIdKeAnimate AnimationsService.
--   - Diagnostik isi karakter setelah rekaman dipasang (Head/Shirt/Pants/Hair/aksesori).
-- =============================================================================
-- 💾 AVATAR TERAKHIR — REKAMAN KARAKTER TERAKHIR + PENJAGA BASELINE
--    ModuleScript di ServerScriptService.Core
-- =============================================================================
--
--  TUGAS
--    1. Merekam otomatis karakter TERAKHIR yang dipakai setiap pemain
--       (seluruh HumanoidDescription: tubuh, warna, skala, aset pakai,
--       aksesori termasuk yang berlapis, dan properti animasi) ke DataStore.
--    2. Memasang rekaman itu setiap kali karakter muncul — SPAWN maupun
--       RESPAWN — sehingga pemain masuk dengan karakter yang sama seperti
--       saat ia terakhir keluar.
--    3. Menjaga agar BASELINE (acuan tombol Reset) tetap menunjuk ke avatar
--       Roblox ASLI, bukan ke karakter Try yang sedang dipasang.
--
--  KENAPA PENJAGA BASELINE PERLU ADA
--    BaselineManager mencatat snapshot ±0,5 detik setelah penampilan selesai
--    dimuat. Karena modul ini memasang karakter Try lebih awal, snapshot itu
--    bisa saja berisi karakter Try — akibatnya tombol Reset mengembalikan
--    karakter Try, padahal yang diminta adalah avatar Roblox asli.
--    Karena itu avatar Roblox direkam LEBIH DULU, lalu dipaksakan kembali ke
--    state SESUDAH pemasangan.
--
--    BaselineManager TIDAK diubah sama sekali. Modul ini hanya menulis nilai
--    state yang memang sudah dibacanya (state.snapshot / state.garisDasar /
--    state.animasiAsli), jadi catatSnapshot(), restore(), dan cocok() tetap
--    berjalan persis seperti sebelumnya.
--
--  KAPAN DISIMPAN
--    • Setiap kali pemasangan item Try BERHASIL (dipanggil Dispatcher).
--    • Saat pemain keluar (PlayerRemoving) sebagai penutup.
--    • Saat pemain menekan Reset → rekaman DIHAPUS, supaya setelah keluar
--      dan masuk lagi ia kembali ke avatar Roblox aslinya.
--
--  KAPAN DIPASANG
--    PlayerAdded → CharacterAdded → tunggu Humanoid + penampilan selesai
--    dimuat → pasang rekaman (kalau ada).
--
--  STUDIO vs LIVE
--    DataStore hanya hidup kalau "Studio Access to API Services" dinyalakan
--    (Game Settings → Security). Kalau mati, modul ini TETAP BEKERJA lewat
--    cache memori — cukup untuk menguji alur respawn di dalam satu sesi Play.
--    Untuk menguji benar-benar keluar-masuk game di Studio, nyalakan opsi itu.
--
--  API PUBLIK
--    AvatarTerakhir.init(deps)
--    AvatarTerakhir.simpan(pemain, karakter, alasan)   → boolean
--    AvatarTerakhir.simpanSekarang(pemain, karakter, alasan) → boolean
--    AvatarTerakhir.hapus(pemain)                      → boolean
--    AvatarTerakhir.ambil(pemain)                      → data | nil
--    AvatarTerakhir.terapkan(pemain, karakter, data)   → boolean
--    AvatarTerakhir.serialkan(desc)                    → tabel
--    AvatarTerakhir.deserialkan(data)                  → HumanoidDescription
--    AvatarTerakhir.adaRekaman(pemain)                 → boolean
-- =============================================================================

local Players          = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")

local AvatarTerakhir = {}
AvatarTerakhir.VERSI = "v1.1"

-- =============================================================================
-- 🔗 DEPENDENSI
-- =============================================================================
local Logger            = nil
local EventBus          = nil
local PlayerStateStore  = nil

-- =============================================================================
-- ⚙️ KONFIGURASI
-- =============================================================================
local NAMA_STORE          = "AvatarTerakhir_v1"
local BATAS_TUNGGU_HUMANOID = 10
local BATAS_TUNGGU_TAMPILAN = 12
local JEDA_TULIS_MINIMAL    = 6      -- batas tulis DataStore per pemain (detik)
local JEDA_TEGASKAN         = { 0, 1.5, 3.0 }  -- kapan baseline dipaksakan
--    Jeda pertama SENGAJA 0,8 detik, bukan 0: pada jeda 0 klon dibuat saat
--    mesh tubuh baru masih dimuat, sehingga Cermin sempat menampilkan karakter
--    yang tampak belum berpakaian. Menyalin setelah aset siap membuat Cermin
--    langsung menampilkan bentuk akhirnya.
local JEDA_SINKRON          = { 0.8, 2.0, 3.5 }  -- kapan Cermin diminta menyalin ulang

-- =============================================================================
-- 📋 DAFTAR PROPERTI YANG DISIMPAN
--    Sumbernya sama dengan PROP_BANDING di BaselineManager dan PROP_VALID di
--    BodyService — tidak ada nama properti yang dikarang di sini.
-- =============================================================================
-- 🔎 Tipe setiap properti diperiksa LANGSUNG dari HumanoidDescription di build
--    ini (bukan diasumsikan). Hasilnya:
--      number → bagian tubuh, Shirt/Pants/GraphicTShirt/Face, skala, animasi
--      string → slot aksesori (Content, contohnya "123456")
--      Color3 → warna kulit
--    EyebrowAccessory & EyelashAccessory TERBUKTI tidak ada di build ini
--    ("not a valid member"), jadi sengaja tidak didaftarkan.
local PROP_ANGKA = {
	-- Bagian tubuh
	"Head", "Torso", "LeftArm", "RightArm", "LeftLeg", "RightLeg",

	-- Pakaian & wajah (bertipe number)
	"Shirt", "Pants", "GraphicTShirt", "Face",

	-- Skala tubuh
	"BodyTypeScale", "HeadScale", "WidthScale",
	"HeightScale", "DepthScale", "ProportionScale",

	-- Animasi
	"IdleAnimation", "WalkAnimation", "RunAnimation", "JumpAnimation",
	"FallAnimation", "ClimbAnimation", "SwimAnimation", "MoodAnimation",
}

-- Slot aksesori: disimpan sebagai PROPERTI SLOT, bukan lewat SetAccessories().
--    Nilainya string (Content) dan SAH berisi beberapa id dipisah koma —
--    mis. HatAccessory = "111,222". Itu bukan kerusakan, itu memang cara
--    engine menyimpan beberapa aksesori di satu slot.
--
--    Kenapa bukan SetAccessories(): diuji langsung pada avatar hidup —
--    memulihkan aksesori lewat DAFTAR membuat ApplyDescription() gagal dengan
--    "The current and new HumanoidDescription have common assets in different
--    properties", dan karakter tidak kembali sama sekali. Memulihkan lewat
--    properti slot tidak pernah memicu galat itu.
local PROP_SLOT = {
	"HairAccessory", "HatAccessory", "FaceAccessory",
	"NeckAccessory", "ShouldersAccessory", "FrontAccessory",
	"BackAccessory", "WaistAccessory",
}

-- Aksesori BERLAPIS tidak punya slot klasik, jadi khusus itu tetap lewat
-- daftar — dan itu SATU-SATUNYA bagian yang memakai SetAccessories().
local SLOT_BERLAPIS = {
	Jacket = true, Sweater = true, Shorts = true,
	LeftShoe = true, RightShoe = true, DressSkirt = true,
}

local PROP_WARNA = {
	"HeadColor", "TorsoColor", "LeftArmColor",
	"RightArmColor", "LeftLegColor", "RightLegColor",
}

-- =============================================================================
-- 🗄️ DATASTORE + CACHE MEMORI
-- =============================================================================
local store, storeSiap = nil, false

do
	local sukses, hasil = pcall(function()
		return DataStoreService:GetDataStore(NAMA_STORE)
	end)
	if sukses then
		store = hasil
		storeSiap = true
	end
end

local cache          = {}   -- [userId] = data tabel
local waktuTulis     = {}   -- [userId] = os.clock() tulis terakhir
local tulisMenunggu  = {}   -- [userId] = true (ada tulisan terjadwal)
local peringatanStore = false

local function log(level, ...)
	if Logger then
		local fn = Logger[level]
		if type(fn) == "function" then
			fn("AvatarTerakhir", ...)
			return
		end
		Logger.info("AvatarTerakhir", ...)
		return
	end
	if level == "warn" or level == "error" then
		warn("[AvatarTerakhir]", ...)
	else
		print("[AvatarTerakhir]", ...)
	end
end

-- =============================================================================
-- 🔧 SERIALISASI
-- =============================================================================
function AvatarTerakhir.serialkan(desc)
	if not desc then return nil end

	local hasil = { prop = {}, waktu = os.time() }

	for _, prop in ipairs(PROP_ANGKA) do
		local ok, nilai = pcall(function() return desc[prop] end)
		if ok and type(nilai) == "number" then
			hasil.prop[prop] = nilai
		end
	end

	for _, prop in ipairs(PROP_WARNA) do
		local ok, nilai = pcall(function() return desc[prop] end)
		if ok and typeof(nilai) == "Color3" then
			hasil.prop[prop] = {
				math.round(nilai.R * 255),
				math.round(nilai.G * 255),
				math.round(nilai.B * 255),
			}
		end
	end

	-- Slot aksesori klasik — disimpan VERBATIM (boleh berisi daftar koma).
	for _, prop in ipairs(PROP_SLOT) do
		local ok, nilai = pcall(function() return desc[prop] end)
		if ok and type(nilai) == "string" and nilai ~= "" then
			hasil.prop[prop] = nilai
		end
	end

	-- Hanya aksesori BERLAPIS yang disimpan sebagai daftar.
	local okAcc, daftar = pcall(function() return desc:GetAccessories(true) end)
	if okAcc and type(daftar) == "table" then
		local berlapis = {}
		for i, entri in ipairs(daftar) do
			local id = tonumber(entri.AssetId)
			local namaTipe = tostring(entri.AccessoryType):gsub("Enum.AccessoryType.", "")
			if id and id > 0 and SLOT_BERLAPIS[namaTipe] then
				table.insert(berlapis, {
					id        = id,
					tipe      = namaTipe,
					berlapis  = true,
					urutan    = tonumber(entri.Order) or i,
					puffiness = tonumber(entri.Puffiness) or 0,
				})
			end
		end
		if #berlapis > 0 then
			hasil.aksesori = berlapis
		end
	end

	return hasil
end

function AvatarTerakhir.deserialkan(data)
	if type(data) ~= "table" then return nil end

	local desc = Instance.new("HumanoidDescription")

	for prop, nilai in pairs(data.prop or {}) do
		if type(nilai) == "table" then
			pcall(function()
				desc[prop] = Color3.fromRGB(nilai[1] or 0, nilai[2] or 0, nilai[3] or 0)
			end)
		elseif type(nilai) == "number" then
			pcall(function() desc[prop] = nilai end)
		elseif type(nilai) == "string" and nilai ~= "" then
			pcall(function() desc[prop] = nilai end)
		end
	end

	if type(data.aksesori) == "table" then
		local daftar = {}
		for i, entri in ipairs(data.aksesori) do
			local id = tonumber(entri.id)
			if id and id > 0 then
				local tipe = Enum.AccessoryType.Hat
				if type(entri.tipe) == "string" then
					local okTipe, hasilTipe = pcall(function()
						return Enum.AccessoryType[entri.tipe]
					end)
					if okTipe and hasilTipe then tipe = hasilTipe end
				end

				local satu = {
					AssetId       = id,
					AccessoryType = tipe,
				}
				if entri.berlapis == true then
					satu.IsLayered = true
					satu.Order     = tonumber(entri.urutan) or i
				end
				table.insert(daftar, satu)
			end
		end

		if #daftar > 0 then
			pcall(function() desc:SetAccessories(daftar, true) end)
		end
	end

	return desc
end

-- =============================================================================
-- 🔧 TULIS / BACA STORE
-- =============================================================================
local function tulisSekarang(uid, data)
	if not (storeSiap and store) then return false, "DataStore tidak tersedia" end

	local sukses, err = pcall(function()
		store:SetAsync(uid, data)
	end)
	if sukses then
		waktuTulis[uid] = os.clock()
		return true
	end

	-- Jangan banjiri Output dengan peringatan yang sama berulang-ulang.
	if not peringatanStore then
		peringatanStore = true
		log("warn", "DataStore gagal ditulis:", tostring(err))
		log("warn", "Kalau ini di Studio, nyalakan Game Settings → Security → "
			.. "Enable Studio Access to API Services supaya keluar-masuk game bisa diuji.")
	end
	return false, err
end

local function jadwalkanTulis(uid, data)
	local terakhir = waktuTulis[uid] or 0
	local sisa = JEDA_TULIS_MINIMAL - (os.clock() - terakhir)

	if sisa <= 0 then
		task.spawn(function() tulisSekarang(uid, data) end)
		return
	end

	if tulisMenunggu[uid] then return end
	tulisMenunggu[uid] = true

	task.delay(sisa, function()
		tulisMenunggu[uid] = nil
		local terbaru = cache[uid]
		if terbaru then
			tulisSekarang(uid, terbaru)
		end
	end)
end

local function bacaDariStore(uid)
	if not (storeSiap and store) then return nil end

	local sukses, hasil = pcall(function()
		return store:GetAsync(uid)
	end)
	if sukses then
		return hasil
	end

	if not peringatanStore then
		peringatanStore = true
		log("warn", "DataStore gagal dibaca:", tostring(hasil))
		log("warn", "Kalau ini di Studio, nyalakan Game Settings → Security → "
			.. "Enable Studio Access to API Services supaya keluar-masuk game bisa diuji.")
	end
	return nil
end

-- =============================================================================
-- 🔧 PEMBANTU
-- =============================================================================
local function ambilDeskripsi(karakter)
	if not karakter then return nil end
	local humanoid = karakter:FindFirstChildOfClass("Humanoid")
	if not humanoid then return nil end

	local ok, desc = pcall(function()
		return humanoid:GetAppliedDescription()
	end)
	if ok then return desc end
	return nil
end

-- Salinan bacaFolderAnimate milik BaselineManager — supaya modul ini tidak
-- perlu mengubah BaselineManager hanya untuk membaca folder Animate.
local function bacaAnimasi(karakter)
	local hasil = {}
	if not karakter then return hasil end

	local animate = karakter:FindFirstChild("Animate")
	if not animate then return hasil end

	for _, anak in ipairs(animate:GetDescendants()) do
		if anak:IsA("Animation") then
			local id = tonumber(string.match(tostring(anak.AnimationId), "%d+"))
			if id and id > 0 then
				local bagian = {}
				local sekarang = anak
				while sekarang and sekarang ~= animate do
					table.insert(bagian, 1, sekarang.Name)
					sekarang = sekarang.Parent
				end
				if sekarang == animate then
					hasil[table.concat(bagian, "/")] = id
				end
			end
		end
	end

	return hasil
end

local function uid(pemain)
	return tostring(pemain.UserId)
end

-- =============================================================================
-- ⚙️ API: Inisialisasi
-- =============================================================================
-- =============================================================================
-- 🔄 SINKRONKAN TAMPILAN SETELAH REKAMAN DIPASANG
--
--    Cermin menyalin karakter pemain pada CharacterAdded — yaitu SEBELUM
--    rekaman terakhir dipasang. Akibatnya pemain melihat dua karakter berbeda:
--    karakter in game sudah memakai karakter Try, sedangkan di KamarPas masih
--    avatar Roblox asli. Karena patokannya Cermin, setiap Try tampak tidak
--    berpengaruh.
--
--    Panel klien juga menyimpan entri dari kehidupan sebelumnya. Server sudah
--    mengosongkan state-nya saat respawn, jadi entri itu tinggal bayangan —
--    KatalogState mengira item masih aktif sehingga tombol Try berubah menjadi
--    TakeOff dan pemain "tidak bisa try item apapun".
--
--    Jadi setelah rekaman terpasang: Cermin diminta menyalin ulang (beberapa
--    kali, karena aksesori baru berwujud beberapa saat setelah
--    ApplyDescription) dan panel klien diminta menyusun ulang daftarnya.
-- =============================================================================
local function ambilPanelBridge()
	local folder = script.Parent
	local modul = folder and folder:FindFirstChild("PanelBridge")
	if not modul then return nil end
	local ok, hasil = pcall(require, modul)
	if ok and type(hasil) == "table" and type(hasil.kirim) == "function" then
		return hasil
	end
	return nil
end

local function ambilAnimationsService()
	local folder = script.Parent
	local induk = folder and folder.Parent
	local svcFolder = induk and induk:FindFirstChild("Services")
	local modul = svcFolder and svcFolder:FindFirstChild("AnimationsService")
	if not modul then return nil end

	local modulReg = folder:FindFirstChild("CoreRegistry")
	if not modulReg then return nil end
	local okReg, CoreRegistry = pcall(require, modulReg)
	if not (okReg and CoreRegistry and type(CoreRegistry.get) == "function") then
		return nil
	end

	local ok, inst = pcall(function() return CoreRegistry.get("AnimationsService") end)
	if ok and type(inst) == "table" and type(inst.tulisIdKeAnimate) == "function" then
		return inst
	end
	return nil
end

local function ambilBodyService()
	local folder = script.Parent
	local induk = folder and folder.Parent
	local svcFolder = induk and induk:FindFirstChild("Services")
	local modul = svcFolder and svcFolder:FindFirstChild("BodyService")
	if not modul then return nil end

	local modulReg = folder:FindFirstChild("CoreRegistry")
	if not modulReg then return nil end
	local okReg, CoreRegistry = pcall(require, modulReg)
	if not (okReg and CoreRegistry and type(CoreRegistry.get) == "function") then
		return nil
	end

	local ok, inst = pcall(function() return CoreRegistry.get("BodyService") end)
	if ok and type(inst) == "table" and type(inst.kirimProfilLengkap) == "function" then
		return inst
	end
	return nil
end

local function ambilPhysicalInstaller()
	local folder = script.Parent
	local modul = folder and folder:FindFirstChild("PhysicalInstaller")
	if not modul then return nil end
	local ok, hasil = pcall(require, modul)
	if ok and type(hasil) == "table" then
		return hasil
	end
	return nil
end

local function sinkronkanTampilan(pemain, karakter, bersihkanPanel, rekaman)
	local rs = game:GetService("ReplicatedStorage")
	local evCermin = rs:FindFirstChild("RefreshCermin")

	-- 🧽 Panel dikosongkan PALING AWAL — saat pemain masih menyimak perubahan
	--    karakter — bukan 1,2 detik kemudian ketika panel sudah terisi lagi dan
	--    kedipannya jadi mencolok.
	--
	--    HANYA kalau memang tidak ada rekaman yang dipulihkan. Kalau rekaman
	--    ada, entri panel yang lama sudah mewakili profil yang sama; membiarkan-
	--    nya membuat penanda Full Body Try tetap hidup di KatalogState klien,
	--    sehingga deteksi bawaan tidak menyedot tubuh Try ke panel — dan tombol
	--    Try tidak berubah menjadi TakeOff.
	if bersihkanPanel then
		task.spawn(function()
			if pemain.Character ~= karakter then return end
			local PanelBridge = ambilPanelBridge()
			if PanelBridge then
				pcall(function() PanelBridge.clearAll(pemain) end)
			end
		end)
	end

	for _, jeda in ipairs(JEDA_SINKRON) do
		task.delay(jeda, function()
			if pemain.Character ~= karakter then return end

			-- 🧾 Kirim daftar bawaan yang sudah di-Take Off ke klien.
			--    Tanpa ini, klien membaca deskripsi avatar Roblox lagi dan
			--    memunculkan item baseline yang sudah dilepas setiap rejoin.
			if jeda == JEDA_SINKRON[1] then
				local PanelB0 = ambilPanelBridge()

				-- Sumber utama: STATE (sesi berjalan). Tapi saat rejoin state baru
				-- dan kosong — penanda sebenarnya ada di REKAMAN. Dulu yang dikirim
				-- hanya state, sehingga klien menerima daftar KOSONG dan item
				-- bawaan yang sudah di-Take Off muncul lagi.
				local PStore0 = PlayerStateStore
				if type(PStore0) ~= "table" then
					local okR, modulR = pcall(function()
						return require(script.Parent.PlayerStateStore)
					end)
					if okR and type(modulR) == "table" then PStore0 = modulR end
				end

				local gabung = {}
				if type(PStore0) == "table" then
					if type(PStore0.tanamCadangan) == "function" then end
					local dariState = PStore0.bawaanDibuang and PStore0.bawaanDibuang(pemain) or nil
					if type(dariState) == "table" then
						for prop, nilai in pairs(dariState) do
							if nilai == true then gabung[prop] = true end
						end
					end
				end
				if type(rekaman) == "table" and type(rekaman.bawaanDibuang) == "table" then
					for prop, nilai in pairs(rekaman.bawaanDibuang) do
						if nilai == true then gabung[prop] = true end
					end
				end

				if PanelB0 and type(PanelB0.bawaanDibuang) == "function" then
					pcall(function() PanelB0.bawaanDibuang(pemain, gabung) end)
				end
			end

			-- ♻️ Pulihkan item KamarPas yang dipasang SEBELUM respawn.
			--    Deskripsi hanya memuat aset yang tercatat di dalamnya; rambut,
			--    baju, dan aksesori tambahan hidup sebagai objek fisik + catatan
			--    di state. Tanpa langkah ini karakter Try kembali tanpa aset
			--    tambahan yang sudah dicoba. Hanya pada kesempatan pertama —
			--    cadangannya sudah dikonsumsi setelah itu.
			local PhysInst = ambilPhysicalInstaller()
			if jeda == JEDA_SINKRON[1] and PhysInst
				and type(PhysInst.pulihkanCadangan) == "function" then
				local okPulih, entri = pcall(function()
					return PhysInst.pulihkanCadangan(pemain, karakter)
				end)

				if okPulih then
					local entriAman = (type(entri) == "table") and entri or {}

					-- 📋 Panel dikirim ULANG secara otoritatif: bersihkan, lalu daftar
					--    lengkap dari rekaman (bundle + body part + aset terbawa +
					--    barang KamarPas). Tanpa ini klien mendeteksi sendiri dan
					--    melihat karakter Try sebagai "bawaan" — panel tidak relevan
					--    dan tombol Try berubah menjadi TakeOff (Try macet).
					local BSvc = ambilBodyService()

					-- 📋 Saat JOIN PERTAMA belum ada rekaman. Dulu cabang ini
					--    dilewati, panel hanya di-clearAll lalu klien mendeteksi
					--    sendiri — dan di klien GetAppliedDescription() selalu nil,
					--    sehingga panel tampak KOSONG.
					--
					--    Sekarang server membuat profil sementara dari DESKRIPSI
					--    YANG TERBACA DI SERVER (di klien tidak terbaca), lalu
					--    mengirimnya sebagai daftar lengkap.
					local rekamanPakai = rekaman
					if type(rekamanPakai) ~= "table" then
						local okDesc, descNow = pcall(function()
							local hum = karakter:FindFirstChildOfClass("Humanoid")
							return hum and hum:GetAppliedDescription()
						end)
						if okDesc and descNow then
							local p = {}
							for _, namaProp in ipairs({
								"Head", "Torso", "LeftArm", "RightArm", "LeftLeg", "RightLeg",
								"Shirt", "Pants", "GraphicTShirt", "Face", "HairAccessory",
								}) do
								local okV, nilai = pcall(function() return descNow[namaProp] end)
								if okV and nilai ~= nil then p[namaProp] = nilai end
							end
							rekamanPakai = { prop = p, waktu = os.time() }
							log("debug", "Profil sementara dari deskripsi server dibuat")
						end
					end

					if BSvc and type(BSvc.kirimProfilLengkap) == "function" and rekamanPakai then
						local okKirim = pcall(function()
							BSvc:kirimProfilLengkap(pemain, karakter, rekamanPakai, entriAman)
						end)
						if not okKirim then
							log("warn", "Gagal mengirim profil lengkap ke panel:", pemain.Name)
						end
					elseif #entriAman > 0 then
						-- Cadangan: kirim entri barang saja
						local PanelBridge = ambilPanelBridge()
						if PanelBridge then
							for _, e in ipairs(entriAman) do
								local dataItem = e.dataItem
								if type(dataItem) ~= "table" then dataItem = {} end
								if dataItem.gambar == nil then
									dataItem.gambar = "rbxthumb://type=Asset&id=" .. tostring(e.kunci)
										.. "&w=420&h=420"
								end
								if dataItem.nama == nil then
									dataItem.nama = "Item " .. tostring(e.kunci)
								end
								if dataItem.sumber == nil then
									dataItem.sumber = "Try"
								end
								pcall(function()
									PanelBridge.kirim(pemain, "Pasang", e.kategori, e.kunci, dataItem, e.slotKunci)
								end)
							end
						end
					end

					log("info", "Profil setelah respawn/rejoin:", #entriAman, "barang KamarPas")
				end
			end

			-- 🧭 Objek fisik dipaksa sama dengan isi deskripsi SEBELUM Cermin
			--    menyalin karakter, supaya klon tidak mewarisi keadaan lama.
			if PhysInst and type(PhysInst.selaraskanAksesori) == "function" then
				pcall(function() PhysInst.selaraskanAksesori(pemain, karakter) end)
			end

			if evCermin and evCermin:IsA("RemoteEvent") then
				pcall(function() evCermin:FireClient(pemain) end)
			end

			-- 🔎 Diagnostik pada kesempatan terakhir: memastikan rekaman benar-
			--    benar MENEMPEL di karakter, bukan hanya "dilaporkan berhasil".
			-- 🕺 Animasi dipulihkan PALING AKHIR — setelah baseline dipaksakan —
			--    supaya tidak tertimpa oleh pengembalian Animate ke kondisi asli.
			--    Animasi hidup di folder "Animate", bukan di deskripsi, jadi tanpa
			--    langkah ini paket animasi Try hilang saat respawn/rejoin.
			if jeda == JEDA_SINKRON[#JEDA_SINKRON] and rekaman
				and type(rekaman.animasi) == "table" then
				local ASvc = ambilAnimationsService()
				if ASvc then
					local ditulis = 0
					pcall(function()
						ditulis = ASvc:tulisIdKeAnimate(karakter, rekaman.animasi) or 0
						if type(ASvc.ulangAnimate) == "function" then
							ASvc:ulangAnimate(karakter)
						end
					end)
					log("info", "Animasi dari rekaman dipulihkan:", ditulis, "properti")
				end
			end

			if jeda == JEDA_SINKRON[#JEDA_SINKRON] then
				local humanoid = karakter:FindFirstChildOfClass("Humanoid")
				if humanoid then
					local okD, desc = pcall(function()
						return humanoid:GetAppliedDescription()
					end)
					if okD and desc then
						local okL, daftar = pcall(function()
							return desc:GetAccessories(true)
						end)
						local fisik = 0
						for _, o in ipairs(karakter:GetChildren()) do
							if o:IsA("Accessory") then fisik = fisik + 1 end
						end
						log("debug", "Isi karakter setelah rekaman dipasang:", pemain.Name,
							"| Head:", tostring(desc.Head),
							"| Shirt:", tostring(desc.Shirt),
							"| Pants:", tostring(desc.Pants),
							"| Hair:", tostring(desc.HairAccessory),
							"| aksesori deskripsi:", tostring(okL and #daftar or -1),
							"| objek aksesori:", tostring(fisik))
					end
				end
			end
		end)
	end

	log("debug", "Cermin & panel disinkronkan setelah karakter siap:", pemain.Name)
end

function AvatarTerakhir.init(deps)
	deps = deps or {}
	Logger           = deps.Logger
	EventBus         = deps.EventBus
	PlayerStateStore = deps.PlayerStateStore

	local sudahPasang = {}

	local function tangani(pemain, karakter)
		if not (pemain and karakter) then return end
		if sudahPasang[karakter] then return end
		sudahPasang[karakter] = true

		task.spawn(function()
			local humanoid = karakter:WaitForChild("Humanoid", BATAS_TUNGGU_HUMANOID)
			if not humanoid then
				log("warn", "Humanoid tidak muncul untuk:", pemain.Name)
				return
			end

			-- Tunggu penampilan avatar Roblox selesai dimuat.
			if not pemain:HasAppearanceLoaded() then
				local selesai = false
				local koneksi = pemain.CharacterAppearanceLoaded:Connect(function(k)
					if k == karakter then selesai = true end
				end)
				local batas = os.clock() + BATAS_TUNGGU_TAMPILAN
				while not selesai and os.clock() < batas do
					task.wait(0.1)
				end
				if koneksi then koneksi:Disconnect() end
			end

			if pemain.Character ~= karakter then
				log("debug", "Karakter berganti saat menunggu — dilewati:", pemain.Name)
				return
			end

			-- 1. Rekam avatar Roblox ASLI sebelum apa pun dipasang.
			local descRoblox = ambilDeskripsi(karakter)
			local animasiRoblox = bacaAnimasi(karakter)

			-- 2. Pasang rekaman terakhir (kalau ada).
			local data = AvatarTerakhir.ambil(pemain)
			local dipasang = false
			if data then
				dipasang = AvatarTerakhir.terapkan(pemain, karakter, data)

				-- 🎒 Kalau rekaman memuat barang KamarPas (tersimpan dari sesi
				--    sebelumnya maupun dari server sebelumnya saat rejoin), tanamkan
				--    sebagai cadangan. pulihkanCadangan() nanti yang membangun
				--    ulang objeknya — jalur yang sudah terbukti saat respawn.
				if dipasang and type(data.barang) == "table"
					and PlayerStateStore and type(PlayerStateStore.tanamCadangan) == "function" then
					pcall(function()
						PlayerStateStore.tanamCadangan(pemain, data.barang, data.bagianAnimasi,
							data.bawaanDibuang)
					end)
					log("info", "Barang dari rekaman ditanamkan:", pemain.Name)
				end

				-- 🧾 Pengecualian bawaan juga ditanamkan walau tidak ada barang,
				--    supaya item baseline yang sudah di-Take Off tidak kembali.
				if dipasang and type(data.bawaanDibuang) == "table"
					and PlayerStateStore and type(PlayerStateStore.tanamCadangan) == "function" then
					if type(data.barang) ~= "table" then
						pcall(function()
							PlayerStateStore.tanamCadangan(pemain, {}, data.bagianAnimasi,
							data.bawaanDibuang)
						end)
					end
				end
			end

			-- 2b. Cermin & panel menyesuaikan diri SETELAH bentuk akhir karakter
			--     tercapai — BAIK ADA REKAMAN MAUPUN TIDAK.
			--
			--     Kalau hanya dijalankan saat ada rekaman, pemain yang baru pertama
			--     masuk tidak punya rekaman; Cermin hanya menyalin sekali pada
			--     CharacterAdded saat karakter belum selesai dibangun, lalu tampak
			--     kosong sampai pemain menekan Reset. Itu gejala yang dilaporkan
			--     sejak awal.
			sinkronkanTampilan(pemain, karakter, not dipasang, data)

			-- 3. Baseline HARUS tetap avatar Roblox asli, bukan karakter Try.
			if dipasang and descRoblox then
				for _, jeda in ipairs(JEDA_TEGASKAN) do
					task.delay(jeda, function()
						if pemain.Character ~= karakter then return end
						AvatarTerakhir.tegaskanDasar(pemain, descRoblox, animasiRoblox)
					end)
				end
			end
		end)
	end

	Players.PlayerAdded:Connect(function(pemain)
		pemain.CharacterAdded:Connect(function(karakter)
			tangani(pemain, karakter)
		end)
		if pemain.Character then
			tangani(pemain, pemain.Character)
		end
	end)

	Players.PlayerRemoving:Connect(function(pemain)
		-- Penutup: simpan keadaan terakhir. Kalau pemain baru saja Reset,
		-- rekamannya sudah dihapus dan yang tersimpan adalah avatar Roblox
		-- asli — hasilnya sama: saat masuk lagi ia memakai avatar Roblox.
		if pemain.Character then
			local ok, err = pcall(function()
				AvatarTerakhir.simpanSekarang(pemain, pemain.Character, "keluar")
			end)
			if not ok then
				log("warn", "Gagal menyimpan saat keluar:", tostring(err))
			end
		end
	end)

	log("info", "Diinisialisasi" .. (storeSiap and " (DataStore aktif)"
		or " (DataStore TIDAK aktif — memakai cache memori)"))

	return true
end

-- =============================================================================
-- 💾 API: Simpan
-- =============================================================================
-- =============================================================================
-- 🎒 LENGKAPI REKAMAN DENGAN BARANG KAMARPAS
--
--    Deskripsi hanya memuat aset yang tercatat DI DALAMNYA. Rambut, baju, dan
--    aksesori yang dipasang lewat KamarPas hidup sebagai objek fisik + catatan
--    di PlayerStateStore. Tanpa ikut disimpan, barang-barang itu hilang begitu
--    pemain berpindah server (rejoin): karakter Try kembali tanpa aset tambahan.
--
--    Yang disimpan hanya nilai primitif supaya aman untuk DataStore.
-- =============================================================================
local function bersihkanNilai(nilai, kedalaman)
	local tipe = type(nilai)
	if tipe == "string" or tipe == "number" or tipe == "boolean" then
		return nilai
	end
	if tipe ~= "table" then
		return nil
	end
	if (kedalaman or 0) > 3 then
		return nil
	end

	local hasil = {}
	for k, v in pairs(nilai) do
		if type(k) == "string" or type(k) == "number" then
			local bersih = bersihkanNilai(v, (kedalaman or 0) + 1)
			if bersih ~= nil then
				hasil[k] = bersih
			end
		end
	end
	if next(hasil) == nil then
		return nil
	end
	return hasil
end

local function lengkapiBarang(pemain, data, dataItem, assetId, karakter)
	if not (pemain and data) then return data end

	-- 🧾 Properti bawaan yang sudah di-Take Off TIDAK BOLEH masuk rekaman.
	--
	--    Tanpa ini, item baseline yang sudah dilepas muncul kembali di panel
	--    setelah rejoin, karena rekaman masih memuatnya. Hanya Reset yang
	--    boleh mengembalikannya (Reset menghapus rekaman).
	local PStore = PlayerStateStore
	if type(PStore) ~= "table" then
		local okReq, modul = pcall(function()
			return require(script.Parent.PlayerStateStore)
		end)
		if okReq and type(modul) == "table" then PStore = modul end
	end

	if type(PStore) == "table" and type(PStore.bawaanDibuang) == "function" then
		local buang = PStore.bawaanDibuang(pemain)
		if type(buang) == "table" and type(data.prop) == "table" then
			local jumlahBuah = 0
			for prop, nilai in pairs(buang) do
				if nilai == true and data.prop[prop] ~= nil then
					data.prop[prop] = 0
					jumlahBuah = jumlahBuah + 1
				end
			end
			if jumlahBuah > 0 then
				log("debug", "Properti bawaan yang sudah dibuang di-nol-kan:", jumlahBuah)
			end
			data.bawaanDibuang = {}
			for prop, nilai in pairs(buang) do
				if nilai == true then data.bawaanDibuang[prop] = true end
			end
		end
	end

	-- 🕺 Paket animasi: sumber kebenarannya folder "Animate" karakter, bukan
	--    deskripsi. Tanpa ikut disimpan, animasi Try hilang saat pemain respawn
	--    atau rejoin. Hanya id yang berbeda dari kondisi bawaan yang disimpan,
	--    supaya rekaman tetap ringkas.
	do
		if karakter then
			local anim = karakter:FindFirstChild("Animate")
			if anim then
				local peta = {}
				local jumlahAnim = 0
				for _, anak in ipairs(anim:GetDescendants()) do
					if anak:IsA("Animation") then
						local id = tonumber(string.match(tostring(anak.AnimationId), "%d+"))
						if id and id > 0 then
							local bagian = {}
							local sekarang = anak
							while sekarang and sekarang ~= anim do
								table.insert(bagian, 1, sekarang.Name)
								sekarang = sekarang.Parent
							end
							if sekarang == anim then
								peta[table.concat(bagian, "/")] = id
								jumlahAnim = jumlahAnim + 1
							end
						end
					end
				end
				if jumlahAnim > 0 then
					data.animasi = peta
				end
			end
		end
	end

	local state = PlayerStateStore and PlayerStateStore.peek and PlayerStateStore.peek(pemain)
	if state and type(state.item) == "table" then
		local barang = { item = {}, slot = {}, urutan = {} }
		local jumlah = 0

		-- Kunci diambil apa adanya dari state, jadi tidak perlu menebak
		-- bentuk normalisasi kuncinya (kunciAman milik PhysicalInstaller).
		for kunciStr, catatan in pairs(state.item) do
			-- ⛔ Catatan semu dari alur bawaan ("bawaan:<id>") bukan item sungguhan.
			--    Kalau ikut disimpan lalu dipulihkan, ia tampil di panel sebagai
			--    kotak kosong tanpa nama/gambar.
			if type(catatan) == "table" and string.sub(tostring(kunciStr), 1, 7) ~= "bawaan:" then
				barang.item[kunciStr] = {
					kunci     = catatan.kunci,
					assetId   = catatan.assetId,
					kategori  = catatan.kategori,
					jenisAset = catatan.jenisAset,
					slotFisik = bersihkanNilai(catatan.slotFisik),
					dataItem  = bersihkanNilai(catatan.dataItem),
				}
				jumlah = jumlah + 1
			end
		end

		if type(state.urutan) == "table" then
			for _, kunci in ipairs(state.urutan) do
				barang.urutan[#barang.urutan + 1] = kunci
			end
		end

		if type(state.slot) == "table" then
			for slotKey, kunci in pairs(state.slot) do
				barang.slot[slotKey] = kunci
			end
		end

		if jumlah > 0 then
			data.barang = barang
		end
	end

	-- 🕺 Daftar BAGIAN animasi (walk/run/swim/…). Catatan ini hidup di state
	--    server, jadi hilang saat pemain berpindah server (rejoin) — padahal
	--    animasinya sendiri tetap menempel. Akibatnya panel kehilangan seluruh
	--    thumbnail bagian animasi setelah rejoin, meski respawn baik-baik saja
	--    (state bertahan di server yang sama).
	if state and type(state.bagianAnimasi) == "table" then
		local bagian = {}
		local jumlahBagian = 0
		for kunci, info in pairs(state.bagianAnimasi) do
			if type(info) == "table" then
				bagian[kunci] = {
					folder = info.folder,
					prop   = info.prop,
					induk  = info.induk,
				}
				jumlahBagian = jumlahBagian + 1
			end
		end
		if jumlahBagian > 0 then
			data.bagianAnimasi = bagian
		end
	end

	-- 🧩 Item bundle yang BUKAN body part (rambut bundle, Mood, …). Daftarnya
	--    dibuat saat Try, jadi harus ikut disimpan agar panel tetap sama setelah
	--    respawn maupun rejoin.
	if state and type(state.itemBundle) == "table" then
		local paket = {}
		local nPaket = 0
		for kunci, infoPaket in pairs(state.itemBundle) do
			if type(infoPaket) == "table" then
				paket[kunci] = {
					id = infoPaket.id,
					nama = infoPaket.nama,
					harga = infoPaket.harga,
				}
				nPaket = nPaket + 1
			end
		end
		if nPaket > 0 then
			data.itemBundle = paket
		end
	end

	-- 🧩 Seluruh aksesori yang TERCATAT DI DESKRIPSI.
	--
	--    prop[] di atas hanya memuat properti slot (HairAccessory, HatAccessory, …).
	--    Rambut milik karakter bundle sering tersimpan di DAFTAR AKSESORI, bukan
	--    di slot — sehingga tanpa ini "Stylish Girl - Hair" tidak pernah muncul
	--    di Panel Item Aktif, dan setelah respawn/rejoin daftarnya jadi timpang.
	if karakter then
		local humAks = karakter:FindFirstChildOfClass("Humanoid")
		if humAks then
			local okD, descAks = pcall(function()
				return humAks:GetAppliedDescription()
			end)
			if okD and descAks then
				local okA, daftarAks = pcall(function()
					return descAks:GetAccessories(true)
				end)
				if okA and type(daftarAks) == "table" then
					local aks = {}
					for _, entri in ipairs(daftarAks) do
						local idAks = tonumber(entri.AssetId)
						if idAks and idAks > 0 then
							table.insert(aks, {
								id   = idAks,
								tipe = tostring(entri.AccessoryType):gsub("Enum.AccessoryType.", ""),
							})
						end
					end
					if #aks > 0 then
						data.aksesoriSemua = aks
					end
				end
			end
		end
	end

	-- Penanda Full Body: tanpa entri bundle, panel klien tidak tahu bahwa
	-- seluruh tubuh adalah karakter Try, lalu menyedot body part ke "Bawaan".
	if type(dataItem) == "table" and dataItem.propertiDesc == "*" and assetId then
		data.bungkus = { id = assetId, dataItem = bersihkanNilai(dataItem) }
	end

	return data
end

function AvatarTerakhir.simpanSekarang(pemain, karakter, alasan)
	if not pemain then return false end

	local desc = ambilDeskripsi(karakter or pemain.Character)
	if not desc then
		log("warn", "Deskripsi tidak terbaca — simpan dilewati:", pemain.Name)
		return false
	end

	local data = AvatarTerakhir.serialkan(desc)
	if not data then return false end
	data = lengkapiBarang(pemain, data, nil, nil, karakter or pemain.Character)

	local kunci = uid(pemain)
	cache[kunci] = data
	tulisSekarang(kunci, data)

	log("debug", "Rekaman disimpan:", pemain.Name,
		"| alasan:", tostring(alasan))

	if EventBus then
		EventBus.emit("avatarTerakhir:disimpan", { pemain = pemain, alasan = alasan })
	end

	return true
end

function AvatarTerakhir.simpan(pemain, karakter, alasan, dataItem, assetId)
	if not pemain then return false end

	local desc = ambilDeskripsi(karakter or pemain.Character)
	if not desc then return false end

	local data = AvatarTerakhir.serialkan(desc)
	if not data then return false end
	data = lengkapiBarang(pemain, data, dataItem, assetId, karakter or pemain.Character)

	-- ✅ PRIORITAS 3: Jika alasan "lepas:" dan state item tidak berubah,
	--    lewati pemutakhiran DataStore untuk menghindari flooding queue.
	if alasan:match("^lepas:") then
		local Store = PlayerStateStore and PlayerStateStore.peek(pemain)
		if Store and type(Store.item) == "table" then
			-- Bandingkan barang yang akan disimpan dengan state yang sudah ada
			local stateItem = Store.item
			local newItem = data.barang and data.barang.item or nil
			if newItem and type(newItem) == "table" then
				-- Cek apakah ada perbedaan kunci atau assetId
				local changed = false
				local existingKeys = {}
				for k in pairs(stateItem) do existingKeys[k] = true end
				local newKeys = {}
				for k in pairs(newItem) do newKeys[k] = true end
				if next(existingKeys) ~= next(newKeys) then
					changed = true
				else
					for k in pairs(existingKeys) do
						if (newItem[k] and stateItem[k] and newItem[k].assetId ~= stateItem[k].assetId) or
							(not newItem[k] and stateItem[k]) or
							(newItem[k] and not stateItem[k]) then
							changed = true
							break
						end
					end
				end
				if not changed then
					log("debug", "AvatarTerakhir: alasan lepas, item tidak berubah, skip penyimpanan:", pemain.Name)
					if EventBus then
						EventBus.emit("avatarTerakhir:disimpan", { pemain = pemain, alasan = alasan })
					end
					return true
				end
			end
		end
	end

	local kunci = uid(pemain)
	cache[kunci] = data
	jadwalkanTulis(kunci, data)

	log("debug", "Rekaman diperbarui:", pemain.Name,
		"| alasan:", tostring(alasan))

	if EventBus then
		EventBus.emit("avatarTerakhir:disimpan", { pemain = pemain, alasan = alasan })
	end

	return true
end

-- =============================================================================
-- 🗑️ API: Hapus (dipakai Reset)
-- =============================================================================
function AvatarTerakhir.hapus(pemain)
	if not pemain then return false end

	local kunci = uid(pemain)
	cache[kunci] = nil

	if storeSiap and store then
		local ok, err = pcall(function()
			store:RemoveAsync(kunci)
		end)
		if not ok then
			log("warn", "Gagal menghapus rekaman:", tostring(err))
		end
	end

	log("info", "Rekaman karakter terakhir DIHAPUS untuk:", pemain.Name,
		"— keluar-masuk berikutnya memakai avatar Roblox asli")

	if EventBus then
		EventBus.emit("avatarTerakhir:dihapus", { pemain = pemain })
	end

	return true
end

-- =============================================================================
-- 📖 API: Ambil
-- =============================================================================
function AvatarTerakhir.ambil(pemain)
	if not pemain then return nil end

	local kunci = uid(pemain)
	if cache[kunci] then return cache[kunci] end

	local dariStore = bacaDariStore(kunci)
	if type(dariStore) == "table" then
		cache[kunci] = dariStore
		return dariStore
	end

	return nil
end

function AvatarTerakhir.adaRekaman(pemain)
	return AvatarTerakhir.ambil(pemain) ~= nil
end

-- =============================================================================
-- 🎭 API: Terapkan Rekaman ke Karakter
-- =============================================================================
function AvatarTerakhir.terapkan(pemain, karakter, data)
	if not (pemain and karakter) then return false end

	data = data or AvatarTerakhir.ambil(pemain)
	if type(data) ~= "table" then return false end

	local humanoid = karakter:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		log("warn", "Humanoid tidak ada — rekaman tidak dipasang:", pemain.Name)
		return false
	end

	local desc = AvatarTerakhir.deserialkan(data)
	if not desc then return false end

	-- 🧾 Properti bawaan yang sudah di-Take Off dipaksa NOL saat menerapkan.
	--
	--    Rekaman lama (dibuat sebelum penanda ada) masih memuat properti itu.
	--    Tanpa pemaksaan di sini, item baseline yang sudah dilepas akan
	--    terpasang kembali setiap rejoin.
	if type(data.bawaanDibuang) == "table" then
		local jumlahNol = 0
		for prop, nilai in pairs(data.bawaanDibuang) do
			if nilai == true then
				local okTulis = pcall(function()
					local sekarang = desc[prop]
					if type(sekarang) == "string" then
						desc[prop] = ""
					else
						desc[prop] = 0
					end
				end)
				if okTulis then jumlahNol = jumlahNol + 1 end
			end
		end
		if jumlahNol > 0 then
			log("debug", "Properti bawaan dipaksa nol saat menerapkan:", jumlahNol)
		end
	end

	local ok, err = pcall(function()
		humanoid:ApplyDescription(desc)
	end)

	if not ok then
		-- Cadangan: buang aksesori berlapis, lalu coba sekali lagi.
		-- Lebih baik pemain kembali dengan tubuh & pakaian yang benar daripada
		-- tidak kembali sama sekali. Kegagalan di sini TIDAK boleh menjatuhkan
		-- sesi — semuanya dibungkus pcall.
		log("warn", "ApplyDescription rekaman gagal untuk", pemain.Name, ":",
			tostring(err), "— mencoba ulang tanpa aksesori berlapis")

		local okBersih, descBersih = pcall(function()
			return AvatarTerakhir.deserialkan({ prop = data.prop, waktu = data.waktu })
		end)

		if okBersih and descBersih then
			local ok2, err2 = pcall(function()
				humanoid:ApplyDescription(descBersih)
			end)
			if ok2 then
				log("info", "Karakter terakhir dipasang (tanpa aksesori berlapis) untuk:",
					pemain.Name)
				return true
			end
			log("warn", "Percobaan kedua juga gagal:", tostring(err2))
		end

		return false
	end

	log("info", "Karakter terakhir dipasang untuk:", pemain.Name)
	return true
end

-- =============================================================================
-- 🛡️ API: Paksa Baseline = Avatar Roblox Asli
--    Hanya menulis state yang memang dibaca BaselineManager.restore().
-- =============================================================================
function AvatarTerakhir.tegaskanDasar(pemain, desc, animasi)
	if not (pemain and desc) then return false end
	if not PlayerStateStore then return false end

	local state = PlayerStateStore.peek(pemain)
	if not state then return false end

	local ok, salinan = pcall(function() return desc:Clone() end)
	local acuan = (ok and salinan) or desc

	state.snapshot   = acuan
	state.garisDasar = acuan

	if type(animasi) == "table" and next(animasi) ~= nil then
		state.animasiAsli = animasi
	end

	-- Log ini SENGAJA permanen: satu-satunya cara memastikan bahwa tombol Reset
	-- benar-benar akan kembali ke avatar Roblox asli, bukan ke karakter Try.
	log("debug", "Baseline dipaksa ke avatar Roblox asli:", pemain.Name,
		"| Head:", tostring(acuan.Head),
		"| HeadColor:", tostring(acuan.HeadColor))

	return true
end

return AvatarTerakhir
