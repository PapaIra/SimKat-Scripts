-- =============================================================================
-- CATATAN VERSI - panel aktif bersih 2026-12-01
--	 - ANTIGRAVITY	
--   - Daftar bawaanDibuang yang dikirim ke klien kini DIGABUNG dari state
--     dan REKAMAN. Saat rejoin state kosong, jadi sebelumnya klien menerima
--     daftar kosong dan item bawaan muncul lagi.
--   - setBawaanDibuang() membuang entri "Bawaan" yang sudah terlanjur ada
--     di panel (urutan pesan tidak lagi menentukan hasil).
--   - Sisa kepala yang dibersihkan kini memperbarui rekaman (item Try tidak
--     hidup lagi setelah rejoin).
-- =============================================================================
-- =============================================================================
-- CATATAN VERSI - perbaikan exception argumen 2026-12-01
--
--   - kirimPanel() dipanggil dengan urutan argumen BENAR (assetId, dataItem).
--     Versi sebelumnya menyelipkan nil di posisi assetId, sehingga dataItem
--     menerima slotKey berupa string → pairs() melempar exception.
--   - PanelBridge.lengkapi() kini tahan dataItem yang bukan tabel.
-- =============================================================================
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
-- CATATAN VERSI - perbaikan kepala/dynamic head 2026-11-30
--
-- Perubahan putaran ini:
--   - kembarKepala kini menilai dari SLOT (bukan nama): semua catatan yang
--     mengklaim slot kepala dianggap kembar.
--   - samaNama: pencocokan nama tahan pemotongan tampilan ("…") dan akhiran
--     "- Dynamic Head"/"- Head".
--   - Hapus kepala: itemBundle ikut dibersihkan (tidak hidup lagi setelah rejoin).
--   - Bangkai bundle tanpa wujud fisik (slotFisik kosong) dibuang saat Take Off kepala.
--   - Pasang kepala baru: sisa kepala lama dipurgasi + panel dikabari Lepas.
-- =============================================================================
-- =============================================================================
-- CATATAN VERSI - putaran 2026-11-30 (lanjutan)
--
-- Perubahan pada putaran ini:
--   - _beritahuPanelTersingkir: panel dikabari saat item lama tersingkir (sepatu tidak menumpuk).
--   - Bundle bersarang / Dynamic Head tidak dicatat sebagai item bundle (satu kotak saja).
--   - Replay panel menyaring emote basi yang tidak lagi aktif.
-- =============================================================================
-- =============================================================================
-- CATATAN VERSI - sesi perbaikan 2026-11-28 s/d 2026-11-30
-- Konstanta versi modul: v2.0-sprint3f (tidak diubah)
--
-- Perubahan sesi ini:
--   - Aset dari karakter sebelumnya dibawa ke deskripsi Try (gabungAsetAsal).
--   - Aset fisik (bertanda KamarPasAssetId) direkatkan lalu dipasang ulang saat ganti tubuh.
--   - Aksesori & pakaian dari deskripsi dibentuk ulang, bertipe benar, berpenanda DariDeskripsi.
--   - kirimProfilLengkap: panel dikirim ulang otoritatif (bundle, body part, terbawa, barang, animasi).
--   - Item bundle non-body-part (Hair, Mood) dipasang ke karakter, bukan sekadar didaftarkan.
--   - Nama/tipe/harga entri panel memakai Core.InfoAset.
-- =============================================================================
-- 🧍 BODY SERVICE — SERVICE KATEGORI UNTUK KAMAR PAS V2
--    ModuleScript di ServerScriptService.Services
--
--    Port 1:1 dari LogicBody r19 dengan adaptasi:
--      • UtilKamarPas.X → self.deps.X (via helper self:X())
--      • statePerPemain[pemain] → PlayerStateStore.get(pemain)
--      • print/warn → self:log()
--      • Fungsi jadi method: LogicBody.terapkan → BodyService:apply
--      • Cross-service: require LogicAnimasi → self:service("AnimationsService")
--
--    Satu modul menangani DUA hal sekaligus:
--      • Full Body  — bundle karakter utuh (BodyParts / DynamicHeadAvatar)
--      • Body Part  — satu bagian tubuh (Head / Torso / Left Arm / ...),
--                     baik berupa BUNDLE maupun ASET tunggal
-- =============================================================================
--
--  MODE YANG DITANGANI:
--    TUBUH   — Full Body via UserOutfit (gantiDeskripsiTotal)
--    KEPALA  — hanya Head (+Face) — tubuh TIDAK disentuh
--    TAMBAL  — bagian tubuh tertentu saja
--    SEPATU  — bundle Shoes (aset kaki)
--    BODYPART ASET — aset bagian tubuh tunggal (Torso/Arms/Legs)
--    ANIMASI — bundle Animations → delegasi ke AnimationsService
-- =============================================================================

local AssetService        = game:GetService("AssetService")
local MarketplaceService  = game:GetService("MarketplaceService")
local Players             = game:GetService("Players")

local ServiceBase = require(script.Parent.ServiceBase)

-- =============================================================================
-- 🧬 PEWARISAN DARI ServiceBase
--
--    __index berupa FUNGSI (bukan tabel) supaya pencarian method bertingkat:
--      BodyService.X  → tidak ada → fallback ke ServiceBase.X
--
--    ⚠️ JANGAN pakai `setmetatable(BodyService, { __index = ServiceBase })`
--       lalu `BodyService.__index = BodyService` — itu MEMUTUS rantai
--       pewarisan, sehingga method ServiceBase (log, pcall, dll) tidak
--       ditemukan oleh instance.
-- =============================================================================
local BodyService = {}
BodyService.VERSI = "v2.0-sprint3f"

setmetatable(BodyService, { __index = ServiceBase })
BodyService.__index = BodyService

-- =============================================================================
-- 📋 KONSTANTA KATEGORI
-- =============================================================================
local KATEGORI = "Kotak_Body"

-- =============================================================================
-- 📋 PETA NAMA ITEM BUNDLE → PROPERTI HUMANOIDDESCRIPTION
-- =============================================================================
local PETA_BODY_PART = {
	["Head"]      = "Head",
	["Torso"]     = "Torso",
	["Left Arm"]  = "LeftArm",
	["Right Arm"] = "RightArm",
	["Left Leg"]  = "LeftLeg",
	["Right Leg"] = "RightLeg",
}

-- =============================================================================
-- ✅ PROPERTI VALID HUMANOIDDESCRIPTION
-- =============================================================================
local PROP_VALID = {
	Head = true, Torso = true, LeftArm = true, RightArm = true,
	LeftLeg = true, RightLeg = true,
	HeadColor = true, TorsoColor = true, LeftArmColor = true,
	RightArmColor = true, LeftLegColor = true, RightLegColor = true,
	BodyTypeScale = true, HeadScale = true, WidthScale = true,
	HeightScale = true, DepthScale = true, ProportionScale = true,
	HairAccessory = true, HatAccessory = true, FaceAccessory = true,
	NeckAccessory = true, ShouldersAccessory = true, FrontAccessory = true,
	BackAccessory = true, WaistAccessory = true,
	Shirt = true, Pants = true, GraphicTShirt = true,
	Face = true,
}

-- Bagian tubuh & warna default Blocky (R15)
local BODY_PART_BLOCKY = {
	"Head", "Torso", "LeftArm", "RightArm", "LeftLeg", "RightLeg",
}
local WARNA_BLOCKY = {
	"HeadColor", "TorsoColor", "LeftArmColor",
	"RightArmColor", "LeftLegColor", "RightLegColor",
}
local WARNA_BLOCKY_NILAI = Color3.fromRGB(163, 162, 165)

-- Peta bagian tubuh → properti warnanya
local PETA_WARNA = {
	Head     = "HeadColor",
	Torso    = "TorsoColor",
	LeftArm  = "LeftArmColor",
	RightArm = "RightArmColor",
	LeftLeg  = "LeftLegColor",
	RightLeg = "RightLegColor",
}

-- Set properti bagian tubuh
local PROP_BAGIAN_SET = {
	Head = true, Torso = true, LeftArm = true,
	RightArm = true, LeftLeg = true, RightLeg = true,
}

-- Kata kunci nama item bundle → properti HumanoidDescription
local PETA_KATA_BAGIAN = {
	{ kata = "torso",     prop = "Torso" },
	{ kata = "left arm",  prop = "LeftArm" },
	{ kata = "right arm", prop = "RightArm" },
	{ kata = "left leg",  prop = "LeftLeg" },
	{ kata = "right leg", prop = "RightLeg" },
	{ kata = "head",      prop = "Head" },
}

-- =============================================================================
-- 🔧 HELPER: Ambil properti desc dengan pcall (aman)
-- =============================================================================
local function ambilAman(desc, prop)
	if not PROP_VALID[prop] then return nil end
	local sukses, nilai = pcall(function()
		return desc[prop]
	end)
	if sukses then return nilai end
	return nil
end

-- =============================================================================
-- 🔧 HELPER: Properti dari nama item
-- =============================================================================
local function propertiDariNamaItem(nama)
	if type(nama) ~= "string" then return nil end

	local persis = PETA_BODY_PART[nama]
	if persis then return persis end

	local teks = string.lower(nama)
	for _, peta in ipairs(PETA_KATA_BAGIAN) do
		if string.find(teks, peta.kata, 1, true) then
			return peta.prop
		end
	end

	return nil
end

-- =============================================================================
-- 🔧 HELPER: Apakah deskripsi punya tubuh utuh?
-- =============================================================================
local function deskripsiPunyaTubuhPenuh(desc)
	if not desc then return false end

	local torso  = tonumber(ambilAman(desc, "Torso")) or 0
	local lengan = (tonumber(ambilAman(desc, "LeftArm"))  or 0)
		+ (tonumber(ambilAman(desc, "RightArm")) or 0)
	local kaki   = (tonumber(ambilAman(desc, "LeftLeg"))  or 0)
		+ (tonumber(ambilAman(desc, "RightLeg")) or 0)

	return torso > 0 and lengan > 0 and kaki > 0
end

-- =============================================================================
-- 🔧 HELPER: Tipe aset sebuah ID (dengan cache)
--
--    Pencocokan kepala BERDASARKAN NAMA tidak aman. Bundle "Hazel Doll head V2"
--    berisi:
--        • Hazel Doll head - Eyelash      (tipe 77)  ← mengandung kata "head"
--        • Hazel Doll head - Dynamic Head (tipe 79)  ← kepala yang sebenarnya
--    Pencocokan nama memilih yang PERTAMA, yaitu Eyelash. Ketika ID eyelash
--    ditulis ke HumanoidDescription.Head, ApplyDescription menolak:
--        "ContentId: rbxassetid://... failed due to: Asset type does not match
--         requested type"
--    Akibatnya kepala asli hilang dan karakter memakai kepala Blocky polos,
--    sementara tanda centang item tetap muncul di panel.
--
--    Karena itu kepala sekarang dipilih dari TIPE ASET (17 = Head,
--    79 = DynamicHead), dan deskripsi outfit bundle dipakai lebih dulu
--    karena Roblox sudah menyusunnya dengan benar.
-- =============================================================================
local TIPE_ASET_HEAD = (Enum.AssetType and Enum.AssetType.Head
	and Enum.AssetType.Head.Value) or 17
local TIPE_ASET_DYNAMIC_HEAD = (Enum.AssetType and Enum.AssetType.DynamicHead
	and Enum.AssetType.DynamicHead.Value) or 79

local cacheTipeAset = {}

local function tipeAsetDari(id)
	local angka = tonumber(id)
	if not angka or angka <= 0 then return nil end

	local tersimpan = cacheTipeAset[angka]
	if tersimpan ~= nil then
		return tersimpan or nil
	end

	local sukses, produk = pcall(function()
		return MarketplaceService:GetProductInfo(angka, Enum.InfoType.Asset)
	end)
	if sukses and produk then
		cacheTipeAset[angka] = produk.AssetTypeId or false
		return produk.AssetTypeId
	end

	cacheTipeAset[angka] = false
	return nil
end

-- true = kepala, false = BUKAN kepala, nil = tipe tidak diketahui
-- (nil sengaja TIDAK menghalangi supaya perilaku lama tetap jalan kalau
--  GetProductInfo gagal, mis. karena masalah jaringan).
local function asetAdalahKepala(id)
	local tipe = tipeAsetDari(id)
	if tipe == nil then return nil end
	return (tipe == TIPE_ASET_HEAD) or (tipe == TIPE_ASET_DYNAMIC_HEAD)
end

-- =============================================================================
-- 🏗️ KONSTRUKTOR
-- =============================================================================
function BodyService.new(deps)
	local self = ServiceBase.new("BodyService", deps)
	self.kategori = KATEGORI   -- untuk self:kirimPanel()
	return setmetatable(self, BodyService)
end

-- =============================================================================
-- ⚙️ INIT
-- =============================================================================
function BodyService:init()
	ServiceBase.init(self)

	-- Pastikan deps yang dibutuhkan ada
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

	self:log("info", "BodyService siap (port dari LogicBody r19)")
end

-- =============================================================================
-- 🧹 HELPER: Sapu catatan kategori Body (tanpa restore)
-- =============================================================================
function BodyService:_sapuCatatanKategori(pemain)
	local Store = self:PlayerStateStore()
	local state = Store.peek(pemain)
	if not state then return 0 end

	local akanBuang = {}
	for kunci, catatan in pairs(state.item) do
		if catatan.kategori == KATEGORI then
			table.insert(akanBuang, kunci)
		end
	end

	local jumlah = 0
	local DescMgr = self:DescriptionManager()
	for _, kunci in ipairs(akanBuang) do
		DescMgr.hapusCatatanTanpaRestore(pemain, kunci)
		jumlah = jumlah + 1
	end
	return jumlah
end

