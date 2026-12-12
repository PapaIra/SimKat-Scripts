-- =============================================================================
-- 🎬 HOVER PREVIEW — ORKESTRATOR VIEWPORTFRAME (Fase B v8 FINAL)
--    ModuleScript di ReplicatedStorage.CoreClient
-- =============================================================================

local Players    = game:GetService("Players")
local RunService = game:GetService("RunService")

local PreviewBuilder = require(script.Parent:WaitForChild("PreviewBuilder"))
local KameraFokus    = require(script.Parent:WaitForChild("KameraFokus"))

local HoverPreview = {}
HoverPreview.VERSI = "v2.2-fokus-tipe-aset"

local player = Players.LocalPlayer

local viewport      = nil
local kartuAktif    = nil
local karakterAktif = nil
local renderConn    = nil
local generation    = 0   
local sedangDialog  = false -- 🆕 Penanda anti-race dialog

local ID_IDLE_BAWAAN = 507766388
local TINGGI_PARKIR = -400

-- =============================================================================
-- HELPER
-- =============================================================================
local function dapatkanScreenGui(kartu)
	return kartu and kartu:FindFirstAncestorOfClass("ScreenGui")
end

local function buatViewportFrame()
	local vf = Instance.new("ViewportFrame")
	vf.Name = "PreviewHover"
	vf.BackgroundTransparency = 1
	vf.BorderSizePixel = 0
	vf.Active = false
	vf.Ambient = Color3.fromRGB(255, 255, 255)
	vf.LightColor = Color3.fromRGB(255, 255, 255)
	vf.LightDirection = Vector3.new(-1, -1, -1)
	vf.ZIndex = 1000
	vf.Visible = false

	local wm = Instance.new("WorldModel")
	wm.Name = "WadahKarakter"
	wm.Parent = vf

	local cam = Instance.new("Camera")
	cam.CameraType = Enum.CameraType.Scriptable
	cam.FieldOfView = 102
	cam.Parent = vf
	vf.CurrentCamera = cam

	return vf
end

local function setArchivable(instance, nilai)
	instance.Archivable = nilai
	for _, anak in ipairs(instance:GetDescendants()) do
		anak.Archivable = nilai
	end
end

local function suntikAnimasi(humanoid, idAnimasi)
	if not humanoid then return end
	local animator = humanoid:FindFirstChildOfClass("Animator")
	if not animator then
		animator = Instance.new("Animator")
		animator.Parent = humanoid
	end
	for _, track in ipairs(animator:GetPlayingAnimationTracks()) do
		track:Stop()
	end
	local idAngka = tonumber(string.match(tostring(idAnimasi), "%d+"))
	if not idAngka then return end
	local objekAnim = Instance.new("Animation")
	objekAnim.AnimationId = "rbxassetid://" .. idAngka
	local sukses, track = pcall(function()
		return animator:LoadAnimation(objekAnim)
	end)
	if sukses and track then
		track.Looped = true
		track.Priority = Enum.AnimationPriority.Action
		track:Play()
		return track
	end
	return nil
end

local function putarAnimasiPertamaYangJalan(humanoid, daftar)
	for _, id in ipairs(daftar) do
		local track = suntikAnimasi(humanoid, id)
		if track then
			local tenggat = os.clock() + 0.6
			while track.Length == 0 and os.clock() < tenggat do
				task.wait(0.05)
			end
			if track.Length > 0 then
				return track
			end
			pcall(function() track:Stop() end)
			pcall(function() track:Destroy() end)
		end
	end
	return nil
end

local function ambilIdIdleAsli()
	local char = player.Character
	if not char then return ID_IDLE_BAWAAN end
	local animate = char:FindFirstChild("Animate")
	if not animate then return ID_IDLE_BAWAAN end
	local idle = animate:FindFirstChild("idle")
	if not idle then return ID_IDLE_BAWAAN end
	local anim = idle:FindFirstChild("Animation1") or idle:FindFirstChildOfClass("Animation")
	if not anim then return ID_IDLE_BAWAAN end
	local id = tonumber(string.match(tostring(anim.AnimationId), "%d+"))
	return id or ID_IDLE_BAWAAN
