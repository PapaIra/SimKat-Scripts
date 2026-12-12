-- =============================================================================
-- 🛒 SKRIP CLONE — KATALOG ITEM (r16 — Clean & Dialog Integration)
--    LocalScript di HalamanKatalog.ItemScroller
-- =============================================================================
--  PERUBAHAN r16 (Cleanup)
--  1. Menghapus seluruh logika UI lama (OverlayTombol, FrameTryBuy, FrameTakeOff).
--  2. Menghapus logika Zoom manual (sudah digantikan HoverPreview ViewportFrame).
--  3. Try/TakeOff/Buy sekarang dipicu via Callback dari DialogPreview.
-- =============================================================================

local ReplicatedStorage  = game:GetService("ReplicatedStorage")
local Players            = game:GetService("Players")
local MarketplaceService = game:GetService("MarketplaceService")
local AssetService       = game:GetService("AssetService")

local eventAmbilBaju    = ReplicatedStorage:WaitForChild("AmbilBajuLive")
local template          = ReplicatedStorage:WaitForChild("ItemSampel")
local ambilKatalog      = ReplicatedStorage:WaitForChild("AmbilKatalog")
-- 🆕 Tahap 2 — ditembak SeeItems saat teks "By <NamaCreator>" di CreatorRow diklik
local eventFilterKreator = ReplicatedStorage:WaitForChild("EventFilterKreator", 10)
local tombolSubTemplate = ReplicatedStorage:WaitForChild("TombolSubTemplate")
local SubKategoriData   = require(ReplicatedStorage:WaitForChild("SubKategoriData"))
local KatalogState      = require(ReplicatedStorage:WaitForChild("KatalogState"))
local SkripKartuItem    = require(script.Parent:WaitForChild("SkripKartuItem"))
local CoreClient        = ReplicatedStorage:WaitForChild("CoreClient")
local DialogPreview     = require(CoreClient:WaitForChild("DialogPreview"))
local HoverPreview      = require(CoreClient:WaitForChild("HoverPreview"))

local STATE = SkripKartuItem.STATE

local scroller = script.Parent
local mainGui  = script:FindFirstAncestorOfClass("ScreenGui")
local player   = Players.LocalPlayer

local NAMA_LABEL_NAMA  = "NamaItem"
local NAMA_LABEL_HARGA = "HargaItem"
local NAMA_GAMBAR      = "GambarItem"

local bento   = mainGui and mainGui:FindFirstChild("BentoContainer", true)
local halaman = mainGui and mainGui:FindFirstChild("HalamanKatalog", true)

-- =============================================================================
-- 🆕 r23 — LAPISAN DIALOG TANPA CLIP (perbaikan kartu terlihat keluar batas)
--
-- MASALAH: ItemScroller ber-ClipsDescendants = false, sehingga kartu yang
-- tergulir keluar area scroller TETAP TERGAMBAR (menonjol keluar batas atas &
-- bawah scroller). Nilai itu dipasang karena Dialog kartu di-parent ke dalam
-- kartu dan ukurannya 2x lebar gambar — kalau di-clip, Dialog terpotong.
--
-- SOLUSI: Dialog dipindahkan ke lapisan layar-penuh yang tidak ter-clip
-- (mekanisme opsi.induk yang sudah dipakai PanelSeeItems), lalu ItemScroller
-- boleh di-clip dengan aman.
-- =============================================================================
local NAMA_LAPISAN_DIALOG = "LapisanDialogKatalog"

local function ambilLapisanDialog()
	local gui = player and player:FindFirstChild("PlayerGui")
	if not gui then return nil end
	local akar = (mainGui and mainGui.Parent == gui) and mainGui or gui:FindFirstChild("MainGui")
	if not akar then return nil end

	local lapisan = akar:FindFirstChild(NAMA_LAPISAN_DIALOG)
	if not lapisan then
		lapisan = Instance.new("Frame")
		lapisan.Name = NAMA_LAPISAN_DIALOG
		lapisan.Size = UDim2.fromScale(1, 1)
		lapisan.Position = UDim2.fromScale(0, 0)
		lapisan.BackgroundTransparency = 1
		lapisan.BorderSizePixel = 0
		lapisan.Active = false          -- klik tetap diteruskan ke bawah
		lapisan.ZIndex = 500            -- di atas scroller (ZIndex 200/250)
		lapisan.ClipsDescendants = false
		lapisan.Parent = akar
	end
	return lapisan
end

-- =============================================================================
-- STATE MODULE-LEVEL
-- =============================================================================
local sedangMemuat     = false
local sedangMemuatLagi = false
local subKategoriAktif = {}
local kategoriAktif    = nil
local subIdAktif       = nil
local adaLagi          = true

-- =============================================================================
-- 🆕 TAHAP 2 — STATE MODE KREATOR
--    modeKreator = { id, nama, tipe, aset, item, namaItem, kategori } atau nil.
--    Selama tidak nil, ItemScroller menampilkan item milik kreator itu saja.
-- =============================================================================
local modeKreator = nil
local barisKreator, tmblA, tmblB
local tampilkanBarisKreator -- diisi di bagian 9B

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
-- 5b. UKURAN GAMBAR ADAPTIF (FACES)
-- =============================================================================
local SASARAN_ISI    = 0.66
local SKALA_MIN      = 0.35
local rasioTersimpan = {}
local antreanUkur    = {}