-- =============================================================================
-- 👕 HELPER: Bawa Aset Karakter Sebelumnya ke Deskripsi Karakter Try
--
--    Dipakai HANYA pada mode TUBUH (karakter utuh).
--
--    Sebelum gantiTotal() dijalankan, deskripsi bundle digabungkan lebih dulu
--    dengan aset yang SEDANG dipakai pemain — baju, celana, graphic t-shirt,
--    wajah, rambut, topi, dan aksesori lain. Jadi tetap hanya ada SATU
--    ApplyDescription, dan karakter Try tampil "lengkap dengan asetnya".
--
--    Sumbernya adalah deskripsi yang SEDANG TERPASANG di karakter, bukan
--    rekaman garis dasar. Alasannya: garis dasar adalah kondisi saat pemain
--    masuk, sedangkan yang diminta adalah aset dari karakter terakhir yang
--    dipakai — dan keduanya sama pada percobaan pertama.
--
--    Bagian tubuh, warna, dan skala TIDAK ikut dibawa; kalau ikut, karakter
--    yang dicoba akan kehilangan tubuhnya sendiri.
-- =============================================================================
function BodyService:_bawaAsetKarakterSebelumnya(pemain, karakter, descTujuan)
	if not descTujuan then return 0, 0 end

	local humanoid = karakter:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		self:log("warn", "Humanoid tidak ada — aset karakter sebelumnya dilewati")
		return 0, 0
	end

	local sukses, descSekarang = pcall(function()
		return humanoid:GetAppliedDescription()
	end)

	if not (sukses and descSekarang) then
		self:log("warn", "Deskripsi karakter sekarang tidak terbaca — aset dilewati")
		return 0, 0
	end

	local DescMgr = self:DescriptionManager()
	if not (DescMgr and type(DescMgr.gabungAsetAsal) == "function") then
		self:log("warn", "DescriptionManager.gabungAsetAsal tidak tersedia")
		return 0, 0
	end

	local suksesGabung, dibawa, dilewati, daftar = pcall(function()
		return DescMgr.gabungAsetAsal(descTujuan, descSekarang)
	end)

	if not suksesGabung then
		self:log("warn", "Gagal membawa aset karakter sebelumnya:", tostring(dibawa))
		return 0, 0
	end

	-- 🕺 Animasi yang dipakai pemain lewat KamarPas ikut terbawa seperti item
	--    Try lain, berapa kali pun tubuh diganti. Hanya properti yang MEMANG
	--    dipegang pemain (ada pemilik slotnya di state) yang dibawa — animasi
	--    bawaan avatar tidak, supaya karakter Try tetap memakai animasi
	--    miliknya sendiri kalau pemain belum memilih apa pun.
	local PROP_ANIMASI = {
		"IdleAnimation", "WalkAnimation", "RunAnimation",
		"JumpAnimation", "FallAnimation", "ClimbAnimation", "SwimAnimation",
	}

	local animasiDibawa = 0
	local PState = (self.deps and self.deps.PlayerStateStore) or nil
	local state = PState and PState.peek and PState.peek(pemain) or nil

	if state and state.slot then
		-- Ingat nilai asli bundle, untuk berjaga-jaga kalau ada id kembar
		local asalAnimasi = {}
		for _, prop in ipairs(PROP_ANIMASI) do
			local okAsal, nilaiAsal = pcall(function() return descTujuan[prop] end)
			asalAnimasi[prop] = (okAsal and type(nilaiAsal) == "number") and nilaiAsal or 0
		end

		local terpakai = {}
		for _, prop in ipairs(PROP_ANIMASI) do
			if asalAnimasi[prop] and asalAnimasi[prop] > 0 then
				terpakai[asalAnimasi[prop]] = true
			end
		end

		for _, prop in ipairs(PROP_ANIMASI) do
			if state.slot["desc:" .. prop] then
				local okNilai, nilai = pcall(function() return descSekarang[prop] end)
				if okNilai and type(nilai) == "number" and nilai > 0 then
					-- ApplyDescription MENOLAK dua properti animasi ber-id sama,
					-- jadi id yang sudah dipakai bundle dilewati.
					if not terpakai[nilai] then
						if asalAnimasi[prop] and asalAnimasi[prop] > 0 then
							terpakai[asalAnimasi[prop]] = nil
						end
						local okTulis = pcall(function() descTujuan[prop] = nilai end)
						if okTulis then
							terpakai[nilai] = true
							animasiDibawa = animasiDibawa + 1
						end
					end
				end
			end
		end

		if animasiDibawa > 0 then
			self:log("info", "Animasi pemain dibawa:", animasiDibawa, "properti")
		end
	end

	self:log("info", "Aset karakter sebelumnya dibawa:",
		tostring(dibawa), "dibawa |", tostring(dilewati), "dilewati",
		"| animasi:", tostring(animasiDibawa))

	return (dibawa or 0) + animasiDibawa, dilewati or 0, daftar
end

-- =============================================================================
-- 🔎 KLASIFIKASI BUNDLE — TUBUH / KEPALA / TAMBAL
-- =============================================================================
function BodyService:_klasifikasiBundle(jenisBundle, info, descOutfit)
	if jenisBundle == "DynamicHead" or jenisBundle == "DynamicHeadAvatar" then
		return "KEPALA"
	end

	local adaTubuh = false
	local adaKepala = false

	for _, item in ipairs(info.Items or {}) do
		local prop = propertiDariNamaItem(item.Name)
		if prop == "Head" then
			adaKepala = true
		elseif prop then
			adaTubuh = true
		end
	end

	if adaTubuh then
		if descOutfit and deskripsiPunyaTubuhPenuh(descOutfit) then
			return "TUBUH"
		end
		return "TAMBAL"
	end

	if adaKepala then
		return "KEPALA"
	end

	if descOutfit then
		if deskripsiPunyaTubuhPenuh(descOutfit) then
			return "TUBUH"
		end
		if (tonumber(ambilAman(descOutfit, "Head")) or 0) > 0 then
			return "KEPALA"
		end
	end

	return "TAMBAL"
end

