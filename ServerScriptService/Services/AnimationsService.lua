-- =============================================================================
-- CATATAN VERSI - Take Off bersih 2026-12-01
--
-- Perubahan:
--   - Rekaman AvatarTerakhir disimpan di akhir remove() (modul di-require
--     langsung: service terdaftar tanpa daftar deps).
--   - Tidak ada lagi 'return false' yang memotong alur saat objek fisik
--     tidak ditemukan: panel & rekaman tetap dibersihkan.
-- =============================================================================
-- =============================================================================
-- 🎬 ANIMATIONS SERVICE — SERVICE KATEGORI UNTUK KAMAR PAS V2
--    ModuleScript di ServerScriptService.Services
--
--    Port 1:1 dari LogicAnimasi r16 dengan adaptasi V2:
--      • UtilKamarPas.X → self.deps.X (via helper self:X())
--      • statePerPemain[pemain].emoteAktif → PlayerStateStore.get(pemain).emoteAktif
--      • print/warn → self:log()
--      • SnapshotAvatar → BaselineManager (deps)
--
--    FITUR:
--      • Bundle Animasi (7 gerakan: idle/walk/run/jump/fall/climb/swim)
--      • Aset Animasi Tunggal
--      • Emote UGC (dengan pengambilan ID animasi ASLI dari dalam aset)
--      • Load paralel 7 aset (~1 dtk, dari ~6 dtk)
--      • Tulis ulang folder "Animate" + restart
--      • Kabari cermin via RemoteEvent "AnimasiTerapkan"
-- =============================================================================

local AssetService       = game:GetService("AssetService")
local InsertService      = game:GetService("InsertService")
local MarketplaceService = game:GetService("MarketplaceService")
local ReplicatedStorage  = game:GetService("ReplicatedStorage")

local ServiceBase = require(script.Parent.ServiceBase)

local AnimationsService = {}
AnimationsService.VERSI = "v2.0-sprint3e"

-- =============================================================================
-- 📌 RIWAYAT PERUBAHAN
--
--   sprint3e  Animasi TUNGGAL di dalam bundle tipe-2 tampil di panel.
--
--     Bundle animasi Roblox berisi 7 aset bertipe animasi khusus:
--       Idle 51 · Walk 55 · Run 53 · Jump 52 · Fall 50 · Climb 48 · Swim 54
--     Masing-masing punya thumbnail sendiri (Blocky berkaus oranye), berbeda
--     dari thumbnail bundle (Blocky polos). Setelah bundle dipasang, ketujuh
--     bagian itu sekarang dikirim ke panel sebagai TURUNAN bundle
--     (turunan=true, induk=<id bundle>) sehingga pemain bisa melihat bagian
--     mana saja yang aktif dan melepas satu bagian saja.
--
--     Bagian TIDAK membuat catatan HumanoidDescription. Sumber kebenaran
--     animasi adalah folder "Animate", jadi menambah catatan deskripsi hanya
--     memicu ApplyDescription yang berisiko menimpa folder Animate yang sudah
--     benar. Status bagian disimpan ringan di state.bagianAnimasi.
--     Take Off satu bagian = kembalikan HANYA folder itu dari garis dasar.
--
--   sprint3d  Behaviour Try / Take Off kategori Animasi.
--
--     DUA TIPE ITEM
--       • Tipe-1 = Emote Animation  → diputar sebagai track Animator
--                  (loop, Priority Action). TIDAK menyentuh deskripsi
--                  maupun folder "Animate".
--       • Tipe-2 = Bundle Animations → menulis properti deskripsi
--                  (IdleAnimation..SwimAnimation) + folder "Animate".
--
--     PERILAKU BARU
--       1. Tipe-1 hanya bertahan selama karakter DIAM. Begitu pemain
--          berjalan / melompat, emote otomatis dilepas (tanpa menekan
--          Take Off atau Reset). Tipe-2 TIDAK terpengaruh gerakan.
--       2. Tipe-1a → Tipe-1b: emote lama dilepas TOTAL (catatannya dihapus),
--          bukan hanya track-nya dihentikan — supaya centang & thumbnail-nya
--          tidak tertinggal sebagai sampah state.
--       3. Tipe-1 → Tipe-2: emote langsung dilepas total saat bundle dipasang.
--       4. Tipe-2 → Tipe-1: catatan tipe-2 DIPERTAHANKAN (centang & thumbnail
--          tetap tampil). Saat pemain bergerak, emote dilepas dan animasi
--          otomatis kembali ke tipe-2.
--       5. Take Off / pelepas apa pun TIDAK boleh merusak tipe-2:
--          • Take Off emote (tipe-1) → folder "Animate" tidak disentuh sama
--            sekali, jadi tipe-2 yang sedang terpasang tetap utuh.
--          • Take Off tipe-2 → folder "Animate" kembali ke animasi asli.
--
--     DETEKSI GERAK
--       Memakai DELTA POSISI HumanoidRootPart, karena:
--         • Humanoid.MoveDirection TIDAK tereplikasi ke server (selalu 0)
--         • Humanoid:GetState() di server selalu "Running" walau diam
--       Hasil ukur: diam 0,000 / jalan ±1,6 / lompat ±3–5 (stud per 100 ms).
--
--     SUMBER KEBENARAN ANIMASI = folder "Animate", BUKAN HumanoidDescription.
--       Bundle animasi Roblox menyimpan asetnya sebagai FOLDER ("R15Anim"),
--       sehingga ApplyDescription ditolak:
--         "Asset id ... should reference a Folder Instance named R15Anim"
--       Akibatnya properti IdleAnimation..SwimAnimation tetap 0 walau bundle
--       terpasang. Membaca deskripsi akan mengembalikan nilai kosong dan
--       menimpa folder Animate dengan animasi default. Karena itu peta
--       animasi dibaca lewat petaDariAnimate().
--
--     ⚠️ Aset animasi TUNGGAL (mis. satu WalkAnimation, bukan emote dan bukan
--        bundle) TIDAK diubah perilakunya — tetap persisten seperti sebelumnya.
-- =============================================================================

setmetatable(AnimationsService, { __index = ServiceBase })
AnimationsService.__index = AnimationsService

local KATEGORI = "Kotak_Animations"
local ID_IDLE_BAWAAN = 507766388