local function ukurRasio(id, tipe)
	local jenis = (tipe == "Bundle") and "BundleThumbnail" or "Asset"
	local url = string.format("rbxthumb://type=%s&id=%d&w=150&h=150", jenis, id)
	local okE, ei = pcall(function()
		return AssetService:CreateEditableImageAsync(Content.fromUri(url))
	end)
	if not okE or not ei then return nil end
	local okB, buf = pcall(function()
		return ei:ReadPixelsBuffer(Vector2.new(0, 0), ei.Size)
	end)
	if not okB then
		pcall(function() ei:Destroy() end)
		return nil
	end
	local lebar, tinggi = ei.Size.X, ei.Size.Y
	local minX, minY, maksX, maksY = lebar, tinggi, -1, -1
	for y = 0, tinggi - 1, 2 do
		local dasar = y * lebar * 4
		for x = 0, lebar - 1, 2 do
			if buffer.readu8(buf, dasar + x * 4 + 3) > 20 then
				if x < minX then minX = x end
				if x > maksX then maksX = x end
				if y < minY then minY = y end
				if y > maksY then maksY = y end
			end
		end
	end
	pcall(function() ei:Destroy() end)
	if maksX < 0 then return nil end
	return math.max((maksX - minX + 1) / lebar, (maksY - minY + 1) / tinggi)
end

local function terapkanUkuran(gambar, kunci)
	local rasio = rasioTersimpan[kunci]
	if not rasio or rasio <= 0 then return end
	local skala = math.clamp(SASARAN_ISI / rasio, SKALA_MIN, 1)
	gambar.Size = UDim2.fromScale(skala, skala)
	gambar.Position = UDim2.fromScale((1 - skala) * 0.5, (1 - skala) * 0.5)
end

local function mintaUkuran(gambar, id, tipe)
	if not id then return end
	local kunci = string.format("%s:%d", tipe or "?", id)
	if rasioTersimpan[kunci] then
		terapkanUkuran(gambar, kunci)
		return
	end
	table.insert(antreanUkur, { gambar = gambar, id = id, tipe = tipe, kunci = kunci })
end

task.spawn(function()
	while true do
		if #antreanUkur == 0 then
			task.wait(0.4)
		else
			local tugas = table.remove(antreanUkur, 1)
			if tugas.gambar and tugas.gambar.Parent and not rasioTersimpan[tugas.kunci] then
				local rasio = ukurRasio(tugas.id, tugas.tipe)
				rasioTersimpan[tugas.kunci] = rasio or -1
				if tugas.gambar.Parent then
					terapkanUkuran(tugas.gambar, tugas.kunci)
				end
			end
			task.wait(0.05)
		end
	end
end)

-- =============================================================================
-- HAPUS KARTU
-- =============================================================================
local function hapusKartu()
	pcall(function() HoverPreview.sembunyikanPaksa() end)

	for _, anak in ipairs(scroller:GetChildren()) do
		if anak:IsA("GuiObject") and string.match(anak.Name, "^Item_") then
			pcall(function() SkripKartuItem.bersihkan(anak) end)
			anak:Destroy()
		end
	end
end

-- =============================================================================
-- PETUNJUK SLOT BODY PART
-- =============================================================================
local PETA_SUB_KE_PROP = {
	["Torso"]        = "Torso",
	["Arms"]         = "LeftArm+RightArm",
	["Legs"]         = "LeftLeg+RightLeg",
	["Head"]         = "Head",
	["Heads"]        = "Head",
	["DynamicHeads"] = "Head",
	["Faces"]        = "Face",
}

local function petunjukBodyPart(kategori, subId, tipe)
	if kategori ~= "Kotak_Body" and kategori ~= "Body" then return nil end
	if tipe == "Bundle" then return nil end
	if not subId then return nil end
	return PETA_SUB_KE_PROP[subId]
end

-- Jenis aset yang thumbnail-nya diadaptasi ukurannya (di kategori mana pun)
local JENIS_ADAPTIF = {
	Face        = true,
	DynamicHead = true,
	-- FaceAccessory = true,  -- aktifkan kalau kacamata/masker juga mau diadaptasi
}

local function perluUkuranAdaptif(item, kunci)
	if kunci == "Kotak_Faces" then return true end -- perilaku lama dipertahankan
	return JENIS_ADAPTIF[item.Aset or ""] == true
		or JENIS_ADAPTIF[item.JenisBundle or ""] == true
end

