-- =============================================================================
-- CATATAN VERSI - sesi perbaikan 2026-11-28 s/d 2026-11-30
-- Konstanta versi modul: r17 (tidak diubah)
--
-- Perubahan sesi ini:
--   - pantauDialog tahan terhadap GUI yang diklon ulang: pantauSekali + ChildAdded/ChildRemoved.
--   - Pemeriksaan berkala 3 detik sebagai jaring pengaman.
--   - Memperbaiki tombol Try On yang mati setelah respawn (dulu hanya pulih lewat rejoin).
-- =============================================================================
-- 🪟 SKRIP DIALOG PREVIEW — HANDLER TOMBOL (v2.6)
--    LocalScript di StarterPlayerScripts
-- =============================================================================
--  PERUBAHAN v2.6 (Tugas 8-11-26, Tahap 1)
--
--  1. 🆕 KARTU RELATED/RECOMMENDED BISA DIKLIK → DIALOG.
--     Modul SeeItems memanggil SeeItems.bukaDialogKartu(item, kartu); fungsi
--     itu dipasang di sini karena di sinilah logika tombol terpusat.
--     Dialognya dipasang ke lapisan layar penuh "LapisanDialogKartu" di dalam
--     PanelSeeItems (bukan ke dalam ScrollingFrame yang meng-clip), lewat
--     parameter baru DialogPreview.buka(..., { induk = lapisan }).
--
--  2. 🆕 TOMBOL SEE ITEMS MENDORONG RIWAYAT.
--     Saat TombolSeeItems diklik, halaman See Items yang sedang tampil
--     didorong ke SeeItems.riwayat sebelum halaman baru dibuka — itulah yang
--     membuat TombolBack bisa kembali ke 1 halaman sebelumnya.
--     Kalau dialognya berasal dari kartu Related/Recommended (mode lapisan),
--     dialog itu ditutup dulu supaya panel yang baru tidak tertutup popup.
--
--  3. 🆕 KATEGORI ITEM DIBACA DARI KARTU.
--     Tombol Try / Take Off memakai kategori (mis. "Kotak_Hair") yang
--     dititipkan SeeItems sebagai atribut "Kategori" pada setiap kartu.
--     Ada peta cadangan dari jenis aset kalau atributnya tidak ada.
-- =============================================================================

print("🚀 [SkripDialogPreview] Script mulai berjalan...")

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local MarketplaceService = game:GetService("MarketplaceService")

local player = Players.LocalPlayer

local CoreClient = ReplicatedStorage:WaitForChild("CoreClient")
local DialogPreview = require(CoreClient:WaitForChild("DialogPreview"))
local SeeItems = require(CoreClient:WaitForChild("SeeItems"))
local KatalogState = require(ReplicatedStorage:WaitForChild("KatalogState"))
local WishlistState = require(ReplicatedStorage:WaitForChild("WishlistState"))

local eventAmbilBaju = ReplicatedStorage:WaitForChild("AmbilBajuLive")

local NAMA_LAPISAN = "LapisanDialogKartu"
-- 🆕 r23 — lapisan yang dipakai kartu katalog (dibuat SkripClone)
local NAMA_LAPISAN_KATALOG = "LapisanDialogKatalog"

-- =============================================================================
-- HELPER
-- =============================================================================
local function teksHarga(harga)
	if harga == nil then return "-" end
	if type(harga) == "string" then
		if harga == "" then return "-" end
		return harga
	end
	if harga == 0 then return "Free" end
	return "\u{E002} " .. tostring(harga)
end

local function alamatGambar(item)
	local idAngka = tonumber(item.Id)
	if not idAngka then return "" end
	local tipe = (item.Tipe == "Bundle") and "BundleThumbnail" or "Asset"
	return string.format("rbxthumb://type=%s&id=%d&w=150&h=150", tipe, idAngka)
end