-- =============================================================================
-- 📡 REMOTE EVENT "AnimasiTerapkan"
--    Dibuat di sini kalau belum ada (jangan WaitForChild tanpa timeout).
-- =============================================================================
local eventAnimasiTerapkan = ReplicatedStorage:FindFirstChild("AnimasiTerapkan")
if not eventAnimasiTerapkan then
	eventAnimasiTerapkan = Instance.new("RemoteEvent")
	eventAnimasiTerapkan.Name = "AnimasiTerapkan"
	eventAnimasiTerapkan.Parent = ReplicatedStorage
	print("[AnimationsService] RemoteEvent \"AnimasiTerapkan\" dibuat di ReplicatedStorage")
end

-- =============================================================================
-- 📋 KONSTANTA — KATA KUNCI AKSI
-- =============================================================================
local KATA_KUNCI_AKSI = {
	{ "idle",  "IdleAnimation" },
	{ "walk",  "WalkAnimation" },
	{ "run",   "RunAnimation" },
	{ "jump",  "JumpAnimation" },
	{ "fall",  "FallAnimation" },
	{ "climb", "ClimbAnimation" },
	{ "swim",  "SwimAnimation" },
}

-- =============================================================================
-- 🗂️ PETA KATA KUNCI AKSI → NAMA FOLDER DI DALAM "Animate"
-- =============================================================================
local PETA_FOLDER_ANIMATE = {
	idle  = "IdleAnimation",
	walk  = "WalkAnimation",
	run   = "RunAnimation",
	jump  = "JumpAnimation",
	fall  = "FallAnimation",
	climb = "ClimbAnimation",
	swim  = "SwimAnimation",
}

-- =============================================================================
-- 🏷️ NAMA TAMPILAN ANIMASI TUNGGAL (bagian dari bundle tipe-2)
--    Semua diberi awalan "Animasi" supaya mengelompok rapi di panel.
-- =============================================================================
local NAMA_BAGIAN_ANIMASI = {
	idle  = "Animasi Idle",
	walk  = "Animasi Walk",
	run   = "Animasi Run",
	jump  = "Animasi Jump",
	fall  = "Animasi Fall",
	climb = "Animasi Climb",
	swim  = "Animasi Swim",
}

-- Properti deskripsi (WalkAnimation) → nama folder di "Animate" (walk)
local FOLDER_DARI_PROP = {}
for _, pasangan in ipairs(KATA_KUNCI_AKSI) do
	FOLDER_DARI_PROP[pasangan[2]] = pasangan[1]
end

-- =============================================================================
-- 🗺️ PETA ASSET TYPE → PROPERTI
-- =============================================================================
local PETA_ASSET_TYPE_ANIMASI = {}
do
	local pasangan = {
		{ "IdleAnimation",  "IdleAnimation",  "idle",  51 },
		{ "WalkAnimation",  "WalkAnimation",  "walk",  55 },
		{ "RunAnimation",   "RunAnimation",   "run",   53 },
		{ "JumpAnimation",  "JumpAnimation",  "jump",  52 },
		{ "FallAnimation",  "FallAnimation",  "fall",  50 },
		{ "ClimbAnimation", "ClimbAnimation", "climb", 48 },
		{ "SwimAnimation",  "SwimAnimation",  "swim",  54 },
	}
	for _, p in ipairs(pasangan) do
		local itemEnum = Enum.AssetType and Enum.AssetType[p[1]]
		local nilai = (itemEnum and itemEnum.Value) or p[4]
		PETA_ASSET_TYPE_ANIMASI[nilai] = {
			prop = p[2],
			kataKunci = p[3],
		}
	end
end

-- =============================================================================
-- 🎬 PETA ASET ANIMASI TUNGGAL → PROPERTI + FOLDER
-- =============================================================================
local PETA_ASET_ANIMASI = {}
do
	local daftar = {
		{ nama = "IdleAnimation",  folder = "idle",  nomor = 51 },
		{ nama = "WalkAnimation",  folder = "walk",  nomor = 55 },
		{ nama = "RunAnimation",   folder = "run",   nomor = 53 },
		{ nama = "JumpAnimation",  folder = "jump",  nomor = 52 },
		{ nama = "FallAnimation",  folder = "fall",  nomor = 50 },
		{ nama = "ClimbAnimation", folder = "climb", nomor = 48 },
		{ nama = "SwimAnimation",  folder = "swim",  nomor = 54 },
	}

	for _, entri in ipairs(daftar) do
		PETA_ASET_ANIMASI[entri.nomor] = entri
		local dariAsset = Enum.AssetType[entri.nama]
		if dariAsset then PETA_ASET_ANIMASI[dariAsset.Value] = entri end
		local dariAvatar = Enum.AvatarAssetType[entri.nama]
		if dariAvatar then PETA_ASET_ANIMASI[dariAvatar.Value] = entri end
	end
end

-- =============================================================================
-- 🕺 ID TIPE EMOTE (EmoteAnimation)
-- =============================================================================
local TIPE_EMOTE
do
	local dariAvatar = Enum.AvatarAssetType and Enum.AvatarAssetType.EmoteAnimation
	local dariAsset  = Enum.AssetType and Enum.AssetType.EmoteAnimation
	TIPE_EMOTE = (dariAvatar and dariAvatar.Value)
		or (dariAsset and dariAsset.Value)
		or 61
end

-- =============================================================================
-- 🎬 CACHE EMOTE ASLI (modul-level, bukan per-pemain)
--    Cache ID animasi asli untuk setiap emote yang pernah dilihat.
-- =============================================================================
local cacheEmoteAsli = {}

-- =============================================================================
-- 🔧 HELPER
-- =============================================================================
local function tebakAksi(...)
	local kandidat = { ... }
	for _, teks in ipairs(kandidat) do
		if type(teks) == "string" and teks ~= "" then
			local kecil = string.lower(teks)
			for _, pasangan in ipairs(KATA_KUNCI_AKSI) do
				if string.find(kecil, pasangan[1], 1, true) then
					return pasangan[2], pasangan[1]
				end
			end
		end
	end
	return nil
end

-- =============================================================================
-- 🏗️ KONSTRUKTOR
-- =============================================================================
function AnimationsService.new(deps)
	local self = ServiceBase.new("AnimationsService", deps)
	self.kategori = KATEGORI
	return setmetatable(self, AnimationsService)
end