-- =============================================================================
-- 7. BUAT KARTU
-- =============================================================================
local function buatKartu(i, item, kunci)
	local kartu = template:Clone()
	kartu.Name = "Item_" .. i
	kartu.LayoutOrder = i
	kartu.Visible = true

	kartu:SetAttribute("ItemId", item.Id)
	kartu:SetAttribute("Kategori", kunci)
	kartu:SetAttribute("Tipe", item.Tipe)
	-- 🆕 r25 — sub-kategori ikut dititipkan di kartu. Tanpa ini SeeItems tidak
	-- tahu item berasal dari sub mana, sehingga pengecualian 3D per-sub
	-- (mis. Kotak_Body|Characters) tidak bisa dinilai.
	kartu:SetAttribute("SubId", subIdAktif)

	local tc = kartu:FindFirstChild("TandaCentang", true)
	if tc then tc.Visible = KatalogState.apakahItemAktif(item.Id) end

	local labelNama  = kartu:FindFirstChild(NAMA_LABEL_NAMA, true)
	local labelHarga = kartu:FindFirstChild(NAMA_LABEL_HARGA, true)
	local gambar     = kartu:FindFirstChild(NAMA_GAMBAR, true)

	local alamatGambarItem    = alamatGambar(item)
	local subIdSaatBuat       = subIdAktif
	local adalahBundleAnimasi = SkripKartuItem.apakahBundleAnimasi(item, kunci)

	-- =========================================================================
	-- ACTION HANDLERS (Dikirim ke DialogPreview)
	-- =========================================================================
	local function handleTry()
		local dataItem = {
			nama     = item.Nama,
			harga    = teksHarga(item.Harga),
			gambar   = alamatGambarItem,
			kategori = kunci,
			tipe     = item.Tipe,
			asetType = item.Aset,
			sumber   = "Try",
		}

		local propBP = petunjukBodyPart(kunci, subIdSaatBuat, item.Tipe)
		if propBP then
			dataItem.slotKunci    = "desc:" .. propBP
			dataItem.slot         = propBP
			dataItem.propertiDesc = propBP
			dataItem.tipe         = "BodyPart"
		end

		if KatalogState.setItemAktifOptimis then
			KatalogState.setItemAktifOptimis(item.Id, dataItem)
		else
			KatalogState.setItemAktif(item.Id, dataItem)
		end
		if tc then tc.Visible = true end
		eventAmbilBaju:FireServer("Pasang", item.Id, kunci, dataItem)
	end

	local function handleTakeOff()
		local dataLama = KatalogState.getItemData(item.Id) or {}
		local dataItem = {
			nama          = dataLama.nama or item.Nama,
			harga         = dataLama.harga or teksHarga(item.Harga),
			gambar        = dataLama.gambar or alamatGambarItem,
			kategori      = kunci,
			tipe          = dataLama.tipe or item.Tipe,
			asetType      = dataLama.asetType or item.Aset,
			slot          = dataLama.slot,
			slotKunci     = dataLama.slotKunci,
			accessoryType = dataLama.accessoryType,
			propertiDesc  = dataLama.propertiDesc,
			sumber        = dataLama.sumber,
		}
		KatalogState.hapusItemAktif(item.Id)
		if tc then tc.Visible = false end
		eventAmbilBaju:FireServer("Lepas", item.Id, kunci, dataItem)
	end

	local function handleBuy()
		local idAngka = tonumber(item.Id)
		if not idAngka then
			print("[Buy] Bukan aset ber-ID angka:", tostring(item.Id))
			return
		end
		pcall(function()
			MarketplaceService:PromptPurchase(player, idAngka)
		end)
	end

	-- =========================================================================
	-- SETUP STATE MACHINE
	-- =========================================================================
	local api 

	api = SkripKartuItem.setup(kartu, {
		adalahBundleAnimasi = adalahBundleAnimasi,

		onStateBerubah = function(stateBaru, stateLama)
			if stateBaru == STATE.PREVIEW then
				-- 🆕 Tahap 1b — selama Dialog tampil, hover preview di belakangnya
				-- tidak aktif. Jangan kosongkan gambar kalau preview memang tidak
				-- jadi ditampilkan.
				if DialogPreview.adaDialogAktif and DialogPreview.adaDialogAktif() then
					-- 🆕 Di perangkat sentuh, PREVIEW hanya bisa muncul dari tahan-lama
					-- (tidak ada hover). Sentuhan itu diperlakukan sebagai klik1:
					-- cukup menutup Dialog, tanpa aksi lanjutan.
					if DialogPreview.perangkatSentuh and DialogPreview.perangkatSentuh() then
						DialogPreview.tutup()
						task.defer(function()
							if api and api.tutupDialog then pcall(api.tutupDialog) end
						end)
					end
					return
				end
				if gambar then gambar.Visible = false end
				HoverPreview.tampilkan(kartu, {
					Id    = item.Id,
					Nama  = item.Nama,
					Tipe  = item.Tipe,
					Aset  = item.Aset,
				}, kunci, subIdSaatBuat, function()
					-- Callback jika preview gagal dimuat
					if gambar then gambar.Visible = true end
				end)

			elseif stateBaru == STATE.DIALOG then
				if gambar then gambar.Visible = true end
				HoverPreview.masukModeDialog(kartu) 

			else -- DEFAULT
				if gambar then gambar.Visible = true end
				HoverPreview.sembunyikan(kartu)
			end
		end,

		onTriggerDialog = function()
			DialogPreview.buka({
				Id     = item.Id,
				Nama   = item.Nama,
				Harga  = item.Harga,
				Aset   = item.Aset,
				Tipe   = item.Tipe,
				Gambar = alamatGambarItem,
			}, kartu, api, function(namaAksi)
				if namaAksi == "Try" then
					handleTry()
				elseif namaAksi == "TakeOff" then
					handleTakeOff()
				elseif namaAksi == "Buy" then
					handleBuy()
				end
			end,
			-- 🆕 r23: Dialog di-parent ke lapisan tanpa-clip, bukan ke dalam kartu,
			-- supaya ItemScroller bisa di-clip (kartu tidak lagi menonjol keluar batas).
			{ induk = ambilLapisanDialog() })
		end,
	})

	-- Handler Klik (Desktop)
	kartu.InputBegan:Connect(function(input)
		if input.UserInputType ~= Enum.UserInputType.MouseButton1 then 
			return 
		end

		if api.getState() == STATE.PREVIEW or api.getState() == STATE.DEFAULT then
			api.bukaDialog() 
		end
	end)

	-- =========================================================================
	-- ISI DATA KARTU
	-- =========================================================================
	if labelNama  then labelNama.Text  = item.Nama end
	if labelHarga then labelHarga.Text = teksHarga(item.Harga) end
	if gambar     then gambar.Image    = alamatGambarItem end

	if gambar and perluUkuranAdaptif(item, kunci) then
		mintaUkuran(gambar, tonumber(item.Id), item.Tipe)
	end

	kartu.Parent = scroller
