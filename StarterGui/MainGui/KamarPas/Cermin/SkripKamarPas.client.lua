-- =============================================================================
-- 🦾 SKRIP KAMAR PAS — CERMIN AVATAR (r13.1)
--    LocalScript di ViewportFrame (WadahKarakter)
-- =============================================================================
--
--  PERUBAHAN r13
--
--  1. ANIMASI TIDAK LAGI DISUNTIK DUA KALI.
--     Versi lama menyuntik animasi default LALU menyuntik animasi terakhir,
--     sehingga animasi default dimainkan dan langsung dihentikan. Sekarang
--     hanya satu animasi yang dimainkan: yang terakhir dipilih.
--
--  2. DETEKSI MOUSE TIDAK LAGI POLLING TIAP FRAME.
--     Versi lama memakai RunService.RenderStepped untuk membandingkan posisi
--     mouse dengan kotak cermin setiap frame — pekerjaan yang tidak perlu.
--     Sekarang memakai MouseEnter/MouseLeave milik ViewportFrame.
--
--  3. DEBOUNCE MENYUSUL, BUKAN MENJATUHKAN.
--     Versi lama membuang permintaan refresh yang datang terlalu cepat.
--     Akibatnya cermin bisa tertinggal menampilkan keadaan lama. Sekarang
--     permintaan yang tertahan dijalankan sekali lagi setelah jeda.
--
--  4. API USANG DIPERBARUI.
--     tick() → os.clock(), SetPrimaryPartCFrame() → PivotTo().
--
--  5. Archivable DIPULIHKAN ke nilai semula, tidak dipaksa false.
--     Versi lama selalu menyetel false, yang bisa mengubah perilaku karakter
--     pemain kalau sebelumnya memang true.
--
--  6. Tekan-lama untuk reset tidak lagi memakai loop polling 0.1 detik.
--
--  PERUBAHAN r13.1
--
--  1. PETA ANIMASI DARI SERVER DIPAKAI PENUH (kunci FOLDER *dan* JALUR).
--     Versi r13 hanya mengerti kunci folder, dan di dalam folder itu hanya
--     menyentuh anak Animation PERTAMA:
--         local objekAnim = folderGerak:FindFirstChildOfClass("Animation")
--     Akibatnya, untuk folder "idle" yang punya Animation1 DAN Animation2,
--     Animation2 tidak pernah ikut diperbarui — cermin menyimpang dari
--     karakter asli. Sekarang kedua bentuk kunci dihormati:
--         • kunci JALUR  "idle/Animation2" → menulis persis satu objek,
--         • kunci FOLDER "idle"            → menulis SELURUH anak Animation.
--
--  2. ANIMASI CERMIN TIDAK LAGI TERKUNCI PADA NILAI LAMA.
--     Versi r13 mengingat satu ID (idAnimasiTerakhir) lalu memakainya lagi
--     setiap kali cermin disegarkan. Setelah RESET, server sudah memulihkan
--     animasi asli, tetapi cermin tetap memainkan animasi Try yang terakhir.
--     Sekarang urutan sumbernya:
--         ID dari server → folder "Animate" karakter asli
--         → nilai yang diingat → animasi idle bawaan
--     Folder "Animate" karakter adalah keadaan nyata yang sedang tampil, jadi
--     cermin ikut pulih walaupun tidak ada sinyal animasi dari server.
--
--  3. NILAI YANG DIINGAT DIBUANG SAAT RESPAWN.
--     Karakter baru = avatar baru. ID animasi Try dari karakter lama tidak
--     boleh menempel ke cermin karakter baru.
--
--  ============================================================================
--  PERUBAHAN r17 — CERMIN IKUT MENARI SAAT TRY EMOTE
--
--    Diambil dari LogicAnimasi VERSI LAMA yang perilakunya sudah sempurna:
--    di versi lama karakter in-game DAN cermin sama-sama menari.
--
--    Di versi lama itu terjadi OTOMATIS karena animasi paket menulis ID-nya
--    ke folder "Animate" karakter asli (idle/walk/run/...). Dengan begitu
--    ambilIdIdleKarakterAsli() membaca ID Try — bukan idle asli — sehingga
--    cermin ikut memakainya.
--
--    EMOTE TIDAK BISA MEMAKAI JALUR ITU. Emote tidak mengubah folder
--    "Animate" sama sekali (ia hanya memainkan satu track di atas animasi
--    yang sedang berjalan). Jadi ambilIdIdleKarakterAsli() tetap
--    mengembalikan idle ASLI, dan cermin selalu kembali ke idle setiap kali
--    disegarkan.
--
--    Karena itu ditambahkan SATU sumber khusus emote (idEmoteTerakhir) yang
--    diletakkan DI ATAS folder "Animate". Urutan prioritas yang lama TIDAK
--    diubah, jadi perilaku animasi paket dan pemulihan Reset tetap persis
--    seperti sebelumnya.
--
--    Penanda emote dibersihkan pada tiga saat: sinyal non-emote masuk
--    (Take Off / animasi paket), Reset selesai, dan karakter respawn.
--  ============================================================================