end

local function hapusKarakterLama()
	if karakterAktif then
		if karakterAktif.Parent then
			karakterAktif:Destroy()
		end
		karakterAktif = nil
	end
end

local function bersihkanWadah()
	local wadah = viewport and viewport:FindFirstChild("WadahKarakter")
	if not wadah then return end
	for _, anak in ipairs(wadah:GetChildren()) do
		if anak:IsA("Model") or anak:IsA("BasePart") then
			anak:Destroy()
		end
	end
end

local function sinkronkanBentuk(kg)
	if not (viewport and kg) then return end
	if viewport.BackgroundColor3 ~= kg.BackgroundColor3 then
		viewport.BackgroundColor3 = kg.BackgroundColor3
	end
	if viewport.BackgroundTransparency ~= kg.BackgroundTransparency then
		viewport.BackgroundTransparency = kg.BackgroundTransparency
	end
	local sudutAsli = kg:FindFirstChildOfClass("UICorner")
	local sudutKita = viewport:FindFirstChildOfClass("UICorner")
	if sudutAsli then
		if not sudutKita then
			sudutKita = Instance.new("UICorner")
			sudutKita.Parent = viewport
		end
		if sudutKita.CornerRadius ~= sudutAsli.CornerRadius then
			sudutKita.CornerRadius = sudutAsli.CornerRadius
		end
	elseif sudutKita then
		sudutKita:Destroy()
	end
	local strokeAsli = kg:FindFirstChildOfClass("UIStroke")
	local strokeKita = viewport:FindFirstChildOfClass("UIStroke")
	if strokeAsli then
		if not strokeKita then
			strokeKita = Instance.new("UIStroke")
			strokeKita.Parent = viewport
		end
		strokeKita.Color = strokeAsli.Color
		strokeKita.Thickness = strokeAsli.Thickness
		strokeKita.Transparency = strokeAsli.Transparency
		strokeKita.ApplyStrokeMode = strokeAsli.ApplyStrokeMode
	elseif strokeKita then
		strokeKita:Destroy()
	end
end

local kgCache = nil

local function terapkanPosisi()
	if not viewport then return end
	if not kartuAktif or not kartuAktif.Parent then
		viewport.Visible = false
		kgCache = nil
		return
	end
	if not kgCache or not kgCache.Parent then
		kgCache = kartuAktif:FindFirstChild("KotakGambar", true)
	end
	local kg = kgCache
	if not kg then return end
	local lebar = math.ceil(kg.AbsoluteSize.X)
	local tinggi = math.ceil(kg.AbsoluteSize.Y)
	if lebar <= 0 or tinggi <= 0 then return end
	if viewport.Parent ~= kg then
		viewport.Parent = kg
		viewport.Position = UDim2.fromScale(0, 0)
		sinkronkanBentuk(kg)
	end
	local ukuranBaru = UDim2.fromOffset(lebar, tinggi)
	if viewport.Size ~= ukuranBaru then
		viewport.Size = ukuranBaru
	end
end

local function mulaiRenderUpdater()
	if not renderConn then
		renderConn = RunService.RenderStepped:Connect(terapkanPosisi)
	end
end