end

-- =============================================================================
-- 🆕 7B. PESAN KOSONG (sisa Tahap 3)
-- =============================================================================
-- Muncul ketika pencarian tidak menemukan apa pun — termasuk saat berada di mode
-- kreator lalu membuka kategori yang belum punya item dari kreator tersebut.
-- Teksnya sendiri ada di HalamanKatalog.PesanKosong (dibuat terpisah), jadi di
-- sini hanya menyalakan / mematikannya.
local function tampilkanPesanKosong(aktif)
	local pesan = halaman and halaman:FindFirstChild("PesanKosong")
	if not pesan then return end
	pesan.Visible = (aktif == true)
	if aktif then
		pcall(function() scroller.CanvasPosition = Vector2.new(0, 0) end)
	end
end

-- =============================================================================
-- 8. MUAT KATALOG (infinite scroll)
-- =============================================================================
local function muat(kategori, subId, mode, keyword)
	mode = mode or "Baru"
	keyword = keyword or ""

	if mode == "Baru" then
		if sedangMemuat then return end
		sedangMemuat = true
	else
		if sedangMemuatLagi then return end
		sedangMemuatLagi = true
	end

	local berhasil, jawaban = pcall(function()
		-- 🆕 Tahap 2 — kalau sedang di mode kreator, sertakan filter kreatornya.
		-- Dikirim juga saat "Lanjut" supaya server memakai kunci pagination
		-- yang sama dengan halaman pertamanya.
		local opsiKreator = nil
		if modeKreator then
			opsiKreator = {
				id   = modeKreator.id,
				nama = modeKreator.nama,
				tipe = modeKreator.tipe,
				aset = modeKreator.aset,
			}
		end
		return ambilKatalog:InvokeServer(kategori, subId, mode, keyword, opsiKreator)
	end)

	if berhasil and jawaban and jawaban.ok then
		if mode == "Baru" then
			hapusKartu()
			kategoriAktif = kategori
			subIdAktif = subId
		end

		local offset = 0
		for _, anak in ipairs(scroller:GetChildren()) do
			if anak:IsA("GuiObject") and string.match(anak.Name, "^Item_") then
				if anak.LayoutOrder > offset then offset = anak.LayoutOrder end
			end
		end

		for i, item in ipairs(jawaban.data) do
			buatKartu(offset + i, item, kategori)
		end

		adaLagi = jawaban.adaLagi
		-- 🆕 Sisa Tahap 3 — halaman baru yang kosong menampilkan pesan.
		if mode == "Baru" then
			tampilkanPesanKosong(#jawaban.data == 0)
		end
		print("[muat]", mode, "— render:", #jawaban.data, "item, adaLagi:", adaLagi)
	else
		warn("Gagal memuat " .. tostring(kategori) .. ": "
			.. tostring(jawaban and jawaban.pesan or jawaban))
	end

	if mode == "Baru" then
		sedangMemuat = false
	else
		sedangMemuatLagi = false
	end
end

-- Scroll listener
scroller:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
	if not adaLagi then return end
	if sedangMemuat or sedangMemuatLagi then return end
	if not kategoriAktif then return end

	local posisi = scroller.CanvasPosition.Y
	local batas  = scroller.AbsoluteCanvasSize.Y - scroller.AbsoluteSize.Y
	if batas > 0 and posisi >= batas * 0.8 then
		muat(kategoriAktif, subIdAktif, "Lanjut")
	end
end)

-- =============================================================================
-- 9. SUB-KATEGORI & KATEGORI
-- =============================================================================
local function subPertama(kategori)
	local daftar = SubKategoriData[kategori]
	if daftar and daftar[1] and daftar[1].id then
		return daftar[1].id
	end
	return "All"
end

local function tampilkanSubKategori(kategori)
	local subScroller = halaman and halaman:FindFirstChild("SubKategoriScroller")
	if not subScroller then return end

	-- 🆕 Tahap 2 — di mode kreator, kotak sub-kategori disembunyikan dan diganti
	-- BarisKreator (tmblA + tmblB). Tombol lama tetap dibersihkan supaya tidak
	-- menyisakan tombol basi saat keluar dari mode kreator.
	if modeKreator then
		for _, anak in ipairs(subScroller:GetChildren()) do
			if anak:IsA("TextButton") and string.match(anak.Name, "^Sub_") then
				anak:Destroy()
			end
		end
		if tampilkanBarisKreator then tampilkanBarisKreator() end
		return
	end

	if tampilkanBarisKreator then tampilkanBarisKreator() end

	for _, anak in ipairs(subScroller:GetChildren()) do
		if anak:IsA("TextButton") and string.match(anak.Name, "^Sub_") then
			anak:Destroy()
		end
	end

	local daftarSub = SubKategoriData[kategori] or {}
	local subAktif  = subKategoriAktif[kategori] or subPertama(kategori)

	for i, sub in ipairs(daftarSub) do
		if not tombolSubTemplate then return end
		local tombol = tombolSubTemplate:Clone()
		tombol.Name = "Sub_" .. sub.id
		tombol.LayoutOrder = i
		tombol.Visible = true
		tombol.Size = UDim2.new(0, 110, 0, 36)

		local label = tombol:FindFirstChild("Label", true)
		if label then label.Text = sub.nama end

		if sub.id == subAktif then
			tombol.BackgroundColor3 = Color3.fromRGB(80, 150, 220)
		else
			tombol.BackgroundColor3 = Color3.fromRGB(40, 40, 40)
		end

		tombol.MouseButton1Click:Connect(function()
			subKategoriAktif[kategori] = sub.id
			kategoriAktif = kategori
			subIdAktif    = sub.id
			tampilkanSubKategori(kategori)
			muat(kategori, sub.id, "Baru")
		end)

		tombol.Parent = subScroller
	end
end

local DAFTAR_KATEGORI = {
	{ id = "Kotak_Faces",       nama = "Faces" },
	{ id = "Kotak_Clothing",    nama = "Clothing" },
	{ id = "Kotak_All_Items",   nama = "All Items" },
	{ id = "Kotak_Hair",        nama = "Hair" },
	{ id = "Kotak_Accessories", nama = "Accessories" },
	{ id = "Kotak_Animations",  nama = "Animations" },
	{ id = "Kotak_Body",        nama = "Body" },
	{ id = "Kotak_MakeUp",      nama = "Makeup" },
}

local function tampilkanKategori()
	local katScroller = halaman and halaman:FindFirstChild("KategoriScroller")
	if not katScroller then return end

	local listLayout = katScroller:FindFirstChildOfClass("UIListLayout")
	if listLayout then
		listLayout.FillDirection = Enum.FillDirection.Horizontal
		listLayout.SortOrder = Enum.SortOrder.LayoutOrder
		listLayout.Padding = UDim.new(0, 8)
		listLayout.VerticalAlignment = Enum.VerticalAlignment.Center
		listLayout.HorizontalAlignment = Enum.HorizontalAlignment.Left
	end

	katScroller.ScrollingDirection = Enum.ScrollingDirection.X
	katScroller.AutomaticCanvasSize = Enum.AutomaticSize.X
	katScroller.CanvasSize = UDim2.new(0, 0, 0, 0)
	katScroller.ScrollBarThickness = 0

	for _, anak in ipairs(katScroller:GetChildren()) do
		if anak:IsA("TextButton") and string.match(anak.Name, "^Kat_") then
			anak:Destroy()
		end
	end

	local kategoriSkr = kategoriAktif or "Kotak_Clothing"

	for i, kat in ipairs(DAFTAR_KATEGORI) do
		if not tombolSubTemplate then return end
		local tombol = tombolSubTemplate:Clone()
		tombol.Name = "Kat_" .. kat.id
		tombol.LayoutOrder = i
		tombol.Visible = true
		tombol.Size = UDim2.new(0, 160, 0, 54)

		local label = tombol:FindFirstChild("Label", true)
		if label then
			label.Text = kat.nama
			-- 🆕 r24: font kategori diperbesar lagi (16 → 24) supaya jelas lebih
			-- besar dari kotak sub-kategori (14). Kotak tombol ikut dilebarkan
			-- (160x54) agar nama terpanjang "Accessories" tidak terpotong.
			label.TextSize = 24
			label.TextScaled = false
			label.Size = UDim2.new(1, -10, 1, 0)
			label.TextWrapped = false
			label.TextTruncate = Enum.TextTruncate.AtEnd
		end

		if kat.id == kategoriSkr then
			tombol.BackgroundColor3 = Color3.fromRGB(80, 150, 220)
		else
			tombol.BackgroundColor3 = Color3.fromRGB(40, 40, 40)
		end

		tombol.MouseButton1Click:Connect(function()
			kategoriAktif = kat.id
			-- 🆕 Tahap 2 — di mode kreator, kunci "satu jenis aset" dilepas supaya
			-- kotak kategori menampilkan SELURUH item kreator di kategori itu,
			-- memakai filter pencarian kategorinya sendiri (sama seperti biasa).
			if modeKreator then modeKreator.aset = nil end
			local subAwal = subPertama(kat.id)
			subIdAktif    = subAwal
			subKategoriAktif[kat.id] = subAwal
			tampilkanKategori()
			tampilkanSubKategori(kat.id)
			hapusKartu()
			muat(kat.id, subAwal, "Baru")
		end)

		tombol.Parent = katScroller
	end
end

-- =============================================================================
-- 9B. 🆕 TAHAP 2 — MODE KREATOR
-- =============================================================================
--  Dipicu EventFilterKreator (BindableEvent) dari SeeItems saat teks
--  "By <NamaCreator>" di CreatorRow diklik.
--
--    • ItemScroller diisi SEMUA item kreator itu pada jenis aset yang sama,
--      diurutkan Recently Created (server yang mengurutkan).
--    • Kotak sub-kategori disembunyikan, diganti BarisKreator:
--         tmblA "Back to <nama item>"  (kiri)
--         tmblB "X - by <kreator>"     (kanan)
--    • Kotak kategori tetap tampil; diklik di mode kreator → item kreator
--      pada kategori itu (tanpa mengunci satu jenis aset).
--
--    tmblB → keluar dari mode kreator, ItemScroller kembali normal.
--    tmblA → membuka ulang PanelSeeItems untuk item terakhir itu, berikut
--            Dialog kartunya kalau kartunya ada di panel.
-- =============================================================================

-- Jenis aset → kategori yang paling cocok, dipakai saat masuk mode kreator.
local KATEGORI_DARI_ASET = {
	HairAccessory       = "Kotak_Hair",
	Face                = "Kotak_Faces",
	FaceAccessory       = "Kotak_Faces",
	EyebrowAccessory    = "Kotak_Accessories",
	EyelashAccessory    = "Kotak_Accessories",
	Hat                 = "Kotak_Accessories",
	FrontAccessory      = "Kotak_Accessories",
	NeckAccessory       = "Kotak_Accessories",
	ShoulderAccessory   = "Kotak_Accessories",
	WaistAccessory      = "Kotak_Accessories",
	BackAccessory       = "Kotak_Accessories",
	Shirt               = "Kotak_Clothing",
	Pants               = "Kotak_Clothing",
	TShirt              = "Kotak_Clothing",
	ShirtAccessory      = "Kotak_Clothing",
	PantsAccessory      = "Kotak_Clothing",
	JacketAccessory     = "Kotak_Clothing",
	SweaterAccessory    = "Kotak_Clothing",
	ShortsAccessory     = "Kotak_Clothing",
	DressSkirtAccessory = "Kotak_Clothing",
	LeftShoeAccessory   = "Kotak_Clothing",
	RightShoeAccessory  = "Kotak_Clothing",
}

local SeeItemsModul, sudahCariSeeItems = nil, false

local function ambilSeeItems()
	if SeeItemsModul then return SeeItemsModul end
	if sudahCariSeeItems then return nil end
	sudahCariSeeItems = true
	local mod = CoreClient:FindFirstChild("SeeItems")
	if mod then
		local ok, hasil = pcall(require, mod)
		if ok then SeeItemsModul = hasil else warn("[SkripClone] SeeItems gagal di-require:", tostring(hasil)) end
	end
	return SeeItemsModul
end

-- Cari kartu di PanelSeeItems yang mewakili item tertentu (untuk tmblA).
local function cariKartuPanel(item)
	if not item then return nil end
	local pg = player:FindFirstChild("PlayerGui")
	local panel = pg and pg:FindFirstChild("PanelSeeItems")
	local mainFrame = panel and panel:FindFirstChild("MainFrame")
	local panelScroller = mainFrame and mainFrame:FindFirstChild("Scroller")
	if not panelScroller then return nil end

	for _, wadah in ipairs(panelScroller:GetChildren()) do
		local grid = wadah:FindFirstChild("GridContainer")
		if grid then
			for _, kartu in ipairs(grid:GetChildren()) do
				if kartu:IsA("GuiObject") then
					local label = kartu:FindFirstChild("NamaItem", true)
					if label and label.Text == item.Nama then return kartu end
				end
			end
		end
	end
	return nil
end

local function buatBarisKreator()
	if barisKreator and barisKreator.Parent then return barisKreator end
	local subScroller = halaman and halaman:FindFirstChild("SubKategoriScroller")
	if not halaman or not subScroller then return nil end

	local function sudut(tombol)
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0, 6)
		c.Parent = tombol
	end

	local baris = Instance.new("Frame")
	baris.Name = "BarisKreator"
	-- Menempati persis posisi & ukuran kotak sub-kategori yang digantikannya.
	baris.AnchorPoint = subScroller.AnchorPoint
	baris.Position    = subScroller.Position
	baris.Size        = subScroller.Size
	baris.BackgroundTransparency = 1
	baris.Visible     = false
	baris.ZIndex      = 2

	local tombolA = Instance.new("TextButton")
	tombolA.Name = "tmblA"
	-- Ukuran dasar sama dengan kotak sub-kategori; dilebarkan supaya teks
	-- "Back to <nama item>" terbaca. Silakan dirapikan sesuai selera.
	tombolA.Size = UDim2.new(0, 260, 0, 36)
	tombolA.Position = UDim2.new(0, 0, 0, 0)
	tombolA.BackgroundColor3 = Color3.fromRGB(40, 40, 40)
	tombolA.TextColor3 = Color3.fromRGB(255, 255, 255)
	tombolA.TextSize = 13
	tombolA.Font = Enum.Font.GothamBold
	tombolA.TextXAlignment = Enum.TextXAlignment.Center
	tombolA.TextTruncate = Enum.TextTruncate.AtEnd
	tombolA.Text = "Back"
	tombolA.ZIndex = 3
	sudut(tombolA)
	tombolA.Parent = baris

	local tombolB = Instance.new("TextButton")
	tombolB.Name = "tmblB"
	tombolB.Size = UDim2.new(0, 110, 0, 36) -- sama dengan kotak sub-kategori
	tombolB.AnchorPoint = Vector2.new(1, 0)
	tombolB.Position = UDim2.new(1, 0, 0, 0) -- menempel di sebelah kanan
	tombolB.BackgroundColor3 = Color3.fromRGB(80, 150, 220)
	tombolB.TextColor3 = Color3.fromRGB(255, 255, 255)
	tombolB.TextSize = 13
	tombolB.Font = Enum.Font.GothamBold
	tombolB.TextXAlignment = Enum.TextXAlignment.Center
	tombolB.TextTruncate = Enum.TextTruncate.AtEnd
	tombolB.Text = "X"
	tombolB.ZIndex = 3
	sudut(tombolB)
	tombolB.Parent = baris

	baris.Parent = halaman
	barisKreator, tmblA, tmblB = baris, tombolA, tombolB
	return baris
