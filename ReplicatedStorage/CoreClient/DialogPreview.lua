-- =============================================================================
-- 🪟 DIALOG PREVIEW — KONTROL UI DIALOG ITEM (v8.2 - Full Integration)
-- =============================================================================

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local player = Players.LocalPlayer

local DialogPreview = {}
DialogPreview.VERSI = "v8.6"

-- =============================================================================
-- 🆕 v8.6 — TUGAS 9-11-26
--    • Mode lapisan (Dialog di Scroller PanelSeeItems) sekarang MENGIKUTI kartunya
--      tiap frame, jadi ikut ter-scroll seperti Dialog di ItemScroller, dan
--      posisinya dihitung dari area lapisan yang sebenarnya (bukan ViewportSize
--      kamera yang bisa berbeda).
--    • Kalau kartu ada di baris bawah sehingga Dialog terpotong, scroller digulir
--      otomatis supaya Dialog tampil utuh.
--

-- =============================================================================
-- 🆕 v8.5 — KONSISTENSI KLIK1 DI PERANGKAT SENTUH
--    • perangkatSentuh() dipakai pemanggil (kartu ItemScroller dan kartu
--      Related/Recommended) untuk membedakan tahan-lama di layar sentuh dari
--      hover mouse. Di perangkat sentuh tidak ada hover, jadi state PREVIEW
--      pasti berasal dari sentuhan dan boleh diperlakukan sebagai klik1.
-- =============================================================================

local dialogAktif = nil
local apiKartuAktif = nil
local kartuAktif = nil       
local zIndexKotakAsli = 0 
local zIndexAsli = 0         
local connInput = nil
local connRender = nil
local waktuBukaTerakhir = 0

-- =============================================================================
-- 🆕 v8.4 — AKSES MODUL HOVER PREVIEW (dimuat malas, tidak wajib)
-- =============================================================================
local HoverPreview, sudahCariHover = nil, false

local function ambilHoverPreview()
	if HoverPreview then return HoverPreview end
	if sudahCariHover then return nil end
	sudahCariHover = true
	local cc = game:GetService("ReplicatedStorage"):FindFirstChild("CoreClient")
	local mod = cc and cc:FindFirstChild("HoverPreview")
	if mod then
		local ok, hasil = pcall(require, mod)
		if ok then HoverPreview = hasil end
	end
	return HoverPreview
end

-- 🆕 v8.4 — dipakai pemanggil lain untuk tahu apakah dialog sedang tampil.
function DialogPreview.adaDialogAktif()
	return dialogAktif ~= nil
end

-- 🆕 v8.5 — apakah perangkat ini murni sentuh (tanpa hover sama sekali)?
-- Dipakai pemanggil untuk membedakan tahan-lama di layar sentuh dari hover mouse.
function DialogPreview.perangkatSentuh()
	return UserInputService.TouchEnabled and not UserInputService.MouseEnabled
end

-- 🆕 VARIABEL BARU UNTUK DATA & CALLBACK
local itemAktif = nil
local callbackAksi = nil

-- 🆕 FUNGSI BARU UNTUK SKRIP DIALOG
function DialogPreview.getInfoAktif()
	return itemAktif, kartuAktif
end

function DialogPreview.triggerAksi(namaAksi)
	if callbackAksi then
		callbackAksi(namaAksi)
	end
end

local function formatHarga(harga)
	if harga == nil then return "-" end
	if type(harga) == "string" then return harga end
	if harga <= 0 then return "Free" end
	return "\u{E002} " .. tostring(harga)
end

local function bersihkanKoneksi()
	if connInput then connInput:Disconnect() connInput = nil end
	if connRender then connRender:Disconnect() connRender = nil end
end

-- =============================================================================
-- FUNGSI TUTUP
-- =============================================================================
function DialogPreview.tutup()
	print("[DialogPreview] Tutup dipanggil")
	bersihkanKoneksi()

	if kartuAktif then
		kartuAktif.ZIndex = zIndexAsli
		local kg = kartuAktif:FindFirstChild("KotakGambar", true)
		if kg then
			kg.ZIndex = zIndexKotakAsli
		end
		kartuAktif = nil
	end

	if dialogAktif and dialogAktif.Parent then
		dialogAktif:Destroy() 
	end
	dialogAktif = nil

	-- 🆕 Reset data
	itemAktif = nil
	callbackAksi = nil

	if apiKartuAktif and apiKartuAktif.tutupDialog then
		pcall(function() apiKartuAktif.tutupDialog() end)
	end
	apiKartuAktif = nil

	-- 🆕 v8.4 — lepas kunci hover supaya preview di kartu belakang hidup lagi
	local hp = ambilHoverPreview()
	if hp and hp.resetDialog then pcall(hp.resetDialog) end