-- =============================================================================
-- ⚙️ INIT
-- =============================================================================
function AnimationsService:init()
	ServiceBase.init(self)

	local depsWajib = {
		"Logger", "EventBus", "PlayerStateStore", "SlotResolver",
		"AssetLoader", "PhysicalInstaller", "DescriptionManager",
		"BaselineManager", "PanelBridge", "CoreRegistry",
	}
	for _, namaDep in ipairs(depsWajib) do
		if not self.deps[namaDep] then
			self:log("warn", "Dependensi tidak ada:", namaDep)
		end
	end

	self:log("info", "AnimationsService siap (port dari LogicAnimasi r16 — emote asli)")
end

-- =============================================================================
-- ✍️ TULIS ID ANIMASI KE FOLDER "ANIMATE"
-- =============================================================================
function AnimationsService:tulisIdKeAnimate(karakter, petaAnimasi)
	local animate = karakter:FindFirstChild("Animate")
	if not animate then return 0 end
	if type(petaAnimasi) ~= "table" then return 0 end

	local jumlahDitulis = 0

	local function tulisKeObjek(objek, id)
		if not (objek and objek:IsA("Animation")) then return end
		if not (id and tonumber(id) and tonumber(id) > 0) then return end
		local sukses = pcall(function()
			objek.AnimationId = "rbxassetid://" .. tostring(tonumber(id))
		end)
		if sukses then jumlahDitulis = jumlahDitulis + 1 end
	end

	-- A. Kunci JALUR ("idle/Animation1") → tulis persis
	for kunci, id in pairs(petaAnimasi) do
		if type(kunci) == "string" and string.find(kunci, "/", 1, true) then
			local objek = animate
			for potongan in string.gmatch(kunci, "[^/]+") do
				if not objek then break end
				objek = objek:FindFirstChild(potongan)
			end
			tulisKeObjek(objek, id)
		end
	end

	-- B. Kunci FOLDER ("idle") → tulis ke semua anak Animation
	for namaFolder in pairs(PETA_FOLDER_ANIMATE) do
		local id = petaAnimasi[namaFolder]
		if id then
			local folder = animate:FindFirstChild(namaFolder)
			if folder then
				for _, anim in ipairs(folder:GetChildren()) do
					tulisKeObjek(anim, id)
				end
			end
		end
	end

	return jumlahDitulis
end

-- =============================================================================
-- 🎬 ID IDLE DARI PETA
-- =============================================================================
function AnimationsService:idIdleDariPeta(peta)
	if type(peta) ~= "table" then return nil end

	local idle = peta.idle
	if not (idle and tonumber(idle) and tonumber(idle) > 0) then
		local kandidat = nil
		for kunci, id in pairs(peta) do
			if type(kunci) == "string" and string.match(kunci, "^idle/") then
				if string.match(kunci, "/Animation1$") then
					kandidat = id
					break
				elseif kandidat == nil then
					kandidat = id
				end
			end
		end
		idle = kandidat
	end

	local idAngka = tonumber(idle)
	if idAngka and idAngka > 0 then return idAngka end
	return nil
end

-- =============================================================================
-- 📡 KIRIM PETA ANIMASI KE CERMIN
-- =============================================================================
function AnimationsService:kirimAnimasiKeCermin(pemain, peta)
	if type(peta) ~= "table" then peta = {} end

	local idIdle = self:idIdleDariPeta(peta) or ID_IDLE_BAWAAN
	eventAnimasiTerapkan:FireClient(pemain, idIdle, peta)
	return idIdle
end

-- =============================================================================
-- 🔄 RESTART SCRIPT ANIMATE
-- =============================================================================
function AnimationsService:ulangAnimate(karakter)
	local animate = karakter:FindFirstChild("Animate")
	if not animate then return end
	animate.Disabled = true
	task.wait(0.05)
	animate.Disabled = false
end

-- =============================================================================
-- 🎞️ PETA ANIMASI YANG SEDANG TERPASANG (dibaca dari folder "Animate")
--
--    ⚠️ HumanoidDescription BUKAN sumber yang bisa diandalkan untuk animasi.
--    Bundle animasi Roblox menyimpan asetnya sebagai FOLDER ("R15Anim"),
--    sehingga ApplyDescription ditolak dengan pesan:
--        "Asset id ... should reference a Folder Instance named R15Anim"
--    dan properti IdleAnimation..SwimAnimation tetap 0.
--
--    Satu-satunya sumber kebenaran adalah folder "Animate" pada karakter,
--    karena di situlah animasi tipe-2 (bundle) benar-benar dipasang.
--
--    Hasil: { ["idle/Animation1"] = 507766388, ... } — bentuk yang sama
--    dengan yang dipakai tulisIdKeAnimate() dan BaselineManager.
-- =============================================================================
function AnimationsService:petaDariAnimate(karakter)
	local hasil = {}
	local animate = karakter and karakter:FindFirstChild("Animate")
	if not animate then return hasil end

	for _, anak in ipairs(animate:GetDescendants()) do
		if anak:IsA("Animation") then
			local idAngka = tonumber(string.match(tostring(anak.AnimationId), "%d+"))
			if idAngka and idAngka > 0 then
				local bagian = {}
				local sekarang = anak
				while sekarang and sekarang ~= animate do
					table.insert(bagian, 1, sekarang.Name)
					sekarang = sekarang.Parent
				end
				if sekarang == animate then
					hasil[table.concat(bagian, "/")] = idAngka
				end
			end
		end
	end

	return hasil
end

-- =============================================================================
-- 🎬 KABARI CERMIN SETELAH RESET (dipanggil Dispatcher)
-- =============================================================================
function AnimationsService:kirimAnimasiAsli(pemain)
	-- Hentikan emote Try yang sedang berjalan
	self:hentikanEmote(pemain)

	local BaselineMgr = self:BaselineManager()
	if not BaselineMgr then return false end

	local peta = BaselineMgr.ambilAnimasi(pemain)
	if not (peta and next(peta) ~= nil) then
		return false
	end

	self:kirimAnimasiKeCermin(pemain, peta)
	self:log("debug", "Animasi asli dikirim ke cermin:", pemain.Name)
	return true
end

-- =============================================================================
-- 🕺 ID ANIMASI ASLI DI DALAM SEBUAH EMOTE (r16)
-- =============================================================================
function AnimationsService:idAnimasiAsli(idKatalog)
	local tersimpan = cacheEmoteAsli[idKatalog]
	if tersimpan ~= nil then
		if tersimpan == false then return nil end
		return tersimpan
	end

	local hasil = false
	local sukses, model = pcall(function()
		return InsertService:LoadAsset(idKatalog)
	end)

	if sukses and model then
		local objekAnim = model:FindFirstChildWhichIsA("Animation", true)
		if objekAnim then
			local angka = tonumber(string.match(tostring(objekAnim.AnimationId), "%d+"))
			if angka and angka > 0 then
				hasil = angka
			end
		end
		pcall(function()
			model:Destroy()
		end)
	end

	cacheEmoteAsli[idKatalog] = hasil
	if hasil == false then return nil end
	return hasil