-- =============================================================================
-- 🧲 ASET FISIK PEMAIN — direkatkan melewati pergantian tubuh
--
--    Rambut, topi, pakaian, dan aksesori yang dipasang lewat PhysicalInstaller
--    TIDAK PERNAH masuk HumanoidDescription: ia hanya objek fisik di dalam
--    karakter (AddAccessory / Parent). Karena itu gantiTotal membuangnya pada
--    langkah "buang objek fisik lama", dan deskripsi tidak bisa menggantikannya.
--
--    Akibat nyatanya: pemain memakai rambut, mencoba tubuh baru, rambut hilang.
--    Fungsi di bawah merekam objek itu SEBELUM gantiTotal, lalu memasangnya
--    kembali setelah tubuh baru terpasang.
-- =============================================================================
function BodyService:_rekatkanAsetFisik(pemain, karakter)
	local PState = (self.deps and self.deps.PlayerStateStore)
		or self:service("PlayerStateStore")
	local state = nil
	if PState then
		state = (PState.peek and PState.peek(pemain)) or nil
	end

	local hasil = {}
	for _, o in ipairs(karakter:GetChildren()) do
		local cocok = o:IsA("Accessory") or o:IsA("Shirt")
			or o:IsA("Pants") or o:IsA("ShirtGraphic")
		local idAttr = cocok and o:GetAttribute("KamarPasAssetId") or nil

		-- Aset milik avatar Roblox sendiri tidak perlu direkatkan di sini:
		-- ia sudah terbawa lewat deskripsi (_bawaAsetKarakterSebelumnya).
		if cocok and idAttr ~= nil then
			local kunci = tostring(idAttr)

			local catatan = nil
			if state and state.item then
				for _, c in pairs(state.item) do
					if tostring(c.kunci) == kunci then
						catatan = c
						break
					end
				end
			end

			-- Archivable dimatikan pada sebagian objek hasil InsertService
			local archivableAsli = o.Archivable
			o.Archivable = true
			local klon = o:Clone()
			o.Archivable = archivableAsli

			if klon then
				table.insert(hasil, {
					kunci     = kunci,
					kategori  = catatan and catatan.kategori or nil,
					dataItem  = catatan and catatan.dataItem or nil,
					jenisAset = catatan and catatan.jenisAset or "Accessory",
					slotKey   = (catatan and catatan.slotFisik and catatan.slotFisik[1]) or nil,
					klon      = klon,
				})
			end
		end
	end

	if #hasil > 0 then
		self:log("info", "Aset fisik pemain direkatkan:", #hasil, "objek")
	end
	return hasil
end

-- Pasang kembali objek yang direkam _rekatkanAsetFisik().
-- catatSaja dipakai (bukan pasang) supaya rambut/aksesori tetap MENUMPUK:
-- pasang() akan menyingkirkan penghuni slot yang sama.
function BodyService:_pasangUlangAsetFisik(pemain, karakter, daftar)
	if not daftar or #daftar == 0 then return 0 end

	local PhysInst = self:PhysicalInstaller()
	local humanoid = karakter:FindFirstChildOfClass("Humanoid")
	if not (PhysInst and humanoid) then
		self:log("warn", "Tidak bisa memasang ulang aset fisik")
		return 0
	end

	local berhasil = 0
	for _, entri in ipairs(daftar) do
		local o = entri.klon

		-- Kalau aset ini ternyata SUDAH selamat (tidak ikut dibuang), pakai
		-- objek yang ada — jangan tambah salinan kedua di slot yang sama.
		local sudahAda = nil
		if o then
			for _, anak in ipairs(karakter:GetChildren()) do
				if (anak:IsA("Accessory") or anak:IsA("Shirt") or anak:IsA("Pants")
					or anak:IsA("ShirtGraphic"))
					and tostring(anak:GetAttribute("KamarPasAssetId")) == entri.kunci then
					sudahAda = anak
					break
				end
			end
		end

		if sudahAda then
			o:Destroy()
			o = sudahAda
		end

		if o then
			local tertempel = (o.Parent == karakter)

			if not tertempel and o.Parent == nil then
				if o:IsA("Accessory") then
					pcall(function() PhysInst.pulihkanTipeAksesori(o) end)
					pcall(function() humanoid:AddAccessory(o) end)
					tertempel = (o.Parent == karakter)
				else
					local ok = pcall(function() o.Parent = karakter end)
					tertempel = ok and (o.Parent == karakter)
				end
			end

			if tertempel then
				berhasil = berhasil + 1
				if entri.slotKey then
					local okCatat, errCatat = pcall(function()
						PhysInst.catatSaja(pemain, karakter, entri.kunci,
							entri.kategori, entri.slotKey, o, entri.dataItem)
					end)
					if not okCatat then
						self:log("warn", "catatSaja aset rekat gagal:", tostring(errCatat))
					end

					-- Panel Item Aktif harus memuat aset yang sedang aktif, termasuk
					-- yang direkatkan ini. Nama/tipe/harga diambil dari InfoAset —
					-- BUKAN dari dataItem lama, karena dataItem itu milik BUNDLE:
					-- semua entri jadi tampil dengan nama & thumbnail bundle yang sama.
					local infoAset = nil
					local okIA, modulIA = pcall(function()
						return require(script.Parent.Parent.Core.InfoAset)
					end)
					if okIA and type(modulIA) == "table" then
						infoAset = modulIA.lengkap(entri.kunci, nil, "Aset")
					end

					local dataPanel = {
						nama = (infoAset and infoAset.nama)
							or ("Item " .. tostring(entri.kunci)),
						tipe = (infoAset and infoAset.tipe) or "Aset",
						harga = infoAset and infoAset.harga or nil,
						statusLabel = infoAset and infoAset.statusLabel or nil,
						gambar = "rbxthumb://type=Asset&id=" .. tostring(entri.kunci) .. "&w=420&h=420",
						sumber = "Try",
						kategori = entri.kategori,
						slotKunci = entri.slotKey,
					}

					pcall(function()
						self:kirimPanel(pemain, "Pasang", entri.kunci,
							dataPanel, entri.slotKey)
					end)
				end
			else
				self:log("warn", "Gagal memasang ulang aset:", o.Name)
			end
		end
	end

	if berhasil > 0 then
		self:log("info", "Aset fisik pemain dipasang ulang:", berhasil, "objek")
	end
	return berhasil
end

-- =============================================================================
-- 👕 PASTIKAN PAKAIAN BENAR-BENAR TERBENTUK
--
--    Gejala yang sama seperti aksesori: ApplyDescription pada karakter HIDUP
--    memperbarui deskripsi (Shirt/Pants tercatat di sana) tetapi objek
--    Shirt/Pants-nya TIDAK dibuat. Karakter Try tampak bugil sampai di-respawn,
--    karena saat respawn barulah pakaian dibangun dari deskripsi.
--
--    Objek pakaian dibangun dari TEMPLATE teksturnya, bukan dari id asetnya,
--    jadi template diambil sekali lewat InsertService lalu di-cache.
-- =============================================================================
function BodyService:_pastikanPakaianTerbentuk(pemain, karakter)
	local humanoid = karakter:FindFirstChildOfClass("Humanoid")
	if not humanoid then return 0 end

	local okD, desc = pcall(function() return humanoid:GetAppliedDescription() end)
	if not (okD and desc) then return 0 end

	local DAFTAR = {
		{ prop = "Shirt",         kelas = "Shirt",        properti = "ShirtTemplate" },
		{ prop = "Pants",         kelas = "Pants",        properti = "PantsTemplate" },
		{ prop = "GraphicTShirt", kelas = "ShirtGraphic", properti = "Graphic" },
	}

	self._cachePakaian = self._cachePakaian or {}
	local InsertService = game:GetService("InsertService")

	local dibuat = 0
	for _, info in ipairs(DAFTAR) do
		local okId, id = pcall(function() return tonumber(desc[info.prop]) end)
		if okId and id and id > 0 and not karakter:FindFirstChildOfClass(info.kelas) then
			local template = self._cachePakaian[id]

			if not template then
				local okMuat, model = pcall(function() return InsertService:LoadAsset(id) end)
				if okMuat and model then
					local sumber = model:FindFirstChildOfClass(info.kelas)
					if sumber then
						local okAmbil, nilai = pcall(function() return sumber[info.properti] end)
						if okAmbil then template = nilai end
					end
					model:Destroy()
				end

				if type(template) == "string" and template ~= "" then
					self._cachePakaian[id] = template
				else
					template = nil
				end
			end

			if template then
				local objek = Instance.new(info.kelas)
				objek.Name = info.kelas
				objek[info.properti] = template

				-- 🏷️ Penanda id ASET, bukan id tekstur.
				--
				--    ShirtTemplate / PantsTemplate berisi URL TEKSTUR, sehingga
				--    tidak mungkin dicocokkan dengan asset id di deskripsi. Tanpa
				--    penanda ini, BawaanRemover tidak dapat mengenali objek pakaian
				--    yang dibuat di sini: Take Off entri baseline melaporkan
				--    "dihilangkan" tetapi bajunya tetap menempel, dan baru hilang
				--    setelah Respawn.
				pcall(function()
					objek:SetAttribute("DariDeskripsi", tostring(id))
				end)

				objek.Parent = karakter
				dibuat = dibuat + 1
			end
		end
	end

	if dibuat > 0 then
		self:log("info", "Pakaian deskripsi dibentuk ulang:", dibuat, "objek")
	end
	return dibuat
end

-- =============================================================================
-- 🏷️ TAMPILKAN ASET BAWAAN DI PANEL ITEM AKTIF
--
--    Aset yang dibawa dari karakter sebelumnya tidak punya entri katalog, jadi
--    tanpa ini panel hanya menampilkan aset milik Karakter Try sendiri —
--    pemain tidak melihat rambut/baju bawaannya yang ikut terpakai.
-- =============================================================================
local LABEL_ASET_BAWAAN = {
	Shirt = "Baju Bawaan", Pants = "Celana Bawaan", GraphicTShirt = "Kaos Bawaan",
	Face = "Wajah Bawaan",
	HairAccessory = "Rambut Bawaan", HatAccessory = "Topi Bawaan",
	FaceAccessory = "Aksesori Wajah Bawaan", NeckAccessory = "Aksesori Leher Bawaan",
	ShouldersAccessory = "Aksesori Bahu Bawaan", FrontAccessory = "Aksesori Depan Bawaan",
	BackAccessory = "Aksesori Punggung Bawaan", WaistAccessory = "Aksesori Pinggang Bawaan",
}

local KATEGORI_ASET_BAWAAN = {
	Shirt = "Kotak_Clothing", Pants = "Kotak_Clothing", GraphicTShirt = "Kotak_Clothing",
	Face = "Kotak_Faces", HairAccessory = "Kotak_Hair",
	HatAccessory = "Kotak_Accessories", FaceAccessory = "Kotak_Accessories",
	NeckAccessory = "Kotak_Accessories", ShouldersAccessory = "Kotak_Accessories",
	FrontAccessory = "Kotak_Accessories", BackAccessory = "Kotak_Accessories",
	WaistAccessory = "Kotak_Accessories",
}

function BodyService:_kirimPanelAsetDibawa(pemain, daftar)
	if type(daftar) ~= "table" or #daftar == 0 then return 0 end

	local PanelB = self.deps and self.deps.PanelBridge
	if not PanelB then return 0 end

	local jumlah = 0
	for _, entri in ipairs(daftar) do
		local id = tonumber(entri.id)
		local prop = tostring(entri.prop or "")
		if id and id > 0 and prop ~= "" then
			local okIA, IA = pcall(function()
				return require(script.Parent.Parent.Core.InfoAset)
			end)
			if not okIA then IA = nil end

			local info = (IA and IA.lengkap(id,
				LABEL_ASET_BAWAAN[prop] or ("Aset Bawaan " .. prop), "Aset")) or {}

			local ok = pcall(function()
				PanelB.kirim(pemain, "Pasang",
					KATEGORI_ASET_BAWAAN[prop] or "Kotak_All_Items",
					id, {}, "desc:" .. prop, {
						nama = info.nama or LABEL_ASET_BAWAAN[prop] or ("Aset Bawaan " .. prop),
						tipe = info.tipe or "Aset",
						harga = info.harga,
						statusLabel = info.statusLabel,
						gambar = "rbxthumb://type=Asset&id=" .. id .. "&w=420&h=420",
						slot = prop,
						-- ⚠️ BUKAN "Bawaan": KatalogState.pasangBawaan() membuang SEMUA
						-- entri bersumber "Bawaan" pada tiap pemindaian, jadi entri
						-- ini akan langsung hilang dari panel. "Try" membuatnya
						-- dianggap item aktif biasa dan aman dari sapuan itu.
						sumber = "Try",
					})
			end)
			if ok then jumlah = jumlah + 1 end
		end
	end

	if jumlah > 0 then
		self:log("info", "Aset bawaan dikirim ke panel:", jumlah, "item")
	end
	return jumlah
end

-- =============================================================================
-- 📋 KIRIM ULANG SELURUH PROFIL KE PANEL (OTORITATIF)
--
--    Panel Item Aktif harus mencerminkan profil yang SEDANG dipakai. Setelah
--    respawn/rejoin, klien mulai dari keadaan kosong lalu mendeteksi sendiri —
--    dan deteksi itu melihat karakter Try sebagai "bawaan" sehingga panel tidak
--    relevan. Solusinya: bersihkan panel, lalu kirim ulang daftar yang BENAR
--    dari rekaman pemain: bundle + body part + aset terbawa + barang KamarPas.
--
--    Semua entri bertanda sumber = "Try" karena pasangBawaan() di klien
--    membuang setiap entri bersumber "Bawaan" pada tiap pemindaian.
-- =============================================================================
-- 🏷️ InfoAset dipakai malas (lazy): modul itu tidak punya init() dan tidak
-- didaftarkan di Bootstrap, jadi cukup di-require saat pertama dibutuhkan.
local InfoAset = nil
local function ambilInfoAset()
	if InfoAset then return InfoAset end
	local ok, modul = pcall(function()
		return require(script.Parent.Parent.Core.InfoAset)
	end)
	if ok and type(modul) == "table" then
		InfoAset = modul
		return InfoAset
	end
	return nil
end

function BodyService:kirimProfilLengkap(pemain, karakter, rekaman, entriBarang)
	local PanelB = self.deps and self.deps.PanelBridge
	if not PanelB then return 0 end

	local IA = ambilInfoAset()

	PanelB.clearAll(pemain)

	local prop = (type(rekaman) == "table" and type(rekaman.prop) == "table") and rekaman.prop or {}
	local jumlah = 0

	-- 1. Bundle penuh — ini yang menandai "Full Body Try" di KatalogState klien
	local bungkus = rekaman and rekaman.bungkus

	-- 🆕 FALLBACK: kalau rekaman.bungkus nil (bisa terjadi kalau AvatarTerakhir
	--    tidak menyertakannya), cari bundle dari state.item. Bundle Full Body
	--    dari gantiTotal punya jenisAset = "Bundle" (DH bundle punya
	--    "Deskripsi", body part punya "Deskripsi" — jadi filter ini aman).
	if not (type(bungkus) == "table" and bungkus.id) then
		local StoreB = self:PlayerStateStore()
		local stateB = StoreB and StoreB.peek and StoreB.peek(pemain)
		if stateB and type(stateB.item) == "table" then
			for kunciB, catB in pairs(stateB.item) do
				if tostring(catB.jenisAset or "") == "Bundle" then
					local idB = tonumber(catB.kunci or kunciB)
					if idB then
						bungkus = {
							id = idB,
							dataItem = catB.dataItem,
						}
						break
					end
				end
			end
		end
	end

	local namaBundel = "Karakter Try"
	if type(bungkus) == "table" and bungkus.id then
		local di = (type(bungkus.dataItem) == "table") and bungkus.dataItem or {}
		local info = (IA and IA.lengkap(bungkus.id, di.nama or "Karakter Try", "Bundel")) or {}
		namaBundel = info.nama or di.nama or "Karakter Try"

		local ok = pcall(function()
			PanelB.kirim(pemain, "Pasang", KATEGORI, bungkus.id, {
				nama = namaBundel,
				tipe = info.tipe or "Bundel",
				harga = info.harga,
				statusLabel = info.statusLabel,
				gambar = "rbxthumb://type=BundleThumbnail&id=" .. tostring(bungkus.id) .. "&w=150&h=150",
				slot = "bundle",
				sumber = "Try",
				propertiDesc = di.propertiDesc or "*",
			}, "bundle:" .. tostring(bungkus.id))
		end)
		if ok then jumlah = jumlah + 1 end
	end

	-- 2. Body part dari rekaman
	local PROP_BP = { "Head", "Torso", "LeftArm", "RightArm", "LeftLeg", "RightLeg" }

	-- 🎭 Dynamic Head SELALU tampil sebagai dua kotak aktif: satu dari body part
	--    (desc:Head) dan satu dari bundle-nya. Itu tidak bisa dihindari.
	--    Maka keduanya dinormalkan: NAMA disamakan, dan Take Off salah satu
	--    menghapus keduanya (dijembatani di BodyService:remove).
	local namaKepala = nil
	do
		local idKepala = tonumber(prop.Head)
		if idKepala and idKepala > 0 then
			local infoKepala = IA and IA.lengkap(idKepala, nil, "Dynamic Head") or {}

			-- 🏷️ Utamakan NAMA BUNDLE: nama aset kepala sering terpotong ("…")
			-- karena batas panjang Roblox, sedangkan nama bundle utuh. Dengan
			-- memakai nama bundle, kotak kepala dan kotak bundle terbaca sama.
			local namaDariBungkus = nil
			if type(rekaman) == "table" and type(rekaman.bungkus) == "table" then
				local diB = rekaman.bungkus.dataItem
				if type(diB) == "table" and type(diB.nama) == "string" then
					namaDariBungkus = diB.nama
				end
			end

			local dasar = namaDariBungkus or infoKepala.nama
			if dasar then
				local bersih = string.gsub(dasar, "%s*%-%s*Dynamic Head%s*$", "")
				bersih = string.gsub(bersih, "%s*%-%s*Head%s*$", "")
				namaKepala = bersih
			end
			-- ADDED: a Full Body bundle's own head keeps its real asset name ("<Bundle> - Dynamic Head").
			--        The shared-name rule is only for a twin-box Dynamic Head.
			if type(rekaman) == "table" and type(rekaman.bungkus) == "table"
				and type(infoKepala.nama) == "string" and namaDariBungkus
				and string.sub(infoKepala.nama, 1, #namaDariBungkus) == namaDariBungkus then
				namaKepala = infoKepala.nama
			end
		end
	end

	for _, p in ipairs(PROP_BP) do
		local id = tonumber(prop[p])
		if id and id > 0 then
			local namaEntri = namaBundel .. " - " .. p
			if p == "Head" and namaKepala then
				-- Nama default = nama asli aset kepala, tanpa akhiran "- Head",
				-- supaya sama persis dengan kotak bundle kembarnya.
				namaEntri = namaKepala
			end

			-- Mark parts as children of the Full Body bundle so the panel keeps the bundle box.
			local tambahan = nil
			if type(bungkus) == "table" and bungkus.id then
				tambahan = { turunan = true, induk = tostring(bungkus.id) }
			end

			local ok = pcall(function()
				PanelB.kirim(pemain, "Pasang", KATEGORI, id, {
					nama = namaEntri,
					tipe = "Bagian Tubuh",
					gambar = "rbxthumb://type=Asset&id=" .. tostring(id) .. "&w=420&h=420",
					slot = p,
					sumber = "Try",
				}, "desc:" .. p, tambahan)   -- <- added: tambahan
			end)
			if ok then jumlah = jumlah + 1 end
		end
	end

	-- 3. Aset terbawa (baju, celana, wajah, rambut)
	local daftarDibawa = {}
	for _, p in ipairs({ "Shirt", "Pants", "GraphicTShirt", "Face", "HairAccessory" }) do
		local id = tonumber(prop[p])
		if id and id > 0 then
			table.insert(daftarDibawa, { id = id, prop = p })
		end
	end
	if #daftarDibawa > 0 then
		jumlah = jumlah + (self:_kirimPanelAsetDibawa(pemain, daftarDibawa) or 0)
	end

	-- 🚫 Kumpulkan id yang SUDAH dikirim langkah 1–3 (bundle, body part, aset
	--    terbawa). Body part juga tercatat sebagai item KamarPas di state, jadi
	--    tanpa penyaring ini setiap bagian tubuh dikirim DUA KALI — yang kedua
	--    dengan slot nil dan thumbnail bundle yang tidak pernah termuat,
	--    sehingga tampil sebagai KOTAK KOSONG di Panel Item Aktif.
	local idSudah = {}
	if type(bungkus) == "table" and bungkus.id then
		idSudah[tostring(bungkus.id)] = true
	end
	for _, p in ipairs(PROP_BP) do
		local idBP = tonumber(prop[p])
		if idBP then idSudah[tostring(idBP)] = true end
	end
	for _, p in ipairs({ "Shirt", "Pants", "GraphicTShirt", "Face", "HairAccessory" }) do
		local idProp = tonumber(prop[p])
		if idProp then idSudah[tostring(idProp)] = true end
	end

	-- 📚 Sumber kebenaran animasi yang SAH.
	--
	--    Rekaman bisa memuat emote yang sudah lama dilepas (rekaman lama hanya
	--    diperbarui pada jalur tertentu). Emote tidak punya wujud fisik, jadi
	--    entri basi seperti itu tampil sebagai KOTAK KOSONG di panel.
	--    Yang sah hanya: bagian animasi yang tercatat di state, dan emote yang
	--    benar-benar sedang aktif.
	-- (Store, state, dan bagianAnimasi sudah dibaca di langkah 4)

	local animasiSah = {}
	if type(bagianAnimasi) == "table" then
		for k in pairs(bagianAnimasi) do
			animasiSah[tostring(k)] = true
		end
	end

	local emoteSah = nil
	if state and state.emoteAktif and state.emoteAktif.kunci ~= nil then
		emoteSah = tostring(state.emoteAktif.kunci)
	end

	-- 4. Barang KamarPas yang dipulihkan
	for _, e in ipairs(entriBarang or {}) do
		local kunciStr = tostring(e.kunci)

		-- ⛔ Catatan semu dari alur bawaan ("bawaan:<id>") bukan item sungguhan:
		--    tidak punya nama/gambar asli, dan dulu muncul sebagai kotak kosong.
				local animasiBasi = (e.kategori == "Kotak_Animations")
			and not animasiSah[kunciStr] and kunciStr ~= emoteSah

		-- ADDED: a previous head (replaced by a new Dynamic Head) is a ghost record.
		--        Only the current prop.Head is a valid head box.
		local kepalaBasi = false
		if IA and e.kategori ~= "Kotak_Animations" then
			local i0 = IA.lengkap(kunciStr, nil, nil)
			if i0 and (i0.tipe == "Dynamic Head" or i0.tipe == "Kepala")
				and tonumber(kunciStr) ~= tonumber(prop.Head) then
				kepalaBasi = true
			end
		end

		if string.sub(kunciStr, 1, 7) ~= "bawaan:" and not idSudah[kunciStr]
			and not animasiBasi and not kepalaBasi then
			local di = e.dataItem
			if type(di) ~= "table" then di = {} end
			di.sumber = di.sumber or "Try"

			local info = IA and IA.lengkap(kunciStr, di.nama, di.tipe) or nil
			if info then
				di.nama = info.nama or di.nama
				di.tipe = di.tipe or info.tipe
				if di.harga == nil then di.harga = info.harga end
				if di.statusLabel == nil then di.statusLabel = info.statusLabel end
			end

			-- Nama cadangan dibedakan per kategori supaya tidak muncul
			-- "Item 123456" yang tidak berarti apa-apa bagi pemain.
			if di.nama == nil then
				if e.kategori == "Kotak_Animations" then
					di.nama = "Paket Animasi " .. kunciStr
				elseif e.kategori == "Kotak_Body" then
					di.nama = "Karakter " .. kunciStr
				else
					di.nama = "Item " .. kunciStr
				end
			end

			-- 🖼️ Bundle butuh tipe thumbnail BundleThumbnail; kalau dipaksa
			--    type=Asset hasilnya KOTAK KOSONG tanpa gambar.
			local jenisThumb = "Asset"
			if info and info.tipe == "Bundel" then
				jenisThumb = "BundleThumbnail"
			elseif e.kategori == "Kotak_Body" or e.kategori == "Kotak_Animations" then
				jenisThumb = "BundleThumbnail"
			end
			di.gambar = "rbxthumb://type=" .. jenisThumb .. "&id=" .. kunciStr .. "&w=420&h=420"

			local ok = pcall(function()
				PanelB.kirim(pemain, "Pasang", e.kategori, e.kunci, di, e.slotKunci)
			end)
			if ok then jumlah = jumlah + 1 end
		end
	end

	-- 4b. Aksesori yang tercatat di DESKRIPSI tetapi tidak berada di properti slot:	--     inilah tempat rambut milik karakter bundle (mis. "Stylish Girl - Hair")
	--     dan aksesori lain yang dipasang engine. Tanpa langkah ini, item-item itu
	--     ada di karakter tetapi tidak pernah muncul di Panel Item Aktif.
	local aksesoriSemua = (type(rekaman) == "table") and rekaman.aksesoriSemua or nil
	if type(aksesoriSemua) == "table" then
		for _, aks in ipairs(aksesoriSemua) do
			local idAks = tonumber(aks.id)
			local kunciAks = idAks and tostring(idAks) or nil

			if kunciAks and not idSudah[kunciAks] then
				idSudah[kunciAks] = true

				local tipeAks = tostring(aks.tipe or "")
				local info = (IA and IA.lengkap(idAks, nil, "Aksesori")) or {}

				local ok = pcall(function()
					PanelB.kirim(pemain, "Pasang", "Kotak_Accessories", idAks, {
						nama = info.nama or ((tipeAks ~= "" and (tipeAks .. " ")) or "Aksesori ") .. kunciAks,
						tipe = info.tipe or "Aksesori",
						harga = info.harga,
						statusLabel = info.statusLabel,
						gambar = "rbxthumb://type=Asset&id=" .. kunciAks .. "&w=420&h=420",
						sumber = "Try",
						slot = "acc:" .. tipeAks,
						slotKunci = "acc:" .. tipeAks,
					}, "acc:" .. tipeAks)
				end)
				if ok then jumlah = jumlah + 1 end
			end
		end
	end

	-- 4c. Item bundle bukan-body-part (rambut bundle, Mood, …) yang tercatat
	--     saat Try. Tidak punya properti slot, jadi tanpa langkah ini tidak
	--     pernah muncul lagi setelah respawn/rejoin.
	local itemBundle = (type(rekaman) == "table") and rekaman.itemBundle or nil
	if type(itemBundle) == "table" then
		for kunciPaket, infoPaket in pairs(itemBundle) do
			local idPaket = tonumber(kunciPaket) or tonumber(infoPaket and infoPaket.id)
			local kunciPaketStr = idPaket and tostring(idPaket) or nil

			if kunciPaketStr and not idSudah[kunciPaketStr] then
				idSudah[kunciPaketStr] = true

				local info = (IA and IA.lengkap(idPaket, infoPaket.nama, "Item Bundle")) or {}
				local ok = pcall(function()
					PanelB.kirim(pemain, "Pasang", "Kotak_All_Items", idPaket, {
						nama = info.nama or infoPaket.nama or ("Item " .. kunciPaketStr),
						tipe = "Item Bundle",
						harga = info.harga or infoPaket.harga,
						statusLabel = info.statusLabel or infoPaket.harga,
						gambar = "rbxthumb://type=Asset&id=" .. kunciPaketStr .. "&w=420&h=420",
						sumber = "Try",
						slot = "bundleItem:" .. kunciPaketStr,
						slotKunci = "bundleItem:" .. kunciPaketStr,
					}, "bundleItem:" .. kunciPaketStr)
				end)
				if ok then jumlah = jumlah + 1 end
			end
		end
	end

	-- 5. Paket animasi: kotak INDUK dulu, lalu bagian-bagiannya.
	--
	--    Kotak induk (slotKunci = "animasi") adalah SATU-SATUNYA jalan untuk
	--    me-Take Off seluruh paket. Tanpa mengirimnya ulang, setelah respawn
	--    pemain hanya melihat bagian-bagiannya dan harus mencopot satu per satu
	--    (dan animasinya pun tidak berhenti).
	--
	--    Identitas paket diambil dari field `induk` yang sudah disimpan setiap
	--    bagian animasi.
	local Store = self:PlayerStateStore()
	local state = Store and Store.peek and Store.peek(pemain)
	local bagianAnimasi = state and state.bagianAnimasi

	if type(bagianAnimasi) == "table" then
		local indukTerkirim = {}
		for _, bagian in pairs(bagianAnimasi) do
			local idInduk = tonumber((type(bagian) == "table") and bagian.induk or nil)
			if idInduk and idInduk > 0 and not indukTerkirim[idInduk] then
				indukTerkirim[idInduk] = true
				local infoI = (IA and IA.lengkap(idInduk, "Paket Animasi", "Paket Animasi")) or {}
				local okI = pcall(function()
					PanelB.kirim(pemain, "Pasang", "Kotak_Animations", idInduk, {
						nama = infoI.nama or ("Paket Animasi " .. tostring(idInduk)),
						tipe = "Paket Animasi",
						harga = infoI.harga,
						statusLabel = infoI.statusLabel,
						gambar = "rbxthumb://type=BundleThumbnail&id=" .. tostring(idInduk) .. "&w=150&h=150",
						kategori = "Kotak_Animations",
						sumber = "Try",
						slot = "animasi",
						slotKunci = "animasi",
					}, "animasi")
				end)
				if okI then jumlah = jumlah + 1 end
			end
		end
	end

	if type(bagianAnimasi) == "table" then
		for kunciBagian, bagian in pairs(bagianAnimasi) do
			local idAnim = tonumber(kunciBagian)
			local folder = (type(bagian) == "table") and bagian.folder or nil

			if idAnim and idAnim > 0 and folder then
				local info = (IA and IA.lengkap(idAnim, "Animasi " .. folder, "Animasi")) or {}
				local ok = pcall(function()
					PanelB.kirim(pemain, "Pasang", "Kotak_Animations", idAnim, {
						nama = info.nama or ("Animasi " .. folder),
						tipe = "Bagian Animasi",
						harga = info.harga,
						statusLabel = info.statusLabel,
						gambar = "rbxthumb://type=Asset&id=" .. tostring(idAnim) .. "&w=420&h=420",
						kategori = "Kotak_Animations",
						sumber = "Try",
						slot = folder,
						slotKunci = "animasi:" .. folder,
						propertiDesc = bagian.prop,
					}, "animasi:" .. folder, { turunan = true, induk = bagian.induk })
				end)
				if ok then jumlah = jumlah + 1 end
			end
		end
	end

	self:log("info", "Profil lengkap dikirim ke panel:", jumlah, "item")
	return jumlah
end

-- =============================================================================
-- 🩹 PASTIKAN AKSESORI BENAR-BENAR TERBENTUK
--
--    ApplyDescription pada karakter HIDUP memperbarui deskripsi, tetapi objek
--    Accessory-nya sering tidak ikut terbentuk — deskripsi mengaku ada rambut,
--    karakter tampak botak. Saat respawn barulah aksesori dibangun dari
--    deskripsi, itulah mengapa gejalanya "baru benar setelah respawn".
--
--    Fungsi ini menutup celah itu: setiap aksesori yang tercatat di deskripsi
--    tetapi tidak punya objek fisik akan dimuat lalu ditempelkan langsung.
-- =============================================================================
function BodyService:_pastikanAksesoriTerpasang(pemain, karakter)
	-- 🧭 DELEGASI ke sumber kebenaran tunggal.
	--
	--    Implementasi lama memelihara hitungan sendiri (tipe aksesori vs id
	--    deskripsi) dan tidak pernah MEMBUANG proyeksi yang sudah tidak diakui
	--    deskripsi. Karena itu tiga catatan kembali saling bertentangan dan
	--    masalah yang sama muncul lagi dari sudut berbeda. Sekarang seluruh
	--    logika ada di PhysicalInstaller.selaraskanAksesori: di sana objek
	--    fisik dipaksa sama dengan isi deskripsi, dua arah.
	local PhysInst = self:PhysicalInstaller()
	if not (PhysInst and type(PhysInst.selaraskanAksesori) == "function") then
		return 0
	end

	local dibuat = PhysInst.selaraskanAksesori(pemain, karakter)
	if (dibuat or 0) > 0 then
		self:log("info", "Aksesori deskripsi dibentuk ulang:", dibuat, "objek")
	end

	return dibuat or 0
end

-- =============================================================================
-- 🧹 PURGASI KEPALA LAMA DARI STATE
--
--    Dipakai oleh SEMUA jalur yang memasang kepala baru (TUBUH dan KEPALA).
--    Sebelumnya pemurgasan hanya ada di _deteksiBodyPartDariBundle (jalur
--    TUBUH), sehingga jalur KEPALA (_pasangKepala) membiarkan DH lama
--    menumpuk di state.item dan terulang setelah respawn.
--
--    Mengembalikan daftar { kunci = ..., dataItem = ... } yang dibuang,
--    supaya pemanggil bisa mengabari panel kalau perlu.
-- =============================================================================
local PROP_NON_HEAD_BP = {
	Torso = true, LeftArm = true, RightArm = true,
	LeftLeg = true, RightLeg = true,
}

local function adalahFullBodyCatatan(cat)
	if type(cat) ~= "table" then return false end
	if tostring(cat.jenisAset or "") == "Bundle" then return true end
	if type(cat.dataItem) == "table" and cat.dataItem.propertiDesc == "*" then
		return true
	end
	return false
end

local function ambilSlotKunci(cat)
	if type(cat) ~= "table" then return "" end
	if cat.slotKunci ~= nil and cat.slotKunci ~= "" then
		return tostring(cat.slotKunci)
	end
	if type(cat.dataItem) == "table" and cat.dataItem.slotKunci ~= nil then
		return tostring(cat.dataItem.slotKunci)
	end
	return ""
end

local function catatanPunyaNonHeadBP(cat)
	if type(cat) ~= "table" then return false end
	if type(cat.properti) == "table" then
		for k, v in pairs(cat.properti) do
			local s = (type(k) == "string") and k or tostring(v)
			if PROP_NON_HEAD_BP[s] then return true end
		end
	end
	if type(cat.slotFisik) == "table" then
		for _, s in ipairs(cat.slotFisik) do
			local ss = string.gsub(tostring(s), "^desc:", "")
			if PROP_NON_HEAD_BP[ss] then return true end
		end
	end
	local sk = string.gsub(ambilSlotKunci(cat), "^desc:", "")
	if PROP_NON_HEAD_BP[sk] then return true end
	if type(cat.dataItem) == "table" then
		local ds = string.gsub(tostring(cat.dataItem.slot or cat.dataItem.slotKunci or ""), "^desc:", "")
		if PROP_NON_HEAD_BP[ds] then return true end
	end
	return false
end

local function catatanKlaimKepala(cat)
	if type(cat) ~= "table" then return false end
	if type(cat.properti) == "table" then
		if cat.properti.Head then return true end
		for _, v in ipairs(cat.properti) do
			if tostring(v) == "Head" then return true end
		end
	end
	if ambilSlotKunci(cat) == "desc:Head" then
		return true
	end
	if type(cat.dataItem) == "table" then
		if cat.dataItem.slot == "Head" or cat.dataItem.slotKunci == "desc:Head"
			or cat.dataItem.propertiDesc == "Head" then
			return true
		end
	end
	if type(cat.slotFisik) == "table" then
		for _, s in ipairs(cat.slotFisik) do
			local teks = tostring(s)
			if teks == "desc:Head" or teks == "Head"
				or string.find(teks, "HeadAttachment", 1, true) ~= nil then
				return true
			end
		end
	end
	return false
end

local function hapusJejakCatatan(state, kunciStr)
	state.item[kunciStr] = nil
	if type(state.urutan) == "table" then
		for i = #state.urutan, 1, -1 do
			if tostring(state.urutan[i]) == kunciStr then
				table.remove(state.urutan, i)
			end
		end
	end
	if type(state.slot) == "table" then
		for slotKey, pemilik in pairs(state.slot) do
			if tostring(pemilik) == kunciStr then
				state.slot[slotKey] = nil
			end
		end
	end
	if type(state.itemBundle) == "table" then
		state.itemBundle[kunciStr] = nil
	end
end

function BodyService:_purgasiKepalaLama(pemain, kunciBaru)
	local Store = self:PlayerStateStore()
	local state = Store and Store.peek and Store.peek(pemain)
	if not (state and type(state.item) == "table") then return {} end

	local buang = {}
	for kunciLama, catLama in pairs(state.item) do
		local kl = tostring(catLama.kunci or kunciLama)
		if kl ~= tostring(kunciBaru)
			and not adalahFullBodyCatatan(catLama)
			and not catatanPunyaNonHeadBP(catLama) then
			local slotLama = ambilSlotKunci(catLama)
			local tanpaWujud = (type(catLama.slotFisik) ~= "table") or (#catLama.slotFisik == 0)
			local isBundleItem = string.sub(slotLama, 1, 11) == "bundleItem:"
			local isBundle = (string.sub(slotLama, 1, 7) == "bundle:")
				and (slotLama ~= "bundle:Shoes")

			if catatanKlaimKepala(catLama) or isBundleItem or (isBundle and tanpaWujud) then
				table.insert(buang, {
					kunci = kl,
					dataItem = catLama.dataItem,
				})
			end
		end
	end

	for _, b in ipairs(buang) do
		hapusJejakCatatan(state, b.kunci)
		self:log("debug", "Kepala lama dipurgasi (helper):", b.kunci)
	end

	-- 🧹 OVERRIDE catatan.asal untuk properti kepala
	--
	--    DH lama sudah dipurgasi, jadi jangan biarkan catatan.asal menunjuk
	--    ke DH lama itu. Set ke 0 (Blocky) supaya Take Off DH baru → Blocky
	--    basic, sesuai desain: "kepala lama terhapus sama sekali".
	--
	--    Tanpa ini, lepasSaja() akan revert ke DH lama yang sudah dipurgasi
	--    (bayangan masa lalu), bukan ke Blocky.
	local catatanBaru = state.item[tostring(kunciBaru)]
	if catatanBaru then
		if type(catatanBaru.asal) ~= "table" then catatanBaru.asal = {} end
		-- Properti yang diubah _pasangKepala: Head, Face, HairAccessory
		catatanBaru.asal.Head          = { nilai = 0, pemilik = nil }
		catatanBaru.asal.Face          = { nilai = 0, pemilik = nil }
		catatanBaru.asal.HairAccessory = { nilai = 0, pemilik = nil }
	end

	return buang
end

-- =============================================================================
-- 🎯 APPLY — port dari LogicBody.terapkan
-- =============================================================================
function BodyService:apply(pemain, karakter, assetId, dataItem)
	local kunci = tostring(assetId)

	local humanoid = karakter:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		self:log("warn", "Humanoid tidak ada")
		return false
	end

	-- 1. Detail bundle
	local suksesInfo, info = pcall(function()
		return AssetService:GetBundleDetailsAsync(tonumber(assetId))
	end)

	-- 1b. BUKAN BUNDLE → coba jalur aset bagian tubuh tunggal
	if not (suksesInfo and info) then
		self:log("debug", "Bukan bundle — coba jalur aset body part:", assetId)
		return self:_pasangBodyPartAset(pemain, karakter, assetId, dataItem)
	end

	local jenisBundle = (info.BundleType and info.BundleType.Name) or "BodyParts"
	self:log("debug", "Bundle", assetId, "| jenis:", jenisBundle,
		"| item:", #(info.Items or {}))

	-- 2. Animasi → AnimationsService
	if jenisBundle == "Animations" then
		local AnimSvc = self:service("AnimationsService")
		if AnimSvc then
			return AnimSvc:apply(pemain, karakter, assetId, dataItem)
		end
		self:log("warn", "AnimationsService tidak tersedia")
		return false
	end

	-- 3. Sepatu (dari jenisBundle)
	if jenisBundle == "Shoes" then
		return self:_pasangSepatu(pemain, karakter, assetId, dataItem, info, kunci)
	end

	-- 3b. Deteksi sepatu dari bundle tipe lain
	local daftarSepatu = self:_deteksiSepatuDariBundle(info)
	if #daftarSepatu > 0 then
		self:log("debug", "Bundle", assetId, "isi", #daftarSepatu, "aset kaki")
		local PhysInst = self:PhysicalInstaller()
		local slotKey, tersingkir = PhysInst.pasang(
			pemain, karakter, kunci, KATEGORI, daftarSepatu, "Accessory", dataItem
		)
		if slotKey then
			for _, lama in ipairs(tersingkir or {}) do
				self:_beritahuPanelTersingkir(pemain, lama)
			end
			self:kirimPanel(pemain, "Pasang", assetId, dataItem, "bundle:Shoes")
			return true
		end
		return false
	end

	-- 4. Ambil Outfit (kalau ada) — dipakai WASIT
	local outfitId = nil
	for _, item in ipairs(info.Items or {}) do
		if item.Type == "UserOutfit" then
			outfitId = item.Id
			break
		end
	end

	local descOutfit = nil
	if outfitId then
		local suksesDesc, hasil = pcall(function()
			return Players:GetHumanoidDescriptionFromOutfitIdAsync(outfitId)
		end)
		if suksesDesc and hasil then
			descOutfit = hasil
		else
			self:log("warn", "Gagal ambil descBundle outfit", outfitId)
		end
	end

	-- 5. WASIT: TUBUH / KEPALA / TAMBAL
	local mode = self:_klasifikasiBundle(jenisBundle, info, descOutfit)
	self:log("debug", "Mode:", mode,
		"| outfit:", tostring(outfitId),
		"| isi:", #(info.Items or {}))

	-- 5a. TUBUH — karakter diganti total
	if mode == "TUBUH" and descOutfit then
		self:log("debug", "🟢 Mode Full Body via Outfit", outfitId)

		local DescMgr = self:DescriptionManager()

		-- 🧭 Rapikan lebih dulu: kalau deskripsi dan objek fisik sudah berbeda
		--    (misal sisa Take Off sebelumnya), ApplyDescription berikutnya akan
		--    ditolak — "common assets in different properties" — sehingga Try
		--    ikut macet. Selaraskan dulu supaya gantiTotal mulai dari keadaan bersih.
		self:_pastikanAksesoriTerpasang(pemain, karakter)

		-- 🆕 Bawa aset yang sedang dipakai pemain ke karakter Try.
		--    Dijalankan SEBELUM gantiTotal, jadi gantiTotal tetap melakukan
		--    satu kali ApplyDescription seperti sebelumnya.
		local _, _, daftarDibawa = self:_bawaAsetKarakterSebelumnya(pemain, karakter, descOutfit)

		-- 🧲 Rekam aset FISIK (yang tidak pernah masuk deskripsi) sebelum
		--    gantiTotal membuangnya.
		local rekatFisik = self:_rekatkanAsetFisik(pemain, karakter)

		local sukses = DescMgr.gantiTotal(
			pemain, karakter, kunci, KATEGORI, descOutfit, dataItem
		)

		if sukses then
			-- Panel: buang seluruh item Try lama, lalu pasang entri baru
			local PanelB = self:PanelBridge()
			if PanelB then
				PanelB.clearAll(pemain)
			end

			local slotPanel = "bundle:" .. tostring(assetId)
			self:log("debug", "Bundle", assetId, "dipasang TOTAL (Full Body)")

			-- propertiDesc = "*" → bundle ini memegang SELURUH properti
			self:kirimPanel(pemain, "Pasang", assetId, dataItem, slotPanel,
				{ propertiDesc = "*" })

			-- Catat body part sebagai item tersendiri
			self:_deteksiBodyPartDariBundle(pemain, karakter, info, kunci, dataItem)

			-- 🧲 Pasang kembali aset fisik setelah tubuh baru siap
			self:_pasangUlangAsetFisik(pemain, karakter, rekatFisik)

			-- 🩹 Aksesori yang tercatat di deskripsi tapi belum berwujud
			self:_pastikanAksesoriTerpasang(pemain, karakter)

			-- 👕 Pakaian (Shirt/Pants/GraphicTShirt) juga tidak terbentuk di
			--    karakter hidup — tanpa ini karakter Try tampak bugil.
			self:_pastikanPakaianTerbentuk(pemain, karakter)

			-- 🏷️ Aset bawaan yang ikut terbawa tampil di Panel Item Aktif.
			self:_kirimPanelAsetDibawa(pemain, daftarDibawa)
			return true
		end

		self:log("warn", "gantiTotal gagal, fallback ke Tambal Part")
		mode = "TAMBAL"
	end

	-- 5b. KEPALA — hanya Head (+Face)
	local berhasil
	if mode == "KEPALA" then
		berhasil = self:_pasangKepala(
			pemain, karakter, assetId, dataItem, info, kunci, descOutfit
		)
	else
		-- 5c. TAMBAL PART
		self:log("debug", "Mode Tambal Part")
		berhasil = self:_tambalPart(
			pemain, karakter, assetId, dataItem, info, kunci, descOutfit
		)
	end

	if berhasil then
		return true
	end

	-- 6. CADANGAN — PAKET ANIMASI YANG TIDAK MELAPORKAN JENISNYA
	--
	--    Banyak paket animasi UGC (mis. "Cute Kawaii Sleepy Animation Pack")
	--    melaporkan BundleType = BodyParts, sehingga langkah 2 di atas tidak
	--    menangkapnya dan jalur tubuh tidak menemukan apa pun untuk diubah.
	--    Dulu inilah sebabnya item yang sama GAGAL di All Items tetapi
	--    BERHASIL di kategori Animations.
	--
	--    Jadi kalau jalur tubuh tidak menghasilkan perubahan, paket dicoba
	--    lewat AnimationsService — jalur yang sama dengan kategori Animations.
	--    Baru kalau di sana juga tidak ada yang bisa dipakai, item dinyatakan
	--    gagal.
	local AnimSvc = self:service("AnimationsService")
	if AnimSvc then
		self:log("debug", "Tidak ada perubahan tubuh — coba jalur animasi:", assetId)
		local okAnim, hasilAnim = pcall(function()
			return AnimSvc:apply(pemain, karakter, assetId, dataItem)
		end)
		if okAnim and hasilAnim then
			self:log("debug", "Paket animasi dipasang lewat AnimationsService:", assetId)
			return true
		end
	end

	-- 7. GAGAL TOTAL — kabari panel supaya entri optimistisnya langsung dibuang
	--    dengan alasan yang jelas, bukan hilang diam-diam setelah batas waktu.
	local PanelBridge = self.deps and self.deps.PanelBridge
	if PanelBridge then
		PanelBridge.gagal(pemain, assetId,
			(dataItem and dataItem.kategori) or self.kategori,
			"Paket ini tidak dapat dipasang")
	end
	return false
end

-- =============================================================================
-- 🎭 MODE KEPALA — HANYA KEPALA (+WAJAH)
-- =============================================================================
function BodyService:_pasangKepala(pemain, karakter, assetId, dataItem, info, kunci, descOutfit)
	local perubahan = {}

	-- 1. Ambil deskripsi outfit bundle LEBIH DULU.
	--    Ini sumber paling akurat: Roblox sudah menyusun Head/Face/Hair dengan
	--    benar, termasuk untuk kepala dinamis (DynamicHead).
	if not descOutfit then
		for _, item in ipairs(info.Items or {}) do
			if item.Type == "UserOutfit" then
				local suksesDesc, hasil = pcall(function()
					return Players:GetHumanoidDescriptionFromOutfitIdAsync(item.Id)
				end)
				if suksesDesc and hasil then
					descOutfit = hasil
				end
				break
			end
		end
	end

	-- 2. Head dari deskripsi outfit
	if descOutfit then
		local headVal = tonumber(ambilAman(descOutfit, "Head")) or 0
		if headVal > 0 then
			perubahan.Head = headVal
		end
	end

	-- 3. Cadangan: pindai item bundle BERDASARKAN TIPE ASET, bukan nama.
	--    Hanya aset bertipe Head (17) / DynamicHead (79) yang boleh dipakai;
	--    item lain di dalam bundle (mis. "…head - Eyelash", tipe 77) ditolak.
	if not perubahan.Head then
		for _, item in ipairs(info.Items or {}) do
			if item.Type == "Asset" and item.Id
				and asetAdalahKepala(item.Id) ~= false then
				perubahan.Head = item.Id
				break
			end
		end
	end

	-- 4. Face — dari outfit (bundle kepala tidak memuat aset Face)
	if descOutfit and not perubahan.Face then
		local faceVal = ambilAman(descOutfit, "Face")
		if faceVal and faceVal ~= 0 and faceVal ~= "" then
			perubahan.Face = faceVal
		end
	end

	if not perubahan.Head then
		self:log("warn", "Bundle kepala tanpa aset Head:", assetId)
		return false
	end

	-- Kepala dinamis membawa wajahnya sendiri → decal Face lama dilepas
	if perubahan.Face == nil then
		perubahan.Face = 0
	end

	-- 🧹 Rambut lama juga harus dibersihkan (perbaikan r14)
	local hairVal = nil
	if descOutfit then
		hairVal = ambilAman(descOutfit, "HairAccessory")
	end
	if hairVal and hairVal ~= 0 and hairVal ~= "" then
		perubahan.HairAccessory = hairVal
	else
		perubahan.HairAccessory = 0
	end
	self:log("debug", "Head diganti — Face & Hair lama dibersihkan")

	local perubahanBersih = {}
	local daftarNama = {}
	for prop, nilai in pairs(perubahan) do
		if PROP_VALID[prop] then
			perubahanBersih[prop] = nilai
			table.insert(daftarNama, prop)
		else
			self:log("warn", "Properti tidak valid, di-skip:", prop)
		end
	end

	if next(perubahanBersih) == nil then
		self:log("warn", "Kepala tidak menghasilkan perubahan:", assetId)
		return false
	end

	table.sort(daftarNama)
	self:log("debug", "Pasang kepala — perubahan:", table.concat(daftarNama, ", "))

	local DescMgr = self:DescriptionManager()
	local suksesApply = DescMgr.pasang(
		pemain, karakter, kunci, KATEGORI, perubahanBersih
	)
	if not suksesApply then
		self:log("warn", "pasangDeskripsi (kepala) gagal:", assetId)
		return false
	end

	-- =====================================================================
	-- 🏷️ FIX A v2 — LENGKAPI CATATAN STATE SETELAH _pasangKepala
	--
	--    DescMgr.pasang mencatat minimal (kunci + kategori + properti) —
	--    TANPA dataItem, slotKunci, atau jenisAset. Akibatnya:
	--      • _purgasiKepalaLama tidak bisa membedakan DH vs body part
	--      • Replay menampilkan nama generik "Karakter Try - Torso"
	--      • Rekaman menyimpan DH basi → respawn memunculkan semuanya
	--
	--    Versi v2 memakai tostring(assetId) langsung (tidak bergantung
	--    variabel lokal `kunci`), dengan fallback loop kalau key berbeda,
	--    dan diagnostik [FIX-A] untuk verifikasi.
	-- =====================================================================
	do
		local StoreL = self:PlayerStateStore()
		local stateL = StoreL and StoreL.peek and StoreL.peek(pemain)
		if stateL and type(stateL.item) == "table" then
			local kunciCatat = tostring(assetId)
			local catatanL = stateL.item[kunciCatat]

			-- Fallback: kalau key state bukan persis tostring(assetId),
			-- cari catatan yang kunci-nya cocok via tostring.
			if not catatanL then
				for k, c in pairs(stateL.item) do
					if tostring(c.kunci or k) == kunciCatat then
						catatanL = c
						break
					end
				end
			end

			if catatanL then
				local slotBundle = "bundle:" .. kunciCatat
				catatanL.slotKunci = catatanL.slotKunci or slotBundle
				catatanL.jenisAset = catatanL.jenisAset or "Deskripsi"
				if type(dataItem) == "table" and not catatanL.dataItem then
					local salinanData = {}
					for k, v in pairs(dataItem) do
						salinanData[k] = v
					end
					salinanData.slotKunci = salinanData.slotKunci or slotBundle
					catatanL.dataItem = salinanData
				elseif type(catatanL.dataItem) == "table" and not catatanL.dataItem.slotKunci then
					catatanL.dataItem.slotKunci = slotBundle
				end

				-- 🏷️ LENGKAPI PROPERTI untuk DH bundle (Fix A v3)
				--    Tanpa ini, kembarKepala tidak bisa mengenali bundle sebagai
				--    "kepala" saat Take Off body part desc:Head — karena
				--    idAsetKepala hanya berisi catatan yang propertinya
				--    mengandung "Head". Bundle DH dari DescMgr.pasang datang
				--    dengan properti = {} (kosong), sehingga tidak dikenali.
				-- 🏷️ PAKAI FORMAT DICTIONARY (konsisten dengan pasang/catatSaja/lepasSaja)
				--    JANGAN pakai { "Head" } (array) — itu bikin lepasSaja crash di line 331
				--    karena pairs() mengembalikan (1, "Head") bukan ("Head", true).
				if type(catatanL.properti) ~= "table" then
					catatanL.properti = {}
				end
				catatanL.properti.Head = true
			end
		end
	end
	-- 🧹 PURGASI KEPALA LAMA dari state.item (fix utama):
	--    Sebelumnya jalur KEPALA tidak memurgasi DH lama, sehingga state
	--    menumpuk dan rekaman menyimpannya → respawn memunculkan semua DH
	--    yang pernah dicoba. Sekarang dibersihkan SEBELUM panel dikirimi
	--    entri baru, supaya state bersih = rekaman bersih.
	local daftarDibuang = self:_purgasiKepalaLama(pemain, kunci)
	for _, b in ipairs(daftarDibuang or {}) do
		pcall(function()
			self:kirimPanel(pemain, "Lepas", b.kunci, b.dataItem, nil)
		end)
	end
	if #(daftarDibuang or {}) > 0 then
		self:log("debug", "Sisa kepala lama dipurgasi setelah pasang KEPALA:",
			#daftarDibuang, "item")
	end

	-- 🎭 propertiDesc untuk kotak bundle kepala.
	--
	--    Klien membuang entri yang PROPERTINYA bertabrakan dengan entri lain
	--    (itemBertabrakan). Kotak desc:Head pasangannya sudah mengklaim "Head",
	--    jadi kalau bundle IKUT mengklaim "Head", salah satunya terbuang —
	--    itulah sebabnya tanda centang hilang untuk Dynamic Head dari Faces.
	--
	--    Bundle hanya mengklaim Face & HairAccessory (yang memang ia bawa),
	--    sehingga kedua kotak bertahan dan masing-masing punya centang.
	local klaimBundle = {}
	for _, nama in ipairs(daftarNama) do
		if nama ~= "Head" and nama ~= "Torso" and nama ~= "LeftArm"
			and nama ~= "RightArm" and nama ~= "LeftLeg" and nama ~= "RightLeg" then
			table.insert(klaimBundle, nama)
		end
	end

	self:kirimPanel(pemain, "Pasang", assetId, dataItem,
		"bundle:" .. tostring(assetId),
		{ propertiDesc = (#klaimBundle > 0) and table.concat(klaimBundle, "+") or nil })

	-- 🎭 KOTAK KEDUA: body part kepala.
	--
	--    Jalur replay (kirimProfilLengkap) mengirim desc:Head + bundle, sedangkan
	--    jalur Try hanya mengirim bundle. Akibatnya panel menampilkan SATU kotak
	--    di awal, lalu DUA setelah respawn. Supaya konsisten sejak awal, entri
	--    kepala dikirim di sini juga — dengan nama yang dinormalkan sama persis
	--    seperti replay, agar kedua kotak terbaca identik.
	local karakterK = karakter or (pemain and pemain.Character)
	local humanoidK = karakterK and karakterK:FindFirstChildOfClass("Humanoid")

	if humanoidK then
		local okD, descK = pcall(function()
			return humanoidK:GetAppliedDescription()
		end)

		if okD and descK then
			local idKepala = tonumber(descK.Head)
			local namaK = nil
			if idKepala and idKepala > 0 then
				local IA = ambilInfoAset()
				local infoK = (IA and IA.lengkap(idKepala, nil, "Dynamic Head")) or {}

				-- 💰 Harga diambil dari dataItem KLIEN (data katalog), bukan dari
				-- InfoAset: API tidak mengembalikan harga untuk id seperti ini
				-- (PriceInRobux & IsForSale = nil), sehingga label jadi mengarang.
				local labelHargaK = nil
				if type(dataItem) == "table" then
					labelHargaK = dataItem.statusLabel or dataItem.harga
				end
				-- 🏷️ Nama kotak kepala = NAMA BUNDLE-nya, supaya kedua kotak
				-- terbaca sama. Nama aset kepala sering terpotong ("…") karena
				-- Roblox membatasi panjangnya, sedangkan nama bundle utuh.
				local namaBundelK = (type(dataItem) == "table" and dataItem.nama) or nil
				namaK = namaBundelK or infoK.nama or ("Kepala " .. tostring(idKepala))
				namaK = string.gsub(namaK, "%s*%-%s*Dynamic Head%s*$", "")
				namaK = string.gsub(namaK, "%s*%-%s*Head%s*$", "")

				pcall(function()
					self:kirimPanel(pemain, "Pasang", idKepala, {
						nama = namaK,
						tipe = "Bagian Tubuh",
						harga = labelHargaK,
						statusLabel = labelHargaK,
						gambar = "rbxthumb://type=Asset&id=" .. tostring(idKepala) .. "&w=420&h=420",
						slot = "Head",
						sumber = "Try",
					}, "desc:Head")
				end)
			end
			-- 🧷 CATAT BODY PART DI STATE (Fix v4)
			--
			--    Body part hanya dikirim ke panel, tidak pernah dicatat ke state.item.
			--    Akibatnya kembarKepala tidak bisa menemukannya saat Take Off bundle,
			--    sehingga hanya bundle yang lepas dari panel — body part tertinggal
			--    sebagai kotak basi.
			--
			--    Dengan dicatat, kembarKepala akan menemukan bundle ↔ body part
			--    sebagai pasangan, dan remove() akan melepas KEDUANYA dari panel.
			--
			--    ⚠️ PENTING: blok ini harus SETELAH _purgasiKepalaLama() dan loop
			--    daftarDibuang — supaya purge tidak salah memurgasi body part yang
			--    baru dipasang.
			if idKepala and idKepala > 0 and DescMgr and type(DescMgr.catatSaja) == "function" then
				local dataBodyPart = {
					nama         = namaK,
					tipe         = "Bagian Tubuh",
					slot         = "Head",
					slotKunci    = "desc:Head",
					propertiDesc = "Head",
					kategori     = KATEGORI,
					sumber       = "Try",
				}
				local okCatatBP = pcall(function()
					DescMgr.catatSaja(pemain, karakter, idKepala, KATEGORI, { "Head" }, dataBodyPart, 0)
				end)
				if okCatatBP then
					local StoreBP = self:PlayerStateStore()
					local stateBP = StoreBP and StoreBP.peek and StoreBP.peek(pemain)
					if stateBP and type(stateBP.item) == "table" then
						local idKepalaStr = tostring(idKepala)
						local catatanBP = stateBP.item[idKepalaStr]
						if catatanBP and idKepalaStr ~= kunci then
							catatanBP.slotKunci = "desc:Head"
							catatanBP.asal = { Head = { nilai = 0, pemilik = nil } }
						end
						-- DescMgr.catatSaja mencabut kepemilikan Head dari catatan bundle;
						-- kembalikan Head pada bundle supaya Take Off lewat kotak bundle
						-- atau dialog ItemScroller juga melepas desc.Head.
						local catatanBundle = stateBP.item[kunci]
						if catatanBundle then
							if type(catatanBundle.properti) ~= "table" then
								catatanBundle.properti = {}
							end
							catatanBundle.properti.Head = true
						end
					end
				end
			end
		end
	end

	return true
end

-- =============================================================================
-- 🦵 MODE ASET BAGIAN TUBUH TUNGGAL
-- =============================================================================
local PETA_TIPE_ASET_BAGIAN = {}
do
	local nomorCadangan = {
		Head = 17, Torso = 27, RightArm = 28, LeftArm = 29,
		LeftLeg = 30, RightLeg = 31,
	}

	for nama, nomor in pairs(nomorCadangan) do
		PETA_TIPE_ASET_BAGIAN[nomor] = nama
	end

	for _, nama in ipairs({ "Head", "Torso", "LeftArm", "RightArm", "LeftLeg", "RightLeg" }) do
		local dariAsset = Enum.AssetType[nama]
		if dariAsset then
			PETA_TIPE_ASET_BAGIAN[dariAsset.Value] = nama
		end
		local dariAvatar = Enum.AvatarAssetType[nama]
		if dariAvatar then
			PETA_TIPE_ASET_BAGIAN[dariAvatar.Value] = nama
		end
	end

	-- =========================================================================
	-- 🔹 ASET KEPALA & WAJAH
	--
	--   Sub-kategori "Heads" berisi aset bertipe Head (17) DAN DynamicHead (79),
	--   sedangkan "Faces" berisi Face (18) dan FaceAccessory (42). Dulu hanya
	--   tipe 17 yang dipetakan, sehingga item seperti "Jack O Lantern" atau
	--   "Cleo De Nile's Makeup" (FaceAccessory) dan kepala dinamis tunggal
	--   ditolak dengan pesan "bukan bagian tubuh yang dikenal".
	--
	--   Semua properti di bawah ini ada di PROP_VALID dan diterima
	--   HumanoidDescription, jadi cukup dipetakan — tidak ada logika baru.
	--   MoodAnimation/78 sengaja TIDAK dipetakan: tidak punya properti
	--   HumanoidDescription, dan selalu datang sebagai bagian bundle kepala.
	--
	--   ⚠️ EyebrowAccessory/76 dan EyelashAccessory/77 JUGA TIDAK dipetakan.
	--   HumanoidDescription build ini benar-benar tidak punya kedua properti
	--   itu (dibuktikan: desc.EyelashAccessory → "not a valid member").
	--   Bulu mata & alis adalah aksesori FISIK yang menempel di
	--   FaceFrontAttachment / EyelashAttachment, jadi jalurnya lewat
	--   FacesService, bukan deskripsi.
	-- =========================================================================
	local tipeKepalaWajah = {
		{ nama = "DynamicHead",      nomor = 79, prop = "Head" },
		{ nama = "Face",             nomor = 18, prop = "Face" },
		{ nama = "FaceAccessory",    nomor = 42, prop = "FaceAccessory" },
	}

	for _, entri in ipairs(tipeKepalaWajah) do
		if PROP_VALID[entri.prop] then
			PETA_TIPE_ASET_BAGIAN[entri.nomor] = entri.prop

			local dariAsset = Enum.AssetType[entri.nama]
			if dariAsset then
				PETA_TIPE_ASET_BAGIAN[dariAsset.Value] = entri.prop
			end
			local dariAvatar = Enum.AvatarAssetType[entri.nama]
			if dariAvatar then
				PETA_TIPE_ASET_BAGIAN[dariAvatar.Value] = entri.prop
			end
		end
	end
end

function BodyService:_pasangBodyPartAset(pemain, karakter, assetId, dataItem)
	local idAngka = tonumber(assetId)
	if not idAngka or idAngka <= 0 then
		self:log("warn", "Bukan bundle dan bukan aset ber-ID angka:", assetId)
		return false
	end

	local kunci = tostring(assetId)

	-- 1. Properti dari data yang dikirim client
	local prop = nil
	local kandidat = dataItem and (dataItem.propertiDesc or dataItem.slot)
	if type(kandidat) == "string" then
		local bersih = string.gsub(kandidat, "^desc:", "")
		if PROP_BAGIAN_SET[bersih] then
			prop = bersih
		end
	end

	-- 2. Properti dari tipe aset di katalog
	local tipeAset = nil
	if not prop then
		local sukses, infoProduk = pcall(function()
			return MarketplaceService:GetProductInfo(idAngka, Enum.InfoType.Asset)
		end)
		if sukses and infoProduk then
			tipeAset = infoProduk.AssetTypeId
			prop = PETA_TIPE_ASET_BAGIAN[infoProduk.AssetTypeId]
		end
	end

	if not prop then
		self:log("warn", "Aset", assetId,
			"bukan bagian tubuh yang dikenal — dilewati | tipe aset:",
			tostring(tipeAset))
		return false
	end

	self:log("debug", "Body part aset", assetId, "→ properti", prop)

	local DescMgr = self:DescriptionManager()
	local suksesApply = DescMgr.pasang(
		pemain, karakter, kunci, KATEGORI, { [prop] = idAngka }
	)
	if not suksesApply then
		self:log("warn", "pasangDeskripsi (body part aset) gagal:", assetId)
		return false
	end

	self:log("debug", "Body part", prop, "terpasang dari aset", assetId)
	self:kirimPanel(pemain, "Pasang", assetId, dataItem,
		"desc:" .. prop,
		{ slot = prop, propertiDesc = prop, tipe = "BodyPart" })
	return true
end

-- =============================================================================
-- 🔧 MODE TAMBAL PART
-- =============================================================================
function BodyService:_tambalPart(pemain, karakter, assetId, dataItem, info, kunci, descOutfit)
	local perubahan = {}
	local adaHeadBaru = false

	for _, item in ipairs(info.Items or {}) do
		if item.Type == "Asset" and item.Id then
			local propName = propertiDariNamaItem(item.Name)
			-- Kepala hanya boleh dari aset bertipe Head / DynamicHead.
			-- Item seperti "…head - Eyelash" (tipe 77) juga mengandung kata
			-- "head" dan dulu ikut terpasang sebagai Head — lihat catatan di
			-- asetAdalahKepala().
			if propName == "Head" and asetAdalahKepala(item.Id) == false then
				self:log("debug", "Item dilewati (bukan aset kepala):", item.Name,
					"| id:", item.Id)
				propName = nil
			end

			if propName then
				perubahan[propName] = item.Id
				if propName == "Head" then
					adaHeadBaru = true
				end
			end
		end
	end

	if not descOutfit then
		for _, item in ipairs(info.Items or {}) do
			if item.Type == "UserOutfit" then
				local suksesDesc, hasil = pcall(function()
					return Players:GetHumanoidDescriptionFromOutfitIdAsync(item.Id)
				end)
				if suksesDesc and hasil then
					descOutfit = hasil
				end
				break
			end
		end
	end

	if descOutfit then
		if not perubahan.Head then
			local headVal = tonumber(ambilAman(descOutfit, "Head")) or 0
			if headVal > 0 then
				perubahan.Head = headVal
				adaHeadBaru = true
			end
		end
		if not perubahan.Face then
			local faceVal = ambilAman(descOutfit, "Face")
			if faceVal and faceVal ~= 0 and faceVal ~= "" then
				perubahan.Face = faceVal
			end
		end
	end

	if adaHeadBaru and perubahan.Face == nil then
		perubahan.Face = 0
		self:log("debug", "Head diganti — decal Face lama dibersihkan")
	end

	if next(perubahan) == nil then
		self:log("warn", "Bundle tidak menghasilkan perubahan:", assetId)
		return false
	end

	local perubahanBersih = {}
	local daftarNama = {}
	for prop, nilai in pairs(perubahan) do
		if PROP_VALID[prop] then
			perubahanBersih[prop] = nilai
			table.insert(daftarNama, prop)
		else
			self:log("warn", "Properti tidak valid, di-skip:", prop)
		end
	end

	if next(perubahanBersih) == nil then
		self:log("warn", "Semua properti di-skip:", assetId)
		return false
	end

	table.sort(daftarNama)
	self:log("debug", "Tambal Part perubahan:", table.concat(daftarNama, ", "))

	local DescMgr = self:DescriptionManager()
	local suksesApply = DescMgr.pasang(
		pemain, karakter, kunci, KATEGORI, perubahanBersih
	)
	if not suksesApply then
		self:log("warn", "pasangDeskripsi gagal:", assetId)
		return false
	end

	local slotPanel = "bundle:" .. tostring(assetId)
	self:log("debug", "Bundle", assetId, "dipasang (Tambal Part)")
	self:kirimPanel(pemain, "Pasang", assetId, dataItem, slotPanel,
		{ propertiDesc = table.concat(daftarNama, "+") })
	return true
end

-- =============================================================================
-- 👟 PASANG SEPATU
-- =============================================================================
-- =============================================================================
-- 🧹 KABARI PANEL BAHWA SEBUAH ITEM TERSINGKIR DARI SLOTNYA
--
--    PhysicalInstaller melepas pemilik slot lama saat item baru dipasang, tetapi
--    itu hanya menyentuh state server. Tanpa pemberitahuan ini, klien tetap
--    menampilkan kotak item lama — panel dan karakter jadi tidak sinkron.
-- =============================================================================
function BodyService:_beritahuPanelTersingkir(pemain, tersingkir)
	local PanelB = self.deps and self.deps.PanelBridge
	if not (PanelB and type(tersingkir) == "table" and tersingkir.kunci) then
		return false
	end

	local kunci = tostring(tersingkir.kunci)
	local dataItem = tersingkir.dataItem

	-- Item KamarPas punya catatan; aset bawaan memakai id "bawaan:".
	if not dataItem and string.sub(kunci, 1, 7) == "bawaan:" then
		dataItem = { sumber = "Bawaan" }
	elseif not dataItem then
		dataItem = { sumber = "Try" }
	end

	local ok = pcall(function()
		PanelB.kirim(pemain, "Lepas", tersingkir.kategori, kunci, dataItem, nil)
	end)

	if ok then
		self:log("debug", "Panel dikabari item tersingkir:", kunci)
	end
	return ok
end

function BodyService:_pasangSepatu(pemain, karakter, assetId, dataItem, info, kunci)
	local PhysInst = self:PhysicalInstaller()
	local AssetLoad = self:AssetLoader()
	local berhasil = 0

	for _, item in ipairs(info.Items or {}) do
		if item.Type == "Asset" and item.Id then
			local hasilMuat = AssetLoad.muat(item.Id, "Accessory")
			if hasilMuat then
				local daftar = (type(hasilMuat) == "table") and hasilMuat or { hasilMuat }
				for _, objek in ipairs(daftar) do
					local slotKey, tersingkir = PhysInst.pasang(
						pemain, karakter, kunci, KATEGORI, objek, "Accessory", dataItem
					)
					if slotKey then berhasil = berhasil + 1 end

					-- 🧹 Sepatu TIDAK menumpuk: memasang sepatu baru menyingkirkan
					--    sepatu lama dari slotnya. Panel harus ikut diberi tahu,
					--    kalau tidak kotak sepatu lama tetap tampil walau karakter
					--    sudah memakai yang baru.
					for _, lama in ipairs(tersingkir or {}) do
						self:_beritahuPanelTersingkir(pemain, lama)
					end
				end
			end
		end
	end

	if berhasil == 0 then
		self:log("warn", "Tidak ada sepatu yang berhasil dipasang:", assetId)
		return false
	end

	self:log("debug", "Sepatu terpasang:", berhasil, "objek")
	self:kirimPanel(pemain, "Pasang", assetId, dataItem, "bundle:Shoes")
	return true
end

-- =============================================================================
-- 🦶 DETEKSI SEPATU DARI BUNDLE
-- =============================================================================
function BodyService:_deteksiSepatuDariBundle(info)
	local daftarItem = info.Items or {}

	if #daftarItem > 5 then
		return {}
	end

	local AssetLoad = self:AssetLoader()
	local SlotRes = self:SlotResolver()
	local daftar = {}

	for _, item in ipairs(daftarItem) do
		if item.Type == "Asset" and item.Id then
			local nama = string.lower(tostring(item.Name or ""))
			local kemungkinanSepatu =
				string.find(nama, "shoe", 1, true) or
				string.find(nama, "foot", 1, true) or
				string.find(nama, "boot", 1, true) or
				string.find(nama, "sandal", 1, true) or
				string.find(nama, "sneaker", 1, true)

			if kemungkinanSepatu then
				local isi = AssetLoad.muat(item.Id, "Accessory")
				if type(isi) == "table" then
					for _, o in ipairs(isi) do
						if SlotRes.apakahAsetKaki(o) then
							table.insert(daftar, o)
						else
							o:Destroy()
						end
					end
				elseif isi and SlotRes.apakahAsetKaki(isi) then
					table.insert(daftar, isi)
				elseif isi then
					isi:Destroy()
				end
			end
		end
	end
	return daftar
end

-- =============================================================================
-- 🔍 CATAT BODY PART DARI BUNDLE
-- =============================================================================
function BodyService:_deteksiBodyPartDariBundle(pemain, karakter, info, kunciBundle, dataItem)
	local ditemukan = 0
	local jumlahBundle = 0
	local DescMgr = self:DescriptionManager()

	for _, item in ipairs(info.Items or {}) do
		if item.Type == "Asset" and item.Id then
			local propCocok = propertiDariNamaItem(item.Name)

			if propCocok then
				local kunciBP = tostring(item.Id)

				-- 🧹 Saat kepala baru dipasang, sisa kepala LAMA harus dibuang.
				--
				--    Tanpa ini, mencoba Dynamic Head lain meninggalkan catatan
				--    kepala sebelumnya: panel menampilkan dua kotak dengan nama
				--    berbeda, dan setelah respawn jumlahnya terus bertambah.
				if propCocok == "Head" then
					local daftarDibuang = self:_purgasiKepalaLama(pemain, kunciBP)
					for _, b in ipairs(daftarDibuang or {}) do
						pcall(function()
							self:kirimPanel(pemain, "Lepas", b.kunci, b.dataItem, nil)
						end)
					end
					-- Sisa logika (itemBundle cleanup, rekaman simpan) tetap sama.
				end

				-- ✅ HANYA CATAT — nilaiAsal = 0 (perbaikan r19)
				local suksesCatat = DescMgr.catatSaja(
					pemain, karakter, kunciBP, KATEGORI, { propCocok }, dataItem, 0
				)

				if suksesCatat then
					local StoreBP = self:PlayerStateStore()
					local stateBP = StoreBP and StoreBP.peek and StoreBP.peek(pemain)
					if stateBP and type(stateBP.item) == "table" and stateBP.item[kunciBP] then
						stateBP.item[kunciBP].slotKunci = "desc:" .. propCocok
					end
					local infoProduk = nil
					local suksesInfo, hasil = pcall(function()
						return MarketplaceService:GetProductInfo(item.Id, Enum.InfoType.Asset)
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

					local gambar = string.format(
						"rbxthumb://type=Asset&id=%d&w=420&h=420",
						item.Id
					)

					self:kirimPanel(
						pemain, "Pasang",
						item.Id,
						{
							nama = item.Name or propCocok,
							harga = statusLabel,
							gambar = gambar,
							kategori = KATEGORI,
							sumber = "Try",
							tipe = "BodyPart",
							slot = propCocok,
							slotKunci = "desc:" .. propCocok,
							propertiDesc = propCocok,
							statusLabel = statusLabel,
						},
						"desc:" .. propCocok,
						{ turunan = true, induk = tostring(kunciBundle) }
					)
					ditemukan = ditemukan + 1
				end
			else
				-- 🧩 Item bundle yang BUKAN body part: rambut milik bundle
				--    ("Stylish Girl - Hair"), Mood, dan sejenisnya. Item-item ini
				--    benar-benar dipakai karakter tetapi tidak punya properti slot,
				--    sehingga tanpa langkah ini tidak pernah tampil di panel.
				local StoreB = self:PlayerStateStore()
				local stateB = StoreB and StoreB.peek and StoreB.peek(pemain)

				local infoProdukB = nil
				local okInfoB, hasilB = pcall(function()
					return MarketplaceService:GetProductInfo(item.Id, Enum.InfoType.Asset)
				end)
				if okInfoB then infoProdukB = hasilB end

				local hargaB = (infoProdukB and infoProdukB.PriceInRobux) or 0
				local jualB = (infoProdukB and infoProdukB.IsForSale) or false
				local labelB
				if not jualB then
					labelB = "Off Sale"
				elseif hargaB == 0 then
					labelB = "Free"
				else
					labelB = "\u{E002} " .. tostring(hargaB)
				end

				local tipeIdB = tonumber(infoProdukB and infoProdukB.AssetTypeId) or 0
				local kategoriB = (tipeIdB == 41) and "Kotak_Hair" or "Kotak_All_Items"

				-- ⛔ BUNDLE BERSARANG BUKAN ITEM.
				--    Sebagian bundle berisi bundle lain (mis. "Anime Dreamer Girl (Red)").
				--    Isinya sudah diwakili body part, jadi mencatatnya sebagai item
				--    hanya melahirkan KOTAK KEDUA untuk aset yang sama — panel lalu
				--    menampilkan dua entri untuk satu Dynamic Head.
				-- 🎭 BUNDLE KEPALA DIBIARKAN TERCATAT.
				--
				--    Sebelumnya sempat dicoba disembunyikan, tetapi hasilnya tidak
				--    stabil: untuk Dynamic Head, body part-nya sendiri sudah menjadi
				--    kotak tersendiri, sehingga menyembunyikan bundle hanya memindahkan
				--    masalah. Keputusan pemilik proyek: BIARKAN dua kotak tampil,
				--    tetapi namanya disamakan dan Take Off keduanya dijembatani
				--    (lihat BodyService:kembarKepala).
				local bundleBersarang = false

				if not bundleBersarang then
					local namaB = (infoProdukB and infoProdukB.Name)
						or item.Name or ("Item " .. tostring(item.Id))
					local idB = tostring(item.Id)

					self:kirimPanel(
						pemain, "Pasang",
						item.Id,
						{
							nama = namaB,
							harga = labelB,
							gambar = string.format(
								"rbxthumb://type=Asset&id=%d&w=420&h=420", item.Id
							),
							kategori = kategoriB,
							sumber = "Try",
							tipe = "Item Bundle",
							slot = "bundleItem:" .. idB,
							slotKunci = "bundleItem:" .. idB,
							statusLabel = labelB,
						},
						"bundleItem:" .. idB,
						{ turunan = true, induk = tostring(kunciBundle) }
					)

					-- Disimpan supaya ikut dipulihkan setelah respawn/rejoin.
					if stateB then
						stateB.itemBundle = stateB.itemBundle or {}
						stateB.itemBundle[idB] = {
							id = item.Id,
							nama = namaB,
							harga = labelB,
						}
					end
					jumlahBundle = jumlahBundle + 1

					-- 🧷 PASANG JUGA KE KARAKTER.
					--
					--    Sebelumnya item bundle non-body-part hanya DIDAftarkan di panel
					--    tanpa pernah dipakai. Akibatnya panel menyatakan "Stylish Girl -
					--    Hair" aktif, sementara karakter di game maupun Cermin botak —
					--    panel dan visual saling bertentangan.
					--
					--    Dipasang lewat PhysicalInstaller seperti item KamarPas biasa,
					--    sehingga ia berdiri sendiri: Take Off rambut bawaan pemain tidak
					--    ikut mencopotnya, dan ia ikut tersimpan serta dipulihkan.
					local AssetLoad = self:AssetLoader()
					local PhysInst = self:PhysicalInstaller()

					if AssetLoad and PhysInst and type(PhysInst.pasang) == "function" then
						local sudahTerpasang = false
						for _, o in ipairs(karakter:GetChildren()) do
							if o:IsA("Accessory")
								and o:GetAttribute("KamarPasAssetId") == idB then
								sudahTerpasang = true
								break
							end
						end

						if not sudahTerpasang then
							local okMuat, isi = pcall(function()
								return AssetLoad.muat(item.Id, "Accessory")
							end)

							if okMuat and isi then
								local objek = (type(isi) == "table") and isi[1] or isi

								if objek and objek:IsA("Accessory") then
									local okPasang = pcall(function()
										PhysInst.pasang(pemain, karakter, idB, kategoriB,
											objek, "Accessory", dataItem)
									end)
									if not okPasang then
										pcall(function() objek:Destroy() end)
									end
								elseif objek then
									objek:Destroy()
								end
							end
						end
					end
				end -- bundleBersarang
			end
		end
	end

	self:log("debug", "Total body part ditemukan:", ditemukan,
		"| item bundle:", jumlahBundle)
	return ditemukan
end

-- =============================================================================
-- 🗑️ REMOVE — port dari LogicBody.lepas
-- =============================================================================
-- =============================================================================
-- 🎭 KEMBAR DYNAMIC HEAD
--
--    Satu Dynamic Head selalu menghasilkan DUA kotak aktif di Panel Item Aktif:
--    satu dari body part (desc:Head) dan satu dari bundle-nya (bundleItem:<id>).
--    Itu tidak bisa dihindari tanpa merombak cara panel disusun.
--
--    Yang bisa dipastikan: KEDUANYA mewakili satu aset yang sama. Karena itu
--    Take Off salah satu harus menghapus keduanya — kalau tidak, tersisa satu
--    kotak yang tidak punya wujud di karakter.
--
--    Fungsi ini mengembalikan daftar kunci KEMBAR yang harus ikut dilepas.
-- =============================================================================
-- =============================================================================
-- 🧹 BERSIHKAN BANGKAI BUNDLE KEPALA
--
--    Body part kepala TIDAK punya catatan di state.item — ia hanya hidup di
--    properti deskripsi (rekaman.prop.Head). Karena itu Take Off-nya masuk ke
--    jalur BAWAAN (BawaanRemover), bukan ke BodyService:remove, sehingga
--    mekanisme "kembar" di sana tidak pernah dijalankan.
--
--    Akibatnya catatan bundle kepala tertinggal: kotaknya tetap di panel,
--    ikut tersimpan ke rekaman, dan setiap percobaan berikutnya menambah satu
--    kotak baru (2 → 3 → 4).
--
--    Yang dibuang HANYA bundleItem yang slotFisik-nya kosong — artinya ia
--    tidak pernah benar-benar terpasang di karakter. Item bundle yang sah
--    (rambut, mood) selalu punya slotFisik karena dipasang lewat pasang().
-- =============================================================================
function BodyService:bersihkanBangkaiKepala(pemain, namaTarget)
	local Store = self:PlayerStateStore()
	local state = Store and Store.peek and Store.peek(pemain)
	if not state then return {} end

	-- Nama dibandingkan setelah dinormalkan, supaya nama terpotong di panel
	-- ("…") maupun akhiran "- Dynamic Head" tidak menggagalkan pencocokan.
	local function kunciNama(teks)
		local s = string.lower(tostring(teks or ""))
		s = string.gsub(s, "…", "")
		s = string.gsub(s, "%s*%-%s*dynamic head%s*$", "")
		s = string.gsub(s, "%s*%-%s*head%s*$", "")
		s = string.gsub(s, "%s+", " ")
		return (string.gsub(s, "^%s-", ""))
	end

	local intiTarget = kunciNama(namaTarget)

	local buang = {}
	for kunci, catatan in pairs(state.item or {}) do
		if not adalahFullBodyCatatan(catatan) and not catatanPunyaNonHeadBP(catatan) then
			local kunciStr = tostring(catatan.kunci or kunci)
			local slotKunci = ambilSlotKunci(catatan)
			local nama = kunciNama((type(catatan.dataItem) == "table" and catatan.dataItem.nama) or "")
			local tanpaWujud = (type(catatan.slotFisik) ~= "table") or (#catatan.slotFisik == 0)

			local kandidatBundle = string.sub(slotKunci, 1, 11) == "bundleItem:"
				or string.find(nama, "dynamic head", 1, true) ~= nil

			local cocokNama = true
			if intiTarget ~= "" and nama ~= "" then
				local pendek = (#intiTarget < #nama) and intiTarget or nama
				local panjang = (#intiTarget < #nama) and nama or intiTarget
				cocokNama = (intiTarget == nama)
					or (#pendek >= 10 and string.sub(panjang, 1, #pendek) == pendek)
			end

			if tanpaWujud and kandidatBundle and cocokNama and not catatanKlaimKepala(catatan) then
				table.insert(buang, {
					kunci = kunciStr,
					dataItem = catatan.dataItem,
				})
			end
		end
	end

	for _, b in ipairs(buang) do
		hapusJejakCatatan(state, b.kunci)
		self:log("debug", "Kepala lama dipurgasi (helper):", b.kunci)
	end

	return buang
end

function BodyService:kembarKepala(pemain, assetId)
	local Store = self:PlayerStateStore()
	local state = Store and Store.peek and Store.peek(pemain)
	if not state then return {} end

	local target = tostring(assetId)
	local catatan = state.item[target]
	if not catatan then return {} end

	-- 🥾 GUARD 1: sepatu bundle, Full Body, dan body part non-Head bukan kembar kepala.
	local slotTargetStr = ambilSlotKunci(catatan)
	if slotTargetStr == "bundle:Shoes"
		or adalahFullBodyCatatan(catatan)
		or catatanPunyaNonHeadBP(catatan) then
		return {}
	end

	local tanpaWujudTarget = (type(catatan.slotFisik) ~= "table") or (#catatan.slotFisik == 0)
	local targetKlaimKepala = catatanKlaimKepala(catatan)

	-- Item fisik non-kepala (sepatu, aksesori, dll.) bukan bagian mekanisme kembar kepala.
	if not tanpaWujudTarget and not targetKlaimKepala then
		return {}
	end

	local namaTargetAwal = tostring((type(catatan.dataItem) == "table" and catatan.dataItem.nama) or "")
	local namaTargetLower = string.lower(namaTargetAwal)
	local tampakNamaKepala = string.find(namaTargetLower, "head", 1, true) ~= nil
		or string.find(namaTargetLower, "face", 1, true) ~= nil
		or string.find(namaTargetLower, "makeup", 1, true) ~= nil

	local isBundleHead = (string.sub(slotTargetStr, 1, 7) == "bundle:")
		or (string.sub(slotTargetStr, 1, 11) == "bundleItem:")
	local hanyaWajahKlasik = (not targetKlaimKepala) and (not isBundleHead)
		and type(catatan.properti) == "table"
		and (catatan.properti.Face == true or catatan.properti.FaceAccessory == true)

	if hanyaWajahKlasik then
		return {}
	end

	local targetBundle = (not targetKlaimKepala) and (
		isBundleHead
			or (slotTargetStr == "" and tanpaWujudTarget and tampakNamaKepala)
	)

	if not targetKlaimKepala and not targetBundle then
		return {}
	end

	local function kunciNama(teks)
		local s = string.lower(tostring(teks or ""))
		s = string.gsub(s, "…", "")
		s = string.gsub(s, "%s*%-%s*dynamic head%s*$", "")
		s = string.gsub(s, "%s*%-%s*head%s*$", "")
		s = string.gsub(s, "%s+", " ")
		s = string.gsub(s, "^%s-", "")
		s = string.gsub(s, "%s-$", "")
		return s
	end

	local function samaNama(a, b)
		local ka, kb = kunciNama(a), kunciNama(b)
		if ka == "" or kb == "" then return false end
		if ka == kb then return true end

		local pendek = (#ka < #kb) and ka or kb
		local panjang = (#ka < #kb) and kb or ka
		if #pendek < 6 then return false end

		if string.sub(panjang, 1, #pendek) == pendek then return true end

		local tanpaEkor = string.gsub(panjang, "%s+[^%s]*$", "")
		if #tanpaEkor >= 6 and string.sub(pendek, 1, #tanpaEkor) == tanpaEkor then
			return true
		end

		return false
	end

	local hasil = {}
	local sudahAda = {}
	local function tambahKembar(kunciLain)
		if kunciLain ~= target and not sudahAda[kunciLain] then
			sudahAda[kunciLain] = true
			table.insert(hasil, kunciLain)
		end
	end

	for kunci, lain in pairs(state.item) do
		local kunciLain = tostring(lain.kunci or kunci)
		local slotLain = ambilSlotKunci(lain)
		if kunciLain ~= target
			and slotLain ~= "bundle:Shoes"
			and not adalahFullBodyCatatan(lain)
			and not catatanPunyaNonHeadBP(lain) then
			local tanpaWujudLain = (type(lain.slotFisik) ~= "table") or (#lain.slotFisik == 0)
			local klaimLain = catatanKlaimKepala(lain)
			local isBundleItemLain = string.sub(slotLain, 1, 11) == "bundleItem:"
			local isBundleLain = string.sub(slotLain, 1, 7) == "bundle:"
			local katLain = tostring(lain.kategori or "")
			local namaLain = tostring((type(lain.dataItem) == "table" and lain.dataItem.nama) or "")

			if klaimLain
				or (isBundleLain and tanpaWujudLain)
				or (isBundleItemLain and tanpaWujudLain)
				or (tanpaWujudLain and (katLain == "Kotak_Body" or katLain == "Kotak_Faces")
					and samaNama(namaTargetAwal, namaLain)) then
				tambahKembar(kunciLain)
			end
		end
	end

	if #hasil > 0 then
		self:log("debug", "Kembar kepala:", target, "->", table.concat(hasil, ","))
	end

	return hasil
end

function BodyService:remove(pemain, karakter, assetId, dataItem)
	local kunci = tostring(assetId)

	local Store = self:PlayerStateStore()
	local state = Store.peek(pemain)
	if not state then
		self:log("warn", "Item", assetId, "tidak tercatat — dilewati")
		return false
	end

	local catatan = state.item[kunci]
	if not catatan then
		self:log("warn", "Item", assetId, "tidak tercatat — dilewati")
		return false
	end

	-- 🎭 Dynamic Head punya DUA kotak aktif untuk satu aset. Take Off salah satu
	--    harus menghapus keduanya, kalau tidak tersisa kotak tanpa wujud.
	--    Dihitung SEBELUM perubahan apa pun, karena catatan bisa berubah.
	local kembar = self:kembarKepala(pemain, assetId)

	local humanoid = karakter:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		self:log("warn", "Humanoid tidak ada")
		return false
	end

	-- Deteksi: Full Body atau Body Part?
	local adalahFullBody = (catatan.jenisAset == "Bundle")
	local adalahBodyPart = false
	local propBodyPart = nil

	if not adalahFullBody then
		for prop in pairs(catatan.properti or {}) do
			if PROP_BAGIAN_SET[prop] then
				adalahBodyPart = true
				propBodyPart = prop
				break
			end
		end
	end

	-- =========================================================================
	-- FULL BODY → semua body part jadi Blocky
	-- =========================================================================
	if adalahFullBody then
		self:log("debug", "Take Off Full Body → semua body part jadi Blocky")

		local sukses, desc = pcall(function()
			return humanoid:GetAppliedDescription()
		end)
		if not (sukses and desc) then
			self:log("warn", "Gagal ambil desc")
			return false
		end

		-- Body part = 0 (Blocky) + warna default
		pcall(function()
			for _, prop in ipairs(BODY_PART_BLOCKY) do
				desc[prop] = 0
			end
			for _, prop in ipairs(WARNA_BLOCKY) do
				desc[prop] = WARNA_BLOCKY_NILAI
			end
		end)

		local suksesApply, err = pcall(function()
			humanoid:ApplyDescription(desc)
		end)
		if not suksesApply then
			self:log("warn", "ApplyDescription (Blocky) gagal:", err)
			return false
		end

		-- Buang catatan kategori Body SAJA
		local jumlahDibuang = self:_sapuCatatanKategori(pemain)
		self:log("debug", "Catatan Body dibuang (tanpa restore):", jumlahDibuang)

		-- Panel kategori Body dibersihkan + sinyal blocky
		local PanelB = self:PanelBridge()
		if PanelB then
			PanelB.blocky(pemain, true)
		end

		-- Objek fisik yang masih tercatat dipasang kembali
		local PhysInst = self:PhysicalInstaller()
		PhysInst.pulihkanSemua(pemain, karakter)

		self:log("debug", "Karakter jadi Blocky, busana & aksesori tetap")
		return true
	end

	-- =========================================================================
	-- BODY PART individual → lepas lewat jalur generik
	-- =========================================================================
	if adalahBodyPart then
		local punyaRekaman = (catatan.asal and catatan.asal[propBodyPart] ~= nil)
		self:log("debug", "Take Off body part:", propBodyPart,
			"→ dikembalikan ke keadaan sebelum dipasang (cadangan:",
			punyaRekaman and "keadaan sebelum dipasang" or "garis dasar", ")")
	end

	-- Pastikan catatan DH (termasuk yang dipulihkan pasca-respawn) punya
	-- properti & asal agar lepasKunciLengkap tetap mengembalikan Head ke Blocky.
	local function pastikanPropertiKepala(cat)
		if type(cat) ~= "table" or cat.jenisAset ~= "Deskripsi" then return end
		if type(cat.properti) == "table" and next(cat.properti) ~= nil then return end
		local sk = ambilSlotKunci(cat)
		if catatanKlaimKepala(cat) then
			cat.properti = { Head = true }
			cat.asal = { Head = { nilai = 0, pemilik = nil } }
		elseif string.sub(sk, 1, 7) == "bundle:" and sk ~= "bundle:Shoes"
			and not adalahFullBodyCatatan(cat) and not catatanPunyaNonHeadBP(cat) then
			cat.properti = { Head = true, Face = true, HairAccessory = true }
			cat.asal = {
				Head = { nilai = 0, pemilik = nil },
				Face = { nilai = 0, pemilik = nil },
				HairAccessory = { nilai = 0, pemilik = nil },
			}
		end
	end
	pastikanPropertiKepala(catatan)

	-- Fallback: lepas biasa
	local DescMgr = self:DescriptionManager()
	local berhasil = DescMgr.lepasKunciLengkap(pemain, karakter, kunci)

	if not berhasil then
		self:log("warn", "Item", assetId, "tidak tercatat — dilewati")
		return false
	end

	self:log("debug", "Item dilepas:", assetId)
	self:kirimPanel(pemain, "Lepas", assetId, dataItem, nil)

	-- 🎒 itemBundle juga harus dibersihkan.
	--
	--    Tanpa ini, catatan bundle tertinggal di state lalu DISIMPAN ke rekaman
	--    dan diputar ulang saat respawn/rejoin — kotak yang sudah di-Take Off
	--    hidup lagi, dan setiap percobaan berikutnya menambah satu kotak.
	if type(state.itemBundle) == "table" then
		state.itemBundle[kunci] = nil
	end

	-- 🎭 Lepas juga KEMBAR-nya (Dynamic Head: body part + bundle).
	--    Dicek terakhir supaya kalau salah satu gagal, yang berhasil tetap lepas.
	for _, kunciKembar in ipairs(kembar or {}) do
		local kunciKembarStr = tostring(kunciKembar)
		if kunciKembarStr ~= kunci then
			local catatanKembar = state.item[kunciKembarStr]
			pastikanPropertiKepala(catatanKembar)
			local okKembar, hasilKembar = pcall(function()
				return DescMgr.lepasKunciLengkap(pemain, karakter, kunciKembarStr)
			end)

			if okKembar and hasilKembar then
				self:kirimPanel(pemain, "Lepas", tonumber(kunciKembarStr) or kunciKembarStr,
					catatanKembar and catatanKembar.dataItem or dataItem, nil)
				self:log("debug", "Kembar kepala ikut dilepas:", kunciKembarStr)
			end

			-- Bersihkan juga jejaknya di state.
			if type(state.itemBundle) == "table" then
				state.itemBundle[kunciKembarStr] = nil
			end
		end
	end

	-- 💾 Rekaman wajib diperbarui setelah Take Off (modul di-require langsung;
	--    service terdaftar tanpa daftar deps sehingga self.deps tidak memuatnya).
	local AT = nil
	local okAT, modulAT = pcall(function()
		return require(script.Parent.Parent.Core.AvatarTerakhir)
	end)
	if okAT and type(modulAT) == "table" and type(modulAT.simpan) == "function" then
		AT = modulAT
	end
	if AT then
		pcall(function()
			AT.simpan(pemain, karakter, "lepas:takeoff", dataItem, assetId)
		end)
		self:log("debug", "Rekaman diperbarui setelah Take Off:", assetId)
	end

	return true
end

-- =============================================================================
-- 🏷️ EXPORT
-- =============================================================================
return BodyService
