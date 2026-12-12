-- =============================================================================
-- 📸 BASELINE MANAGER — GARIS DASAR + SNAPSHOT UNTUK KAMAR PAS V2
--    ModuleScript di ServerScriptService.Core
-- =============================================================================
--
--  TANGGUNG JAWAB
--    Menyatukan dua sistem baseline yang di V1 terpisah:
--      - UtilKamarPas.garisDasar (deskripsi sebelum Try pertama)
--      - SnapshotAvatar.snapshot (deskripsi + animasi dari folder Animate)
--
--  KEUNTUNGAN vs V1
--    - V1: dua sistem paralel, logika "paksa" kompleks di Dispatcher
--    - V2: satu modul, satu tanggung jawab, satu state
--    - Auto-hook PlayerAdded/CharacterAdded/PlayerRemoving di sini
--    - Snapshot menunggu CharacterAppearanceLoaded (bukan task.wait kaku)
--
--  STRUKTUR STATE (di PlayerStateStore)
--    state.garisDasar   = HumanoidDescription | nil
--    state.snapshot     = HumanoidDescription | nil
--    state.animasiAsli  = { ["idle/Animation1"] = 507766388, ... }
--
--  KONSEP
--    garisDasar  = deskripsi saat mutasi pertama. Reset pertama memakai ini.
--    snapshot    = deskripsi saat penampilan SELESAI dimuat. Reset kedua
--                  (setelah Take Off) memakai ini untuk memastikan utuh.
--    animasiAsli = ID animasi asli per jalur di folder "Animate".
--
--  CARA PAKAI
--    local BaselineManager = require(...Core.BaselineManager)
--    BaselineManager.init({ Logger=..., EventBus=..., PlayerStateStore=... })
--
--    BaselineManager.catatGarisDasar(pemain, karakter)
--    local garis = BaselineManager.ambilGarisDasar(pemain)
--
--    BaselineManager.restore(pemain, karakter, paksa)
--
--  API PUBLIK
--    BaselineManager.init(deps)
--    BaselineManager.catatGarisDasar(pemain, karakter)
--    BaselineManager.ambilGarisDasar(pemain)
--    BaselineManager.catatSnapshot(pemain, karakter)
--    BaselineManager.ambilSnapshot(pemain)
--    BaselineManager.catatAnimasi(pemain, karakter)
--    BaselineManager.ambilAnimasi(pemain)
--    BaselineManager.restore(pemain, karakter, paksa)
--    BaselineManager.cocok(descSekarang, acuan)
--    BaselineManager.hapus(pemain)
--    BaselineManager.bersihkan(pemain)
-- =============================================================================

local Players = game:GetService("Players")

local BaselineManager = {}

-- =============================================================================
-- 🔗 DEPENDENSI
-- =============================================================================
local Logger = nil
local EventBus = nil
local PlayerStateStore = nil

-- =============================================================================
-- ⚙️ KONFIGURASI
-- =============================================================================
local BATAS_TUNGGU_HUMANOID   = 10
local BATAS_TUNGGU_ANIMATE    = 5
local BATAS_TUNGGU_TAMPILAN   = 10
local JEDA_SETELAH_MUNCUL     = 0.5

-- =============================================================================
-- 📋 PROPERTI UNTUK PERBANDINGAN DESKRIPSI
-- =============================================================================
local PROP_BANDING = {
	"Head", "Torso", "LeftArm", "RightArm", "LeftLeg", "RightLeg",
	"HeadColor", "TorsoColor", "LeftArmColor", "RightArmColor",
	"LeftLegColor", "RightLegColor",
	"BodyTypeScale", "HeadScale", "WidthScale", "HeightScale",
	"DepthScale", "ProportionScale",
	"Shirt", "Pants", "GraphicTShirt", "Face",
	"HairAccessory", "HatAccessory", "FaceAccessory", "NeckAccessory",
	"ShouldersAccessory", "FrontAccessory", "BackAccessory", "WaistAccessory",
	"EyebrowAccessory", "EyelashAccessory",
	"IdleAnimation", "WalkAnimation", "RunAnimation",
	"JumpAnimation", "FallAnimation", "ClimbAnimation", "SwimAnimation",
	"MoodAnimation",
	"UseAvatarSettings", "StaticFacialAnimation",
}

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
-- 🔧 HELPER
-- =============================================================================
local function bacaProp(desc, prop)
	if not desc then return nil end
	local sukses, nilai = pcall(function()
		return desc[prop]
	end)
	if sukses then return nilai end
	return nil
end