end

-- =============================================================================
-- FUNGSI BUKA
-- =============================================================================
function DialogPreview.buka(item, kartu, api, callback, opsi)
	opsi = opsi or {}

	-- =========================================================================
	-- 🆕 v8.4 — ATURAN KLIK1 (Tahap 1b)
	--   Selama Dialog tampil, klik PERTAMA hanya menutup Dialog dan tidak
	--   menimbulkan aksi lanjutan apa pun — termasuk tidak langsung membuka
	--   Dialog baru untuk item lain yang terkena klik itu.
	--   Klik KEDUA barulah berfungsi seperti biasa.
	--
	--   Ditaruh di sini karena buka() adalah satu-satunya pintu masuk dialog,
	--   jadi semua pemanggil (kartu ItemScroller, kartu Related/Recommended,
	--   tombol See Items) ikut aturan ini tanpa perlu diubah satu per satu.
	-- =========================================================================
	if dialogAktif and (os.clock() - waktuBukaTerakhir) > 0.35 then
		-- Kartu yang kliknya terpakai untuk menutup HARUS dikembalikan ke state
		-- Default, kalau tidak kartu itu tertahan di state Dialog dan klik
		-- berikutnya tidak akan membuka apa-apa.
		if api and api.tutupDialog then pcall(api.tutupDialog) end
		DialogPreview.tutup()
		return
	end

	print("[DialogPreview] Mencoba buka untuk:", item.Nama)

	DialogPreview.tutup()
	apiKartuAktif = api
	waktuBukaTerakhir = os.clock()

	-- 🆕 v8.4 — Hover Preview di belakang Dialog dimatikan. Penjagaan supaya
	-- preview baru tidak muncul lagi ada di sisi pemanggil (kartu ItemScroller
	-- dan kartu Related/Recommended), karena mereka yang memanggil tampilkan().
	local hp = ambilHoverPreview()
	if hp and hp.sembunyikanPaksa then pcall(hp.sembunyikanPaksa) end

	-- 🆕 Simpan item & callback
	itemAktif = item
	callbackAksi = callback

	kartuAktif = kartu
	zIndexAsli = kartu.ZIndex
	kartu.ZIndex = 50 

	local kg = kartu:FindFirstChild("KotakGambar", true)
	if kg then
		zIndexKotakAsli = kg.ZIndex
		kg.ZIndex = 50 
	end

	local ok, err = pcall(function()
		local kotakGambarKartu = kartu:FindFirstChild("KotakGambar", true)
		local gambarItemKartu = kotakGambarKartu and kotakGambarKartu:FindFirstChild("GambarItem", true)
		if not gambarItemKartu then return end

		local template = game:GetService("StarterGui"):FindFirstChild("DialogTemplate")
		if not template then return end

		local dialog = template:Clone()
		dialog.Name = "DialogInstance"
		dialog.Visible = true
		-- 🆕 v8.3 — opsi.induk: lapisan layar penuh yang tidak meng-clip.
		-- Dipakai kartu Related/Recommended di PanelSeeItems, yang berada di
		-- dalam ScrollingFrame ber-ClipsDescendants = true.
		dialog.Parent = opsi.induk or gambarItemKartu
		dialogAktif = dialog

		local lebarKotak = kotakGambarKartu.AbsoluteSize.X
		local lebarGambar = gambarItemKartu.AbsoluteSize.X
		local lebarDialog, tinggiDialog

		if lebarGambar < (lebarKotak * 0.9) then
			lebarDialog = lebarKotak * 2
			tinggiDialog = lebarKotak * 2.2
		else
			lebarDialog = lebarGambar * 2
			tinggiDialog = lebarGambar * 2.2
		end
		dialog.Size = UDim2.fromOffset(lebarDialog, tinggiDialog)

		local kamera = workspace.CurrentCamera
		local layarX = kamera and kamera.ViewportSize.X or 1920

		local selisihY = gambarItemKartu.AbsolutePosition.Y - kotakGambarKartu.AbsolutePosition.Y
		selisihY = math.max(0, selisihY)

		local kartuX = kotakGambarKartu.AbsolutePosition.X
		local deltaXRight = (kotakGambarKartu.AbsolutePosition.X + lebarKotak) - (gambarItemKartu.AbsolutePosition.X + lebarGambar)

		local OFFSET_KIRI = -2
		local itemScroller = kartu.Parent
		local isKolom1 = false

		-- 🆕 Tugas 9-11-26 — penanda supaya penutupan otomatis tidak ikut aktif
		-- saat scroller sedang digulirkan otomatis untuk menampilkan Dialog utuh.
		local sedangGulir = false
		-- 🆕 Tugas 9-11-26 — fungsi yang menyetel posisi Dialog mengikuti kartunya.
		local ikutiKartu = nil

		if opsi.induk then
			-- 🆕 Tugas 9-11-26 — mode lapisan DIUBAH supaya Dialog IKUT TER-SCROLL
			-- mengikuti kartunya, sama seperti Dialog di ItemScroller.
			-- Sebelumnya posisi dihitung sekali saat dibuka lalu dijepit memakai
			-- ViewportSize kamera, padahal area GUI sebenarnya bisa berbeda
			-- (mis. 1350x478 sedangkan kamera melaporkan 1360x536). Akibatnya
			-- koordinat kemunculannya meleset DAN Dialog diam saja saat di-scroll.
			local basis = opsi.induk.AbsolutePosition
			local areaInduk = opsi.induk.AbsoluteSize
			local layarNyataX = math.max(1, areaInduk.X)

			ikutiKartu = function()
				local posX = kotakGambarKartu.AbsolutePosition.X - basis.X + OFFSET_KIRI
				local posY = kotakGambarKartu.AbsolutePosition.Y - basis.Y
				posX = math.clamp(posX, 8, math.max(8, layarNyataX - lebarDialog - 8))
				dialog.AnchorPoint = Vector2.new(0, 0)
				dialog.Position = UDim2.fromOffset(posX, posY)
			end
			ikutiKartu()

			-- Ikuti tiap frame supaya Dialog bergerak bersama kartunya saat di-scroll,
			-- dan tutup kalau kartunya sudah keluar dari pandangan (persis perilaku
			-- Dialog di ItemScroller).
			local scrollerLapisan = kartu:FindFirstAncestorOfClass("ScrollingFrame")
			connRender = RunService.RenderStepped:Connect(function()
				if not dialogAktif or not dialogAktif.Parent then return end
				ikutiKartu()
				if sedangGulir or not scrollerLapisan then return end

				local batasAtasL = scrollerLapisan.AbsolutePosition.Y
				local batasBawahL = batasAtasL + scrollerLapisan.AbsoluteSize.Y
				local dYL = dialog.AbsolutePosition.Y
				local dHL = dialog.AbsoluteSize.Y

				if (dYL + dHL < batasAtasL) or (dYL > batasBawahL) then
					DialogPreview.tutup()
				end
			end)
		else

		if itemScroller then
			local jarakDariKiri = kotakGambarKartu.AbsolutePosition.X - itemScroller.AbsolutePosition.X
			if jarakDariKiri < 50 then isKolom1 = true end
		end

		local selisihXKiriMatematis = (lebarKotak - lebarGambar) / 2

		if isKolom1 then
			dialog.AnchorPoint = Vector2.new(0, 0)
			dialog.Position = UDim2.fromOffset(OFFSET_KIRI - selisihXKiriMatematis, -selisihY)
		elseif (kartuX + lebarKotak) > (layarX - lebarDialog / 2) then
			dialog.AnchorPoint = Vector2.new(1, 0)
			dialog.Position = UDim2.new(1, deltaXRight, 0, -selisihY)
		else
			dialog.AnchorPoint = Vector2.new(0.5, 0)
			dialog.Position = UDim2.new(0.5, 0, 0, -selisihY)
		end

		end

		-- 🆕 Tugas 9-11-26 — kalau kartu yang diklik ada di baris paling bawah
		-- sehingga sebagian GambarItem-nya terpotong batas layar, Dialog ikut
		-- terpotong. Setelah Dialog benar-benar terpasang, ukur posisi nyatanya
		-- lalu gulirkan scroller supaya Dialog tampil utuh di dalam layar.
		task.spawn(function()
			local scrollerGulir = opsi.induk and kartu:FindFirstAncestorOfClass("ScrollingFrame") or itemScroller
			if not scrollerGulir then return end

			RunService.Heartbeat:Wait()
			RunService.Heartbeat:Wait()
			if dialogAktif ~= dialog or not dialog.Parent then return end

			local batasAtas = scrollerGulir.AbsolutePosition.Y
			local batasBawah = batasAtas + scrollerGulir.AbsoluteSize.Y
			local dY = dialog.AbsolutePosition.Y
			local dH = dialog.AbsoluteSize.Y

			local geser = 0
			if (dY + dH) > batasBawah then
				geser = (dY + dH) - batasBawah + 8
			elseif dY < batasAtas then
				geser = dY - batasAtas - 8
			end
			if math.abs(geser) < 1 then return end

			local maks = math.max(0, scrollerGulir.AbsoluteCanvasSize.Y - scrollerGulir.AbsoluteSize.Y)
			local tujuan = math.clamp(scrollerGulir.CanvasPosition.Y + geser, 0, maks)
			if math.abs(tujuan - scrollerGulir.CanvasPosition.Y) < 1 then return end

			sedangGulir = true
			local tween = TweenService:Create(scrollerGulir,
				TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ CanvasPosition = Vector2.new(scrollerGulir.CanvasPosition.X, tujuan) })
			tween:Play()
			tween.Completed:Wait()
			sedangGulir = false
			print("[DialogPreview] Auto-scroll", math.floor(geser), "px supaya Dialog utuh")
		end)

		-- Isi Data
		local namaLabel = dialog:FindFirstChild("NamaItem", true)
		local hargaFrame = dialog:FindFirstChild("HargaFrame", true)
		local hargaText = hargaFrame and hargaFrame:FindFirstChild("HargaText", true)
		local gambarItemDialog = dialog:FindFirstChild("GambarItem", true)

		if namaLabel then namaLabel.Text = item.Nama or "Nama Item" end
		if hargaText then hargaText.Text = formatHarga(item.Harga) end
		if gambarItemDialog and item.Gambar then gambarItemDialog.Image = item.Gambar end

		-- Background Clicker
		local bgClicker = Instance.new("TextButton")
		bgClicker.Name = "BgClicker"
		bgClicker.Size = UDim2.fromScale(1, 1)
		bgClicker.BackgroundTransparency = 1
		bgClicker.Text = ""
		bgClicker.ZIndex = 100 
		bgClicker.Parent = dialog
		bgClicker.MouseButton1Click:Connect(function()
			DialogPreview.tutup()
		end)

		-- Klik di Luar
		local baruDibuka = true
		task.delay(0.1, function() baruDibuka = false end)

		connInput = UserInputService.InputBegan:Connect(function(input, gameProcessed)
			-- 🆕 v8.4 — gameProcessed SENGAJA tidak dipakai untuk menolak klik.
			-- Klik di luar kotak Dialog sering jatuh ke UI lain (mis. Scroller yang
			-- Active = true), sehingga gameProcessed bernilai true. Padahal klik
			-- itu tetap harus menutup Dialog. Klik di dalam kotak Dialog tidak
			-- ikut tertutup di sini karena dijaga oleh uji `diDalam` di bawah.
			if baruDibuka then return end
			if not dialogAktif then return end

			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				local pos = input.Position
				local absPos = dialogAktif.AbsolutePosition
				local absSize = dialogAktif.AbsoluteSize

				local diDalam = (pos.X >= absPos.X and pos.X <= absPos.X + absSize.X)
					and (pos.Y >= absPos.Y and pos.Y <= absPos.Y + absSize.Y)

				if not diDalam then
					DialogPreview.tutup()
				end
			end
		end)

		-- Auto-Close Scroll
		-- (di mode lapisan, penutupan ditangani loop ikutiKartu di atas)
		if itemScroller and not opsi.induk then
			connRender = RunService.RenderStepped:Connect(function()
				if not dialogAktif or not dialogAktif.Parent then return end
				if sedangGulir then return end

				local batasAtas = itemScroller.AbsolutePosition.Y
				local batasBawah = batasAtas + itemScroller.AbsoluteSize.Y

				local dialogY = dialogAktif.AbsolutePosition.Y
				local dialogH = dialogAktif.AbsoluteSize.Y

				if (dialogY + dialogH < batasAtas) or (dialogY > batasBawah) then
					DialogPreview.tutup()
				end
			end)
		end

		print("[DialogPreview] ✅ Buka sukses")
	end)

	if not ok then 
		warn("[DialogPreview] ❌ Error fatal:", tostring(err)) 
		DialogPreview.tutup()
	end
end

return DialogPreview