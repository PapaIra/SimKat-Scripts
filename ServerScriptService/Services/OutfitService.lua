-- =============================================================================
-- 👗 OUTFIT SERVICE — SIMPAN & MUAT OUTFIT PEMAIN
--    ModuleScript di ServerScriptService.Services
--    Versi: v1.2-fase1b-offline-safe (CRUD + pakai)
-- =============================================================================
--
--  A slot stores the same record AvatarTerakhir uses, so the apply phase can
--  reuse the existing restore path.
--
--  API:
--    OutfitService:simpan(pemain, slot, nama)         → (sukses, err)
--    OutfitService:ambil(pemain, slot)                → (rekaman, err, nama)
--    OutfitService:ambilSemua(pemain)                 → (array metadata, err)
--    OutfitService:rename(pemain, slot, namaBaru)     → (sukses, err)
--    OutfitService:hapus(pemain, slot)                → (sukses, err)
--    OutfitService:snapshot(pemain)                   → (rekaman, err)
--    OutfitService:pakai(pemain, slot)                → (sukses, err)
-- =============================================================================

local Players          = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")
local RunService       = game:GetService("RunService")
local TextService      = game:GetService("TextService")

local ServiceBase = require(script.Parent.ServiceBase)

local OutfitService = setmetatable({}, { __index = ServiceBase })
OutfitService.__index = OutfitService
OutfitService.VERSI = "v1.2-fase1b-offline-safe"

-- =============================================================================
-- KONSTANTA
-- =============================================================================
local MAKS_SLOT         = 6
local MAKS_PANJANG_NAMA = 20
local STORE_NAMA        = "Outfits_v1"
local COOLDOWN_TULIS    = 2
local COOLDOWN_PAKAI    = 4
local ATRIBUT_SIBUK     = "OutfitSibuk" -- read by SkripDispatcher
local VERSI_DATA        = 2

-- =============================================================================
-- STATE INTERNAL
-- =============================================================================
local store = nil
local modeLokalTanpaPublish = (game.GameId == 0)
local cache = {}       -- [userId] = { versi, daftar = { ["1"] = entri } }
local cooldown = {}    -- [userId] = os.clock() of the last write request
local sibuk = {}       -- [userId] = true while a write or apply is in progress
local cooldownPakai = {} -- [userId] = os.clock() of the last apply request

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

	-- === Fase 1c — RemoteEvent handler untuk panel outfit ===
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local eventOutfit = ReplicatedStorage:FindFirstChild("OutfitAction")
	if not eventOutfit then
		eventOutfit = Instance.new("RemoteEvent")
		eventOutfit.Name = "OutfitAction"
		eventOutfit.Parent = ReplicatedStorage
	end

	eventOutfit.OnServerEvent:Connect(function(pemain, aksi, slot, nama)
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

		if aksi == "AmbilSemua" then
			local daftar, err = self:ambilSemua(pemain)
			if daftar then
				Bridge.daftar(pemain, daftar)
			else
				Bridge.gagal(pemain, "AmbilSemua", nil, err or "Gagal memuat")
			end

		elseif aksi == "Pakai" then
			slot = tonumber(slot)
			if not slot or slot < 1 or slot > MAKS_SLOT then
				Bridge.gagal(pemain, "Pakai", slot, "Slot tidak valid")
				return
			end

			local sukses, err = self:pakai(pemain, slot)
			if sukses then
				Bridge.sukses(pemain, "Pakai", slot)
			else
				Bridge.gagal(pemain, "Pakai", slot, err or "Gagal memakai outfit")
			end
		end
	end)

			

self:log("info", "OutfitService siap | maks slot:", MAKS_SLOT,
	"| store:", store and "aktif" or "MODE LOKAL (memori)")
end

-- =============================================================================
-- HELPER
-- =============================================================================
local function uid(pemain)
	return tostring(pemain.UserId)
end

local function salin(nilai)
	if type(nilai) ~= "table" then return nilai end
	local hasil = {}
	for k, v in pairs(nilai) do
		hasil[k] = salin(v)
	end
	return hasil
end

-- DataStore rejects or mangles sparse numeric keys, so ID-keyed maps use strings.
local function kunciString(peta)
	if type(peta) ~= "table" then return peta end
	local hasil = {}
	for k, v in pairs(peta) do
		hasil[tostring(k)] = v
	end
	return hasil
end

local function cekSlot(slot)
	slot = tonumber(slot)
	if not slot or slot % 1 ~= 0 or slot < 1 or slot > MAKS_SLOT then
		return nil
	end
	return slot
end

