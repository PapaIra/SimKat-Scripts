-- =============================================================================
-- 👗 OUTFIT SERVICE — v3.0 (My Outfits v1)
--    ID-based, unlimited, soft delete 30 hari, restore, auto-cleanup
-- =============================================================================

local Players          = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")
local RunService       = game:GetService("RunService")
local TextService      = game:GetService("TextService")

local ServiceBase = require(script.Parent.ServiceBase)

local OutfitService = setmetatable({}, { __index = ServiceBase })
OutfitService.__index = OutfitService
OutfitService.VERSI = "v3.0-fase1c"

-- =============================================================================
-- KONSTANTA
-- =============================================================================
local MAKS_PANJANG_NAMA = 20
local STORE_NAMA        = "Outfits_v1"
local COOLDOWN_TULIS    = 2
local COOLDOWN_PAKAI    = 4
local ATRIBUT_SIBUK     = "OutfitSibuk"
local VERSI_DATA        = 3
local BATAS_HAPUS_DETIK = 30 * 86400  -- 30 hari

-- =============================================================================
-- STATE INTERNAL
-- =============================================================================
local store = nil
local modeLokalTanpaPublish = (game.GameId == 0)
local cache = {}
local cooldown = {}
local sibuk = {}
local cooldownPakai = {}

-- =============================================================================
-- KONSTRUKTOR & INIT
-- =============================================================================
function OutfitService.new(deps)
	local self = ServiceBase.new("OutfitService", deps)
	return setmetatable(self, OutfitService)
end

function OutfitService:init()
	if not modeLokalTanpaPublish then
		local ok, hasil = pcall(function()
			return DataStoreService:GetDataStore(STORE_NAMA)
		end)
		if ok and hasil then
			store = hasil
		else
			self:log("warn", "Gagal inisialisasi DataStore:", tostring(hasil))
			store = nil
		end
	end

	Players.PlayerRemoving:Connect(function(pemain)
		local userId = tostring(pemain.UserId)
		cache[userId] = nil
		cooldown[userId] = nil
		sibuk[userId] = nil
		cooldownPakai[userId] = nil
	end)

	-- RemoteEvent handler
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local eventOutfit = ReplicatedStorage:FindFirstChild("OutfitAction")
	if not eventOutfit then
		eventOutfit = Instance.new("RemoteEvent")
		eventOutfit.Name = "OutfitAction"
		eventOutfit.Parent = ReplicatedStorage
	end

	eventOutfit.OnServerEvent:Connect(function(pemain, aksi, id, nama)
		local Bridge = self.deps and self.deps.OutfitPanelBridge
		if not Bridge then
			local ok, modul = pcall(function()
				return require(game.ServerScriptService.Core.OutfitPanelBridge)
			end)
			if ok and type(modul) == "table" then Bridge = modul end
		end
		if not Bridge then
			self:log("warn", "OutfitPanelBridge tidak tersedia — respons dilewati")
			return
		end

		local function pushDaftar()
			local daftar = self:ambilSemua(pemain)
			if daftar then Bridge.daftar(pemain, daftar) end
		end

		if aksi == "AmbilSemua" then
			local daftar, err = self:ambilSemua(pemain)
			if daftar then
				Bridge.daftar(pemain, daftar)
			else
				Bridge.gagal(pemain, "AmbilSemua", nil, err or "Gagal memuat")
			end

		elseif aksi == "Simpan" then
			local sukses, err, idBaru = self:simpan(pemain, nama)
			if sukses then
				pushDaftar()
				Bridge.sukses(pemain, "Simpan", idBaru)
			else
				Bridge.gagal(pemain, "Simpan", nil, err or "Gagal menyimpan")
			end

		elseif aksi == "Pakai" then
			if not id then
				Bridge.gagal(pemain, "Pakai", nil, "ID tidak valid")
				return
			end
			local sukses, err = self:pakai(pemain, id)
			if sukses then
				Bridge.sukses(pemain, "Pakai", id)
			else
				Bridge.gagal(pemain, "Pakai", id, err or "Gagal memakai")
			end

		elseif aksi == "Rename" then
			local sukses, err = self:rename(pemain, id, nama)
			if sukses then
				pushDaftar()
				Bridge.sukses(pemain, "Rename", id)
			else
				Bridge.gagal(pemain, "Rename", id, err or "Gagal rename")
			end

		elseif aksi == "Hapus" then
			local sukses, err = self:hapus(pemain, id)
			if sukses then
				pushDaftar()
				Bridge.sukses(pemain, "Hapus", id)
			else
				Bridge.gagal(pemain, "Hapus", id, err or "Gagal hapus")
			end

		elseif aksi == "Pulihkan" then
			local sukses, err = self:pulihkan(pemain, id)
			if sukses then
				pushDaftar()
				Bridge.sukses(pemain, "Pulihkan", id)
			else
				Bridge.gagal(pemain, "Pulihkan", id, err or "Gagal pulihkan")
			end

		elseif aksi == "HapusPermanen" then
			local sukses, err = self:hapusPermanen(pemain, id)
			if sukses then
				pushDaftar()
				Bridge.sukses(pemain, "HapusPermanen", id)
			else
				Bridge.gagal(pemain, "HapusPermanen", id, err or "Gagal hapus permanen")
			end
		end
	end)

	self:log("info", "OutfitService siap | versi:", VERSI_DATA,
		"| store:", store and "aktif" or "MODE LOKAL (memori)")