local function normalTeks(nilai)
	if nilai == nil then return "0" end
	if type(nilai) == "number" then return tostring(nilai) end
	local teks = tostring(nilai)
	if teks == "" then return "0" end
	return teks
end

local function tandaAksesori(desc)
	local sukses, daftar = pcall(function()
		return desc:GetAccessories(true)
	end)
	if not (sukses and type(daftar) == "table") then return nil end

	local bagian = {}
	for _, entri in ipairs(daftar) do
		table.insert(bagian, table.concat({
			tostring(entri.AccessoryType),
			tostring(entri.AssetId),
			tostring(entri.IsLayered),
			tostring(entri.Order),
			tostring(entri.Puffiness),
		}, "|"))
	end
	table.sort(bagian)
	return table.concat(bagian, ";")
end

-- =============================================================================
-- 🎬 HELPER ANIMASI: jalur relatif & ambil lewat jalur
-- =============================================================================
local function jalurRelatif(akar, objek)
	local bagian = {}
	local sekarang = objek
	while sekarang and sekarang ~= akar do
		table.insert(bagian, 1, sekarang.Name)
		sekarang = sekarang.Parent
	end
	if sekarang ~= akar then return nil end
	return table.concat(bagian, "/")
end

local function ambilLewatJalur(akar, jalur)
	local sekarang = akar
	for potong in string.gmatch(jalur, "[^/]+") do
		sekarang = sekarang:FindFirstChild(potong)
		if not sekarang then return nil end
	end
	return sekarang
end

local function bacaFolderAnimate(karakter)
	local hasil = {}
	local animate = karakter and karakter:FindFirstChild("Animate")
	if not animate then return hasil end

	for _, anak in ipairs(animate:GetDescendants()) do
		if anak:IsA("Animation") then
			local idAngka = tonumber(string.match(tostring(anak.AnimationId), "%d+"))
			if idAngka and idAngka > 0 then
				local jalur = jalurRelatif(animate, anak)
				if jalur then
					hasil[jalur] = idAngka
				end
			end
		end
	end

	return hasil
end

-- =============================================================================
-- ⚙️ API: Inisialisasi
-- =============================================================================
function BaselineManager.init(deps)
	deps = deps or {}
	Logger = deps.Logger
	EventBus = deps.EventBus
	PlayerStateStore = deps.PlayerStateStore

	-- Auto-hook
	Players.PlayerAdded:Connect(function(pemain)
		pemain.CharacterAdded:Connect(function(karakter)
			task.spawn(function()
				-- Tunggu karakter siap
				local humanoid = karakter:WaitForChild("Humanoid", BATAS_TUNGGU_HUMANOID)
				if not humanoid then
					if Logger then
						Logger.warn("BaselineManager", "Humanoid tidak muncul untuk:",
							pemain.Name)
					end
					return
				end

				karakter:WaitForChild("Animate", BATAS_TUNGGU_ANIMATE)

				-- Tunggu penampilan benar-benar selesai dimuat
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

					if not selesai and Logger then
						Logger.warn("BaselineManager",
							"CharacterAppearanceLoaded tidak datang untuk",
							pemain.Name, "— snapshot diambil apa adanya")
					end
				end

				task.wait(JEDA_SETELAH_MUNCUL)

				if pemain.Character ~= karakter then
					if Logger then
						Logger.warn("BaselineManager",
							"Karakter berganti saat menunggu — snapshot dibatalkan")
					end
					return
				end

				BaselineManager.catatSnapshot(pemain, karakter)
			end)
		end)

		-- Pemain mungkin sudah punya karakter
		if pemain.Character then
			task.spawn(function()
				local karakter = pemain.Character
				if karakter:FindFirstChildOfClass("Humanoid") then
					BaselineManager.catatSnapshot(pemain, karakter)
				end
			end)
		end
	end)

	Players.PlayerRemoving:Connect(function(pemain)
		BaselineManager.hapus(pemain)
	end)

	if Logger then
		Logger.info("BaselineManager", "Diinisialisasi (auto-hook aktif)")
	end
	return true
end

-- =============================================================================
-- 📸 API: Garis Dasar
-- =============================================================================
function BaselineManager.catatGarisDasar(pemain, karakter)
	if not pemain or not karakter then return nil end

	local state = PlayerStateStore.get(pemain)
	if state.garisDasar then
		return state.garisDasar  -- sudah ada, jangan timpa
	end

	local humanoid = karakter:FindFirstChildOfClass("Humanoid")
	if not humanoid then return nil end

	local sukses, desc = pcall(function()
		return humanoid:GetAppliedDescription()
	end)
	if not (sukses and desc) then
		if Logger then
			Logger.warn("BaselineManager", "Gagal ambil garis dasar untuk:",
				pemain.Name)
		end
		return nil
	end

	state.garisDasar = desc
	if Logger then
		Logger.info("BaselineManager", "Garis dasar dicatat untuk:", pemain.Name)
	end
	if EventBus then
		EventBus.emit("baseline:captured", { pemain = pemain, jenis = "garisDasar" })
	end
	return desc