end

-- =============================================================================
-- 🕺 HENTIKAN EMOTE YANG SEDANG BERJALAN
--    State disimpan di PlayerStateStore (bukan modul-level).
-- =============================================================================
function AnimationsService:hentikanEmote(pemain)
	local Store = self:PlayerStateStore()
	local state = Store.peek(pemain)
	if not state then return end

	-- ⏹️ Batalkan pengawas gerak (kalau ada) supaya loop lamanya berhenti.
	--    Token dinaikkan, jadi loop yang masih jalan akan melihat
	--    `pengawasGerak ~= token` dan keluar sendiri.
	state.pengawasGerak = nil

	local entri = state.emoteAktif
	if not entri then return end
	state.emoteAktif = nil

	pcall(function()
		if entri.track then entri.track:Stop() end
	end)
	pcall(function()
		if entri.track then entri.track:Destroy() end
	end)
	pcall(function()
		if entri.animasi then entri.animasi:Destroy() end
	end)
end

-- =============================================================================
-- 🚶 PENGAWAS GERAK — EMOTE (TIPE-1) HANYA BERTAHAN SAAT KARAKTER DIAM
--
--    Tipe-1 pada dasarnya animasi keadaan idle: selama pemain tidak berjalan
--    atau melompat, emote tetap aktif. Begitu karakter bergerak, emote
--    dilepas otomatis — tanpa menekan Take Off atau Reset.
--
--    Tipe-2 (bundle) TIDAK pernah dilepas oleh pengawas ini.
--
--    DETEKSI: delta POSISI HumanoidRootPart (3D, jadi lompat di tempat pun
--    terdeteksi). Bukan MoveDirection — tidak tereplikasi ke server. Bukan
--    Humanoid:GetState() — di server selalu "Running" walaupun diam.
--
--    Hasil ukur di Studio:
--      • diam   : 0,000 stud / 100 ms
--      • jalan  : ±1,6 stud / 100 ms
--      • lompat : ±3–5 stud / 100 ms
-- =============================================================================
local AMBANG_GERAK  = 0.35   -- stud per sampel
local JEDA_SAMPEL   = 0.1    -- detik antar sampel
local TENGGANG_AWAL = 0.3    -- abaikan gerakan sesaat setelah Try

function AnimationsService:_mulaiPengawasGerak(pemain, karakter, kunci)
	local Store = self:PlayerStateStore()
	local state = Store.peek(pemain)
	if not state then return end

	-- Token unik per emote: loop lama otomatis berhenti saat token berubah.
	local token = (tonumber(state.pengawasGerak) or 0) + 1
	state.pengawasGerak = token

	task.spawn(function()
		local humanoid = karakter and karakter:FindFirstChildOfClass("Humanoid")
		local root = karakter and karakter:FindFirstChild("HumanoidRootPart")
		if not (humanoid and root) then return end

		task.wait(TENGGANG_AWAL)
		if karakter.Parent == nil or root.Parent == nil then return end

		local posisiAwal = root.Position

		while true do
			task.wait(JEDA_SAMPEL)

			local st = Store.peek(pemain)
			if not st then return end
			if st.pengawasGerak ~= token then return end
			if not (st.emoteAktif and st.emoteAktif.kunci == kunci) then return end
			if karakter.Parent == nil or root.Parent == nil then return end

			local posisi = root.Position
			local delta = (posisi - posisiAwal).Magnitude
			posisiAwal = posisi

			if delta > AMBANG_GERAK then
				self:log("debug", "Karakter bergerak — emote dilepas otomatis:", kunci)
				self:_lepasEmoteOtomatis(pemain, karakter, kunci, false)
				return
			end
		end
	end)
end

-- =============================================================================
-- 🧹 LEPAS EMOTE (TIPE-1) — DIPAKAI TIGA JALUR
--
--    1. Pengawas gerak   → pemain berjalan / melompat
--    2. Penggantian      → Try tipe-1a lalu tipe-1b (yang lama dibuang total)
--    3. Penimpaan        → Try tipe-2 sesudah tipe-1
--
--    tanpaPulih = true  → JANGAN sentuh folder Animate, karena pemanggil
--    akan segera memasang animasi lain (bundle / emote berikutnya).
--
--    Catatan: track emote memang sudah mati saat ApplyDescription berjalan,
--    tetapi CATATAN-nya tetap ada — itulah yang membuat tanda centang dan
--    thumbnail tertinggal di panel. Karena itu catatan harus dihapus di sini.
-- =============================================================================
function AnimationsService:_lepasEmoteOtomatis(pemain, karakter, kunci, tanpaPulih)
	local Store = self:PlayerStateStore()
	local state = Store.peek(pemain)
	if not state then return false end
	if not (state.emoteAktif and state.emoteAktif.kunci == kunci) then
		return false
	end

	-- 1. Hentikan track + batalkan pengawas gerak
	self:hentikanEmote(pemain)

	-- 2. Hapus catatan → tanda centang & thumbnail hilang dari panel
	local DescMgr = self:DescriptionManager()
	local terhapus = false
	if DescMgr and type(DescMgr.lepasKunciLengkap) == "function" then
		local sukses, hasil = pcall(function()
			return DescMgr.lepasKunciLengkap(pemain, karakter, kunci)
		end)
		if sukses then terhapus = hasil end
	end

	-- 3. Emote TIDAK pernah menyentuh folder Animate maupun deskripsi.
	--    Jadi animasi tipe-2 (kalau ada) cukup dibiarkan apa adanya —
	--    cukup restart Animate dan beri tahu cermin.
	if not tanpaPulih then
		self:ulangAnimate(karakter)
		self:kirimAnimasiKeCermin(pemain, self:petaDariAnimate(karakter))
	end

	-- 4. Kabari panel supaya item hilang dari daftar item aktif
	self:kirimPanel(pemain, "Lepas", kunci, nil, nil)

	self:log("debug", "Emote dilepas:", kunci,
		"| tanpa pulih:", tostring(tanpaPulih == true),
		"| catatan terhapus:", tostring(terhapus))
	return true
end