end

-- =============================================================================
-- HELPER
-- =============================================================================
local function uid(pemain) return tostring(pemain.UserId) end

local function salin(nilai)
	if type(nilai) ~= "table" then return nilai end
	local hasil = {}
	for k, v in pairs(nilai) do hasil[k] = salin(v) end
	return hasil
end

local function kunciString(peta)
	if type(peta) ~= "table" then return peta end
	local hasil = {}
	for k, v in pairs(peta) do hasil[tostring(k)] = v end
	return hasil
end

local function bersihNama(pemain, nama, fallback)
	local default = fallback or "Outfit Baru"
	if type(nama) ~= "string" then return default end
	local s = string.match(nama, "^%s*(.-)%s*$")
	local panjang = utf8.len(s)
	if not panjang or panjang == 0 then return default end
	if panjang > MAKS_PANJANG_NAMA then
		s = string.sub(s, 1, utf8.offset(s, MAKS_PANJANG_NAMA + 1) - 1)
	end
	if modeLokalTanpaPublish then return s end
	local ok, hasil = pcall(function()
		return TextService:FilterStringAsync(s, pemain.UserId)
			:GetNonChatStringForUserAsync(pemain.UserId)
	end)
	return ok and hasil or s
end

local function hitungAktif(daftar)
	local n = 0
	for _, entri in pairs(daftar) do
		if not entri.dihapus then n += 1 end
	end
	return n
end

-- Auto-cleanup record yang sudah > 30 hari terhapus
local function bersihkanTerhapusLama(daftar)
	local now = os.time()
	local jumlah = 0
	for id, entri in pairs(daftar) do
		if entri.dihapus and (now - entri.dihapus) > BATAS_HAPUS_DETIK then
			daftar[id] = nil
			jumlah += 1
		end
	end
	return jumlah
end