end

function BaselineManager.ambilGarisDasar(pemain)
	local state = PlayerStateStore.peek(pemain)
	return state and state.garisDasar or nil
end

-- =============================================================================
-- 📸 API: Snapshot
-- =============================================================================
function BaselineManager.catatSnapshot(pemain, karakter)
	if not pemain or not karakter then return false end

	local humanoid = karakter:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		if Logger then
			Logger.warn("BaselineManager", "Humanoid tidak ada saat snapshot:",
				pemain.Name)
		end
		return false
	end

	local sukses, desc = pcall(function()
		return humanoid:GetAppliedDescription()
	end)

	local state = PlayerStateStore.get(pemain)

	if sukses and desc then
		state.snapshot = desc:Clone()
	end

	state.animasiAsli = bacaFolderAnimate(karakter)

	local jumlah = 0
	for _ in pairs(state.animasiAsli) do jumlah = jumlah + 1 end

	if Logger then
		Logger.info("BaselineManager", "Snapshot disimpan untuk:", pemain.Name,
			"| animasi:", jumlah, "objek")
	end
	if EventBus then
		EventBus.emit("baseline:captured", { pemain = pemain, jenis = "snapshot" })
	end

	return true
end

function BaselineManager.ambilSnapshot(pemain)
	local state = PlayerStateStore.peek(pemain)
	return state and state.snapshot or nil
end

function BaselineManager.catatAnimasi(pemain, karakter)
	local state = PlayerStateStore.get(pemain)
	state.animasiAsli = bacaFolderAnimate(karakter)
	return state.animasiAsli
end

function BaselineManager.ambilAnimasi(pemain)
	local state = PlayerStateStore.peek(pemain)
	return state and state.animasiAsli or nil
end

-- =============================================================================
-- 🧪 API: Perbandingan Deskripsi
-- =============================================================================
function BaselineManager.cocok(descSekarang, acuan)
	if not descSekarang or not acuan then return false end

	for _, prop in ipairs(PROP_BANDING) do
		local a = bacaProp(descSekarang, prop)
		local b = bacaProp(acuan, prop)

		local sama
		if typeof(a) == "Color3" and typeof(b) == "Color3" then
			sama = (a == b)
		else
			sama = (normalTeks(a) == normalTeks(b))
		end

		if not sama then return false end
	end

	local ta = tandaAksesori(descSekarang)
	local tb = tandaAksesori(acuan)
	if ta == nil or tb == nil then
		return false
	end
	return ta == tb
end

-- =============================================================================
-- 🎬 INTERNAL: Hentikan track, restart Animate, tulis ulang animasi
-- =============================================================================
local function hentikanAnimasiBerjalan(humanoid)
	local animator = humanoid:FindFirstChildOfClass("Animator")
	if not animator then return end

	for _, track in ipairs(animator:GetPlayingAnimationTracks()) do
		pcall(function()
			track:Stop(0)
		end)
	end
end

local function kembalikanAnimasi(pemain, karakter)
	local animate = karakter:FindFirstChild("Animate")
	if not animate then return false end

	local state = PlayerStateStore.peek(pemain)
	if not state then return false end

	local peta = state.animasiAsli or {}
	local jumlahDitulis = 0
	local sudahDitulis = {}

	local function tulisLewatJalur(jalur)
		local objek = ambilLewatJalur(animate, jalur)
		if not (objek and objek:IsA("Animation")) then return false end

		local sukses = pcall(function()
			objek.AnimationId = "rbxassetid://" .. tostring(peta[jalur])
		end)
		if sukses then
			jumlahDitulis = jumlahDitulis + 1
			sudahDitulis[jalur] = true
			return true
		end
		return false
	end

	for jalur in pairs(peta) do
		tulisLewatJalur(jalur)
	end

	-- Cadangan per objek
	local snapshot = state.snapshot
	if snapshot then
		for namaFolder, prop in pairs(PETA_FOLDER_ANIMATE) do
			local folder = animate:FindFirstChild(namaFolder)
			if folder then
				local idAngka = tonumber(bacaProp(snapshot, prop))
				if idAngka and idAngka > 0 then
					for _, animObj in ipairs(folder:GetDescendants()) do
						if animObj:IsA("Animation") then
							local jalur = jalurRelatif(animate, animObj)
							if jalur and not sudahDitulis[jalur] then
								local sukses = pcall(function()
									animObj.AnimationId = "rbxassetid://" .. tostring(idAngka)
								end)
								if sukses then
									jumlahDitulis = jumlahDitulis + 1
									sudahDitulis[jalur] = true
								end
							end
						end
					end
				end
			end
		end
	end

	if jumlahDitulis == 0 and Logger then
		Logger.warn("BaselineManager", "Tidak ada ID animasi asli yang bisa ditulis")
	end

	return jumlahDitulis > 0