local uis               = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local player            = game.Players.LocalPlayer
local viewportFrame     = script.Parent

-- === Status ===
local MouseInDisplay, HoldInDisplay = false, false
local ClonedChar = nil
local sedangMenyegarkan = false

-- =============================================================================
-- 📊 STATE ROTASI (STATE TERPISAH, TIDAK MENUMPUK)
-- =============================================================================
local rotasiHorizontalSekarang = 0
local rotasiVertikalSekarang = 0

-- =============================================================================
-- ⏱️ DEBOUNCE REFRESH CERMIN
-- =============================================================================
local lastRefreshTime = 0
local DEBOUNCE_TIME = 0.2
local adaPermintaanTertunda = false

-- =============================================================================
-- 📷 KONFIGURASI KAMERA
-- =============================================================================
local fovMin = 30
local fovMax = 120
local fovDefault = 102
local fovSekarang = 102

local sensitivitasRotasi = 0.025
local sensitivitasRotasiVertikal = 0.020
local batasVertikal = math.rad(60)
local currentX, currentY = nil, nil

-- 💡 Cahaya
viewportFrame.Ambient = Color3.fromRGB(255, 255, 255)
viewportFrame.LightColor = Color3.fromRGB(255, 255, 255)
viewportFrame.LightDirection = Vector3.new(-1, -1, -1)

-- 📷 Kamera
local VPFcam = Instance.new("Camera")
VPFcam.CameraType = Enum.CameraType.Scriptable
VPFcam.FieldOfView = fovSekarang
VPFcam.Parent = viewportFrame
viewportFrame.CurrentCamera = VPFcam

local function aturPosisiKamera()
	VPFcam.CFrame = CFrame.new(Vector3.new(0, 0.25, -3.5), Vector3.new(0, 0.25, 0))
end
aturPosisiKamera()

-- 🌐 Wadah karakter
local worldModel = viewportFrame:WaitForChild("WadahKarakter")

-- =============================================================================
-- 🔒 KUNCI ZOOM KAMERA ASLI
-- =============================================================================
local zoomAsliMin, zoomAsliMax
local zoomTerkunci = false

local function kunciZoomAsli()
	if zoomTerkunci then return end
	local kameraPemain = workspace.CurrentCamera
	if not kameraPemain then return end
	zoomAsliMin = player.CameraMinZoomDistance or 0.5
	zoomAsliMax = player.CameraMaxZoomDistance or 50
	local posisiKamera = kameraPemain.CFrame.Position
	local posisiFokus = kameraPemain.Focus.Position
	local jarak = (posisiKamera - posisiFokus).Magnitude
	player.CameraMinZoomDistance = jarak
	player.CameraMaxZoomDistance = jarak
	zoomTerkunci = true
end

local function lepasKunciZoomAsli()
	if not zoomTerkunci then return end
	if zoomAsliMin and zoomAsliMax then
		player.CameraMinZoomDistance = zoomAsliMin
		player.CameraMaxZoomDistance = zoomAsliMax
	end
	zoomTerkunci = false
end

-- =============================================================================
-- 🔒 KUNCI ROTASI KAMERA ASLI
-- =============================================================================
local rotasiTerkunci = false
local cameraTypeAsli = nil

