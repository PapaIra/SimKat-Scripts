-- =============================================================================
-- 🎥 PREVIEW 3D SEE ITEMS — v3.5 (Animasi memakai avatar pemain)
--    ModuleScript di ReplicatedStorage.CoreClient
--
--  PERUBAHAN v3.5 (dari v3.4):
--   • Preview animasi dapat memakai AVATAR PEMAIN (klon player.Character)
--     alih-alih karakter blocky abu-abu. Atur lewat PAKAI_AVATAR_PEMAIN.
--   • Hanya dipakai bila avatar R15 dan punya root part; selain itu (R6,
--     karakter belum ada) otomatis kembali ke blocky.
--   • `pakaiBlocky` tetap berarti "MODE ANIMASI" (kamera, lighting, fisika,
--     idle R15). Sumber model ditentukan terpisah oleh `pakaiAvatar`.
--   • opsi.paksaBlocky = true memaksa blocky untuk satu pemanggilan.
--
--  PERUBAHAN v3.4: fokus kamera murni berdasar tipe aset (KameraFokus v5.0).
--
--  PERUBAHAN v3.3 (dari v3.2):
--   1. Drag rotasi: `processed` tidak lagi membatalkan drag (vf.Active = true
--      membuat klik dianggap sudah diproses UI). Pengecekan area viewport
--      tetap dipakai.
--   2. Anchor konsisten: mode non-blocky kini meng-anchor HANYA root part
--      (sama seperti HoverPreview), jadi idle/animasi bisa menggerakkan sendi.
--      Persiapan fisika dipanggil lagi SESUDAH PreviewBuilder.bangun, karena
--      ApplyDescription bisa membuat part baru.
--   3. Baris Humanoid:ChangeState / PlatformStand / WalkSpeed dihapus
--      (tidak berguna di dalam WorldModel dan berisiko error).
--   4. hasilBuild.ok == false pada mode non-blocky → klon dibuang,
--      return false (thumbnail kartu tetap tampil).
--   5. FOV item biasa kembali ke 102 (sama dengan HoverPreview), di-reset
--      eksplisit sebelum KameraFokus.setup.
--   6. Race template: pemanggil menunggu template yang sedang dibuat
--      (dengan batas waktu) alih-alih gagal diam-diam.
--   7. Pembersihan: template di-Destroy saat bersihkan, log bising dan
--      DEBUG dipindah ke flag DEBUG.
-- =============================================================================
local Players            = game:GetService("Players")
local RunService         = game:GetService("RunService")
local UserInputService   = game:GetService("UserInputService")
local ReplicatedStorage  = game:GetService("ReplicatedStorage")

local CoreClient     = ReplicatedStorage:WaitForChild("CoreClient")
local PreviewBuilder = require(CoreClient:WaitForChild("PreviewBuilder"))
local KameraFokus    = require(CoreClient:WaitForChild("KameraFokus"))

local player = Players.LocalPlayer
local Preview3D = {}
Preview3D.VERSI = "v3.5"

-- true  → preview animasi memakai avatar pemain (jika R15)
-- false → selalu memakai karakter blocky abu-abu seperti sebelumnya
local PAKAI_AVATAR_PEMAIN = true

-- Ubah ke true untuk melihat log diagnostik (pivot, warna, dsb.)
local DEBUG = false

local function logDebug(...)
	if DEBUG then print(...) end
end

local viewport, karakterAktif = nil, nil
local inputBeganConn, inputChangedConn, inputEndedConn, autoConn = nil, nil, nil, nil
local generation = 0
local rotasiY = 0
local sedangDrag = false
local dragStartX = 0
local rotasiAwalDrag = 0
local autoRotateAktif = true
local modeAnimasiAktif = false
local lastFrame = os.clock()

local AUTO_SPEED = 0.4
local ROTASI_HADAP_KAMERA = math.pi
local IDLE_R15_DEFAULT = 507766388
local FOV_ITEM = 102      -- sama dengan HoverPreview; turunkan jika terlalu "lebar"
local FOV_ANIMASI = 65
local BATAS_TUNGGU_TEMPLATE = 10 -- detik

