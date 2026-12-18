-- PanelKonfirmasiReset/SkripKotakKonfirmasi (LocalScript)
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local KatalogState      = require(ReplicatedStorage:WaitForChild("KatalogState"))
local eventAmbilBaju    = ReplicatedStorage:WaitForChild("AmbilBajuLive")

local panel = script.Parent
local judul       = panel:WaitForChild("Judul")
local pesan       = panel:WaitForChild("Pesan")
local namaInput   = panel:FindFirstChild("NamaInput")   -- 🆕 TextBox
local tombolYa    = panel:WaitForChild("TombolYa")
local tombolTidak = panel:WaitForChild("TombolTidak")
local tombolTutup = panel:WaitForChild("TombolTutup")

local mainGui = script:FindFirstAncestorOfClass("ScreenGui")

local bukaKonfirmasi = Instance.new("BindableEvent")
bukaKonfirmasi.Name = "BukaKonfirmasiReset"
bukaKonfirmasi.Parent = script

-- 🆕 Callback untuk flow baru (Save/Rename/HapusPermanen)
local hasilEvent = Instance.new("BindableEvent")
hasilEvent.Name = "HasilKonfirmasi"
hasilEvent.Parent = script

local konteksSaatIni = nil
local modeInput = false
local sedangProses = false

local function buka(data)
	data = data or {}
	konteksSaatIni = data.konteks
	modeInput = (data.mode == "input")

	judul.Text = data.judul or "Konfirmasi"
	pesan.Text = data.pesan or ""

	if namaInput then
		namaInput.Visible = modeInput
		if modeInput then
			namaInput.Text = data.defaultValue or ""
			namaInput.MaxLength = data.maxLength or 20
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

tombolYa.MouseButton1Click:Connect(function()
	if sedangProses then
		print("[KotakKonfirmasi] Sedang proses — klik diabaikan")
		return
	end
	sedangProses = true

	if konteksSaatIni and konteksSaatIni.aksi then
		-- New flow: emit hasil untuk panel Outfit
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

print("[SkripKotakKonfirmasi] v2 siap (mode input + legacy reset)")
