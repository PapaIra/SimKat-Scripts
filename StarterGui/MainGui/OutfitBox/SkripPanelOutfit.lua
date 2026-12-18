-- OutfitBox/SkripPanelOutfit (LocalScript)
-- v3.0 — Tahap 3: dynamic list, + card, trash mode, menu, dialog
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local OutfitState   = require(ReplicatedStorage:WaitForChild("OutfitState"))
local eventAction   = ReplicatedStorage:WaitForChild("OutfitAction")
local eventPanel    = ReplicatedStorage:WaitForChild("OutfitPanelUpdate")
local kartuTemplate = ReplicatedStorage:WaitForChild("KotakOutfitTemplate")
local plusTemplate  = ReplicatedStorage:WaitForChild("KotakOutfitPlusTemplate")

local pemain = Players.LocalPlayer
local panel = script.Parent
local scroller = panel:WaitForChild("OutfitScroller")
local tombolTrash = panel:FindFirstChild("TombolTrash")

local mainGui = script:FindFirstAncestorOfClass("ScreenGui")

-- Referensi dialog konfirmasi
local panelKonfirmasi = mainGui and mainGui:FindFirstChild("PanelKonfirmasiReset")
local skripKonfirmasi = panelKonfirmasi and panelKonfirmasi:FindFirstChild("SkripKotakKonfirmasi")
local bukaDialog = skripKonfirmasi and skripKonfirmasi:FindFirstChild("BukaKonfirmasiReset")
local hasilEvent = skripKonfirmasi and skripKonfirmasi:FindFirstChild("HasilKonfirmasi")

-- Menu aktif (dropdown)
local menuAktif = nil
local backdropAktif = nil

local function tutupMenu()
	if menuAktif then menuAktif:Destroy() menuAktif = nil end
	if backdropAktif then backdropAktif:Destroy() backdropAktif = nil end
end

-- =============================================================================
-- BUKA DIALOG
-- =============================================================================
local function bukaDialogSimpan()
	if not bukaDialog then
		warn("[OutfitPanel] Dialog tidak tersedia")
		return
	end
	local defaultNama = "Outfit " .. (OutfitState.countAktif() + 1)
	bukaDialog:Fire({
		judul = "Simpan Outfit",
		pesan = "Beri nama outfit ini:",
		mode = "input",
		defaultValue = defaultNama,
		maxLength = 20,
		labelYa = "Simpan",
		konteks = { aksi = "Simpan" },
	})
end

local function bukaDialogRename(id, namaLama)
	if not bukaDialog then return end
	bukaDialog:Fire({
		judul = "Ganti Nama",
		pesan = "Nama baru untuk outfit ini:",
		mode = "input",
		defaultValue = namaLama or "",
		maxLength = 20,
		labelYa = "Simpan",
		konteks = { aksi = "Rename", id = id },
	})
end

local function bukaDialogHapusPermanen(id, nama)
	if not bukaDialog then return end
	bukaDialog:Fire({
		judul = "Hapus Permanen?",
		pesan = '"' .. tostring(nama or "Outfit") .. '" akan dihapus selamanya. Tidak bisa dipulihkan.',
		mode = "confirm",
		labelYa = "Hapus",
		konteks = { aksi = "HapusPermanen", id = id },
	})
end