-- =============================================================================
-- CADANGAN PETA JENIS ASET → KATEGORI
--    Dipakai HANYA kalau atribut "Kategori" pada kartu tidak ada.
--    Sumbernya sama dengan KATEGORI_KE_ASSET di SkripAmbilKatalog.
-- =============================================================================
local PETA_KATEGORI_ASSET = {
	HairAccessory       = "Kotak_Hair",
	Face                = "Kotak_Faces",
	Head                = "Kotak_Body",
	Torso               = "Kotak_Body",
	LeftArm             = "Kotak_Body",
	RightArm            = "Kotak_Body",
	LeftLeg             = "Kotak_Body",
	RightLeg            = "Kotak_Body",
	DynamicHead         = "Kotak_Body",
	Animations          = "Kotak_Animations",
	EmoteAnimation      = "Kotak_Animations",
	Animation           = "Kotak_Animations",
	TShirt              = "Kotak_Clothing",
	Shirt               = "Kotak_Clothing",
	Pants               = "Kotak_Clothing",
	TShirtAccessory     = "Kotak_Clothing",
	ShirtAccessory      = "Kotak_Clothing",
	PantsAccessory      = "Kotak_Clothing",
	JacketAccessory     = "Kotak_Clothing",
	SweaterAccessory    = "Kotak_Clothing",
	ShortsAccessory     = "Kotak_Clothing",
	DressSkirtAccessory = "Kotak_Clothing",
	LeftShoeAccessory   = "Kotak_Clothing",
	RightShoeAccessory  = "Kotak_Clothing",
}

local function kategoriDariAset(aset)
	if aset and PETA_KATEGORI_ASSET[aset] then return PETA_KATEGORI_ASSET[aset] end
	return "Kotak_Accessories"
end

-- =============================================================================
-- LAPISAN LAYAR PENUH UNTUK DIALOG KARTU SEE ITEMS
-- =============================================================================
local function ambilLapisan()
	local gui = player:FindFirstChild("PlayerGui")
	if not gui then return nil end
	local panel = gui:FindFirstChild("PanelSeeItems")
	if not panel then return nil end

	local lapisan = panel:FindFirstChild(NAMA_LAPISAN)
	if not lapisan then
		lapisan = Instance.new("Frame")
		lapisan.Name = NAMA_LAPISAN
		lapisan.Size = UDim2.fromScale(1, 1)
		lapisan.Position = UDim2.fromScale(0, 0)
		lapisan.BackgroundTransparency = 1
		lapisan.BorderSizePixel = 0
		-- Active = false → klik tetap diteruskan ke bawah lapisan.
		lapisan.Active = false
		lapisan.ZIndex = 500
		lapisan.Parent = panel
	end
	return lapisan
end

-- =============================================================================
-- 🆕 v2.6 — BUKA DIALOG DARI KARTU RELATED / RECOMMENDED
-- =============================================================================
-- =============================================================================
-- 🆕 v2.7 — SATU SUMBER KEBENARAN UNTUK AKSI ITEM (Try / Take Off / Buy)
--    Dipakai bersama oleh:
--      • tombol di dalam Dialog  (lewat DialogPreview.triggerAksi)
--      • tombol di PanelDetail.ButtonRow (lewat SeeItems.aksiItem)
--    Jadi perilaku Pasang/Lepas tidak pernah berbeda antara dua tempat itu.
--      aksi  = "Try" | "TakeOff" | "Buy"
--      kartu = opsional; kalau ada, TandaCentang di kartu itu ikut disetel.
-- =============================================================================
local function aksiItem(dataItem, kategori, aksi, kartu)
	if not dataItem then return end
	kategori = kategori or kategoriDariAset(dataItem.Aset)
	local gambar = alamatGambar(dataItem)
	local tc = kartu and kartu:FindFirstChild("TandaCentang", true)

	if aksi == "Try" then
		local data = {
			nama     = dataItem.Nama,
			harga    = teksHarga(dataItem.Harga),
			gambar   = gambar,
			kategori = kategori,
			tipe     = dataItem.Tipe,
			asetType = dataItem.Aset,
			sumber   = "Try",
		}
		if KatalogState.setItemAktifOptimis then
			KatalogState.setItemAktifOptimis(dataItem.Id, data)
		else
			KatalogState.setItemAktif(dataItem.Id, data)
		end
		if tc then tc.Visible = true end
		eventAmbilBaju:FireServer("Pasang", dataItem.Id, kategori, data)

	elseif aksi == "TakeOff" then
		local lama = KatalogState.getItemData(dataItem.Id) or {}
		local data = {
			nama          = lama.nama or dataItem.Nama,
			harga         = lama.harga or teksHarga(dataItem.Harga),
			gambar        = lama.gambar or gambar,
			kategori      = kategori,
			tipe          = lama.tipe or dataItem.Tipe,
			asetType      = lama.asetType or dataItem.Aset,
			slot          = lama.slot,
			slotKunci     = lama.slotKunci,
			accessoryType = lama.accessoryType,
			propertiDesc  = lama.propertiDesc,
			sumber        = lama.sumber,
		}
		KatalogState.hapusItemAktif(dataItem.Id)
		if tc then tc.Visible = false end
		eventAmbilBaju:FireServer("Lepas", dataItem.Id, kategori, data)

	elseif aksi == "Buy" then
		local idAngka = tonumber(dataItem.Id)
		if not idAngka then return end
		pcall(function() MarketplaceService:PromptPurchase(player, idAngka) end)
	end