-- =============================================================================
-- 🕺 PASANG EMOTE UGC (Try = memainkan animasinya)
-- =============================================================================
function AnimationsService:_pasangEmote(pemain, karakter, assetId, dataItem)
	local idAngka = tonumber(assetId)
	if not idAngka or idAngka <= 0 then
		self:log("warn", "Emote tanpa ID angka:", assetId)
		return false
	end

	local humanoid = karakter:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		self:log("warn", "Humanoid tidak ada — emote tidak bisa dimainkan")
		return false
	end

	-- 0. 🧹 Emote sebelumnya DILEPAS TOTAL — bukan hanya track-nya dihentikan.
	--
	--    Track lama memang sudah mati, tetapi CATATAN-nya masih tersimpan.
	--    Catatan itulah yang membuat tanda centang & thumbnail emote lama
	--    tertinggal di panel (dan bisa bentrok dengan item berikutnya).
	--    tanpaPulih = true karena emote baru akan segera dipasang.
	local StoreAwal = self:PlayerStateStore()
	local stateAwal = StoreAwal.peek(pemain)
	local emoteLama = stateAwal and stateAwal.emoteAktif and stateAwal.emoteAktif.kunci
	if emoteLama and emoteLama ~= tostring(assetId) then
		self:_lepasEmoteOtomatis(pemain, karakter, emoteLama, true)
	end

	-- Emote sebelumnya dihentikan dulu
	self:hentikanEmote(pemain)

	local animator = humanoid:FindFirstChildOfClass("Animator")
	if not animator then
		local suksesBuat, hasil = pcall(function()
			local a = Instance.new("Animator")
			a.Parent = humanoid
			return a
		end)
		if suksesBuat then animator = hasil end
	end
	if not animator then
		self:log("warn", "Animator tidak tersedia untuk emote", assetId)
		return false
	end

	local kunci = tostring(assetId)

	-- 1. Catat di registry supaya Take Off menemukan item ini
	local DescMgr = self:DescriptionManager()
	local suksesCatat = DescMgr.catatSaja(
		pemain, karakter, kunci, KATEGORI, {}, dataItem
	)
	if not suksesCatat then
		self:log("warn", "Gagal mencatat emote", assetId)
		return false
	end

	-- 2. Muat & mainkan di karakter asli (dengan ID animasi asli — r16)
	local idMain  = self:idAnimasiAsli(idAngka)
	local idPakai = idMain or idAngka
	if not idMain then
		self:log("debug", "ID animasi asli tidak ditemukan untuk emote",
			idAngka, "— memakai ID katalog langsung")
	end

	local objekAnimasi = Instance.new("Animation")
	objekAnimasi.Name = "EmoteTry_" .. kunci
	objekAnimasi.AnimationId = "rbxassetid://" .. tostring(idPakai)

	local suksesMuat, track = pcall(function()
		return animator:LoadAnimation(objekAnimasi)
	end)
	if not (suksesMuat and track) then
		self:log("warn", "Gagal memuat emote", assetId, ":", tostring(track))
		objekAnimasi:Destroy()
		return false
	end

	track.Looped = true
	track.Priority = Enum.AnimationPriority.Action

	local suksesMain = pcall(function()
		track:Play()
	end)
	if not suksesMain then
		self:log("warn", "Gagal memainkan emote", assetId)
		objekAnimasi:Destroy()
		return false
	end

	-- 3. Simpan state di PlayerStateStore
	local Store = self:PlayerStateStore()
	local state = Store.get(pemain)
	state.emoteAktif = { track = track, animasi = objekAnimasi, kunci = kunci }

	-- 4. Cermin ikut memainkan emote yang sama
	eventAnimasiTerapkan:FireClient(pemain, idPakai, nil)

	-- 5. Panel: item tampil aktif dan bisa di-Take Off
	self:kirimPanel(pemain, "Pasang", assetId, dataItem,
		"animasi:emote", { tipe = "Asset" })

	self:log("debug", "Emote", assetId, "dimainkan (Try) | animasi asli:",
		tostring(idPakai))

	-- 6. 🚶 Pengawas gerak — emote hanya bertahan selama karakter diam.
	--    Begitu pemain berjalan / melompat, emote dilepas otomatis.
	self:_mulaiPengawasGerak(pemain, karakter, kunci)
	return true
end

-- =============================================================================
-- 🎬 PASANG ASET ANIMASI TUNGGAL
-- =============================================================================
function AnimationsService:_pasangAnimasiAset(pemain, karakter, assetId, dataItem)
	local idAngka = tonumber(assetId)
	if not idAngka or idAngka <= 0 then
		self:log("warn", "Bukan bundle dan bukan aset ber-ID angka:", assetId)
		return false
	end

	local sukses, info = pcall(function()
		return MarketplaceService:GetProductInfo(idAngka, Enum.InfoType.Asset)
	end)

	local entri = nil
	if sukses and info then
		entri = PETA_ASET_ANIMASI[info.AssetTypeId]
	end

	-- Emote UGC
	if not entri and sukses and info and info.AssetTypeId == TIPE_EMOTE then
		return self:_pasangEmote(pemain, karakter, assetId, dataItem)
	end

	if not entri then
		self:log("warn", "Aset", assetId,
			"bukan aset animasi yang dikenal — dilewati")
		return false
	end

	self:log("debug", "Aset animasi tunggal", assetId, "→", entri.nama,
		"| folder:", entri.folder)

	local kunci = tostring(assetId)

	-- 1. Terapkan ke deskripsi
	local DescMgr = self:DescriptionManager()
	local suksesTerapkan = DescMgr.pasang(
		pemain, karakter, kunci, KATEGORI, { [entri.nama] = idAngka }
	)
	if not suksesTerapkan then return false end

	-- 2. Tulis ke folder "Animate" + restart
	self:tulisIdKeAnimate(karakter, { [entri.folder] = idAngka })
	self:ulangAnimate(karakter)

	-- 3. Kabari cermin
	self:kirimAnimasiKeCermin(pemain, { [entri.folder] = idAngka })

	self:log("debug", "Aset animasi", assetId, "dipasang →", entri.nama)
	self:kirimPanel(pemain, "Pasang", assetId, dataItem,
		"animasi:" .. entri.folder,
		{ propertiDesc = entri.nama, tipe = "Asset" })
	return true
end