-- =============================================================================
-- DATASTORE
-- =============================================================================
function OutfitService:_baca(pemain)
	local userId = uid(pemain)
	if cache[userId] then return cache[userId] end

	local ok, data = false, "DataStore tidak tersedia"
	if store then
		ok, data = pcall(function()
			return store:GetAsync("Outfits_v1_" .. userId)
		end)
	end

	if not ok then
		if not modeLokalTanpaPublish then
			self:log("warn", "Gagal membaca outfit:", pemain.Name, "|", tostring(data))
			if not RunService:IsStudio() then return nil end
		end
		data = nil
	end

	local hasil = { versi = VERSI_DATA, daftar = {}, berikutId = 0 }
	if type(data) == "table" and type(data.daftar) == "table" then
		for id, entri in pairs(data.daftar) do
			if type(entri) == "table" and type(entri.rekaman) == "table" then
				hasil.daftar[tostring(id)] = entri
			end
		end
		if type(data.berikutId) == "number" then
			hasil.berikutId = data.berikutId
		else
			-- Migration v2 → v3: max numeric key + 1
			local maxId = 0
			for k in pairs(hasil.daftar) do
				local n = tonumber(k)
				if n and n > maxId then maxId = n end
			end
			hasil.berikutId = maxId + 1
		end
	end

	cache[userId] = hasil
	return hasil
end

function OutfitService:_tulis(pemain, data)
	local userId = uid(pemain)
	local ok, err = false, "DataStore tidak tersedia"
	if store then
		ok, err = pcall(function()
			store:SetAsync("Outfits_v1_" .. userId, data)
		end)
	end
	if not ok and not RunService:IsStudio() and not modeLokalTanpaPublish then
		return false, tostring(err)
	end
	cache[userId] = data
	return true
end

-- Callback terima `data` (whole object) supaya bisa akses berikutId
function OutfitService:_ubah(pemain, ubah)
	local userId = uid(pemain)
	if sibuk[userId] then
		return false, "Sedang diproses, tunggu sebentar"
	end
	if os.clock() - (cooldown[userId] or -math.huge) < COOLDOWN_TULIS then
		return false, "Terlalu cepat, tunggu sebentar"
	end
	cooldown[userId] = os.clock()
	sibuk[userId] = true

	local ok, sukses, err = pcall(function()
		local data = self:_baca(pemain)
		if not data then return false, "Data outfit belum bisa dibaca, coba lagi" end

		local baru = salin(data)
		-- Auto-cleanup expired soft-deleted
		local dibersihkan = bersihkanTerhapusLama(baru.daftar)
		if dibersihkan > 0 then
			self:log("debug", "Auto-cleanup terhapus > 30 hari:", dibersihkan)
		end

		local boleh, alasan = ubah(baru)
		if not boleh then return false, alasan end
		return self:_tulis(pemain, baru)
	end)

	sibuk[userId] = nil

	if not ok then
		self:log("warn", "Error saat mengubah outfit:", tostring(sukses))
		return false, "Terjadi kesalahan di server"
	end
	return sukses, err
end

-- =============================================================================
-- SNAPSHOT
-- =============================================================================
function OutfitService:snapshot(pemain)
	local AvatarTerakhir = self.deps.AvatarTerakhir
	if not AvatarTerakhir then return nil, "AvatarTerakhir tidak tersedia" end

	local karakter = pemain.Character
	local humanoid = karakter and karakter:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return nil, "Karakter belum siap"
	end

	local rekaman = AvatarTerakhir.rakitRekaman(pemain, karakter)
	if not rekaman then return nil, "Penampilan belum bisa dibaca" end

	rekaman = salin(rekaman)
	rekaman.itemBundle = kunciString(rekaman.itemBundle)
	rekaman.bagianAnimasi = kunciString(rekaman.bagianAnimasi)
	return rekaman
end

-- =============================================================================
-- METADATA
-- =============================================================================
local function pilihThumbnail(rekaman)
	if rekaman.bungkus and rekaman.bungkus.id then
		return `rbxthumb://type=BundleThumbnail&id={rekaman.bungkus.id}&w=150&h=150`
	end
	local prop = rekaman.prop or {}
	for _, nama in ipairs({ "Head", "HairAccessory", "Shirt", "Pants" }) do
		local id = tonumber(string.match(tostring(prop[nama] or ""), "%d+"))
		if id and id > 0 then
			return `rbxthumb://type=Asset&id={id}&w=420&h=420`
		end
	end
	return nil