local function bersihNama(pemain, nama, slot)
	local default = "Outfit " .. slot
	if type(nama) ~= "string" then return default end

	local s = string.match(nama, "^%s*(.-)%s*$")
	local panjang = utf8.len(s) -- nil for invalid UTF-8
	if not panjang or panjang == 0 then return default end
	if panjang > MAKS_PANJANG_NAMA then
		s = string.sub(s, 1, utf8.offset(s, MAKS_PANJANG_NAMA + 1) - 1)
	end

	if modeLokalTanpaPublish or not RunService:IsStudio() then
		-- Di mode lokal tanpa publish, FilterStringAsync terkadang gagal/timeout di Studio
		if modeLokalTanpaPublish then
			return s
		end
	end

	-- Player-written text must be filtered before it is displayed.
	local ok, hasil = pcall(function()
		return TextService:FilterStringAsync(s, pemain.UserId)
			:GetNonChatStringForUserAsync(pemain.UserId)
	end)
	return ok and hasil or s
end

-- =============================================================================
-- DATASTORE: Baca & Tulis
-- =============================================================================
-- Returns nil when the read fails, so a failed load can never overwrite the
-- player's saved slots with an empty list.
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
		data = nil -- Lokal / Studio tanpa API: memori saja
	end

	local hasil = { versi = VERSI_DATA, daftar = {} }
	if type(data) == "table" and type(data.daftar) == "table" then
		for slot, entri in pairs(data.daftar) do
			-- Entries from v1.0 (recipe format) have no record and are skipped.
			if type(entri) == "table" and type(entri.rekaman) == "table" then
				hasil.daftar[tostring(slot)] = entri
			end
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

	cache[userId] = data -- hanya setelah sukses atau di mode lokal/Studio
	return true
end

-- Shared guard for every write: cooldown, one at a time, and edit on a copy.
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
		if not data then
			return false, "Data outfit belum bisa dibaca, coba lagi"
		end

		local baru = salin(data)
		local boleh, alasan = ubah(baru.daftar)
		if not boleh then
			return false, alasan
		end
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
-- SNAPSHOT: rekaman penampilan saat ini (format AvatarTerakhir)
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

	rekaman = salin(rekaman) -- detach from live state tables
	rekaman.itemBundle = kunciString(rekaman.itemBundle)
	rekaman.bagianAnimasi = kunciString(rekaman.bagianAnimasi)
	return rekaman
end

-- =============================================================================
-- METADATA UNTUK UI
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
		-- Accessory slots may hold several IDs: "111,222"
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
		}) do
		catat(prop[nama])
	end

	if rekaman.bungkus then
		catat(rekaman.bungkus.id) -- a full-body bundle counts once
	else
		for _, nama in ipairs({ "Head", "Torso", "LeftArm", "RightArm", "LeftLeg", "RightLeg" }) do
			catat(prop[nama])
		end
	end

	for _, aksesori in ipairs(rekaman.aksesori or {}) do
		catat(aksesori.id)
	end
	for _, catatan in pairs(rekaman.barang and rekaman.barang.item or {}) do
		catat(catatan.assetId)
	end

	return jumlah
end

-- =============================================================================
-- API: SIMPAN
-- =============================================================================
function OutfitService:simpan(pemain, slot, nama)
	slot = cekSlot(slot)
	if not slot then
		return false, "Slot tidak valid (harus 1-" .. MAKS_SLOT .. ")"
	end

	local namaBersih
	local sukses, err = self:_ubah(pemain, function(daftar)
		local rekaman, gagal = self:snapshot(pemain)
		if not rekaman then return false, gagal end

		namaBersih = bersihNama(pemain, nama, slot)
		daftar[tostring(slot)] = { nama = namaBersih, dibuat = os.time(), rekaman = rekaman }
		return true
	end)
	if not sukses then return false, err end

	self:log("info", "Outfit disimpan:", pemain.Name, "| slot:", slot, "| nama:", namaBersih)
	if self.deps.EventBus then
		self.deps.EventBus.emit("outfit:disimpan", { pemain = pemain, slot = slot, nama = namaBersih })
	end
	return true
end

-- =============================================================================
-- API: AMBIL SATU
-- =============================================================================
function OutfitService:ambil(pemain, slot)
	slot = cekSlot(slot)
	if not slot then return nil, "Slot tidak valid" end

	local data = self:_baca(pemain)
	if not data then return nil, "Data outfit belum bisa dibaca" end

	local entri = data.daftar[tostring(slot)]
	if not entri then return nil, "Outfit tidak ditemukan" end

	return salin(entri.rekaman), nil, entri.nama
end

-- =============================================================================
-- API: AMBIL SEMUA (untuk UI)
-- =============================================================================
function OutfitService:ambilSemua(pemain)
	local data = self:_baca(pemain)
	if not data then return nil, "Data outfit belum bisa dibaca" end

	local hasil = {}
	for slot = 1, MAKS_SLOT do
		local entri = data.daftar[tostring(slot)]
		if entri then
			hasil[slot] = {
				slot = slot,
				nama = entri.nama,
				dibuat = entri.dibuat,
				thumbnail = pilihThumbnail(entri.rekaman),
				jumlahItem = hitungItem(entri.rekaman),
			}
		else
			hasil[slot] = { slot = slot, kosong = true }
		end
	end
	return hasil