end

function tampilkanBarisKreator()
	local subScroller = halaman and halaman:FindFirstChild("SubKategoriScroller")

	if not modeKreator then
		if barisKreator then barisKreator.Visible = false end
		if subScroller then subScroller.Visible = true end
		return
	end

	local baris = buatBarisKreator()
	if baris then
		baris.Visible = true
		if tmblB then tmblB.Text = "X - by " .. tostring(modeKreator.nama or "Creator") end
		if tmblA then tmblA.Text = "Back to " .. tostring(modeKreator.namaItem or "item") end
	end
	if subScroller then subScroller.Visible = false end
end

local function keluarModeKreator(muatUlang)
	if not modeKreator then return end
	modeKreator = nil
	tampilkanBarisKreator()
	if muatUlang == false then return end
	tampilkanSubKategori(kategoriAktif)
	hapusKartu()
	if kategoriAktif then
		muat(kategoriAktif, subIdAktif, "Baru")
	end
end

local function masukModeKreator(idKreator, namaKreator, tipeKreator, asetKreator, itemKreator)
	if not idKreator or tonumber(idKreator) == nil then
		warn("[SkripClone] Mode kreator diminta tanpa ID kreator — diabaikan.")
		return
	end

	modeKreator = {
		id       = tonumber(idKreator),
		nama     = namaKreator or "Creator",
		tipe     = tipeKreator or "User",
		aset     = asetKreator,
		item     = itemKreator,
		namaItem = itemKreator and itemKreator.Nama or nil,
		kategori = itemKreator and itemKreator.kategori or nil,
	}

	local kategori = KATEGORI_DARI_ASET[asetKreator or ""] or kategoriAktif or "Kotak_All_Items"
	kategoriAktif = kategori
	subIdAktif    = subPertama(kategori)
	subKategoriAktif[kategori] = subIdAktif

	tampilkanKategori()
	tampilkanBarisKreator()
	hapusKartu()
	muat(kategori, subIdAktif, "Baru")

	if halaman then halaman.Visible = true end
	print("[SkripClone] Mode kreator:", modeKreator.nama, "| aset:", tostring(asetKreator), "| kategori:", kategori)