-- ============================================================================
-- 🎨 PALET WARNA BLOCKY
-- ============================================================================
local PALET = {
	abu    = Color3.fromRGB(200, 200, 200),
	oranye = Color3.fromRGB(255, 165, 0),
	hijau  = Color3.fromRGB(50, 180, 50),
	merah  = Color3.fromRGB(200, 50, 50),
	biru   = Color3.fromRGB(50, 100, 200),
	kuning = Color3.fromRGB(255, 220, 50),
	ungu   = Color3.fromRGB(150, 80, 200),
	pink   = Color3.fromRGB(255, 105, 180),
	teal   = Color3.fromRGB(0, 150, 150),
	navy   = Color3.fromRGB(60, 90, 140),
}

local DAFTAR_WARNA_TORSO = {
	PALET.oranye, PALET.hijau, PALET.merah, PALET.biru, PALET.kuning,
	PALET.ungu, PALET.pink, PALET.teal, PALET.navy,
}
local WARNA_ANGGOTA = PALET.abu
local warnaCacheItem = {}

local function warnaUntukItem(itemId)
	local kunci = tostring(itemId or "default")
	if not warnaCacheItem[kunci] then
		local idx = math.random(1, #DAFTAR_WARNA_TORSO)
		warnaCacheItem[kunci] = DAFTAR_WARNA_TORSO[idx]
		logDebug(string.format("[Preview3D] Warna blocky item %s → RGB(%d,%d,%d)",
			kunci,
			math.floor(warnaCacheItem[kunci].R * 255),
			math.floor(warnaCacheItem[kunci].G * 255),
			math.floor(warnaCacheItem[kunci].B * 255)))
	end
	return warnaCacheItem[kunci]
end

local function setWarnaDesc(desc, warnaTorso)
	if not desc then return end
	desc.HeadColor     = WARNA_ANGGOTA
	desc.LeftArmColor  = WARNA_ANGGOTA
	desc.RightArmColor = WARNA_ANGGOTA
	desc.LeftLegColor  = WARNA_ANGGOTA
	desc.RightLegColor = WARNA_ANGGOTA
	desc.TorsoColor    = warnaTorso or PALET.abu
end

local PETA_WARNA_PART = {
	Torso = "torso", UpperTorso = "torso", LowerTorso = "torso",
	Head = "anggota",
	LeftArm = "anggota", RightArm = "anggota",
	LeftUpperArm = "anggota", LeftLowerArm = "anggota", LeftHand = "anggota",
	RightUpperArm = "anggota", RightLowerArm = "anggota", RightHand = "anggota",
	LeftLeg = "anggota", RightLeg = "anggota",
	LeftUpperLeg = "anggota", LeftLowerLeg = "anggota", LeftFoot = "anggota",
	RightUpperLeg = "anggota", RightLowerLeg = "anggota", RightFoot = "anggota",
}

local function forceWarnaBlocky(model, warnaTorso)
	if not model then return end
	warnaTorso = warnaTorso or PALET.abu
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			local jenis = PETA_WARNA_PART[d.Name]
			if jenis == "torso" then
				d.Color = warnaTorso
			elseif jenis == "anggota" then
				d.Color = WARNA_ANGGOTA
			end
		end
	end
end

function Preview3D.resetWarnaCache()
	warnaCacheItem = {}
	logDebug("[Preview3D] Cache warna direset")
end

-- ============================================================================
-- HELPER
-- ============================================================================
local blockyTemplate = nil
local sedangBuatTemplate = false

local function setArchivable(i, v)
	i.Archivable = v
	for _, c in ipairs(i:GetDescendants()) do c.Archivable = v end
end

-- Persiapan fisika klon di dalam WorldModel.
--  • blocky     : semua part dilepas dari anchor (agar sendi bisa bergerak),
--                 hanya root yang di-anchor.
--  • non-blocky : hanya root yang di-anchor (sama seperti HoverPreview).
-- Dipanggil sebelum DAN sesudah PreviewBuilder.bangun, karena ApplyDescription
-- bisa membuat part baru.
local function siapkanFisika(clone, blocky)
	if not clone then return end
	if blocky then
		for _, p in ipairs(clone:GetDescendants()) do
			if p:IsA("BasePart") then
				pcall(function()
					p.Anchored = false
					p.Massless = true
					p.CanCollide = false
				end)
			end
		end
	end
	local root = clone.PrimaryPart or clone:FindFirstChild("HumanoidRootPart")
	if root then
		pcall(function() root.Anchored = true end)
	end
end

-- ============================================================================
-- BLOCKY TEMPLATE R15
-- ============================================================================
local function bersihkanModelTemplate(model)
	for _, c in ipairs(model:GetChildren()) do
		if c:IsA("Accessory") or c:IsA("Shirt") or c:IsA("Pants") or c:IsA("ShirtGraphic") then
			c:Destroy()
		elseif c:IsA("Script") or c:IsA("LocalScript") then
			c:Destroy()
		end
	end
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("Script") or d:IsA("LocalScript") then
			d:Destroy()
		elseif d:IsA("BasePart") then
			d.Material = Enum.Material.SmoothPlastic
			if d.Name == "HumanoidRootPart" then
				-- Root harus tetap tak terlihat (penyebab "kotak abu")
				d.Transparency = 1
				d.CanCollide = false
				d.Massless = true
				for _, anak in ipairs(d:GetChildren()) do
					if anak:IsA("Decal") or anak:IsA("Texture") or anak:IsA("SpecialMesh") then
						anak:Destroy()
					end
				end
			else
				d.Transparency = 0
			end
		elseif d:IsA("Decal") then
			d.Transparency = 0
		elseif d:IsA("Highlight") then
			d:Destroy()
		end
	end
end

local function kosongkanAksesoriDesc(desc, termasukFace)
	pcall(function()
		desc.HatAccessory = ""; desc.HairAccessory = ""; desc.FaceAccessory = ""
		desc.NeckAccessory = ""; desc.ShouldersAccessory = ""; desc.FrontAccessory = ""
		desc.BackAccessory = ""; desc.WaistAccessory = ""
		desc.EyebrowAccessory = ""; desc.EyelashAccessory = ""
		desc.Shirt = 0; desc.Pants = 0; desc.GraphicTShirt = 0
		if termasukFace then desc.Face = 0 end
	end)
end

local function buatBlockyTemplateSekali()
	if blockyTemplate then return blockyTemplate end

	-- Race fix: kalau template sedang dibuat pemanggil lain, tunggu (ada batas).
	if sedangBuatTemplate then
		local tenggat = os.clock() + BATAS_TUNGGU_TEMPLATE
		while sedangBuatTemplate and os.clock() < tenggat do
			task.wait(0.05)
		end
		return blockyTemplate
	end

	sedangBuatTemplate = true

	local candidates = {
		{
			nama = "empty-desc",
			fn = function()
				local desc = Instance.new("HumanoidDescription")
				setWarnaDesc(desc)
				return Players:CreateHumanoidModelFromDescriptionAsync(desc, Enum.HumanoidRigType.R15)
			end,
		},
		{
			nama = "roblox-user-1",
			fn = function()
				local ok, desc = pcall(function()
					return Players:GetHumanoidDescriptionFromUserIdAsync(1)
				end)
				if not ok or not desc then return nil end
				kosongkanAksesoriDesc(desc, true)
				return Players:CreateHumanoidModelFromDescriptionAsync(desc, Enum.HumanoidRigType.R15)
			end,
		},
		{
			nama = "player-desc",
			fn = function()
				local ch = player.Character
				local hum = ch and ch:FindFirstChildOfClass("Humanoid")
				local desc = hum and hum:GetAppliedDescription()
				if not desc then return nil end
				kosongkanAksesoriDesc(desc, false)
				return Players:CreateHumanoidModelFromDescriptionAsync(desc, Enum.HumanoidRigType.R15)
			end,
		},
	}

	local model, namaPendekatan
	for _, c in ipairs(candidates) do
		local ok, hasil = pcall(c.fn)
		if ok and hasil then
			if hasil:FindFirstChild("UpperTorso") ~= nil then
				model = hasil
				namaPendekatan = c.nama
				print("[Preview3D] ✓ Blocky R15 via approach:", c.nama)
				break
			else
				print("[Preview3D] ✗ Approach", c.nama, "menghasilkan R6, coba berikutnya")
				hasil:Destroy()
			end
		elseif not ok then
			print("[Preview3D] ✗ Approach", c.nama, "error:", tostring(hasil))
		end
	end

	if not model then
		sedangBuatTemplate = false
		warn("[Preview3D] ❌ SEMUA approach gagal membuat R15")
		return nil
	end

	bersihkanModelTemplate(model)
	forceWarnaBlocky(model, PALET.abu)
	setArchivable(model, true)

	blockyTemplate = model
	sedangBuatTemplate = false
	logDebug("[Preview3D] Blocky template di-cache via:", namaPendekatan)
	return blockyTemplate
end

local function buatKarakterBlocky()
	local tmpl = buatBlockyTemplateSekali()
	if not tmpl then
		warn("[Preview3D] Template blocky nil")
		return nil
	end
	local clone = tmpl:Clone()
	for _, d in ipairs(clone:GetDescendants()) do
		if d:IsA("Script") or d:IsA("LocalScript") then d:Destroy() end
	end
	return clone
end

-- ============================================================================
-- VIEWPORT + LIGHTING
-- ============================================================================
local function buatViewportFrame()
	local vf = Instance.new("ViewportFrame")
	vf.Name = "Preview3DSeeItems"
	vf.BackgroundTransparency = 1
	vf.BorderSizePixel = 0
	vf.Active = true
	vf.Ambient = Color3.fromRGB(255, 255, 255)
	vf.LightColor = Color3.fromRGB(255, 255, 255)
	vf.LightDirection = Vector3.new(-1, -1, -1)
	vf.ZIndex = 5
	vf.Visible = false
	vf.Size = UDim2.new(1, 0, 1, 0)
	vf.Position = UDim2.new(0, 0, 0, 0)

	local wm = Instance.new("WorldModel")
	wm.Name = "WadahKarakter"
	wm.Parent = vf

	local cam = Instance.new("Camera")
	cam.CameraType = Enum.CameraType.Scriptable
	cam.FieldOfView = FOV_ITEM
	cam.Parent = vf
	vf.CurrentCamera = cam

	return vf
end

local function setupLightingAnimasi(vf)
	if not vf then return end
	-- Cahaya dari DEPAN (kamera di +Z, karakter menghadap kamera)
	vf.LightDirection = Vector3.new(-0.3, -0.4, -1)
	vf.Ambient = Color3.fromRGB(230, 230, 230)
	vf.LightColor = Color3.fromRGB(255, 245, 230)
end

local function setupLightingItem(vf)
	if not vf then return end
	vf.LightDirection = Vector3.new(-1, -1, -1)
	vf.Ambient = Color3.fromRGB(255, 255, 255)
	vf.LightColor = Color3.fromRGB(255, 255, 255)
end

-- ============================================================================
-- REPOSISI: DUA MODE
-- ============================================================================
-- BLOCKY: kaki di Y=0 (setupKameraAnimasi memakai tinggi karakter)
local function reposisiDenganFeetDiOrigin(clone, rot)
	if not clone then return 0 end
	clone:PivotTo(CFrame.new(0, 0, 0) * CFrame.Angles(0, rot or 0, 0))
	local cf, size = clone:GetBoundingBox()
	local feetY = cf.Position.Y - size.Y / 2
	if feetY < 0 then
		local pivot = clone:GetPivot()
		local newPos = pivot.Position + Vector3.new(0, -feetY, 0)
		clone:PivotTo(CFrame.new(newPos) * (pivot - pivot.Position))
	end
	return size.Y
end

-- NON-BLOCKY: pivot di origin saja (KameraFokus mengasumsikan ini,
-- sama seperti HoverPreview)
local function reposisiKeOrigin(clone, rot)
	if not clone then return 0 end
	clone:PivotTo(CFrame.new(0, 0, 0) * CFrame.Angles(0, rot or 0, 0))
	local _, size = clone:GetBoundingBox()
	return size.Y
end

-- ============================================================================
-- KAMERA
-- ============================================================================
local function setupKameraAnimasi(cam, tinggiKarakter)
	if not cam or not tinggiKarakter or tinggiKarakter <= 0 then return end
	local jarak = tinggiKarakter * 1.15
	local centerY = tinggiKarakter / 2
	cam.CFrame = CFrame.lookAt(
		Vector3.new(0, centerY - tinggiKarakter * 0.08, jarak),
		Vector3.new(0, centerY, 0)
	)
	cam.FieldOfView = FOV_ANIMASI
end

local function setupKameraItem(cam, itemKamera)
	if not cam then return end
	cam.FieldOfView = FOV_ITEM -- reset eksplisit; KameraFokus boleh menimpa
	cam.CFrame = CFrame.lookAt(Vector3.new(0, 5, 15), Vector3.new(0, 0, 0))
	local ok, err = pcall(function() KameraFokus.setup(cam, itemKamera) end)
	if not ok then
		warn("[Preview3D] KameraFokus error item " .. tostring(itemKamera and itemKamera.Id) .. ": " .. tostring(err))
	end
end

-- ============================================================================
-- ANIMASI
-- ============================================================================
local function muatAnimasiDenganVerifikasi(humanoid, daftar, token)
	if not humanoid or not daftar or #daftar == 0 then return nil end
	local animator = humanoid:FindFirstChildOfClass("Animator")
	if not animator then
		animator = Instance.new("Animator")
		animator.Parent = humanoid
	end
	task.wait(0.1)
	if token and token ~= generation then return nil end

	for _, idAnimasi in ipairs(daftar) do
		if token and token ~= generation then return nil end
		local id = tonumber(string.match(tostring(idAnimasi), "%d+"))
		if id then
			local animObj = Instance.new("Animation")
			animObj.AnimationId = "rbxassetid://" .. id
			local ok, track = pcall(function()
				return animator:LoadAnimation(animObj)
			end)
			if ok and track then
				for _, t in ipairs(animator:GetPlayingAnimationTracks()) do
					if t ~= track then pcall(function() t:Stop() end) end
				end
				track.Looped = true
				track.Priority = Enum.AnimationPriority.Action
				track:Play()
				local tenggat = os.clock() + 2
				while track.Length == 0 and os.clock() < tenggat do
					if token and token ~= generation then
						pcall(function() track:Stop(); track:Destroy() end)
						animObj:Destroy()
						return nil
					end
					task.wait(0.05)
				end
				if track.Length > 0 and track.IsPlaying then
					logDebug("[Preview3D] ✓ Animasi:", id, "| length:", track.Length)
					animObj:Destroy()
					return track
				else
					warn("[Preview3D] ✗ Animasi gagal:", id)
					pcall(function() track:Stop(); track:Destroy() end)
				end
			end
			animObj:Destroy()
		end
	end
	return nil
end

local function ambilIdleAsli()
	local ch = player.Character
	if not ch then return IDLE_R15_DEFAULT end
	local animate = ch:FindFirstChild("Animate")
	local idle = animate and animate:FindFirstChild("idle")
	local anim = idle and (idle:FindFirstChild("Animation1") or idle:FindFirstChildOfClass("Animation"))
	local id = anim and tonumber(string.match(tostring(anim.AnimationId), "%d+"))
	return id or IDLE_R15_DEFAULT
end

local function suntikIdle(humanoid, idAnimasi)
	if not humanoid or not humanoid.Parent then return end
	local animator = humanoid:FindFirstChildOfClass("Animator")
	if not animator then
		animator = Instance.new("Animator")
		animator.Parent = humanoid
	end
	local id = tonumber(string.match(tostring(idAnimasi), "%d+"))
	if not id then return end
	local animObj = Instance.new("Animation")
	animObj.AnimationId = "rbxassetid://" .. id
	local ok, track = pcall(function() return animator:LoadAnimation(animObj) end)
	if ok and track then
		track.Looped = true
		track.Priority = Enum.AnimationPriority.Idle
		track:Play()
	end
end

-- ============================================================================
-- INPUT & AUTO-ROTATE
-- ============================================================================
local function pasangInput(vf)
	if inputBeganConn then inputBeganConn:Disconnect() end
	if inputChangedConn then inputChangedConn:Disconnect() end
	if inputEndedConn then inputEndedConn:Disconnect() end

	-- CATATAN: sengaja TIDAK memeriksa `processed`. vf.Active = true membuat
	-- klik di atas viewport selalu ditandai sudah diproses oleh UI, sehingga
	-- drag tidak akan pernah mulai. Area viewport diperiksa manual di bawah.
	inputBeganConn = UserInputService.InputBegan:Connect(function(input)
		if not vf.Visible then return end
		if input.UserInputType ~= Enum.UserInputType.MouseButton1
			and input.UserInputType ~= Enum.UserInputType.Touch then return end
		local pos = input.Position
		local aPos = vf.AbsolutePosition
		local aSize = vf.AbsoluteSize
		if aSize.X <= 0 or aSize.Y <= 0 then return end
		if pos.X >= aPos.X and pos.X <= aPos.X + aSize.X
			and pos.Y >= aPos.Y and pos.Y <= aPos.Y + aSize.Y then
			sedangDrag = true
			dragStartX = pos.X
			rotasiAwalDrag = rotasiY
		end
	end)

	inputChangedConn = UserInputService.InputChanged:Connect(function(input)
		if not sedangDrag then return end
		if input.UserInputType ~= Enum.UserInputType.MouseMovement
			and input.UserInputType ~= Enum.UserInputType.Touch then return end
		local dx = input.Position.X - dragStartX
		rotasiY = rotasiAwalDrag + dx * 0.015
		if karakterAktif and karakterAktif.PrimaryPart then
			pcall(function()
				local pivot = karakterAktif:GetPivot()
				karakterAktif:PivotTo(CFrame.new(pivot.Position) * CFrame.Angles(0, rotasiY, 0))
			end)
		end
	end)

	inputEndedConn = UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch then
			if not sedangDrag then return end
			sedangDrag = false
			if not modeAnimasiAktif then
				task.delay(2.5, function()
					if not sedangDrag and viewport and viewport.Visible then
						autoRotateAktif = true
					end
				end)
			end
		end
	end)