-- =============================================================================
-- MENU DROPDOWN
-- =============================================================================
local function bukaMenu(kartu, id, nama, isTrash)
	tutupMenu()

	local items = {}
	if isTrash then
		items = {
			{ teks = "Pulihkan", aksi = "Pulihkan", warn = false },
			{ teks = "Hapus Permanen", aksi = "HapusPermanen", warn = true },
		}
	else
		items = {
			{ teks = "Rename", aksi = "Rename", warn = false },
			{ teks = "Hapus", aksi = "Hapus", warn = true },
		}
	end

	-- Backdrop tutup saat klik luar
	local backdrop = Instance.new("TextButton")
	backdrop.Name = "OutfitMenuBackdrop"
	backdrop.Size = UDim2.new(1, 0, 1, 0)
	backdrop.BackgroundTransparency = 1
	backdrop.Text = ""
	backdrop.ZIndex = 200
	backdrop.AutoButtonColor = false
	backdrop.Parent = mainGui
	backdrop.MouseButton1Click:Connect(tutupMenu)
	backdropAktif = backdrop

	-- Menu frame
	local menu = Instance.new("Frame")
	menu.Name = "OutfitMenu"
	menu.Size = UDim2.new(0, 180, 0, #items * 44 + 8)
	menu.BackgroundColor3 = Color3.fromRGB(30, 30, 40)
	menu.BorderSizePixel = 0
	menu.ZIndex = 201
	menu.Parent = mainGui

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = menu

	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 1.5
	stroke.Color = Color3.fromRGB(58, 58, 69)
	stroke.Parent = menu

	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 4)
	layout.Parent = menu

	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 4)
	pad.PaddingBottom = UDim.new(0, 4)
	pad.PaddingLeft = UDim.new(0, 4)
	pad.PaddingRight = UDim.new(0, 4)
	pad.Parent = menu

	-- Position anchored ke tombol menu kartu
	local btn = kartu:FindFirstChild("TombolMenu")
	if btn then
		local absPos = btn.AbsolutePosition
		local absSize = btn.AbsoluteSize
		menu.AnchorPoint = Vector2.new(1, 0)
		menu.Position = UDim2.new(0, absPos.X + absSize.X, 0, absPos.Y + absSize.Y + 4)
	else
		menu.Position = UDim2.new(0, 100, 0, 100)
	end

	for _, item in ipairs(items) do
		local btnItem = Instance.new("TextButton")
		btnItem.Name = "MenuItem_" .. item.aksi
		btnItem.Size = UDim2.new(1, 0, 0, 44)
		btnItem.BackgroundColor3 = item.warn
			and Color3.fromRGB(60, 30, 30)
			or Color3.fromRGB(45, 45, 55)
		btnItem.BorderSizePixel = 0
		btnItem.Text = item.teks
		btnItem.TextColor3 = item.warn
			and Color3.fromRGB(255, 150, 150)
			or Color3.fromRGB(240, 240, 240)
		btnItem.TextSize = 14
		btnItem.Font = Enum.Font.Gotham
		btnItem.ZIndex = 202
		btnItem.Parent = menu

		local cornerI = Instance.new("UICorner")
		cornerI.CornerRadius = UDim.new(0, 6)
		cornerI.Parent = btnItem

		btnItem.MouseButton1Click:Connect(function()
			tutupMenu()
			if item.aksi == "Rename" then
				bukaDialogRename(id, nama)
			elseif item.aksi == "Hapus" then
				-- Soft delete — reversible, no confirm
				eventAction:FireServer("Hapus", id)
			elseif item.aksi == "Pulihkan" then
				eventAction:FireServer("Pulihkan", id)
			elseif item.aksi == "HapusPermanen" then
				bukaDialogHapusPermanen(id, nama)
			end
		end)
	end

	menuAktif = menu
end

-- =============================================================================
-- PAKAI SLOT
-- =============================================================================
local function pakaiOutfit(id)
	if OutfitState.isSibuk() then
		print("[OutfitPanel] Sibuk, abaikan")
		return
	end
	if OutfitState.getSedangPakai() then
		print("[OutfitPanel] Proses lain berjalan")
		return
	end

	OutfitState.setSedangPakai(id)
	eventAction:FireServer("Pakai", id)
	print("[OutfitPanel] Request Pakai id:", id)

	task.delay(12, function()
		if OutfitState.getSedangPakai() == id then
			warn("[OutfitPanel] Timeout — clear loading state id", id)
			OutfitState.setSedangPakai(nil)
		end
	end)
end