end

buatBarisKreator()

if tmblB then
	tmblB.MouseButton1Click:Connect(function()
		print("[SkripClone] tmblB — keluar dari mode kreator")
		keluarModeKreator()
	end)
end

if tmblA then
	tmblA.MouseButton1Click:Connect(function()
		local mk = modeKreator
		print("[SkripClone] tmblA — kembali ke item:", mk and mk.namaItem or "?")
		-- Keluar PENUH dari mode kreator supaya katalog di belakang panel juga
		-- pulih (tombol sub-kategori dibangun ulang). Tanpa ini baris
		-- sub-kategori tertinggal kosong begitu panel ditutup lagi.
		keluarModeKreator()
		if not mk or not mk.item then return end

		local SeeItems = ambilSeeItems()
		if not SeeItems then return end

		-- Buka ulang panel halaman item terakhir itu...
		SeeItems.buka(mk.item, { kategori = mk.kategori })

		-- ...lalu buka lagi Dialog kartunya begitu kartunya tergambar.
		-- PanelSeeItems baru menggambar kartu setelah server menjawab, jadi
		-- penantiannya dibuat longgar (12,5 detik).
		task.spawn(function()
			for _ = 1, 50 do
				task.wait(0.25)
				local kartu = cariKartuPanel(mk.item)
				if kartu and SeeItems.bukaDialogKartu then
					SeeItems.bukaDialogKartu(mk.item, kartu)
					return
				end
			end
		end)
	end)