local function kunciRotasiAsli()
	if rotasiTerkunci then return end
	local kamera = workspace.CurrentCamera
	if not kamera then return end
	cameraTypeAsli = kamera.CameraType
	kamera.CameraType = Enum.CameraType.Scriptable
	kamera.CFrame = kamera.CFrame
	rotasiTerkunci = true
end

local function lepasKunciRotasiAsli()
	if not rotasiTerkunci then return end
	local kamera = workspace.CurrentCamera
	if kamera and cameraTypeAsli then
		kamera.CameraType = cameraTypeAsli
	end
	rotasiTerkunci = false
end

-- =============================================================================
-- 🕺 SUNTIK ANIMASI KE CERMIN
-- =============================================================================
local ID_ANIMASI_IDLE_BAWAAN = 507766388
local idAnimasiTerakhir = nil

-- =============================================================================
-- 🕺 EMOTE YANG SEDANG DIPERTONTONKAN CERMIN  (perbaikan r17)
--
--    MASALAH: Try emote -> karakter in-game menari, tetapi CERMIN tetap
--    memainkan animasi idle. Terbukti saat diukur:
--        Workspace.<pemain>.Humanoid          -> id emote   (benar)
--        ...Cermin.WadahKarakter.<pemain>     -> id idle    (salah)
--
--    SEBABNYA: urutan prioritas di segarkanCerminAvatar() menaruh
--    ambilIdIdleKarakterAsli() DI ATAS idAnimasiTerakhir. Server memang
--    mengirim ID emote, tetapi RefreshCermin membangun ulang cermin tepat
--    sesudahnya, dan folder "Animate" karakter asli berisi idle ASLI (emote
--    tidak mengubah folder itu) — sehingga emote tertimpa kembali.
--
--    Urutan itu sendiri BENAR dan sengaja dibuat begitu di r13.2: animasi
--    paket (idle/walk/run/...) memang menulis ke folder "Animate", jadi folder
--    itu adalah keadaan nyata yang harus menang. Karena itu urutannya TIDAK
--    diubah — yang ditambahkan hanyalah satu sumber di ATASNYA, khusus emote.
--
--    CARA KERJA (meniru versi lama, tanpa efek samping):
--      Server menandai sinyal emote dengan argumen kedua NIL:
--          emote   -> FireClient(pemain, idEmote, nil)
--          lainnya -> FireClient(pemain, idIdle, peta)   (peta = tabel)
--      Jadi nil = emote, tabel = animasi biasa. Penanda ini yang dipakai.
--
--    DIBERSIHKAN saat: sinyal non-emote masuk (Take Off / animasi paket),
--    Reset selesai, dan karakter respawn — supaya cermin tidak terus menari
--    setelah emote dilepas.
-- =============================================================================
local idEmoteTerakhir = nil

local function suntikAnimasiCermin(targetHumanoid, idAnimasiTarget)
	if not targetHumanoid then return end

	local animator = targetHumanoid:FindFirstChildOfClass("Animator")
	if not animator then
		animator = Instance.new("Animator")
		animator.Parent = targetHumanoid
	end

	for _, track in ipairs(animator:GetPlayingAnimationTracks()) do
		track:Stop()
	end

	local idAngka = string.match(tostring(idAnimasiTarget), "%d+")
	if not idAngka then return end

	local objekAnimasi = Instance.new("Animation")
	objekAnimasi.AnimationId = "rbxassetid://" .. idAngka

	local suksesTrack, track = pcall(function()
		return animator:LoadAnimation(objekAnimasi)
	end)
	if suksesTrack and track then
		track.Looped = true
		track.Priority = Enum.AnimationPriority.Action
		track:Play()
	end
end