-- =============================================================================
-- RENDER
-- =============================================================================
local function render()
	tutupMenu()
	for _, anak in ipairs(scroller:GetChildren()) do
		if anak:IsA("Frame") and (
			string.match(anak.Name, "^OutfitCard_") or anak.Name == "OutfitCard_Plus"
		) then
			anak:Destroy()
		end
	end

	local mode = OutfitState.getMode()
	local sibuk = OutfitState.isSibuk()
	local sedangPakai = OutfitState.getSedangPakai()
	local total = 0

	local function tambahPlusCard()
		local plus = plusTemplate:Clone()
		plus.Name = "OutfitCard_Plus"
		plus.LayoutOrder = 0
		plus.Visible = true
		plus:SetAttribute("IsPlus", true)

		plus.MouseButton1Click:Connect(function()
			if sibuk or sedangPakai then return end
			bukaDialogSimpan()
		end)
		plus.Parent = scroller
		total += 1
	end

	if mode == "active" then
		tambahPlusCard()

		local daftar = OutfitState.getAktif()
		for urutan, entri in ipairs(daftar) do
			local kartu = kartuTemplate:Clone()
			kartu.Name = "OutfitCard_" .. entri.id
			kartu.LayoutOrder = urutan
			kartu.Visible = true
			kartu:SetAttribute("Id", entri.id)
			kartu:SetAttribute("Sumber", entri.sumber or "personal")

			local lblNama   = kartu:FindFirstChild("NamaLabel")
			local lblSlot   = kartu:FindFirstChild("SlotLabel")
			local lblJumlah = kartu:FindFirstChild("JumlahLabel")
			local thumb     = kartu:FindFirstChild("Thumbnail")
			local btnPakai  = kartu:FindFirstChild("TombolPakai")
			local btnMenu   = kartu:FindFirstChild("TombolMenu")

			if lblSlot then lblSlot.Text = "Outfit" end
			if lblNama then lblNama.Text = entri.nama or "Outfit" end
			if lblJumlah then lblJumlah.Text = tostring(entri.jumlahItem or 0) .. " item" end
			if thumb then thumb.Image = entri.thumbnail or "" end

			if btnPakai then
				btnPakai.Visible = true
				local loading = (sedangPakai == entri.id)
				local locked = sibuk or (sedangPakai ~= nil and not loading)
				if loading then
					btnPakai.Text = "Memuat..."
					btnPakai.Active = false
				else
					btnPakai.Text = "Pakai"
					btnPakai.Active = not locked
				end
				btnPakai.MouseButton1Click:Connect(function()
					pakaiOutfit(entri.id)
				end)
			end

			if btnMenu then
				btnMenu.Visible = true
				btnMenu.Active = not (sibuk or sedangPakai ~= nil)
				btnMenu.MouseButton1Click:Connect(function()
					bukaMenu(kartu, entri.id, entri.nama, false)
				end)
			end

			kartu.Parent = scroller
			total += 1
		end

	elseif mode == "trash" then
		local daftar = OutfitState.getTerhapus()
		if #daftar == 0 then
			-- Empty state
			local lbl = Instance.new("TextLabel")
			lbl.Name = "OutfitCard_Empty"
			lbl.Size = UDim2.new(0, 210, 0, 100)
			lbl.BackgroundTransparency = 1
			lbl.Text = "Tidak ada outfit yang dihapus"
			lbl.TextColor3 = Color3.fromRGB(160, 160, 160)
			lbl.TextSize = 16
			lbl.Font = Enum.Font.Gotham
			lbl.LayoutOrder = 0
			lbl.Parent = scroller
			total += 1
		else
			for urutan, entri in ipairs(daftar) do
				local kartu = kartuTemplate:Clone()
				kartu.Name = "OutfitCard_" .. entri.id
				kartu.LayoutOrder = urutan
				kartu.Visible = true
				kartu:SetAttribute("Id", entri.id)
				kartu:SetAttribute("Sumber", entri.sumber or "personal")
				kartu:SetAttribute("Terhapus", true)

				-- Dim card
				kartu.BackgroundColor3 = Color3.fromRGB(25, 25, 35)

				local lblNama   = kartu:FindFirstChild("NamaLabel")
				local lblSlot   = kartu:FindFirstChild("SlotLabel")
				local lblJumlah = kartu:FindFirstChild("JumlahLabel")
				local thumb     = kartu:FindFirstChild("Thumbnail")
				local btnPakai  = kartu:FindFirstChild("TombolPakai")
				local btnMenu   = kartu:FindFirstChild("TombolMenu")

				if lblSlot then
					lblSlot.Text = "Terhapus · " .. tostring(entri.sisaHari or 0) .. " hari lagi"
				end
				if lblNama then lblNama.Text = entri.nama or "Outfit" end
				if lblJumlah then lblJumlah.Text = tostring(entri.jumlahItem or 0) .. " item" end
				if thumb then
					thumb.Image = entri.thumbnail or ""
					thumb.ImageTransparency = 0.5
				end

				if btnPakai then
					btnPakai.Visible = true
					btnPakai.Text = "Pulihkan"
					btnPakai.Active = not sibuk
					btnPakai.MouseButton1Click:Connect(function()
						if sibuk then return end
						eventAction:FireServer("Pulihkan", entri.id)
					end)
				end

				if btnMenu then
					btnMenu.Visible = true
					btnMenu.Active = not sibuk
					btnMenu.MouseButton1Click:Connect(function()
						bukaMenu(kartu, entri.id, entri.nama, true)
					end)
				end

				kartu.Parent = scroller
				total += 1
			end
		end
	end

	-- Update tombol Trash count
	if tombolTrash then
		local n = OutfitState.countTerhapus()
		if mode == "trash" then
			tombolTrash.Text = "← Active (" .. OutfitState.countAktif() .. ")"
		else
			tombolTrash.Text = "🗑 Trash (" .. n .. ")"
		end
	end

	print("[OutfitPanel] Render:", total, "kartu | mode:", mode,
		"| aktif:", OutfitState.countAktif(), "| terhapus:", OutfitState.countTerhapus())
