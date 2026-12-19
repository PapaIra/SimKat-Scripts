-- PanelKonfirmasiReset/SkripKotakKonfirmasi (LocalScript)
-- v2.1 — client validate rename kosong
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local KatalogState      = require(ReplicatedStorage:WaitForChild("KatalogState"))
local eventAmbilBaju    = ReplicatedStorage:WaitForChild("AmbilBajuLive")

local panel = script.Parent
local judul       = panel:WaitForChild("Judul")
local pesan       = panel:WaitForChild("Pesan")
local namaInput   = panel:FindFirstChild("NamaInput")
local tombolYa    = panel:WaitForChild("TombolYa")
local tombolTidak = panel:WaitForChild("TombolTidak")
local tombolTutup = panel:WaitForChild("TombolTutup")

local mainGui = script:FindFirstAncestorOfClass("ScreenGui")

-- 🆕 Buat BindableEvents — selalu Instance.new (auto-created)
local bukaKonfirmasi = script:FindFirstChild("BukaKonfirmasiReset")
if not bukaKonfirmasi then
	bukaKonfirmasi = Instance.new("BindableEvent")
	bukaKonfirmasi.Name = "BukaKonfirmasiReset"
	bukaKonfirmasi.Parent = script
end

local hasilEvent = script:FindFirstChild("HasilKonfirmasi")
if not hasilEvent then
	hasilEvent = Instance.new("BindableEvent")
	hasilEvent.Name = "HasilKonfirmasi"
	hasilEvent.Parent = script
end

local konteksSaatIni = nil
local modeInput = false
local sedangProses = false
local pesanAsli = ""

-- =============================================================================
-- BUKA
-- =============================================================================
local function buka(data)
	data = data or {}
	konteksSaatIni = data.konteks
	modeInput = (data.mode == "input")
	pesanAsli = data.pesan or ""

	judul.Text = data.judul or "Konfirmasi"
	pesan.Text = pesanAsli

	if namaInput then
		namaInput.Visible = modeInput
		if modeInput then
			namaInput.Text = data.defaultValue or ""
		end
	end

	if modeInput and tombolYa then
		tombolYa.Text = data.labelYa or "Simpan"
	elseif tombolYa then
		tombolYa.Text = data.labelYa or "Ya"
	end

	panel.Visible = true
	print("[KotakKonfirmasi] Buka | mode:", modeInput and "input" or "confirm")
end

-- Restore pesan asli saat user ngetik
if namaInput then
	namaInput:GetPropertyChangedSignal("Text"):Connect(function()
		if pesanAsli and pesan.Text ~= pesanAsli and namaInput.Text ~= "" then
			pesan.Text = pesanAsli
		end
	end)
end

-- =============================================================================
-- TUTUP
-- =============================================================================
local function tutup()
	panel.Visible = false
	konteksSaatIni = nil
	print("[KotakKonfirmasi] Tutup")
end

tombolTutup.MouseButton1Click:Connect(tutup)

tombolTidak.MouseButton1Click:Connect(function()
	if konteksSaatIni and konteksSaatIni.aksi then
		hasilEvent:Fire({ konteks = konteksSaatIni, dibatalkan = true })
	end
	tutup()
end)

-- =============================================================================
-- YA — VALIDATE + FIRE
-- =============================================================================
tombolYa.MouseButton1Click:Connect(function()
	if sedangProses then
		print("[KotakKonfirmasi] Sedang proses — klik diabaikan")
		return
	end

	if konteksSaatIni and konteksSaatIni.aksi then
		-- 🆕 Client validate: Rename tidak boleh kosong
		if modeInput and konteksSaatIni.aksi == "Rename" then
			local nilai = namaInput and namaInput.Text or ""
			if string.match(nilai, "^%s*$") then
				pesan.Text = "Nama tidak boleh kosong — isi atau klik Batal"
				return
			end
		end

		-- Save: empty diperbolehkan (server fallback "Outfit N")

		sedangProses = true
		local nilai = modeInput and (namaInput and namaInput.Text or "") or true
		hasilEvent:Fire({
			konteks = konteksSaatIni,
			nilai = nilai,
		})
		tutup()
	else
		-- Legacy flow: Reset
		local panelDialog = mainGui and mainGui:FindFirstChild("PanelDialogItem")
		if panelDialog then panelDialog.Visible = false end
		KatalogState.resetSemua()
		eventAmbilBaju:FireServer("Reset", nil, "Reset")
		tutup()
	end

	task.delay(2, function() sedangProses = false end)
end)

bukaKonfirmasi.Event:Connect(buka)

print("[SkripKotakKonfirmasi] v2.1 siap (client validate + auto-create BindableEvents)")
