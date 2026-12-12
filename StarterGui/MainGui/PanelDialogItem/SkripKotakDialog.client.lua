-- =============================================================================
-- 🎴 SKRIP KOTAK DIALOG ITEM (r13)
--    LocalScript di PanelDialogItem
-- =============================================================================
--
--  PERUBAHAN r13
--
--  1. HARGA selalu diformat jadi TEKS.
--     Untuk item bawaan, harga bisa berupa ANGKA 0. `data.harga or "-"` TIDAK
--     menolong, karena 0 itu truthy di Lua — jadi angkanya tetap terkirim ke
--     properti Text dan fungsi buka() berhenti di situ.
--
--  2. propertiDesc IKUT DIKIRIM saat Take Off.
--     Server memakainya untuk mengenali body part. Tanpa ini, body part
--     bawaan tidak bisa dikenali jalur mana yang harus dipakai.
--
--  3. Take Off item BAWAAN menunggu konfirmasi server (tidak optimistis),
--     supaya kalau server gagal melepasnya, thumbnail tidak hilang diam-diam.
-- =============================================================================

local ReplicatedStorage  = game:GetService("ReplicatedStorage")
local MarketplaceService = game:GetService("MarketplaceService")
local Players            = game:GetService("Players")

local KatalogState   = require(ReplicatedStorage:WaitForChild("KatalogState"))
local eventAmbilBaju = ReplicatedStorage:WaitForChild("AmbilBajuLive")

local panel = script.Parent

local thumbnail     = panel:WaitForChild("Thumbnail")
local namaItem      = panel:WaitForChild("NamaItem")
local hargaItem     = panel:WaitForChild("HargaItem")
local statusItem    = panel:WaitForChild("StatusItem")
local tombolTakeOff = panel:WaitForChild("TombolTakeOff")
local tombolBuy     = panel:WaitForChild("TombolBuy")
local tombolTutup   = panel:WaitForChild("TombolTutup")

local player = Players.LocalPlayer
local itemAktifSekarang = nil

-- BindableEvent
local bukaDialog = Instance.new("BindableEvent")
bukaDialog.Name = "BukaDialogItem"
bukaDialog.Parent = script

-- =============================================================================
-- 🔧 PEMBANTU TEKS
-- =============================================================================
local function keTeks(nilai, kalauKosong)
	if nilai == nil then return kalauKosong end
	if type(nilai) == "string" then
		if nilai == "" then return kalauKosong end
		return nilai
	end
	return tostring(nilai)
end

-- 0 → "Free" (item gratis), angka lain → "󰀂 N" (ikon Robux)
local function formatHarga(nilai)
	if nilai == nil then return "-" end

	if type(nilai) == "number" then
		if nilai <= 0 then return "Free" end
		return "\u{E002} " .. tostring(nilai)
	end

	if type(nilai) == "string" then
		if nilai == "" then return "-" end
		return nilai
	end

	return tostring(nilai)
end

