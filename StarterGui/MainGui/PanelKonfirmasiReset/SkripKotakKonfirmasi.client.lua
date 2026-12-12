-- =============================================================================
-- 🎴 SKRIP KOTAK KONFIRMASI RESET
--    LocalScript di PanelKonfirmasiReset
-- =============================================================================
--
--  Perubahan kecil:
--    - Panel dialog item ditutup dulu supaya tidak ada panel menggantung.
--    - KatalogState.resetSemua() dipanggil, lalu server mengerjakan Reset.
--      Panel akan terisi ulang oleh SkripItemBawaan lewat sinyal ResetSelesai.
-- =============================================================================

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local KatalogState   = require(ReplicatedStorage:WaitForChild("KatalogState"))
local eventAmbilBaju = ReplicatedStorage:WaitForChild("AmbilBajuLive")

local panel = script.Parent

local judul       = panel:WaitForChild("Judul")
local pesan       = panel:WaitForChild("Pesan")
local tombolYa    = panel:WaitForChild("TombolYa")
local tombolTidak = panel:WaitForChild("TombolTidak")
local tombolTutup = panel:WaitForChild("TombolTutup")

local mainGui = script:FindFirstAncestorOfClass("ScreenGui")

-- =============================================================================
-- 📡 BINDABLE EVENT
-- =============================================================================
local bukaKonfirmasi = Instance.new("BindableEvent")
bukaKonfirmasi.Name = "BukaKonfirmasiReset"
bukaKonfirmasi.Parent = script

-- =============================================================================
-- 🎴 BUKA
-- =============================================================================
local function buka(data)
	data = data or {}
	judul.Text = data.judul or "Reset Karakter?"
	pesan.Text = data.pesan or "Semua item Try akan dilepas dan karakter kembali ke avatar asli. Yakin?"
	panel.Visible = true
	print("[KotakKonfirmasi] Buka")
end

-- =============================================================================
-- 🔒 TUTUP
-- =============================================================================
local function tutup()
	panel.Visible = false
	print("[KotakKonfirmasi] Tutup")
end

-- =============================================================================
-- 🖱️ HANDLER
-- =============================================================================
tombolTutup.MouseButton1Click:Connect(tutup)
tombolTidak.MouseButton1Click:Connect(tutup)

-- Penjaga klik ganda. Tanpa ini, dua klik cepat mengirim DUA perintah Reset;
-- Reset kedua berjalan di atas avatar yang sudah dipulihkan dan bisa membuat
-- keadaan panel dan karakter tidak sinkron (Problem 3).
local sedangReset = false

tombolYa.MouseButton1Click:Connect(function()
	if sedangReset then
		print("[KotakKonfirmasi] Reset sedang berjalan — klik diabaikan")
		return
	end
	sedangReset = true

	print("[KotakKonfirmasi] Ya — Reset!")

	-- Tutup panel dialog item kalau sedang terbuka
	local panelDialog = mainGui and mainGui:FindFirstChild("PanelDialogItem")
	if panelDialog then
		panelDialog.Visible = false
	end

	-- Bersihkan panel lebih dulu supaya tidak ada sisa item Try yang
	-- menggantung. Panel akan terisi ulang oleh SkripItemBawaan lewat
	-- sinyal ResetSelesai dari server.
	KatalogState.resetSemua()
	eventAmbilBaju:FireServer("Reset", nil, "Reset")
	tutup()

	-- Kunci dibuka lagi setelah cukup lama untuk server menyelesaikan Reset.
	task.delay(3, function()
		sedangReset = false
	end)
end)

bukaKonfirmasi.Event:Connect(buka)

print("[SkripKotakKonfirmasi] Siap")