end

if eventFilterKreator then
	eventFilterKreator.Event:Connect(function(idKreator, asetKreator, namaKreator, tipeKreator, itemKreator)
		print("[SkripClone] Permintaan mode kreator:", tostring(namaKreator), "| aset:", tostring(asetKreator))
		masukModeKreator(idKreator, namaKreator, tipeKreator, asetKreator, itemKreator)
	end)
else
	warn("[SkripClone] EventFilterKreator tidak ditemukan — link kreator non-aktif.")
end

-- =============================================================================
-- 10. NAVIGASI
-- =============================================================================
local function tampilkanMenu()
	-- 🆕 FIX 19-11-26: Reset mode kreator saat keluar ke menu utama.
	-- Saat user kembali ke BentoContainer, artinya dia SELESAI menelusuri
	-- kreator; lain kali masuk katalog harus mulai bersih.
	if modeKreator then
		print("[SkripClone] tampilkanMenu — reset mode kreator (kembali ke menu)")
		modeKreator = nil
		tampilkanBarisKreator()
	end

	pcall(function()
		if DialogPreview and DialogPreview.tutup then
			DialogPreview.tutup()
		end
	end)

	if halaman then halaman.Visible = false end
	if bento   then bento.Visible   = true  end
end

local function bukaKatalog(kategori)
	-- 🆕 FIX 19-11-26: Reset mode kreator karena ini pintu masuk SEGAR dari
	-- BentoContainer. Tanpa ini, filter kreator terbawa ke kategori baru
	-- (bug: klik Kotak_Animasi dari BentoContainer masih menampilkan item
	-- HairAccessory milik kreator sebelumnya).
	if modeKreator then
		print("[SkripClone] bukaKatalog — reset mode kreator (pintu masuk dari BentoContainer)")
		modeKreator = nil
		tampilkanBarisKreator()
	end

	if bento   then bento.Visible   = false end
	if halaman then halaman.Visible = true  end

	kategoriAktif = kategori
	local subAktif = subKategoriAktif[kategori] or subPertama(kategori)
	subIdAktif = subAktif

	tampilkanKategori()
	tampilkanSubKategori(kategori)
	hapusKartu()
	muat(kategori, subAktif, "Baru")