end

-- =============================================================================
-- 🆕 v2.6 — BUKA DIALOG DARI KARTU RELATED / RECOMMENDED
-- =============================================================================
local function bukaDialogKartu(dataItem, kartu)
	if not dataItem or not kartu then return end
	local lapisan = ambilLapisan()
	if not lapisan then
		warn("[SkripDialogPreview] PanelSeeItems tidak ditemukan — dialog kartu dibatalkan.")
		return
	end

	local kategori = kartu:GetAttribute("Kategori") or kategoriDariAset(dataItem.Aset)

	-- API state machine milik kartu (bukan stub) supaya DialogPreview bisa
	-- mengembalikan kartu ini ke state Default saat dialognya ditutup.
	local apiKartu = SeeItems.getApiKartu and SeeItems.getApiKartu(kartu)
	if not apiKartu then apiKartu = { tutupDialog = function() end } end

	DialogPreview.buka(
		{
			Id     = dataItem.Id,
			Nama   = dataItem.Nama,
			Harga  = dataItem.Harga,
			Aset   = dataItem.Aset,
			Tipe   = dataItem.Tipe,
			Gambar = alamatGambar(dataItem),
		},
		kartu,
		apiKartu,
		function(namaAksi)
			aksiItem(dataItem, kategori, namaAksi, kartu)
		end,
		{ induk = lapisan }
	)

	-- Tandai bahwa dialog kartu sedang terbuka, supaya SkripSeeItems tidak
	-- ikut menutup panel saat pengguna mengklik di luar area panel.
	task.defer(function()
		local d = lapisan:FindFirstChild("DialogInstance")
		if d then
			SeeItems.dialogKartuAktif = true
			d.Destroying:Connect(function()
				SeeItems.dialogKartuAktif = false
			end)
		else
			SeeItems.dialogKartuAktif = false
		end
	end)
end

SeeItems.bukaDialogKartu = bukaDialogKartu
-- 🆕 v2.7 — dipakai tombol Try On / Buy di PanelDetail.ButtonRow
SeeItems.aksiItem = aksiItem