-- =============================================================================
-- 🎯 APPLY — port dari LogicAnimasi.terapkan
-- =============================================================================
function AnimationsService:apply(pemain, karakter, assetId, dataItem)
	local kunci = tostring(assetId)

	-- 1. Ambil detail bundle (gagal → coba jalur aset tunggal)
	local suksesInfo, info = pcall(function()
		return AssetService:GetBundleDetailsAsync(tonumber(assetId))
	end)
	if not (suksesInfo and info and info.Items) then
		self:log("debug", "Bukan bundle — coba jalur aset animasi tunggal:", assetId)
		return self:_pasangAnimasiAset(pemain, karakter, assetId, dataItem)
	end

	-- 2. ✅ FIX 7 — Hapus animasi lama (biar yang baru bersih)
	local Store = self:PlayerStateStore()
	local state = Store.peek(pemain)

	-- 1b. 🧹 Tipe-1 (emote) yang sedang menari DILEPAS TOTAL.
	--
	--     Tipe-2 menggantikannya, jadi tanda centang & thumbnail tipe-1 harus
	--     hilang dan tidak perlu Take Off manual lagi.
	--     tanpaPulih = true karena bundle akan segera menulis folder Animate.
	if state and state.emoteAktif then
		local kunciEmote = state.emoteAktif.kunci
		if kunciEmote and kunciEmote ~= kunci then
			self:_lepasEmoteOtomatis(pemain, karakter, kunciEmote, true)
		end
	end

	if state then
		local kunciLamaDaftar = {}
		for kunciLama in pairs(state.item) do
			table.insert(kunciLamaDaftar, kunciLama)
		end

		local DescMgr = self:DescriptionManager()
		for _, kunciLama in ipairs(kunciLamaDaftar) do
			local catatan = state.item[kunciLama]

			if catatan
				and catatan.kategori == KATEGORI
				and tostring(kunciLama) ~= kunci then

				local adaAnimasi = false
				for prop in pairs(catatan.properti or {}) do
					for _, namaPropAnimasi in ipairs({
						"IdleAnimation", "WalkAnimation", "RunAnimation",
						"JumpAnimation", "FallAnimation", "ClimbAnimation", "SwimAnimation",
						}) do
						if prop == namaPropAnimasi then
							adaAnimasi = true
							break
						end
					end
					if adaAnimasi then break end
				end

				if adaAnimasi then
					self:kirimPanel(pemain, "Lepas", kunciLama, nil, nil)
					DescMgr.lepasKunciLengkap(pemain, karakter, kunciLama)
					self:log("debug", "Animasi lama dilepas:", kunciLama)
				end
			end
		end
	end

	-- 3. Kumpulkan SEMUA aset
	local daftarAset = {}
	for _, item in ipairs(info.Items) do
		if item.Type == "Asset" then
			table.insert(daftarAset, {
				Id   = item.Id,
				Name = (type(item.Name) == "string" and item.Name ~= "") and item.Name or nil,
			})
		end
	end

	if #daftarAset == 0 then
		self:log("warn", "Bundle tidak berisi aset:", assetId)
		return false
	end

	self:log("debug", "Bundle", assetId, "berisi", #daftarAset, "aset")

	-- 4. LOAD PARALEL
	local hasilLoadPerIndex = {}
	local function loadSatuAset(index, idAset)
		local sukses, hasil = pcall(function()
			return InsertService:LoadAsset(idAset)
		end)
		hasilLoadPerIndex[index] = (sukses and hasil) or nil
	end

	for i, entri in ipairs(daftarAset) do
		task.spawn(loadSatuAset, i, entri.Id)
	end

	local waktuMulai = os.clock()
	local semuaSelesai = false
	while not semuaSelesai and os.clock() - waktuMulai < 15 do
		semuaSelesai = true
		for i = 1, #daftarAset do
			if hasilLoadPerIndex[i] == nil then
				semuaSelesai = false
				break
			end
		end
		if not semuaSelesai then task.wait(0.05) end
	end

	self:log("debug", "Load paralel selesai dalam",
		string.format("%.2f", os.clock() - waktuMulai), "detik")

	-- 5. Loop proses
	local kandidatPerProp = {}

	for i, entri in ipairs(daftarAset) do
		local idAset = entri.Id
		local modelAnimasi = hasilLoadPerIndex[i]

		local produk = nil
		local suksesProduk, hasil = pcall(function()
			return MarketplaceService:GetProductInfo(idAset, Enum.InfoType.Asset)
		end)
		if suksesProduk then produk = hasil end

		local namaProduk = produk and produk.Name or nil
		local tipeProduk = produk and produk.AssetTypeId or nil

		local prop, kataKunci, sumber = nil, nil, nil

		local petaTipe = tipeProduk and PETA_ASSET_TYPE_ANIMASI[tipeProduk]
		if petaTipe then
			prop = petaTipe.prop
			kataKunci = petaTipe.kataKunci
			sumber = "AssetType=" .. tostring(tipeProduk)
		end

		local daftarAnimasi = {}
		if modelAnimasi then
			for _, objek in ipairs(modelAnimasi:GetDescendants()) do
				if objek:IsA("Animation") then
					local idAngka = tonumber(string.match(tostring(objek.AnimationId), "%d+"))
					if idAngka and idAngka > 0 then
						table.insert(daftarAnimasi, {
							id    = idAngka,
							nama  = objek.Name,
							induk = (objek.Parent and objek.Parent.Name) or "",
						})
					end
				end
			end
		end

		if not prop then
			local kandidatNama = {}
			for _, a in ipairs(daftarAnimasi) do
				table.insert(kandidatNama, a.nama)
				table.insert(kandidatNama, a.induk)
			end
			if entri.Name then table.insert(kandidatNama, entri.Name) end
			if namaProduk then table.insert(kandidatNama, namaProduk) end
			prop, kataKunci = tebakAksi(table.unpack(kandidatNama))
			if prop then sumber = "nama" end
		end

		if prop then
			local pilih = nil
			if #daftarAnimasi == 1 then
				pilih = daftarAnimasi[1]
			elseif #daftarAnimasi > 1 then
				for _, a in ipairs(daftarAnimasi) do
					if tebakAksi(a.nama, a.induk) == prop then
						pilih = a
						break
					end
				end
				pilih = pilih or daftarAnimasi[1]
			end

			local idPakai, asalId
			if pilih then
				idPakai = pilih.id
				asalId = "Animation.AnimationId"
			else
				idPakai = idAset
				asalId = "id bundle (cadangan)"
			end

			if not kandidatPerProp[prop] then
				kandidatPerProp[prop] = {}
			end
			table.insert(kandidatPerProp[prop], {
				id        = idPakai,
				asetId    = idAset,   -- ID aset pembawa → dipakai untuk thumbnail bagian
				kataKunci = kataKunci,
				nama      = entri.Name or namaProduk,
				sumber    = tostring(sumber) .. ", id dari " .. asalId,
			})

			self:log("debug", "Aset", idAset, "->", prop,
				"| id animasi:", idPakai, "| dari:", asalId)
		else
			self:log("warn", "Aset", idAset, "tidak bisa dipetakan")
		end

		if modelAnimasi then modelAnimasi:Destroy() end
	end

	if next(kandidatPerProp) == nil then
		self:log("warn", "Tidak ada animasi yang bisa dipetakan:", assetId)
		return false
	end

	-- 6. Pilih kandidat
	--
	--    ⚠️ SATU ID ANIMASI TIDAK BOLEH DIPAKAI DUA PROPERTI SEKALIGUS.
	--       Humanoid:ApplyDescription() langsung MENOLAK deskripsi seperti itu
	--       ("HumanoidDescription has the same asset used more than once")
	--       dan SELURUH pemasangan gagal.
	--
	--       Kasus nyata: satu paket animasi memakai klip yang sama untuk
	--       WalkAnimation dan RunAnimation.
	--
	--       Karena itu kandidat dipilih dengan urutan properti yang TETAP
	--       (bukan pairs, yang urutannya acak) dan ID yang sudah dipakai
	--       properti sebelumnya dilewati. Kalau sebuah properti tidak punya
	--       kandidat lain, properti itu DILEWATI — lebih baik satu gerakan
	--       tidak berubah daripada seluruh paket gagal terpasang.
	local perubahan  = {}
	local idPerAksi  = {}
	local pilihanLog = {}
	local idTerpakai = {}
	local dilewati   = {}
	local sudahDicoba = {}

	local function pilihUntuk(prop)
		local daftarKandidat = kandidatPerProp[prop]
		if not daftarKandidat then return end

		for _, kandidat in ipairs(daftarKandidat) do
			if not idTerpakai[kandidat.id] then
				idTerpakai[kandidat.id] = prop
				perubahan[prop] = kandidat.id
				idPerAksi[kandidat.kataKunci] = kandidat.id
				table.insert(pilihanLog, prop .. "=" .. tostring(kandidat.id))
				return
			end
		end

		table.insert(dilewati, prop)
	end

	for _, prop in ipairs({
		"IdleAnimation", "WalkAnimation", "RunAnimation",
		"JumpAnimation", "FallAnimation", "ClimbAnimation", "SwimAnimation",
	}) do
		sudahDicoba[prop] = true
		pilihUntuk(prop)
	end

	-- Properti animasi lain (kalau ada di build ini) tetap diproses.
	for prop in pairs(kandidatPerProp) do
		if perubahan[prop] == nil and not sudahDicoba[prop] then
			sudahDicoba[prop] = true
			pilihUntuk(prop)
		end
	end

	if #dilewati > 0 then
		self:log("warn", "Properti dilewati — ID animasinya sudah dipakai properti lain:",
			table.concat(dilewati, ", "))
	end

	if next(perubahan) == nil then
		self:log("warn", "Tidak ada animasi yang bisa diterapkan:", assetId)
		return false
	end

	self:log("debug", "Diterima:", table.concat(pilihanLog, ", "))

	-- 7. Terapkan ke deskripsi
	local DescMgr = self:DescriptionManager()
	local suksesTerapkan = DescMgr.pasang(pemain, karakter, kunci, KATEGORI, perubahan)
	if not suksesTerapkan then return false end

	-- 8. Tulis ke folder "Animate" + restart
	self:tulisIdKeAnimate(karakter, idPerAksi)
	self:ulangAnimate(karakter)

	-- 9. Kabari cermin
	self:kirimAnimasiKeCermin(pemain, idPerAksi)

	self:log("debug", "Item", assetId, "dipasang")
	self:kirimPanel(pemain, "Pasang", assetId, dataItem, "animasi")

	-- 10. Tampilkan animasi TUNGGAL yang dikandung bundle ini (lihat riwayat
	--     sprint3e). Dikirim SETELAH induknya supaya turunan selalu punya
	--     induk di panel.
	self:_kirimBagianAnimasi(pemain, karakter, assetId, perubahan, kandidatPerProp)
	return true
end

-- =============================================================================
-- 🧩 ANIMASI TUNGGAL DI DALAM BUNDLE (TIPE-2)
--
--    Setiap aset bundle punya thumbnail sendiri, jadi bagian-bagian itu
--    ditampilkan sebagai turunan bundle di panel item aktif. Turunan memakai
--    mekanisme KatalogState yang sudah ada (turunan=true + induk=<id bundle>),
--    sehingga kartunya otomatis ikut hilang ketika bundle dilepas.
-- =============================================================================
function AnimationsService:_kirimBagianAnimasi(pemain, karakter, kunciBundle, perubahan, kandidatPerProp)
	local Store = self:PlayerStateStore()
	local state = Store.peek(pemain)
	if not state then return 0 end

	-- Bundle baru menggantikan bundle lama → daftar bagian lama dibuang.
	state.bagianAnimasi = {}

	local jumlah = 0
	for prop in pairs(perubahan) do
		local folder = FOLDER_DARI_PROP[prop]
		local daftar = kandidatPerProp[prop]
		local terpilih = daftar and daftar[1]
		local asetId = terpilih and terpilih.asetId

		if folder and asetId then
			local kunciBagian = tostring(asetId)

			state.bagianAnimasi[kunciBagian] = {
				folder = folder,
				prop   = prop,
				induk  = tostring(kunciBundle),
			}

			local infoProduk = nil
			local suksesInfo, hasil = pcall(function()
				return MarketplaceService:GetProductInfo(asetId, Enum.InfoType.Asset)
			end)
			if suksesInfo then infoProduk = hasil end

			local harga = (infoProduk and infoProduk.PriceInRobux) or 0
			local isForSale = (infoProduk and infoProduk.IsForSale) or false

			local statusLabel
			if not isForSale then
				statusLabel = "Off Sale"
			elseif harga == 0 then
				statusLabel = "Free"
			else
				statusLabel = "\u{E002} " .. tostring(harga)
			end

			self:kirimPanel(
				pemain, "Pasang",
				asetId,
				{
					nama         = NAMA_BAGIAN_ANIMASI[folder] or prop,
					harga        = statusLabel,
					gambar       = string.format(
						"rbxthumb://type=Asset&id=%d&w=420&h=420", asetId
					),
					kategori     = KATEGORI,
					sumber       = "Try",
					tipe         = "AnimasiPart",
					slot         = folder,
					slotKunci    = "animasi:" .. folder,
					propertiDesc = prop,
					statusLabel  = statusLabel,
				},
				"animasi:" .. folder,
				{ turunan = true, induk = tostring(kunciBundle) }
			)
			jumlah = jumlah + 1
		end
	end

	self:log("debug", "Animasi tunggal ditampilkan:", jumlah, "bagian")
	return jumlah
end

-- =============================================================================
-- 🧩 LEPAS SATU BAGIAN ANIMASI (Take Off per bagian)
--    Hanya folder "Animate" milik bagian itu yang dikembalikan ke garis dasar;
--    bagian lain tetap memakai animasi bundle.
-- =============================================================================
function AnimationsService:_lepasBagianAnimasi(pemain, karakter, kunci, bagian, dataItem)
	local Store = self:PlayerStateStore()
	local state = Store.peek(pemain)
	if state and state.bagianAnimasi then
		state.bagianAnimasi[tostring(kunci)] = nil
	end

	local folder = bagian and bagian.folder
	local potongan = {}
	if folder then
		local BaselineMgr = self:BaselineManager()
		if BaselineMgr then
			local asli = BaselineMgr.ambilAnimasi(pemain)
			if asli then
				local awalan = tostring(folder) .. "/"
				for jalur, id in pairs(asli) do
					if type(jalur) == "string"
						and string.sub(jalur, 1, #awalan) == awalan then
						potongan[jalur] = id
					end
				end
			end
		end
	end

	if next(potongan) ~= nil then
		self:tulisIdKeAnimate(karakter, potongan)
	else
		self:log("warn", "Animasi asli untuk bagian", tostring(folder),
			"tidak ditemukan — folder tidak dikembalikan")
	end

	self:ulangAnimate(karakter)
	self:kirimAnimasiKeCermin(pemain, self:petaDariAnimate(karakter))
	self:kirimPanel(pemain, "Lepas", kunci, dataItem, nil)

	self:log("debug", "Bagian animasi dilepas:", tostring(folder), "| id:", kunci)
	return true
end

-- =============================================================================
-- 🗑️ REMOVE — port dari LogicAnimasi.lepas
-- =============================================================================
function AnimationsService:remove(pemain, karakter, assetId, dataItem)
	local kunci = tostring(assetId)

	local Store = self:PlayerStateStore()
	local state = Store.peek(pemain)

	-- ⚡ Animasi TUNGGAL (bagian dari bundle tipe-2) → lepas satu folder saja.
	if state and state.bagianAnimasi then
		local bagian = state.bagianAnimasi[kunci]
		if bagian then
			return self:_lepasBagianAnimasi(pemain, karakter, kunci, bagian, dataItem)
		end
	end

	-- Kalau yang dilepas adalah emote Try, hentikan animasinya
	local iniEmote = (state ~= nil and state.emoteAktif ~= nil
		and state.emoteAktif.kunci == kunci)
	if iniEmote then
		self:hentikanEmote(pemain)
	end

	local DescMgr = self:DescriptionManager()
	local berhasil = false
	if DescMgr and type(DescMgr.lepasKunciLengkap) == "function" then
		berhasil = DescMgr.lepasKunciLengkap(pemain, karakter, kunci)
	else
		local PhysInst = self:PhysicalInstaller()
		berhasil = PhysInst.lepas(pemain, karakter, kunci)
	end

	if iniEmote then
		-- EMOTE (TIPE-1) tidak pernah menulis ke folder "Animate" maupun
		-- ke deskripsi. Karena itu melepasnya TIDAK boleh menimpa folder
		-- Animate — kalau ditimpa garis dasar, tipe-2 yang sedang terpasang
		-- ikut terhapus (bug alur-3 pada versi lama).
		-- Cukup restart Animate dan beri tahu cermin animasi yang sekarang.
		self:ulangAnimate(karakter)
		self:kirimAnimasiKeCermin(pemain, self:petaDariAnimate(karakter))
	else
		-- TIPE-2 / ASET ANIMASI: kembalikan folder "Animate" ke animasi ASLI
		local petaPulih = {}
		local BaselineMgr = self:BaselineManager()
		if BaselineMgr then
			local asli = BaselineMgr.ambilAnimasi(pemain)
			if asli and next(asli) ~= nil then
				petaPulih = asli
				self:log("debug", "Animasi asli diambil dari BaselineManager")
			end
		end

		if next(petaPulih) ~= nil then
			self:tulisIdKeAnimate(karakter, petaPulih)
		else
			self:log("warn", "Tidak ada sumber animasi asli — folder Animate TIDAK dikembalikan")
		end

		self:ulangAnimate(karakter)
		self:kirimAnimasiKeCermin(pemain, petaPulih)

		-- Daftar bagian milik bundle ini dibuang. Kartunya sudah ikut hilang
		-- lewat turunan/induk di KatalogState, jadi tidak perlu dikabari satu
		-- per satu.
		if state and state.bagianAnimasi then
			for kunciBagian, infoBagian in pairs(state.bagianAnimasi) do
				if infoBagian.induk == kunci then
					state.bagianAnimasi[kunciBagian] = nil
				end
			end
		end
	end

	if berhasil then
		self:log("debug", "Item dilepas:", assetId)
		self:kirimPanel(pemain, "Lepas", assetId, dataItem, nil)
	else
		self:log("warn", "Animasi", assetId,
			"tidak tercatat — folder Animate tetap dikembalikan, panel tidak dikabari")
	end

	-- 💾 Rekaman wajib diperbarui setelah Take Off.
	--    Tanpa ini item animasi yang sudah dilepas tetap tersimpan di rekaman
	--    lalu diputar ulang saat rejoin — kotak basi muncul lagi di panel.
	if berhasil then
		local AT = self.deps and self.deps.AvatarTerakhir
		if type(AT) ~= "table" then
			local okAT, modul = pcall(function()
				return require(script.Parent.Parent.Core.AvatarTerakhir)
			end)
			if okAT and type(modul) == "table" then AT = modul end
		end
		if type(AT) == "table" and type(AT.simpan) == "function" then
			pcall(function()
				AT.simpan(pemain, karakter, "lepas:animasi", dataItem, assetId)
			end)
		end
	end

	return berhasil
end

-- =============================================================================
-- 🏷️ EXPORT
-- =============================================================================
return AnimationsService