end

-- =============================================================================
-- API: RENAME
-- =============================================================================
function OutfitService:rename(pemain, slot, namaBaru)
	slot = cekSlot(slot)
	if not slot then return false, "Slot tidak valid" end

	local sukses, err = self:_ubah(pemain, function(daftar)
		local entri = daftar[tostring(slot)]
		if not entri then return false, "Slot kosong" end
		entri.nama = bersihNama(pemain, namaBaru, slot)
		return true
	end)

	if sukses then
		self:log("info", "Outfit di-rename:", pemain.Name, "| slot:", slot)
	end
	return sukses, err
end

-- =============================================================================
-- API: HAPUS
-- =============================================================================
function OutfitService:hapus(pemain, slot)
	slot = cekSlot(slot)
	if not slot then return false, "Slot tidak valid" end

	local sukses, err = self:_ubah(pemain, function(daftar)
		local kunci = tostring(slot)
		if not daftar[kunci] then return false, "Slot sudah kosong" end
		daftar[kunci] = nil
		return true
	end)

	if sukses then
		self:log("info", "Outfit dihapus:", pemain.Name, "| slot:", slot)
	end
	return sukses, err
end

-- =============================================================================
-- API: PAKAI
-- =============================================================================
-- Removes objects that KamarPas added but no record owns anymore.
local function buangSisaKamarPas(karakter)
	local kepala = karakter:FindFirstChild("Head")
	local daftar = karakter:GetChildren()
	if kepala then
		for _, anak in ipairs(kepala:GetChildren()) do
			table.insert(daftar, anak)
		end
	end
	for _, objek in ipairs(daftar) do
		if objek:GetAttribute("DariKamarPas") then
			objek:Destroy()
		end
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

	-- 1. Make sure Reset still has a baseline to return to.
	self:BaselineManager().catatGarisDasar(pemain, karakter)

	-- 2. Take off everything currently tried on (same step Reset uses).
	if AnimSvc then
		pcall(function() AnimSvc:hentikanEmote(pemain) end)
	end
	self:DescriptionManager().hapusSemuaCatatan(pemain, karakter, false)
	if not masihSama() then return false, "Karakter berganti, coba lagi" end
	buangSisaKamarPas(karakter)

	local state = Store.get(pemain)
	state.item, state.urutan, state.slot = {}, {}, {}
	state.objekKamarPas, state.fisikAsli, state.template = {}, {}, {}
	state.bawaanDibuang = {}
	state.bagianAnimasi = {}
	state.itemBundle = salin(rekaman.itemBundle or {})

	-- 3. Description first, physical items on top of it.
	if not AvatarTerakhir.terapkan(pemain, karakter, rekaman) then
		PanelBridge.clearAll(pemain)
		return false, "Outfit gagal dipasang"
	end
	if not masihSama() then return false, "Karakter berganti, coba lagi" end

	Store.tanamCadangan(pemain, rekaman.barang or {}, rekaman.bagianAnimasi,
	rekaman.bawaanDibuang)
	local entri = PhysInst.pulihkanCadangan(pemain, karakter)
	if not masihSama() then return false, "Karakter berganti, coba lagi" end
	PhysInst.selaraskanAksesori(pemain, karakter)

	-- 4. Animations live in the Animate script, not in the description.
	if AnimSvc and type(rekaman.animasi) == "table" then
		pcall(function()
			AnimSvc:tulisIdKeAnimate(karakter, rekaman.animasi)
			AnimSvc:ulangAnimate(karakter)
			AnimSvc:kirimAnimasiKeCermin(pemain, rekaman.animasi)
		end)
	end

	-- 5. Rebuild the active item panel (kirimProfilLengkap clears it first).
	PanelBridge.bawaanDibuang(pemain, rekaman.bawaanDibuang or {})
	if BodySvc then
		BodySvc:kirimProfilLengkap(pemain, karakter, rekaman, entri)
	end

	local evCermin = game:GetService("ReplicatedStorage"):FindFirstChild("RefreshCermin")
	if evCermin then evCermin:FireClient(pemain) end

	-- 6. The outfit becomes the "last look", so it survives respawn and rejoin.
	local bungkus = rekaman.bungkus
	AvatarTerakhir.simpan(pemain, karakter, "outfit:pakai",
		bungkus and bungkus.dataItem, bungkus and bungkus.id)

	return true
end

function OutfitService:pakai(pemain, slot)
	slot = cekSlot(slot)
	if not slot then return false, "Slot tidak valid" end

	local userId = uid(pemain)
	if sibuk[userId] then
		return false, "Sedang diproses, tunggu sebentar"
	end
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

		local rekaman, gagal = self:ambil(pemain, slot)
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
		self:log("info", "Outfit dipakai:", pemain.Name, "| slot:", slot)
	end
	return sukses, err
end

return OutfitService