-- =============================================================================
-- BUKA
-- =============================================================================
local function buka(data)
	if not data then return end
	itemAktifSekarang = data

	-- Siapkan semua teks lebih dulu, supaya tidak ada nilai mentah yang
	-- dikirim ke properti Text.
	local teksNama  = keTeks(data.nama, "-")
	local teksHarga = formatHarga(data.harga)
	local teksStatus, warnaStatus, tampilBeli

	if data.sumber == "Bawaan" then
		teksStatus  = "Bawaan"
		warnaStatus = Color3.fromRGB(180, 180, 180)
		tampilBeli  = false
	else
		teksStatus  = "Sedang Dipakai"
		warnaStatus = Color3.fromRGB(85, 255, 127)
		tampilBeli  = true
	end

	-- Status lebih dulu, jadi informasi intinya selalu tampil
	statusItem.Text = teksStatus
	statusItem.TextColor3 = warnaStatus
	tombolBuy.Visible = tampilBeli

	namaItem.Text  = teksNama
	hargaItem.Text = teksHarga
	thumbnail.Image = keTeks(data.gambar, "")

	-- =========================================================================
	-- ✅ HARGA ITEM BAWAAN: JANGAN PERCAYA ANGKA 0 DARI HASIL DETEKSI
	--
	--    MarketplaceService mengembalikan PriceInRobux = nil (BUKAN 0) untuk
	--    item yang tidak sedang dijual. Deteksi item bawaan mengubah nil itu
	--    menjadi 0, dan 0 ditampilkan sebagai "Free" — padahal itemnya jelas
	--    berharga.
	--
	--    Jadi untuk item bawaan, harga diambil ulang LANGSUNG dari client.
	-- =========================================================================
	if data.sumber == "Bawaan" and type(data.itemId) == "number"
		and type(data.harga) == "number" and data.harga <= 0 then
		task.spawn(function()
			local sukses, info = pcall(function()
				return MarketplaceService:GetProductInfo(data.itemId, Enum.InfoType.Asset)
			end)

			-- Pastikan panel masih menampilkan item yang sama
			if not itemAktifSekarang or itemAktifSekarang.itemId ~= data.itemId then
				return
			end

			if sukses and info and info.PriceInRobux ~= nil then
				hargaItem.Text = formatHarga(info.PriceInRobux)
				print("[KotakDialog] Harga diperbarui:", info.PriceInRobux)
			else
				hargaItem.Text = "Tidak dijual"
				print("[KotakDialog] Harga tidak tersedia dari API untuk", data.itemId)
			end
		end)
	end

	panel.Visible = true
	print("[KotakDialog] Buka:", teksNama, "| harga:", teksHarga,
		"| sumber:", tostring(data.sumber))
end

-- =============================================================================
-- TUTUP
-- =============================================================================
local function tutup()
	panel.Visible = false
	itemAktifSekarang = nil
	print("[KotakDialog] Tutup")
end

tombolTutup.MouseButton1Click:Connect(tutup)

-- =============================================================================
-- TAKE OFF
-- =============================================================================
tombolTakeOff.MouseButton1Click:Connect(function()
	if not itemAktifSekarang then return end

	local itemId   = itemAktifSekarang.itemId
	local kategori = itemAktifSekarang.kategori
	local sumber   = itemAktifSekarang.sumber

	-- Lewati kartu "Body" (penanda avatar, bukan item)
	if itemId == 0 or kategori == "Body" then
		print("[KotakDialog] Lewati kartu Body")
		tutup()
		return
	end

	print("[KotakDialog] TakeOff:", itemId, kategori, "| sumber:", tostring(sumber))

	local dataItem = {
		nama          = itemAktifSekarang.nama,
		harga         = itemAktifSekarang.harga,
		gambar        = itemAktifSekarang.gambar,
		kategori      = kategori,
		tipe          = itemAktifSekarang.tipe,
		slot          = itemAktifSekarang.slot,
		slotKunci     = itemAktifSekarang.slotKunci,
		accessoryType = itemAktifSekarang.accessoryType,
		propertiDesc  = itemAktifSekarang.propertiDesc,
		sumber        = sumber,
	}

	if sumber == "Bawaan" then
		-- ✅ Item bawaan: panel menunggu konfirmasi server.
		print("[KotakDialog] Item bawaan — menunggu konfirmasi server")
	else
		-- Item Try: hapus langsung supaya terasa responsif
		KatalogState.hapusItemAktif(itemId)
	end

	eventAmbilBaju:FireServer("Lepas", itemId, kategori, dataItem)
	tutup()
end)

-- =============================================================================
-- BELI
-- =============================================================================
tombolBuy.MouseButton1Click:Connect(function()
	if not itemAktifSekarang then return end
	local itemId = itemAktifSekarang.itemId

	-- Kartu "Body" bukan aset, tidak bisa dibeli
	if type(itemId) ~= "number" then
		print("[KotakDialog] Bukan aset ber-ID angka — tidak bisa dibeli:", tostring(itemId))
		return
	end

	print("[KotakDialog] Beli:", itemId)

	pcall(function()
		MarketplaceService:PromptPurchase(player, itemId)
	end)

	tutup()
end)

bukaDialog.Event:Connect(buka)

print("[SkripKotakDialog] Siap (r13)")