end

local function hitungItem(rekaman)
	local sudah, jumlah = {}, 0
	local function catat(nilai)
		for id in string.gmatch(tostring(nilai or ""), "%d+") do
			if id ~= "0" and not sudah[id] then
				sudah[id] = true
				jumlah += 1
			end
		end
	end

	local prop = rekaman.prop or {}
	for _, nama in ipairs({
		"Shirt", "Pants", "GraphicTShirt", "Face",
		"HairAccessory", "HatAccessory", "FaceAccessory", "NeckAccessory",
		"ShouldersAccessory", "FrontAccessory", "BackAccessory", "WaistAccessory",
		}) do catat(prop[nama]) end

	if rekaman.bungkus then
		catat(rekaman.bungkus.id)
	else
		for _, nama in ipairs({ "Head", "Torso", "LeftArm", "RightArm", "LeftLeg", "RightLeg" }) do
			catat(prop[nama])
		end
	end

	for _, aksesori in ipairs(rekaman.aksesori or {}) do catat(aksesori.id) end
	for _, catatan in pairs(rekaman.barang and rekaman.barang.item or {}) do
		catat(catatan.assetId)
	end
	return jumlah
end

-- =============================================================================
-- API: SIMPAN (baru)
-- =============================================================================
function OutfitService:simpan(pemain, nama)
	local idBaru
	local namaBersih
	local sukses, err = self:_ubah(pemain, function(data)
		local rekaman, gagal = self:snapshot(pemain)
		if not rekaman then return false, gagal end

		data.berikutId = (data.berikutId or 0) + 1
		idBaru = tostring(data.berikutId)
		local fallback = "Outfit " .. (hitungAktif(data.daftar) + 1)
		namaBersih = bersihNama(pemain, nama, fallback)

		data.daftar[idBaru] = {
			nama = namaBersih,
			dibuat = os.time(),
			rekaman = rekaman,
		}
		return true
	end)
	if not sukses then return false, err end

	self:log("info", "Outfit disimpan:", pemain.Name, "| id:", idBaru, "| nama:", namaBersih)
	if self.deps.EventBus then
		self.deps.EventBus.emit("outfit:disimpan", { pemain = pemain, id = idBaru, nama = namaBersih })
	end
	return true, nil, idBaru
end

-- =============================================================================
-- API: AMBIL SATU (reject kalau soft-deleted)
-- =============================================================================
function OutfitService:ambil(pemain, id)
	if not id then return nil, "ID tidak valid" end
	id = tostring(id)

	local data = self:_baca(pemain)
	if not data then return nil, "Data outfit belum bisa dibaca" end

	local entri = data.daftar[id]
	if not entri then return nil, "Outfit tidak ditemukan" end
	if entri.dihapus then return nil, "Outfit sudah dihapus, pulihkan dulu" end

	return salin(entri.rekaman), nil, entri.nama
end

-- =============================================================================
-- API: AMBIL SEMUA (structured: aktif + terhapus)
-- =============================================================================
function OutfitService:ambilSemua(pemain)
	local data = self:_baca(pemain)
	if not data then return nil, "Data outfit belum bisa dibaca" end

	local aktif, terhapus = {}, {}
	local now = os.time()

	for id, entri in pairs(data.daftar) do
		local info = {
			id = id,
			nama = entri.nama,
			dibuat = entri.dibuat,
			thumbnail = pilihThumbnail(entri.rekaman),
			jumlahItem = hitungItem(entri.rekaman),
			sumber = "personal",
		}
		if entri.dihapus then
			local sisaDetik = BATAS_HAPUS_DETIK - (now - entri.dihapus)
			if sisaDetik > 0 then
				info.dihapus = entri.dihapus
				info.sisaHari = math.ceil(sisaDetik / 86400)
				table.insert(terhapus, info)
			end
		else
			table.insert(aktif, info)
		end
	end

	-- Sort: aktif by ID desc (newest first), terhapus by dihapus desc
	table.sort(aktif, function(a, b)
		return (tonumber(a.id) or 0) > (tonumber(b.id) or 0)
	end)
	table.sort(terhapus, function(a, b)
		return (a.dihapus or 0) > (b.dihapus or 0)
	end)

	return { aktif = aktif, terhapus = terhapus }