end

local function mulaiAutoRotate()
	if autoConn then return end
	autoConn = RunService.RenderStepped:Connect(function()
		if not viewport or not karakterAktif or sedangDrag or not autoRotateAktif then
			lastFrame = os.clock()
			return
		end
		local dt = os.clock() - lastFrame
		lastFrame = os.clock()
		rotasiY = rotasiY + AUTO_SPEED * dt
		if karakterAktif.PrimaryPart then
			pcall(function()
				local pivot = karakterAktif:GetPivot()
				karakterAktif:PivotTo(CFrame.new(pivot.Position) * CFrame.Angles(0, rotasiY, 0))
			end)
		end
	end)
end

local function hapusKarakter()
	if karakterAktif then
		if karakterAktif.Parent then karakterAktif:Destroy() end
		karakterAktif = nil
	end
end

-- ============================================================================
-- PUBLIK
-- ============================================================================
function Preview3D.inisialisasi(panelKanan)
	if not panelKanan then return end
	if viewport and viewport.Parent then return end
	viewport = buatViewportFrame()
	viewport.Parent = panelKanan
	pasangInput(viewport)
	mulaiAutoRotate()
end

function Preview3D.tampilkan(item, kategori, subId, opsi)
	opsi = opsi or {}
	if not viewport then return false end

	generation = generation + 1
	local token = generation

	hapusKarakter()
	viewport.Visible = false
	sedangDrag = false

	local pakaiBlocky = (item.Aset == "EmoteAnimation")
		or (item.Tipe == "Bundle" and (kategori == "Kotak_Animations" or kategori == "Animations"))
		or opsi.pakaiBlocky == true

	modeAnimasiAktif = pakaiBlocky

	-- Sumber model untuk mode animasi: avatar pemain (R15) atau template blocky.
	local pakaiAvatar = false
	if pakaiBlocky and PAKAI_AVATAR_PEMAIN and opsi.paksaBlocky ~= true then
		local chAvatar = player.Character
		local humAvatar = chAvatar and chAvatar:FindFirstChildOfClass("Humanoid")
		if humAvatar and humAvatar.RigType == Enum.HumanoidRigType.R15
			and (chAvatar.PrimaryPart or chAvatar:FindFirstChild("HumanoidRootPart")) then
			pakaiAvatar = true
		else
			logDebug("[Preview3D] Avatar bukan R15 / belum siap → pakai blocky")
		end
	end

	-- ---- Buat klon ----------------------------------------------------------
	local clone
	if pakaiBlocky and not pakaiAvatar then
		clone = buatKarakterBlocky() -- bisa menunggu template (yield)
	else
		local ch = player.Character
		if not ch then return false end
		local a = ch.Archivable
		setArchivable(ch, true)
		local ok, h = pcall(function() return ch:Clone() end)
		setArchivable(ch, a)
		if not (ok and h) then return false end
		clone = h
	end
	if not clone then return false end
	if token ~= generation then clone:Destroy(); return false end

	for _, c in ipairs(clone:GetChildren()) do
		if (c:IsA("Script") or c:IsA("LocalScript")) and c.Name ~= "Animate" then
			c:Destroy()
		elseif pakaiAvatar and (c:IsA("Tool") or c:IsA("ForceField")) then
			c:Destroy() -- alat yang sedang dipegang tidak relevan untuk animasi
		end
	end
	local animate = clone:FindFirstChild("Animate")
	if animate then pcall(function() animate.Disabled = true end) end

	local humanoid = clone:FindFirstChildOfClass("Humanoid")
	if not humanoid then clone:Destroy(); return false end
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None

	-- ---- Masukkan ke WorldModel, parkir jauh sampai siap ---------------------
	local wadah = viewport:FindFirstChild("WadahKarakter")
	if not wadah then clone:Destroy(); return false end

	siapkanFisika(clone, pakaiBlocky)
	clone.Parent = wadah

	if token ~= generation then clone:Destroy(); return false end

	-- ---- Pasang item ---------------------------------------------------------
	local okApply, hasilBuild = pcall(function()
		return PreviewBuilder.bangun(clone, humanoid, item, kategori, subId)
	end)
	if token ~= generation then clone:Destroy(); return false end

	if not okApply then
		warn("[Preview3D] Apply gagal:", item.Nama, "-", tostring(hasilBuild))
		hasilBuild = nil
	end

	-- Build gagal (error ATAU ok=false) pada mode non-blocky → jangan tampilkan
	-- klon polos yang menyesatkan.
	if not pakaiBlocky then
		local gagal = (not okApply)
			or (type(hasilBuild) == "table" and hasilBuild.ok == false)
		if gagal then
			clone:Destroy()
			return false
		end
	end

	-- ApplyDescription bisa membuat part baru → siapkan fisika ulang
	siapkanFisika(clone, pakaiBlocky)

	if pakaiBlocky and not pakaiAvatar then
		forceWarnaBlocky(clone, warnaUntukItem(item.Id))
	end

	local daftarAnim = (type(hasilBuild) == "table") and hasilBuild.animasi or nil
	if type(daftarAnim) == "number" then daftarAnim = { daftarAnim } end

	-- ---- Lighting, rotasi, posisi -------------------------------------------
	if pakaiBlocky then
		setupLightingAnimasi(viewport)
		rotasiY = ROTASI_HADAP_KAMERA
		autoRotateAktif = false
	else
		setupLightingItem(viewport)
		rotasiY = 0
		autoRotateAktif = true
	end

	local tinggiKarakter
	if pakaiBlocky then
		tinggiKarakter = reposisiDenganFeetDiOrigin(clone, rotasiY)
	else
		tinggiKarakter = reposisiKeOrigin(clone, rotasiY)
	end

	pcall(function()
		for _, d in ipairs(clone:GetDescendants()) do
			if d:IsA("BasePart") or d:IsA("Decal") then d.LocalTransparencyModifier = 0 end
		end
	end)

	-- ---- Kamera --------------------------------------------------------------
	local cam = viewport.CurrentCamera
	if cam then
		if pakaiBlocky then
			setupKameraAnimasi(cam, tinggiKarakter)
		else
			local kameraItem = item
			if type(hasilBuild) == "table" and hasilBuild.tipeId then
				kameraItem = table.clone(item)
				kameraItem.AssetTypeId = hasilBuild.tipeId
			end
			setupKameraItem(cam, kameraItem) -- bisa yield (GetProductInfo pertama kali)
			if token ~= generation then
				clone:Destroy()
				return false
			end
		end
		if DEBUG and clone.PrimaryPart then
			local pivot = clone:GetPivot()
			local bbCF, bbSize = clone:GetBoundingBox()
			print(string.format("[Preview3D] DEBUG — Pivot:(%.2f,%.2f,%.2f) | BB center Y:%.2f | size Y:%.2f | Cam Y:%.2f | FOV:%d",
				pivot.Position.X, pivot.Position.Y, pivot.Position.Z,
				bbCF.Position.Y, bbSize.Y, cam.CFrame.Position.Y, cam.FieldOfView))
		end
	end

	viewport.Visible = true
	karakterAktif = clone

	-- ---- Animasi -------------------------------------------------------------
	local idFallback = pakaiBlocky and IDLE_R15_DEFAULT or ambilIdleAsli()

	if type(daftarAnim) == "table" and #daftarAnim > 0 then
		task.spawn(function()
			local track = muatAnimasiDenganVerifikasi(humanoid, daftarAnim, token)
			if token ~= generation then return end
			if not track then
				warn("[Preview3D] Animasi gagal, fallback idle")
				suntikIdle(humanoid, idFallback)
			end
		end)
	else
		suntikIdle(humanoid, idFallback)
	end

	logDebug("[Preview3D] Aktif:", item.Nama, "| modeAnimasi:", pakaiBlocky, "| avatar:", pakaiAvatar, "| tinggi:", tinggiKarakter)
	return true