-- =============================================================================
-- 🔎 BACA ID IDLE YANG SEDANG DIPAKAI KARAKTER ASLI
--
--    Cermin menampilkan KLON karakter pemain, jadi folder "Animate" milik
--    karakter itu adalah keadaan yang nyata. Kalau server baru saja memulihkan
--    animasi asli (Reset), nilainya sudah ikut berubah di sana — sehingga cermin
--    ikut pulih tanpa harus menunggu sinyal animasi dari server.
--
--    Dijadikan CADANGAN sebelum nilai yang diingat (idAnimasiTerakhir), supaya
--    ID animasi Try lama tidak menempel terus setelah Reset.
-- =============================================================================
local function ambilIdIdleKarakterAsli()
	local karakterAsli = player.Character
	if not karakterAsli then return nil end

	local skripAnimate = karakterAsli:FindFirstChild("Animate")
	if not skripAnimate then return nil end

	local folderIdle = skripAnimate:FindFirstChild("idle")
	if not folderIdle then return nil end

	-- "Animation1" diutamakan; kalau tidak ada, anak Animation mana pun.
	local objekAnim = folderIdle:FindFirstChild("Animation1")
		or folderIdle:FindFirstChildOfClass("Animation")
	if not objekAnim then return nil end

	local idAngka = tonumber(string.match(tostring(objekAnim.AnimationId), "%d+"))
	if idAngka and idAngka > 0 then return idAngka end
	return nil
end

-- =============================================================================
-- 🔄 RESET POSISI
-- =============================================================================
local function resetPosisiCermin()
	print("[Cermin] Reset posisi dipanggil")

	rotasiHorizontalSekarang = 0
	rotasiVertikalSekarang = 0
	currentX, currentY = nil, nil
	fovSekarang = fovDefault
	VPFcam.FieldOfView = fovSekarang
	aturPosisiKamera()

	if ClonedChar and ClonedChar.PrimaryPart then
		ClonedChar:PivotTo(CFrame.new(Vector3.new(0, 0, 0)))
	end
end

-- =============================================================================
-- 🤖 SEGARKAN AVATAR (KLON DULU + DEBOUNCE MENYUSUL)
-- =============================================================================
local function setArchivable(instance, nilai)
	instance.Archivable = nilai
	for _, anak in ipairs(instance:GetDescendants()) do
		anak.Archivable = nilai
	end
end

local function segarkanCerminAvatar(idAnimasiOpsional)
	if sedangMenyegarkan then
		adaPermintaanTertunda = true
		return
	end

	local now = os.clock()
	if now - lastRefreshTime < DEBOUNCE_TIME then
		-- Bukan dibuang: dicatat untuk dijalankan setelah jeda.
		adaPermintaanTertunda = true
		task.delay(DEBOUNCE_TIME, function()
			if adaPermintaanTertunda then
				adaPermintaanTertunda = false
				segarkanCerminAvatar()
			end
		end)
		return
	end
	lastRefreshTime = now

	sedangMenyegarkan = true

	local karakterArena = player.Character or player.CharacterAdded:Wait()

	local archivableAsli = karakterArena.Archivable
	setArchivable(karakterArena, true)
	local suksesClone, hasilClone = pcall(function() return karakterArena:Clone() end)
	setArchivable(karakterArena, archivableAsli)

	if not suksesClone or not hasilClone then
		sedangMenyegarkan = false
		return
	end

	local cloneBaru = hasilClone
	for _, child in ipairs(cloneBaru:GetChildren()) do
		if child:IsA("Script") or child:IsA("LocalScript") then child:Destroy() end
	end

	-- ✅ HANCURKAN LAMA
	for _, child in ipairs(worldModel:GetChildren()) do
		if child:IsA("Model") then child:Destroy() end
	end

	-- ✅ PASANG BARU
	ClonedChar = cloneBaru
	ClonedChar.Parent = worldModel

	-- ✅ APPLY ROTASI (Y dulu, X kedua)
	if ClonedChar.PrimaryPart then
		ClonedChar:PivotTo(
			CFrame.new(Vector3.new(0, 0, 0))
				* CFrame.Angles(0, rotasiHorizontalSekarang, 0)
				* CFrame.Angles(rotasiVertikalSekarang, 0, 0)
		)
		ClonedChar.PrimaryPart.Anchored = true
	end

	local humanoid = ClonedChar:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None

		-- ✅ SATU animasi saja. Nilai yang paling spesifik menang:
		--    permintaan refresh > EMOTE yang sedang aktif
		--    > folder "Animate" karakter asli
		--    > animasi terakhir dari server > animasi idle bawaan.
		--
		--    Folder "Animate" sengaja ada di urutan kedua: setelah Reset, server
		--    memulihkan animasi asli di sana, sedangkan idAnimasiTerakhir masih
		--    menyimpan ID animasi Try. Tanpa baris ini, cermin tetap memainkan
		--    animasi Try meski karakter sudah kembali normal.
		--
		--    🕺 r17: idEmoteTerakhir ditaruh DI ATAS folder "Animate" karena
		--       emote TIDAK menulis ke folder itu. Tanpa baris ini, cermin
		--       selalu kembali ke idle asli setiap kali disegarkan, sehingga
		--       karakter in-game menari tetapi cermin diam. Nilainya hanya
		--       terisi selama emote Try aktif, jadi tidak mengganggu animasi
		--       paket maupun pemulihan Reset.
		local idGerakanFinal = idAnimasiOpsional
			or idEmoteTerakhir
			or ambilIdIdleKarakterAsli()
			or idAnimasiTerakhir
			or ID_ANIMASI_IDLE_BAWAAN
		suntikAnimasiCermin(humanoid, idGerakanFinal)
	end

	aturPosisiKamera()
	sedangMenyegarkan = false

	if adaPermintaanTertunda then
		adaPermintaanTertunda = false
		task.defer(segarkanCerminAvatar)
	end
