-- =============================================================================
-- 🛍️ SKRIP SEE ITEMS — HANDLER UI (v1.5 — Riwayat di Modul)
--    LocalScript di StarterGui.PanelSeeItems
-- =============================================================================
--  PERUBAHAN v1.6 (Tugas 8-11-26)
--    • Klik/tap di luar MainFrame kini juga berlaku di perangkat sentuh.
--      Sebelumnya cek gameProcessed membuat ketukan di HP tidak pernah
--      menutup panel, karena ketukan di UI selalu dianggap processed.
--
--  PERUBAHAN v1.5 (Tugas 8-11-26, Tahap 1)
--    Tumpukan riwayat halaman See Items kini disimpan di modul SeeItems
--    (SeeItems.riwayat), bukan di skrip ini. Alasannya: halaman baru juga
--    dibuka dari SkripDialogPreview (setelah kartu Related/Recommended
--    diklik), sehingga riwayat harus dimiliki modul bersama — bukan salah
--    satu skrip.
--      • TombolBack  → SeeItems.kembali()   (1 halaman sebelumnya)
--      • TombolClose → SeeItems.tutup()     (langsung ke ItemScroller)
--    Klik di luar panel dan tombol Escape kini juga tidak menutup panel
--    selama Dialog kartu masih terbuka.
-- =============================================================================

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local CoreClient = ReplicatedStorage:WaitForChild("CoreClient")
local SeeItems = require(CoreClient:WaitForChild("SeeItems"))

local panel = script.Parent
local mainFrame = panel:WaitForChild("MainFrame")
local tombolClose = mainFrame:WaitForChild("TombolClose")
local tombolBack = mainFrame:WaitForChild("TombolBack", 3) -- wait max 3s

-- =============================================================================
-- TOMBOL CLOSE (X) — langsung kembali ke ItemScroller
-- =============================================================================
tombolClose.MouseButton1Click:Connect(function()
	SeeItems.tutup()
end)

-- =============================================================================
-- TOMBOL BACK — 1 halaman See Items sebelumnya
-- =============================================================================
if tombolBack then
	tombolBack.MouseButton1Click:Connect(function()
		SeeItems.kembali()
	end)
else
	warn("[SkripSeeItems] TombolBack tidak ditemukan di MainFrame!")
end

-- =============================================================================
-- KLIK DI LUAR AREA MAINFRAME
-- =============================================================================
local bisaTutup = false
task.delay(0.1, function() bisaTutup = true end)

UserInputService.InputBegan:Connect(function(input, gameProcessed)
	-- 🆕 v1.6 — gameProcessed SENGAJA tidak dipakai untuk menolak. Di perangkat
	-- sentuh hampir semua ketukan dianggap "processed", sehingga panel tidak
	-- pernah tertutup saat ditap di luar MainFrame. Konsisten dengan klik1.
	if not bisaTutup then return end
	if not panel.Enabled then return end
	-- Jangan menutup panel selagi Dialog kartu Related/Recommended terbuka.
	if SeeItems.dialogKartuAktif then return end

	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		local pos = input.Position
		local absPos = mainFrame.AbsolutePosition
		local absSize = mainFrame.AbsoluteSize

		local diDalam = (pos.X >= absPos.X and pos.X <= absPos.X + absSize.X)
			and (pos.Y >= absPos.Y and pos.Y <= absPos.Y + absSize.Y)

		if not diDalam then
			SeeItems.tutup()
		end
	end
end)

-- =============================================================================
-- TOMBOL ESCAPE
-- =============================================================================
UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if gameProcessed then return end
	if input.KeyCode == Enum.KeyCode.Escape and panel.Enabled then
		if SeeItems.dialogKartuAktif then return end
		SeeItems.tutup()
	end
end)

print("[SkripSeeItems] v1.6 (Klik luar juga di perangkat sentuh) Siap")