-- =============================================================================
-- PEMASANGAN EVENT TOMBOL DI DALAM DIALOG
-- =============================================================================
local function pasangEventDialog(dialog)
	-- SATPAM: Pastikan dialog belum dihancurkan
	if not dialog or not dialog.Parent then
		return
	end

	print("[SkripDialogPreview] Memasang event ke dialog:", dialog.Name)

	-- Cari semua tombol di dalam dialog
	local tombolWishlist = dialog:FindFirstChild("TombolWishlist", true)
	local tombolSeeItems = dialog:FindFirstChild("TombolSeeItems", true)
	local tombolTry = dialog:FindFirstChild("TombolTry", true)
	local tombolBuy = dialog:FindFirstChild("TombolBuy", true)

	local item, kartu = DialogPreview.getInfoAktif()

	if not item then 
		warn("[SkripDialogPreview] getInfoAktif() nil! Data item tidak terbaca.")
		return 
	end

	-- =========================================================================
	-- 1. LOGIKA WISHLIST
	-- =========================================================================
	local function updateWishlistUI()
		if not tombolWishlist then return end
		if WishlistState.isWishlisted(item.Id) then
			tombolWishlist.Text = "★"
			tombolWishlist.TextColor3 = Color3.fromRGB(255, 215, 0)
		else
			tombolWishlist.Text = "☆"
			tombolWishlist.TextColor3 = Color3.fromRGB(255, 255, 255)
		end
	end

	updateWishlistUI()

	if tombolWishlist then
		tombolWishlist.MouseButton1Click:Connect(function()
			print("[SkripDialogPreview] Tombol Wishlist diklik!")
			WishlistState.toggle(item.Id)
			updateWishlistUI()

			local ukuranAsli = tombolWishlist.Size
			tombolWishlist.Size = UDim2.new(ukuranAsli.X.Scale, ukuranAsli.X.Offset * 1.2, ukuranAsli.Y.Scale, ukuranAsli.Y.Offset * 1.2)
			TweenService:Create(tombolWishlist, TweenInfo.new(0.2, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
				Size = ukuranAsli
			}):Play()
		end)
	else
		warn("[SkripDialogPreview] TombolWishlist tidak ditemukan di dialog!")
	end

	-- =========================================================================
	-- 2. LOGIKA TRY / TAKE OFF
	-- =========================================================================
	local function updateTryButton()
		if not tombolTry then return end
		if KatalogState.apakahItemAktif(item.Id) then
			tombolTry.Text = "Take Off"
			tombolTry.BackgroundColor3 = Color3.fromRGB(200, 50, 50)
		else
			tombolTry.Text = "Try"
			tombolTry.BackgroundColor3 = Color3.fromRGB(50, 200, 50)
		end
	end

	updateTryButton()

	local connState = KatalogState.StateChanged.Event:Connect(updateTryButton)
	dialog.Destroying:Connect(function()
		connState:Disconnect()
	end)

	if tombolTry then
		tombolTry.MouseButton1Click:Connect(function()
			print("[SkripDialogPreview] Tombol Try diklik!")
			if KatalogState.apakahItemAktif(item.Id) then
				DialogPreview.triggerAksi("TakeOff")
			else
				DialogPreview.triggerAksi("Try")
			end
		end)
	end

	-- =========================================================================
	-- 3. LOGIKA BUY
	-- =========================================================================
	if tombolBuy then
		tombolBuy.MouseButton1Click:Connect(function()
			DialogPreview.triggerAksi("Buy")
		end)
	end

	-- =========================================================================
	-- 4. LOGIKA SEE ITEMS
	--    🆕 v2.6 — dorong halaman yang sedang tampil ke riwayat, lalu buka
	--    halaman baru. Kalau dialog ini berasal dari kartu Related/Recommended
	--    (dipasang di lapisan), tutup dulu supaya panel baru tidak tertutup.
	-- =========================================================================
	if tombolSeeItems then
		tombolSeeItems.MouseButton1Click:Connect(function()
			print("[Dialog] Membuka See Items...")

			local kategori = kartu and kartu:GetAttribute("Kategori") or nil
			-- 🆕 r25 — teruskan sub-kategori dari kartu supaya SeeItems bisa
			-- membedakan alur 2D/3D per sub (mis. Kotak_Body|Characters → 3D).
			local subId = kartu and kartu:GetAttribute("SubId") or nil

			-- 🆕 r23: dialog dari kartu katalog kini juga lahir di lapisan
			-- (LapisanDialogKatalog), jadi harus ditutup dengan aturan yang sama.
			local induk = dialog.Parent
			if induk and (induk.Name == NAMA_LAPISAN or induk.Name == NAMA_LAPISAN_KATALOG) then
				DialogPreview.tutup()
			end

			SeeItems.buka(item, { dorong = true, kategori = kategori, subId = subId })
		end)
		print("[SkripDialogPreview] Tombol SeeItems berhasil dipasang!")
	else
		warn("[SkripDialogPreview] GAGAL: TombolSeeItems tidak ditemukan di DialogTemplate!")
	end