end

player.CharacterAdded:Connect(function()
	-- Karakter baru = avatar baru: ID animasi Try dari karakter lama tidak
	-- boleh menempel ke cermin karakter baru.
	idAnimasiTerakhir = nil
	-- 🕺 r17: emote Try juga tidak boleh menempel ke karakter baru.
	idEmoteTerakhir = nil
	task.wait(1)
	segarkanCerminAvatar()
end)

-- =============================================================================
-- 🔍 ZOOM PC — MOUSE WHEEL
-- =============================================================================
uis.InputChanged:Connect(function(input)
	if not MouseInDisplay then return end
	if input.UserInputType == Enum.UserInputType.MouseWheel then
		local kecepatanZoom = 5
		if input.Position.Z > 0 then
			fovSekarang = math.clamp(fovSekarang - kecepatanZoom, fovMin, fovMax)
		else
			fovSekarang = math.clamp(fovSekarang + kecepatanZoom, fovMin, fovMax)
		end
		VPFcam.FieldOfView = fovSekarang
	end
end)

-- =============================================================================
-- 📱 ZOOM MOBILE — PINCH
-- =============================================================================
uis.TouchPinch:Connect(function(_, scale, _, state)
	if not MouseInDisplay then return end
	if state == Enum.UserInputState.Change then
		if not scale or scale <= 0 or scale ~= scale then return end
		local sensitivitasZoom = 0.15
		local perubahanFOV = (1 - scale) * sensitivitasZoom * 100
		fovSekarang = math.clamp(fovSekarang + perubahanFOV, fovMin, fovMax)
		VPFcam.FieldOfView = fovSekarang
	end
end)

-- =============================================================================
-- 🔄 ROTASI
-- =============================================================================
uis.InputBegan:Connect(function(input)
	if (input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.Touch) and MouseInDisplay then
		HoldInDisplay = true
		currentX, currentY = nil, nil
	end
end)

uis.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.Touch then
		HoldInDisplay = false
	end
end)

viewportFrame.MouseMoved:Connect(function(X, Y)
	if not HoldInDisplay or not ClonedChar or not ClonedChar.PrimaryPart then return end

	if currentX and currentY then
		local deltaX = (X - currentX) * sensitivitasRotasi
		rotasiHorizontalSekarang = rotasiHorizontalSekarang + deltaX

		local deltaY = (Y - currentY) * sensitivitasRotasiVertikal
		rotasiVertikalSekarang = math.clamp(
			rotasiVertikalSekarang + deltaY, -batasVertikal, batasVertikal)

		ClonedChar.PrimaryPart.CFrame =
			CFrame.new(ClonedChar.PrimaryPart.Position)
			* CFrame.Angles(0, rotasiHorizontalSekarang, 0)
			* CFrame.Angles(rotasiVertikalSekarang, 0, 0)
	end

	currentX = X
	currentY = Y
end)