end

local function restartAnimate(animate)
	local suksesSet = pcall(function()
		animate.Disabled = true
	end)
	if not suksesSet then return false end

	task.wait(0.1)

	pcall(function()
		animate.Disabled = false
	end)

	return true
end

-- =============================================================================
-- 🔄 API: Restore
--    paksa = true → jangan lewati ApplyDescription walaupun deskripsi
--    yang sedang dipakai terlihat "sudah sama".
-- =============================================================================
function BaselineManager.restore(pemain, karakter, paksa)
	local state = PlayerStateStore.peek(pemain)
	if not state then
		if Logger then
			Logger.warn("BaselineManager", "State tidak ada untuk:", pemain.Name)
		end
		return false
	end

	local acuan = state.snapshot or state.garisDasar
	if not acuan then
		if Logger then
			Logger.warn("BaselineManager", "Baseline tidak ada untuk:", pemain.Name)
		end
		return false
	end

	if not karakter then
		karakter = pemain.Character
	end
	if not karakter then return false end

	local humanoid = karakter:FindFirstChildOfClass("Humanoid")
	if not humanoid then return false end

	if humanoid.Health <= 0 then
		if Logger then
			Logger.warn("BaselineManager", "Karakter", pemain.Name,
				"sedang mati — restore dilewati")
		end
		return false
	end

	-- 1. Kembalikan deskripsi
	local berhasilDeskripsi = false
	local suksesGet, descSekarang = pcall(function()
		return humanoid:GetAppliedDescription()
	end)

	if suksesGet and descSekarang then
		if (not paksa) and BaselineManager.cocok(descSekarang, acuan) then
			if Logger then
				Logger.info("BaselineManager",
					"Deskripsi sudah sama — ApplyDescription dilewati")
			end
			berhasilDeskripsi = true
		else
			local suksesSalin, salinan = pcall(function()
				return acuan:Clone()
			end)
			if not (suksesSalin and salinan) then
				salinan = acuan
			end

			local suksesApply, err = pcall(function()
				humanoid:ApplyDescription(salinan)
			end)

			if suksesApply then
				berhasilDeskripsi = true
				if Logger then
					Logger.info("BaselineManager", "Deskripsi", pemain.Name,
						"dikembalikan")
				end
			elseif Logger then
				Logger.warn("BaselineManager", "Gagal restore deskripsi:", err)
			end
		end
	end

	-- 2. Animasi
	hentikanAnimasiBerjalan(humanoid)

	local berhasilAnimasi = false
	local animate = karakter:FindFirstChild("Animate")
	if animate then
		berhasilAnimasi = kembalikanAnimasi(pemain, karakter)
		restartAnimate(animate)
		if Logger then
			Logger.info("BaselineManager", "Animate di-restart")
		end
	elseif Logger then
		Logger.warn("BaselineManager", "Folder Animate tidak ada")
	end

	if EventBus then
		EventBus.emit("baseline:restored", {
			pemain = pemain,
			cocok = berhasilDeskripsi or berhasilAnimasi,
		})
	end

	return berhasilDeskripsi or berhasilAnimasi
end

-- =============================================================================
-- 🧹 API: Hapus & Bersihkan
-- =============================================================================
function BaselineManager.hapus(pemain)
	local state = PlayerStateStore.peek(pemain)
	if not state then return end

	state.garisDasar = nil
	state.snapshot = nil
	state.animasiAsli = {}

	if Logger then
		Logger.info("BaselineManager", "Baseline dihapus untuk:",
			pemain and pemain.Name or "?")
	end
end

function BaselineManager.bersihkan(pemain)
	-- Alias hapus
	BaselineManager.hapus(pemain)
end

-- =============================================================================
-- 🏷️ PENANDA VERSI
-- =============================================================================
BaselineManager.VERSI = "v2.0-sprint2a"

return BaselineManager