end

-- =============================================================================
-- API: RENAME
-- =============================================================================
function OutfitService:rename(pemain, id, namaBaru)
	if not id then return false, "ID tidak valid" end
	id = tostring(id)

	-- 🆕 Defensive: reject empty rename
	if type(namaBaru) ~= "string" or string.match(namaBaru, "^%s*$") then
		return false, "Nama tidak boleh kosong"
	end

	local namaBersih
	local sukses, err = self:_ubah(pemain, function(data)
		local entri = data.daftar[id]
		if not entri then return false, "Outfit tidak ditemukan" end
		if entri.dihapus then return false, "Outfit sudah dihapus, pulihkan dulu" end
		namaBersih = bersihNama(pemain, namaBaru, entri.nama)
		entri.nama = namaBersih
		return true
	end)

	if sukses then
		self:log("info", "Outfit di-rename:", pemain.Name, "| id:", id, "| nama:", namaBersih)
	end
	return sukses, err
end

-- =============================================================================
-- API: HAPUS (soft delete)
-- =============================================================================


function OutfitService:hapus(pemain, id)
	if not id then return false, "ID tidak valid" end
	id = tostring(id)

	local sukses, err = self:_ubah(pemain, function(data)
		local entri = data.daftar[id]
		if not entri then return false, "Outfit tidak ditemukan" end
		if entri.dihapus then return false, "Outfit sudah dihapus" end
		entri.dihapus = os.time()
		return true
	end)

	if sukses then
		self:log("info", "Outfit dihapus (soft):", pemain.Name, "| id:", id)
	end
	return sukses, err
end

-- =============================================================================
-- API: PULIHKAN
-- =============================================================================
function OutfitService:pulihkan(pemain, id)
	if not id then return false, "ID tidak valid" end
	id = tostring(id)

	local sukses, err = self:_ubah(pemain, function(data)
		local entri = data.daftar[id]
		if not entri then return false, "Outfit tidak ditemukan" end
		if not entri.dihapus then return false, "Outfit tidak dalam status terhapus" end
		entri.dihapus = nil
		return true
	end)

	if sukses then
		self:log("info", "Outfit dipulihkan:", pemain.Name, "| id:", id)
	end
	return sukses, err
end

-- =============================================================================
-- API: HAPUS PERMANEN
-- =============================================================================
function OutfitService:hapusPermanen(pemain, id)
	if not id then return false, "ID tidak valid" end
	id = tostring(id)

	local sukses, err = self:_ubah(pemain, function(data)
		if not data.daftar[id] then return false, "Outfit tidak ditemukan" end
		data.daftar[id] = nil
		return true
	end)

	if sukses then
		self:log("info", "Outfit dihapus permanen:", pemain.Name, "| id:", id)
	end
	return sukses, err
end

-- =============================================================================
-- API: PAKAI
-- =============================================================================
local function buangSisaKamarPas(karakter)
	local kepala = karakter:FindFirstChild("Head")
	local daftar = karakter:GetChildren()
	if kepala then
		for _, anak in ipairs(kepala:GetChildren()) do
			table.insert(daftar, anak)
		end
	end
	for _, objek in ipairs(daftar) do
		if objek:GetAttribute("DariKamarPas") then objek:Destroy() end
	end
end