end

-- =============================================================================
-- STATE CHANGE — update centang
-- =============================================================================
KatalogState.StateChanged.Event:Connect(function()
	for _, anak in ipairs(scroller:GetChildren()) do
		if anak:IsA("GuiObject") and string.match(anak.Name, "^Item_") then
			local itemId = anak:GetAttribute("ItemId")
			local tc = anak:FindFirstChild("TandaCentang", true)
			if tc and itemId ~= nil then
				tc.Visible = KatalogState.apakahItemAktif(itemId)
			end
		end
	end
end)

-- =============================================================================
-- 11. LOOP BENTO & TOMBOL KEMBALI
-- =============================================================================
if bento then
	for _, kotak in ipairs(bento:GetChildren()) do
		if string.match(kotak.Name, "^Kotak_") then
			local tombol = kotak:FindFirstChildWhichIsA("TextButton", true)
			if tombol then
				tombol.Activated:Connect(function() bukaKatalog(kotak.Name) end)
			end
		end
	end
end

local tombolKembali = halaman and halaman:FindFirstChild("TombolKembali", true)
if tombolKembali and tombolKembali:IsA("GuiButton") then
	tombolKembali.Activated:Connect(tampilkanMenu)
end

-- =============================================================================
-- 12. SEARCH HANDLER
-- =============================================================================
local kotakCari = halaman and halaman:FindFirstChild("KotakCari", true)
local kotakTeks = kotakCari and kotakCari:FindFirstChild("KotakTeks", true)
local tombolCari = kotakCari and kotakCari:FindFirstChild("TombolCari", true)

local function lakukanPencarian()
	if not kotakTeks then return end
	local keyword = kotakTeks.Text
	if keyword == "" then return end
	if not kategoriAktif then return end
	subKategoriAktif[kategoriAktif] = "All"
	subIdAktif = "All"
	hapusKartu()
	muat(kategoriAktif, "All", "Baru", keyword)
end

if kotakTeks then
	kotakTeks.FocusLost:Connect(function(enter)
		if enter then lakukanPencarian() end
	end)
end
if tombolCari then
	tombolCari.MouseButton1Click:Connect(lakukanPencarian)
end

tampilkanMenu()
print("[SkripClone] Siap (r17 — Pesan kosong Tahap 3 + kerapatan kartu)")