-- =============================================================================
-- BANGUN KARAKTER
-- =============================================================================
local function bangunKarakter(token, item, kategori, subId)

	if sedangDialog then return false end -- 🆕 Blokir kalau dialog aktif

	local karakterAsli = player.Character
	if not karakterAsli then return false end

	local archivableAsli = karakterAsli.Archivable
	setArchivable(karakterAsli, true)
	local sukses, clone = pcall(function() return karakterAsli:Clone() end)
	setArchivable(karakterAsli, archivableAsli)
	if not (sukses and clone) then return false end

	if token ~= generation then
		clone:Destroy()
		return false
	end

	for _, child in ipairs(clone:GetChildren()) do
		if child:IsA("Script") or child:IsA("LocalScript") then
			if child.Name ~= "Animate" then
				child:Destroy()
			end
		end
	end

	local animate = clone:FindFirstChild("Animate")
	if animate and animate:IsA("BaseScript") then
		pcall(function() animate.Disabled = true end)
	end

	local humanoid = clone:FindFirstChildOfClass("Humanoid")
	if not humanoid then clone:Destroy(); return false end
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None

	if clone.PrimaryPart then
		pcall(function()
			clone:PivotTo(CFrame.new(Vector3.new(0, 0, 0)))
			clone.PrimaryPart.Anchored = true
		end)
	end

	local wadah = viewport and viewport:FindFirstChild("WadahKarakter")
	if not wadah then
		clone:Destroy()
		return false
	end

	clone.Parent = wadah

	pcall(function()
		clone:PivotTo(CFrame.new(Vector3.new(0, TINGGI_PARKIR, 0)))
	end)

	-- 🆕 Cek lagi sebelum ApplyDescription (jika user cepat klik Dialog)
	if sedangDialog or token ~= generation then
		if clone.Parent then clone:Destroy() end
		return false
	end

	-- Apply item. Hasilnya tabel: { ok, jenis, animasi, tipeId }
	local okApply, hasilBuild = pcall(function()
		return PreviewBuilder.bangun(clone, humanoid, item, kategori, subId)
	end)

	if token ~= generation then
		if clone.Parent then clone:Destroy() end
		return false
	end

	if not okApply then
		print("[HoverPreview] Apply gagal:", item.Nama, "-", tostring(hasilBuild))
		hasilBuild = nil
	end

	-- Fokus kamera: murni berdasar tipe aset (dari PreviewBuilder: hasilBuild.tipeId)
	local itemKamera = item
	if type(hasilBuild) == "table" and hasilBuild.tipeId then
		itemKamera = table.clone(item)
		itemKamera.AssetTypeId = hasilBuild.tipeId
	end
	local cam = viewport and viewport.CurrentCamera
	if cam then
		local okCam, errCam = pcall(KameraFokus.setup, cam, itemKamera) -- bisa yield
		if not okCam then warn("[HoverPreview] KameraFokus error:", tostring(errCam)) end
	end
	if token ~= generation then
		if clone.Parent then clone:Destroy() end
		return false
	end

	local daftarAnim = (type(hasilBuild) == "table") and hasilBuild.animasi or nil
	if type(daftarAnim) == "number" then daftarAnim = { daftarAnim } end

	local track = nil
	if type(daftarAnim) == "table" and #daftarAnim > 0 then
		track = putarAnimasiPertamaYangJalan(humanoid, daftarAnim)
	end
	if not track then
		suntikAnimasi(humanoid, ambilIdIdleAsli())
	end

	for _, anak in ipairs(wadah:GetChildren()) do
		if (anak:IsA("Model") or anak:IsA("BasePart")) and anak ~= clone then
			anak:Destroy()
		end
	end
	if clone.PrimaryPart then
		pcall(function()
			clone:PivotTo(CFrame.new(Vector3.new(0, 0, 0)))
		end)
	end

	pcall(function()
		for _, d in ipairs(clone:GetDescendants()) do
			if d:IsA("BasePart") or d:IsA("Decal") then
				d.LocalTransparencyModifier = 0
			end
		end
	end)

	if viewport then
		viewport.Visible = true
		local gambarKartu = viewport.Parent and viewport.Parent:FindFirstChild("GambarItem", true)
		if gambarKartu then
			gambarKartu.Visible = false
		end
	end

	if token ~= generation then
		if clone.Parent then clone:Destroy() end
		return false
	end

	karakterAktif = clone
	return true
end