-- =============================================================================
-- 🎯 DETEKSI MOUSE DI ATAS CERMIN
--    MouseEnter/MouseLeave menggantikan polling RenderStepped tiap frame.
-- =============================================================================
local function masukCermin()
	MouseInDisplay = true
	currentX, currentY = nil, nil
	kunciZoomAsli()
	kunciRotasiAsli()
end

local function keluarCermin()
	MouseInDisplay = false
	HoldInDisplay = false
	currentX, currentY = nil, nil
	lepasKunciZoomAsli()
	lepasKunciRotasiAsli()
end

viewportFrame.MouseEnter:Connect(masukCermin)
viewportFrame.MouseLeave:Connect(keluarCermin)

-- =============================================================================
-- 🔄 RESET — KLIK KANAN (PC)
-- =============================================================================
uis.InputBegan:Connect(function(input, diproses)
	if diproses then return end
	if input.UserInputType == Enum.UserInputType.MouseButton2 and MouseInDisplay then
		print("[Cermin] Reset via klik kanan")
		resetPosisiCermin()
	end
end)

-- =============================================================================
-- 🔄 RESET — TAHAN 1.2 DETIK (MOBILE)
--    Tanpa loop polling: satu task.delay per sentuhan.
-- =============================================================================
local durasiTekanLama = 1.2
local toleransiGerakan = 10
local posisiTekanAwal = nil
local idTekanSekarang = 0

uis.InputBegan:Connect(function(input, diproses)
	if diproses then return end
	if input.UserInputType == Enum.UserInputType.Touch and MouseInDisplay then
		posisiTekanAwal = input.Position
		idTekanSekarang = idTekanSekarang + 1
		local idSaya = idTekanSekarang

		task.delay(durasiTekanLama, function()
			-- Masih tekan yang sama, dan belum dibatalkan?
			if idTekanSekarang == idSaya and posisiTekanAwal ~= nil then
				print("[Cermin] Reset via tahan", durasiTekanLama, "detik")
				resetPosisiCermin()
				posisiTekanAwal = nil
			end
		end)
	end
end)

uis.InputChanged:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.Touch and posisiTekanAwal then
		local jarak = (input.Position - posisiTekanAwal).Magnitude
		if jarak > toleransiGerakan then
			-- Pemain menggeser jari → batalkan niat tekan-lama.
			idTekanSekarang = idTekanSekarang + 1
			posisiTekanAwal = nil
		end
	end
end)

uis.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.Touch then
		idTekanSekarang = idTekanSekarang + 1
		posisiTekanAwal = nil
	end
end)

-- =============================================================================
-- 📸 DENGERIN SINYAL REFRESH CERMIN DARI SERVER
-- =============================================================================
local eventRefreshCermin = ReplicatedStorage:WaitForChild("RefreshCermin")

eventRefreshCermin.OnClientEvent:Connect(function()
	print("[Cermin] Sinyal refresh dari server")
	segarkanCerminAvatar()
end)

-- =============================================================================
-- 🔄 RESET SELESAI — BERSIHKAN PENANDA EMOTE  (perbaikan r17)
--
--    Jaring pengaman. Saat Reset, Dispatcher memang memanggil
--    LogicAnimasi.kirimAnimasiAsli() yang mengirim PETA (tabel) — dan itu
--    sudah membersihkan idEmoteTerakhir lewat handler AnimasiTerapkan.
--
--    Tetapi kalau snapshot animasi TIDAK tersedia, kirimAnimasiAsli() gagal
--    dan TIDAK mengirim apa pun. Tanpa listener ini, penanda emote akan
--    tertinggal dan cermin terus menari walaupun karakter sudah kembali ke
--    Karakter Awal.
--
--    ⚠️ WaitForChild DIBERI BATAS WAKTU. Tanpa batas, LocalScript ini bisa
--       menggantung selamanya kalau event-nya belum dibuat server — dan
--       seluruh penanganan animasi di bawahnya tidak pernah terpasang.
-- =============================================================================
local eventResetSelesai = ReplicatedStorage:WaitForChild("ResetSelesai", 10)
if eventResetSelesai then
	eventResetSelesai.OnClientEvent:Connect(function()
		idEmoteTerakhir = nil
	end)
end