end

-- =============================================================================
-- LISTENER — SERVER RESPONSE
-- =============================================================================
eventPanel.OnClientEvent:Connect(function(data)
	if not data then return end

	if data.aksi == "Daftar" then
		OutfitState.setDaftar(data.daftar)

	elseif data.aksi == "Sukses" then
		print("[OutfitPanel] Sukses:", data.operasi, "id:", tostring(data.id))
		if data.operasi == "Pakai" and OutfitState.getSedangPakai() then
			OutfitState.setSedangPakai(nil)
		end

	elseif data.aksi == "Gagal" then
		warn("[OutfitPanel] Gagal:", data.operasi, "id:", tostring(data.id), "|", data.pesan)
		if data.operasi == "Pakai" and OutfitState.getSedangPakai() then
			OutfitState.setSedangPakai(nil)
		end
	end
end)

-- =============================================================================
-- LISTENER — HASIL DIALOG (dari SkripKotakKonfirmasi)
-- =============================================================================
if hasilEvent then
	hasilEvent.Event:Connect(function(hasil)
		if not hasil or hasil.dibatalkan then return end
		local konteks = hasil.konteks
		if not konteks or not konteks.aksi then return end

		if konteks.aksi == "Simpan" then
			eventAction:FireServer("Simpan", nil, hasil.nilai)
		elseif konteks.aksi == "Rename" then
			eventAction:FireServer("Rename", konteks.id, hasil.nilai)
		elseif konteks.aksi == "HapusPermanen" then
			eventAction:FireServer("HapusPermanen", konteks.id)
		end
	end)
else
	warn("[OutfitPanel] HasilKonfirmasi event tidak ditemukan — dialog callback tidak bekerja")
end

-- =============================================================================
-- LISTENER — ATTRIBUTE OutfitSibuk
-- =============================================================================
pemain:GetAttributeChangedSignal("OutfitSibuk"):Connect(function()
	local sibuk = pemain:GetAttribute("OutfitSibuk") == true
	OutfitState.setSibuk(sibuk)
	if not sibuk and OutfitState.getSedangPakai() then
		OutfitState.setSedangPakai(nil)
	end
end)

-- =============================================================================
-- TOMBOL TRASH (toggle mode)
-- =============================================================================
if tombolTrash then
	tombolTrash.MouseButton1Click:Connect(function()
		local m = OutfitState.getMode()
		OutfitState.setMode(m == "active" and "trash" or "active")
	end)
end

-- =============================================================================
-- REACTIVE RENDER
-- =============================================================================
OutfitState.Changed.Event:Connect(render)

render()
print("[OutfitPanel] Siap (Tahap 3 — My Outfits v1: + card, save, rename, delete, trash)")