end

function Preview3D.sembunyikan()
	generation = generation + 1
	sedangDrag = false
	if viewport then viewport.Visible = false end
	hapusKarakter()
end

function Preview3D.sedangAktif()
	return viewport ~= nil and viewport.Visible == true and karakterAktif ~= nil
end

function Preview3D.resetRotasi()
	rotasiY = modeAnimasiAktif and ROTASI_HADAP_KAMERA or 0
	autoRotateAktif = not modeAnimasiAktif
	if karakterAktif and karakterAktif.PrimaryPart then
		pcall(function()
			local pivot = karakterAktif:GetPivot()
			karakterAktif:PivotTo(CFrame.new(pivot.Position) * CFrame.Angles(0, rotasiY, 0))
		end)
	end
end

function Preview3D.bersihkan()
	generation = generation + 1
	sedangDrag = false
	if autoConn then autoConn:Disconnect(); autoConn = nil end
	if inputBeganConn then inputBeganConn:Disconnect(); inputBeganConn = nil end
	if inputChangedConn then inputChangedConn:Disconnect(); inputChangedConn = nil end
	if inputEndedConn then inputEndedConn:Disconnect(); inputEndedConn = nil end
	hapusKarakter()
	if viewport then viewport:Destroy(); viewport = nil end
	if blockyTemplate then
		pcall(function() blockyTemplate:Destroy() end)
		blockyTemplate = nil
	end
end

return Preview3D