-- =============================================================================
-- PUBLIK: TAMPILKAN
-- =============================================================================
function HoverPreview.tampilkan(kartu, item, kategori, subId, saatGagal)
	if not kartu or not item then return end
	if sedangDialog then return end -- 🆕 Guard utama

	if kartuAktif and kartuAktif ~= kartu then
		generation = generation + 1
	end

	local kotakGambar = kartu:FindFirstChild("KotakGambar", true)
	if not kotakGambar then return end

	local screenGui = dapatkanScreenGui(kartu)
	if not screenGui then return end

	if not viewport or not viewport.Parent then
		viewport = buatViewportFrame()
	end
	if viewport.Parent ~= kotakGambar then
		viewport.Parent = kotakGambar
	end

	viewport.Position = UDim2.fromScale(0, 0)
	viewport.Size = UDim2.fromOffset(math.ceil(kotakGambar.AbsoluteSize.X), math.ceil(kotakGambar.AbsoluteSize.Y))
	viewport.Visible = (karakterAktif ~= nil)

	if not viewport.Visible then
		local gambarKartu = kotakGambar:FindFirstChild("GambarItem", true)
		if gambarKartu then
			gambarKartu.Visible = true
		end
	end

	kartuAktif = kartu
	terapkanPosisi()

	generation = generation + 1
	local token = generation

	if not kartu.Parent then return end

	kartuAktif = kartu
	mulaiRenderUpdater()

	local berhasil = bangunKarakter(token, item, kategori, subId)
	if not berhasil then
		if token == generation then
			viewport.Visible = false
			kartuAktif = nil
			bersihkanWadah()
			if type(saatGagal) == "function" then pcall(saatGagal) end
		end
		return
	end

	terapkanPosisi()
	task.spawn(function()
		local tenggat = os.clock() + 1.2
		while os.clock() < tenggat do
			if generation ~= token then return end
			terapkanPosisi()
			task.wait(0.08)
		end
	end)

	print("[HoverPreview] Tampil:", item.Nama, "| kategori:", kategori)
end

-- =============================================================================
-- PUBLIK: SEMBUNYIKAN (Hanya bersihkan visual)
-- =============================================================================
function HoverPreview.sembunyikan(kartu)
	if kartuAktif and kartuAktif ~= kartu then return end
	generation = generation + 1
	if viewport then viewport.Visible = false end
	hapusKarakterLama()
	bersihkanWadah()
	kartuAktif = nil
	kgCache = nil
end

-- =============================================================================
-- PUBLIK: MASUK MODE DIALOG (Kunci build)
-- =============================================================================
function HoverPreview.masukModeDialog(kartu)
	HoverPreview.sembunyikan(kartu)
	sedangDialog = true

	-- Jaring pengaman: kalau dialog TIDAK muncul (mis. error), bebaskan hover.
	-- Catatan: DialogPreview.tutup() memanggil resetDialog() saat dialog dibuka,
	-- jadi bila flag sudah false di sini, artinya reset resmi sudah terjadi dan
	-- tidak ada yang perlu dilakukan.
	task.delay(1, function()
		if not sedangDialog then return end

		-- PanelDialogPreview ada di dalam MainGui (bukan langsung di PlayerGui)
		local playerGui = player:FindFirstChild("PlayerGui")
		local panel = playerGui and playerGui:FindFirstChild("PanelDialogPreview", true)

		local dialogAktif = false
		if panel then
			if panel:IsA("ScreenGui") and panel.Enabled then dialogAktif = true end
			if panel:IsA("GuiObject") and panel.Visible then dialogAktif = true end
		end

		if not dialogAktif then
			sedangDialog = false
			print("[HoverPreview] Auto-reset: Dialog gagal muncul, hover diaktifkan kembali.")
		end
	end)
end

function HoverPreview.sembunyikanPaksa()
	sedangDialog = false
	generation = generation + 1
	if viewport then viewport.Visible = false end
	hapusKarakterLama()
	bersihkanWadah()
	kartuAktif = nil
	kgCache = nil
end

function HoverPreview.bersihkan()
	sedangDialog = false
	generation = generation + 1
	hapusKarakterLama()
	if renderConn then
		renderConn:Disconnect()
		renderConn = nil
	end
	if viewport then
		viewport:Destroy()
		viewport = nil
	end
	kartuAktif = nil
end

function HoverPreview.resetDialog()
	sedangDialog = false
end

return HoverPreview