end

-- =============================================================================
-- DETEKSI DIALOG BARU
-- =============================================================================
local function pantau(container, label)
	if not container then return end
	print("🔍 [SkripDialogPreview] Mulai memantau:", label)
	container.DescendantAdded:Connect(function(anak)
		if anak.Name == "DialogInstance" and anak:IsA("Frame") then
			print("✨ [SkripDialogPreview] Dialog baru terdeteksi di", label)
			task.defer(pasangEventDialog, anak)
		end
	end)
end

local function pantauDialog()
	local gui = player:WaitForChild("PlayerGui")

	-- 🩹 Tahan rujukan yang sudah dipasang, supaya satu instance tidak
	-- dipantau dua kali, sementara instance BARU tetap ikut dipantau.
	local sudahDipantau = {}

	local function pantauSekali(container, label)
		if not container then return end
		if sudahDipantau[container] then return end
		sudahDipantau[container] = true
		pantau(container, label)
	end

	local function sambungSemua()
		local mainGui = gui:FindFirstChild("MainGui")
		if mainGui then
			local bigBox = mainGui:FindFirstChild("BigBox")
			local halaman = bigBox and bigBox:FindFirstChild("HalamanKatalog")
			local scroller = halaman and halaman:FindFirstChild("ItemScroller")

			if scroller then
				pantauSekali(scroller, "ItemScroller")
			end

			-- 🆕 r23 — Dialog kartu katalog lahir di lapisan LapisanDialogKatalog
			-- (anak MainGui), bukan di dalam kartu — pantau MainGui supaya event
			-- tombolnya (termasuk TombolSeeItems) tetap terpasang.
			pantauSekali(mainGui, "MainGui")
		end

		-- 🆕 v2.6 — Dialog kartu Related/Recommended lahir di dalam PanelSeeItems.
		local panelSeeItems = gui:FindFirstChild("PanelSeeItems")
		if panelSeeItems then
			pantauSekali(panelSeeItems, "PanelSeeItems")
		end
	end

	sambungSemua()

	-- =====================================================================
	-- 🔁 PENTING — GUI DIKLON ULANG SAAT RESPAWN.
	--
	--    Skrip ini hidup di PlayerScripts (tidak ikut di-reset), sedangkan
	--    MainGui dulu punya ResetOnSpawn = true: Roblox MENGHANCURKAN lalu
	--    mengklon ulang MainGui setiap respawn. Rujukan mainGui di sini jadi
	--    menunjuk instance mati, sehingga dialog baru tidak pernah terpasang —
	--    akibatnya tombol Try On mati untuk SEMUA item, sementara Take Off dari
	--    Panel Item Aktif (skripnya ikut diklon ulang) tetap jalan. Hanya rejoin
	--    yang menyembuhkan, karena skrip ini ikut dimulai ulang.
	--
	--    ResetOnSpawn kini dimatikan, dan sebagai lapis kedua pemantauan
	--    diulang setiap kali isi PlayerGui berubah.
	-- =====================================================================
	gui.ChildAdded:Connect(function()
		task.defer(sambungSemua)
	end)

	gui.ChildRemoved:Connect(function()
		task.defer(sambungSemua)
	end)

	-- Jaring pengaman tambahan: kalau instance yang dipantau hilang tanpa
	-- memicu ChildRemoved pada PlayerGui (mis. dihancurkan dari dalam),
	-- sambungkan ulang secara berkala. Murah, hanya memeriksa FindFirstChild.
	task.spawn(function()
		while true do
			task.wait(3)
			sambungSemua()
		end
	end)
end

task.spawn(pantauDialog)