-- =============================================================================
-- 🎬 TERIMA UPDATE ANIMASI DARI SERVER
--
--    Paket dari server boleh memakai DUA bentuk kunci:
--
--      • FOLDER — idle = 507766388
--        Dipakai saat item animasi DIPASANG: satu ID berlaku untuk seluruh
--        gerakan itu, jadi SEMUA anak Animation di folder tersebut ditulis.
--        (Versi r13 hanya menulis anak PERTAMA → "idle/Animation2" tertinggal.)
--
--      • JALUR  — ["idle/Animation1"] = ..., ["idle/Animation2"] = ...
--        Dipakai saat animasi ASLI dipulihkan (Take Off / Reset): tiap objek
--        Animation ditulis sesuai jalurnya sendiri, jadi Animation1 dan
--        Animation2 tidak saling menimpa.
-- =============================================================================
local eventAnimasiTerapkan = ReplicatedStorage:WaitForChild("AnimasiTerapkan")

-- Menulis satu ID ke SELURUH anak Animation di sebuah folder gerak.
local function tulisKeFolderGerak(folderGerak, idBaru)
	if not folderGerak then return end

	local idAngka = tonumber(string.match(tostring(idBaru), "%d+"))
	if not (idAngka and idAngka > 0) then return end

	for _, anak in ipairs(folderGerak:GetChildren()) do
		if anak:IsA("Animation") then
			anak.AnimationId = "rbxassetid://" .. tostring(idAngka)
		end
	end
end

-- Menulis satu ID ke SATU objek Animation tertentu (lewat jalurnya).
local function tulisKeJalur(skripAnimate, jalur, idBaru)
	local namaFolder, namaObjek = string.match(jalur, "^([^/]+)/(.+)$")
	if not (namaFolder and namaObjek) then return end

	local folderGerak = skripAnimate:FindFirstChild(namaFolder)
	local objekAnim = folderGerak and folderGerak:FindFirstChild(namaObjek)
	if not (objekAnim and objekAnim:IsA("Animation")) then return end

	local idAngka = tonumber(string.match(tostring(idBaru), "%d+"))
	if not (idAngka and idAngka > 0) then return end

	objekAnim.AnimationId = "rbxassetid://" .. tostring(idAngka)
end

eventAnimasiTerapkan.OnClientEvent:Connect(function(idIdleBaru, paketIDLengkap)
	-- =========================================================================
	-- 🕺 r17: BEDAKAN EMOTE DARI ANIMASI BIASA
	--
	--    Hanya ada DUA tempat server mengirim event ini:
	--      • LogicAnimasi._pasangEmote          -> argumen kedua NIL
	--      • LogicAnimasi.kirimAnimasiKeCermin  -> argumen kedua PETA (tabel)
	--
	--    Jadi "nil" berarti emote. Penanda ini yang membuat cermin ikut menari.
	--    Sinyal berupa tabel berarti emote sudah tidak berlaku (Take Off atau
	--    animasi paket dipasang), jadi penandanya dibersihkan.
	-- =========================================================================
	if paketIDLengkap == nil then
		if idIdleBaru then
			idEmoteTerakhir = idIdleBaru
		end
	else
		idEmoteTerakhir = nil
	end

	if idIdleBaru then
		idAnimasiTerakhir = idIdleBaru
		if ClonedChar and ClonedChar:FindFirstChild("Humanoid") then
			suntikAnimasiCermin(ClonedChar.Humanoid, idIdleBaru)
		end
	end

	local karakterAsli = player.Character
	local skripAnimateAsli = karakterAsli and karakterAsli:FindFirstChild("Animate")

	if skripAnimateAsli and type(paketIDLengkap) == "table" then
		for kunci, idBaru in pairs(paketIDLengkap) do
			if type(kunci) == "string" then
				if string.find(kunci, "/", 1, true) then
					tulisKeJalur(skripAnimateAsli, kunci, idBaru)
				else
					tulisKeFolderGerak(skripAnimateAsli:FindFirstChild(kunci), idBaru)
				end
			end
		end
	end
end)

-- =============================================================================
-- 🚀 TRIGGER AWAL
-- =============================================================================
if player.Character then
	task.spawn(function() segarkanCerminAvatar() end)
end

print("[SkripKamarPas] Siap (r17 — cermin ikut memainkan emote Try)")