function OutfitService:_terapkan(pemain, karakter, rekaman)
	local AvatarTerakhir = self.deps.AvatarTerakhir
	local Store = self:PlayerStateStore()
	local PhysInst = self:PhysicalInstaller()
	local AnimSvc = self:service("AnimationsService")
	local BodySvc = self:service("BodyService")
	local PanelBridge = self:PanelBridge()

	local function masihSama()
		local humanoid = karakter:FindFirstChildOfClass("Humanoid")
		return pemain.Character == karakter and humanoid ~= nil and humanoid.Health > 0
	end

	self:BaselineManager().catatGarisDasar(pemain, karakter)

	if AnimSvc then pcall(function() AnimSvc:hentikanEmote(pemain) end) end
	self:DescriptionManager().hapusSemuaCatatan(pemain, karakter, false)
	if not masihSama() then return false, "Karakter berganti, coba lagi" end
	buangSisaKamarPas(karakter)

	local state = Store.get(pemain)
	state.item, state.urutan, state.slot = {}, {}, {}
	state.objekKamarPas, state.fisikAsli, state.template = {}, {}, {}
	state.bawaanDibuang = {}
	state.bagianAnimasi = {}
	state.itemBundle = salin(rekaman.itemBundle or {})

	if not AvatarTerakhir.terapkan(pemain, karakter, rekaman) then
		PanelBridge.clearAll(pemain)
		return false, "Outfit gagal dipasang"
	end
	if not masihSama() then return false, "Karakter berganti, coba lagi" end

	Store.tanamCadangan(pemain, rekaman.barang or {}, rekaman.bagianAnimasi, rekaman.bawaanDibuang)
	local entri = PhysInst.pulihkanCadangan(pemain, karakter)
	if not masihSama() then return false, "Karakter berganti, coba lagi" end
	PhysInst.selaraskanAksesori(pemain, karakter)

	if AnimSvc and type(rekaman.animasi) == "table" then
		pcall(function()
			AnimSvc:tulisIdKeAnimate(karakter, rekaman.animasi)
			AnimSvc:ulangAnimate(karakter)
			AnimSvc:kirimAnimasiKeCermin(pemain, rekaman.animasi)
		end)
	end

	PanelBridge.bawaanDibuang(pemain, rekaman.bawaanDibuang or {})
	if BodySvc then
		BodySvc:kirimProfilLengkap(pemain, karakter, rekaman, entri)
	end

	local evCermin = game:GetService("ReplicatedStorage"):FindFirstChild("RefreshCermin")
	if evCermin then evCermin:FireClient(pemain) end

	local bungkus = rekaman.bungkus
	AvatarTerakhir.simpan(pemain, karakter, "outfit:pakai",
		bungkus and bungkus.dataItem, bungkus and bungkus.id)

	return true
end

function OutfitService:pakai(pemain, id)
	if not id then return false, "ID tidak valid" end
	id = tostring(id)

	local userId = uid(pemain)
	if sibuk[userId] then return false, "Sedang diproses, tunggu sebentar" end
	if os.clock() - (cooldownPakai[userId] or -math.huge) < COOLDOWN_PAKAI then
		return false, "Terlalu cepat, tunggu sebentar"
	end
	cooldownPakai[userId] = os.clock()
	sibuk[userId] = true

	local ok, sukses, err = pcall(function()
		local karakter = pemain.Character
		local humanoid = karakter and karakter:FindFirstChildOfClass("Humanoid")
		if not humanoid or humanoid.Health <= 0 then
			return false, "Karakter belum siap"
		end

		local rekaman, gagal = self:ambil(pemain, id)
		if not rekaman then return false, gagal end

		pemain:SetAttribute(ATRIBUT_SIBUK, true)
		return self:_terapkan(pemain, karakter, rekaman)
	end)

	sibuk[userId] = nil
	pemain:SetAttribute(ATRIBUT_SIBUK, nil)

	if not ok then
		self:log("warn", "Error saat memakai outfit:", tostring(sukses))
		return false, "Terjadi kesalahan di server"
	end
	if sukses then
		self:log("info", "Outfit dipakai:", pemain.Name, "| id:", id)
	end
	return sukses, err
end

return OutfitService
