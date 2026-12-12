-- =============================================================================
-- 🛍️ SEE ITEMS — KONTROL UI DIALOG BESAR (v3.2 Clean & Simple)
--    ModuleScript di ReplicatedStorage.CoreClient
-- =============================================================================
--  CATATAN v3.4 (kreator Bundle):
--  GetProductInfo untuk sebagian Bundle tidak memberi Creator (log: KreatorId
--  tidak pernah terisi). Sekarang cadangannya AvatarEditorService:
--  GetItemDetailsAsync (CreatorTargetId / CreatorName / CreatorType), yang
--  sudah terbukti jalan untuk Bundle (dipakai untuk jumlah favorit).
--
--  CATATAN v3.3 (perbaikan klik "By <Kreator>" untuk item Bundle):
--  Item Bundle tidak punya AssetType, jadi dataItem.Aset = nil dan klik kreator
--  ditolak ("Kreator ID belum siap"). Sekarang jenis item ditentukan oleh
--  tentukanJenis(): Aset → JenisBundle → tanya Roblox (BundleType / AssetTypeId,
--  di-cache). Field Aset TIDAK diubah, jadi jalur pasang/3D/fokus kamera lain
--  tidak terpengaruh. Teks Type ditampilkan rapi ("Dynamic Head").
--
--  CATATAN v3.2:
--  Semua logika overlay link (pasangAreaTautan, TextService, dll) dihapus.
--  URL di deskripsi tetap ditampilkan (warna biru via RichText), tapi tidak
--  bisa diklik. Navigasi kreator murni mengandalkan klik pada "By <Nama>".
-- =============================================================================

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local MarketplaceService = game:GetService("MarketplaceService")
local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")

local RemoteAmbilRelated = ReplicatedStorage:FindFirstChild("RemoteAmbilRelated")

local SeeItems = {}
SeeItems.VERSI = "v3.4"

-- Tumpukan halaman See Items sebelumnya: { {item=…, kategori=…}, … }
SeeItems.riwayat       = {}
SeeItems.itemAktif     = nil
SeeItems.kategoriAktif = nil
SeeItems.dialogKartuAktif = false

-- Diisi SkripDialogPreview.
SeeItems.bukaDialogKartu = nil

local function dorongRiwayat()
	if SeeItems.itemAktif then
		table.insert(SeeItems.riwayat, {
			item     = SeeItems.itemAktif,
			kategori = SeeItems.kategoriAktif,
		})
	end
end

local function panggilBukaDialogKartu(dataItem, kartu)
	local handler = SeeItems.bukaDialogKartu
	if handler then
		handler(dataItem, kartu)
	else
		warn("[SeeItems] Handler dialog kartu belum terpasang. Klik kartu diabaikan.")
	end
end

local gui, templateKartu = nil, nil
local koneksiCreator = nil

local function pastikanGui()
	if not gui or not gui.Parent then gui = playerGui:WaitForChild("PanelSeeItems", 5) end
	if not templateKartu then templateKartu = ReplicatedStorage:WaitForChild("ItemSampel", 5) end
end

local function getImageUrl(item)
	if item.Image and item.Image ~= "" then return item.Image end
	if not item.Id then return "" end
	if item.Tipe == "Bundle" then
		return string.format("rbxthumb://type=BundleThumbnail&id=%d&w=420&h=420", item.Id)
	end
	return string.format("rbxthumb://type=Asset&id=%d&w=420&h=420", item.Id)
end

-- =============================================================================
-- UTILITAS RICHTEXT (Hanya untuk mempercantik URL, tanpa overlay klik)
-- =============================================================================
local function amankan(teks)
	local t = tostring(teks or "")
	t = t:gsub("&", "&amp;")
	t = t:gsub("<", "&lt;"):gsub(">", "&gt;")
	return t
end

local function jadikanTautan(teks)
	-- Mengubah URL menjadi tag <a> biru (visual saja)
	return (tostring(teks or ""):gsub("https?://[^%s<>\"]+", function(url)
		return string.format('<a href="%s">%s</a>', url, url)
	end))
end

local function tulisDeskripsi(descLabel, teksMentah)
	if not descLabel then return end
	local teks = tostring(teksMentah or "")

	-- 1. Jadikan URL tag <a>
	local berTag = jadikanTautan(teks)

	-- 2. Escape karakter selain tag <a> (menggunakan placeholder agar tag aman)
	local P = "\1"
	berTag = berTag:gsub('<a href="(.-)">', P .. "%1" .. P)
	berTag = berTag:gsub("</a>", P .. "x" .. P)

	-- 3. Escape sisa teks dan ganti newline dengan <br/>
	local baris = {}
	for potong in (berTag .. "\n"):gmatch("([^\n]*)\n") do
		table.insert(baris, amankan(potong))
	end
	local hasil = table.concat(baris, "<br/>")

	-- 4. Kembalikan tag <a> dari placeholder
	hasil = hasil:gsub(P .. "(.-)" .. P, function(isi)
		return (isi == "x") and "</a>" or ('<a href="' .. isi .. '">')
	end)

	descLabel.RichText = true
	descLabel.Text = hasil
end

-- =============================================================================
-- JENIS ITEM (nama Enum): untuk Bundle = BundleType, untuk aset = AssetType
-- =============================================================================
local AssetService = game:GetService("AssetService")
local cacheJenis = {}

local function namaEnum(nilai)
	if typeof(nilai) == "EnumItem" then return nilai.Name end
	if type(nilai) == "string" and nilai ~= "" then return nilai end
	return nil
end

local function namaTipeAsetDariId(id)
	for _, e in ipairs(Enum.AvatarAssetType:GetEnumItems()) do
		if e.Value == id then return e.Name end
	end
	return nil
end

-- Detail item dari AvatarEditorService (Bundle maupun aset), di-cache.
-- false di cache = sudah dicoba dan gagal (jangan ulang tiap klik).
local cacheDetail = {}
local function detailItem(item)
	if not (item and item.Id) then return nil end
	local kunci = ((item.Tipe == "Bundle") and "B" or "A") .. tostring(item.Id)
	if cacheDetail[kunci] ~= nil then return cacheDetail[kunci] or nil end
	local jenis = (item.Tipe == "Bundle") and Enum.AvatarItemType.Bundle or Enum.AvatarItemType.Asset
	local galat
	for _ = 1, 2 do
		local ok, det = pcall(function()
			return game:GetService("AvatarEditorService"):GetItemDetailsAsync(item.Id, jenis)
		end)
		if ok and det then
			cacheDetail[kunci] = det
			return det
		end
		galat = det
		task.wait(0.3)
	end
	warn("[SeeItems] GetItemDetailsAsync gagal:", tostring(item.Nama), "-", tostring(galat))
	cacheDetail[kunci] = false
	return nil
end

-- "DynamicHead" → "Dynamic Head" (HANYA untuk tampilan; data tetap apa adanya)
local function rapikanNamaTipe(nama)
	if not nama or nama == "" then return nil end
	return (tostring(nama):gsub("(%l)(%u)", "%1 %2"))
end

-- Boleh YIELD pada pertama kali (panggilan Roblox), lalu di-cache.
local function tentukanJenis(item, info)
	if not item then return nil end
	local langsung = item.Aset
	if langsung and langsung ~= "" and langsung ~= "Item" then return langsung end
	if item.JenisBundle and item.JenisBundle ~= "" then return item.JenisBundle end
	if not item.Id then return nil end

	local kunci = ((item.Tipe == "Bundle") and "B" or "A") .. tostring(item.Id)
	if cacheJenis[kunci] then return cacheJenis[kunci] end

	local nama = nil
	if item.Tipe == "Bundle" then
		local ok, det = pcall(function() return AssetService:GetBundleDetailsAsync(item.Id) end)
		if ok and det then nama = namaEnum(det.BundleType) end
	else
		if not info then
			local ok, hasil = pcall(function()
				return MarketplaceService:GetProductInfo(item.Id, Enum.InfoType.Asset)
			end)
			if ok then info = hasil end
		end
		local idTipe = info and tonumber(info.AssetTypeId)
		if idTipe then nama = namaTipeAsetDariId(idTipe) end
	end

	if nama then cacheJenis[kunci] = nama end
	return nama
end

-- =============================================================================
-- UPDATE PANEL KIRI
-- =============================================================================
local function updatePanel(item, panelDetail)
	local panelKiri = panelDetail:FindFirstChild("PanelKiri")
	local panelKanan = panelDetail:FindFirstChild("PanelKanan")
	if not panelKiri then return end

	local namaItem = panelKiri:FindFirstChild("NamaItem")
	if namaItem then namaItem.Text = item.Nama or "Tanpa Nama"; namaItem.TextWrapped = true end

	local creatorRow = panelKiri:FindFirstChild("CreatorRow")
	local namaCreator = creatorRow and creatorRow:FindFirstChild("NamaCreator")

	-- Kosongkan data kreator item sebelumnya: klik sebelum data baru tiba
	-- tidak boleh memakai kreator item lama.
	if creatorRow then
		creatorRow:SetAttribute("KreatorId", nil)
		creatorRow:SetAttribute("KreatorTipe", nil)
		creatorRow:SetAttribute("KreatorNama", nil)
	end

	local priceRow = panelKiri:FindFirstChild("PriceRow")
	if priceRow then
		local angkaPrice = priceRow:FindFirstChild("AngkaPrice")
		if angkaPrice then angkaPrice.Text = tostring(item.Harga or 0) end
	end

	local typeLabel = panelKiri:FindFirstChild("TypeLabel")
	if typeLabel then
		typeLabel.Text = "Type      " .. (rapikanNamaTipe(item.Aset or item.JenisBundle) or item.Tipe or "Item")
	end

	local descLabel = panelKiri:FindFirstChild("DescriptionLabel", true)
	if descLabel then descLabel.Text = "Description\nLoading..." end

	if panelKanan then
		local rp = panelKanan:FindFirstChild("RenderPreview")
		if rp then
			local img = getImageUrl(item)
			rp.Image = img
			rp.BackgroundTransparency = (img ~= "") and 1 or 0.5
		end
	end

	-- 🆕 PUTUS koneksi lama (cegah penumpukan)
	if koneksiCreator then koneksiCreator:Disconnect(); koneksiCreator = nil end

	-- Klik Creator: Buka Filter Katalog Kreator
	local sedangKlik = false
	if creatorRow and creatorRow:IsA("GuiButton") then
		koneksiCreator = creatorRow.MouseButton1Click:Connect(function()
			if sedangKlik then return end
			local idK  = creatorRow:GetAttribute("KreatorId")
			local tipe = creatorRow:GetAttribute("KreatorTipe")
			local nama = creatorRow:GetAttribute("KreatorNama")
			if not (idK and idK > 0) then
				warn("[SeeItems] Kreator ID belum siap, tunggu sebentar.")
				return
			end

			sedangKlik = true
			local aset = tentukanJenis(item) -- biasanya langsung dari cache
			sedangKlik = false
			if SeeItems.itemAktif ~= item then return end -- item berganti saat menunggu
			if not aset then
				warn("[SeeItems] Jenis item tidak diketahui, filter kreator dibatalkan:", tostring(item.Nama))
				return
			end

			print("[SeeItems] Filter Kreator:", idK, "| Aset:", aset, "| Nama:", tostring(nama))
			local ev = ReplicatedStorage:FindFirstChild("EventFilterKreator")
			if ev then
				ev:Fire(idK, aset, nama, tipe, {
					Id          = item.Id,
					Nama        = item.Nama,
					Harga       = item.Harga,
					Aset        = item.Aset,
					JenisBundle = (item.Tipe == "Bundle") and aset or item.JenisBundle,
					Tipe        = item.Tipe,
					kategori    = SeeItems.kategoriAktif,
				})
			end
			SeeItems.tutup()
		end)
	end

	-- FETCH DATA ASLI (Deskripsi, Kreator, Harga, Jenis)
	task.spawn(function()
		local infoType = (item.Tipe == "Bundle") and Enum.InfoType.Bundle or Enum.InfoType.Asset
		local ok, info = pcall(function() return MarketplaceService:GetProductInfo(item.Id, infoType) end)
		if SeeItems.itemAktif ~= item then return end -- sudah pindah ke item lain
		if not ok then
			warn("[SeeItems] GetProductInfo gagal:", tostring(item.Nama), "-", tostring(info))
			info = nil
		end

		-- Kreator: GetProductInfo dulu; kalau tidak lengkap → GetItemDetailsAsync
		local kId, kNama, kTipe
		if info and type(info.Creator) == "table" then
			kId, kNama, kTipe = info.Creator.Id, info.Creator.Name, info.Creator.CreatorType
		end
		local det = nil
		if not (tonumber(kId) and tonumber(kId) > 0 and kNama) then
			det = detailItem(item)
			if SeeItems.itemAktif ~= item then return end
			if det then
				kId, kNama, kTipe = det.CreatorTargetId, det.CreatorName, det.CreatorType
			end
		end
		if typeof(kTipe) == "EnumItem" then kTipe = kTipe.Name end

		-- Deskripsi
		local deskripsi = info and info.Description
		if (not deskripsi or deskripsi == "") and det and det.Description then deskripsi = det.Description end
		if descLabel then
			tulisDeskripsi(descLabel, "Description\n" .. ((deskripsi and deskripsi ~= "") and deskripsi or "No description available."))
		end

		-- Kreator → label + atribut untuk klik
		if tonumber(kId) and tonumber(kId) > 0 and kNama and creatorRow then
			if namaCreator then namaCreator.Text = "By " .. tostring(kNama) end
			creatorRow:SetAttribute("KreatorId", tonumber(kId))
			creatorRow:SetAttribute("KreatorNama", tostring(kNama))
			creatorRow:SetAttribute("KreatorTipe", tostring(kTipe or "User"))
		else
			warn("[SeeItems] Data kreator tidak ditemukan untuk:", tostring(item.Nama))
		end

		-- Harga
		local harga = info and info.PriceInRobux
		if priceRow and item.Harga == 0 and harga then
			local ap = priceRow:FindFirstChild("AngkaPrice")
			if ap then ap.Text = tostring(harga) end
		end

		-- Jenis item (Bundle / aset tanpa AssetType) → isi label Type
		local jenis = tentukanJenis(item, info)
		if SeeItems.itemAktif ~= item then return end
		if typeLabel and jenis then
			typeLabel.Text = "Type      " .. rapikanNamaTipe(jenis)
		end
	end)
end

-- =============================================================================
-- AKSES MODUL PENDUKUNG (SkripKartuItem, HoverPreview, KatalogState, DialogPreview)
-- =============================================================================
local SkripKartuItem, HoverPreview, KatalogState, DialogPreview
local sudahCariKartu, sudahCariHover, sudahCariKatalog, sudahCariDialog = false, false, false, false

local function ambilDialogPreview()
	if DialogPreview then return DialogPreview end
	if sudahCariDialog then return nil end
	sudahCariDialog = true
	local cc = ReplicatedStorage:FindFirstChild("CoreClient")
	local mod = cc and cc:FindFirstChild("DialogPreview")
	if mod then
		local ok, hasil = pcall(require, mod)
		if ok then DialogPreview = hasil end
	end
	return DialogPreview
end

local function ambilSkripKartuItem()
	if SkripKartuItem then return SkripKartuItem end
	if sudahCariKartu then return nil end
	sudahCariKartu = true
	local pg = Players.LocalPlayer:FindFirstChild("PlayerGui")
	local simpul = pg and pg:FindFirstChild("MainGui")
	simpul = simpul and simpul:FindFirstChild("BigBox")
	simpul = simpul and simpul:FindFirstChild("HalamanKatalog")
	simpul = simpul and simpul:FindFirstChild("ItemScroller")
	local mod = simpul and simpul:FindFirstChild("SkripKartuItem")
	if mod then
		local ok, hasil = pcall(require, mod)
		if ok then SkripKartuItem = hasil
		else warn("[SeeItems] SkripKartuItem gagal di-require:", tostring(hasil)) end
	end
	return SkripKartuItem
end

-- 🆕 Preview3D di top-level (bukan nested)
local Preview3D, sudahCari3D = nil, false
local function ambilPreview3D()
	if Preview3D then return Preview3D end
	if sudahCari3D then return nil end
	sudahCari3D = true
	local cc = ReplicatedStorage:FindFirstChild("CoreClient")
	local mod = cc and cc:FindFirstChild("Preview3DSeeItems")
	if mod then
		local ok, hasil = pcall(require, mod)
		if ok then Preview3D = hasil
		else warn("[SeeItems] Preview3D gagal di-require:", tostring(hasil)) end
	end
	return Preview3D
end

local function ambilHoverPreview()
	if HoverPreview then return HoverPreview end
	if sudahCariHover then return nil end
	sudahCariHover = true
	local cc = ReplicatedStorage:FindFirstChild("CoreClient")
	local mod = cc and cc:FindFirstChild("HoverPreview")
	if mod then
		local ok, hasil = pcall(require, mod)
		if ok then HoverPreview = hasil
		else warn("[SeeItems] HoverPreview gagal di-require:", tostring(hasil)) end
	end
	return HoverPreview
end

local function ambilKatalogState()
	if KatalogState then return KatalogState end
	if sudahCariKatalog then return nil end
	sudahCariKatalog = true
	local mod = ReplicatedStorage:FindFirstChild("KatalogState")
	if mod then
		local ok, hasil = pcall(require, mod)
		if ok then KatalogState = hasil end
	end
	return KatalogState
end

local function renderKartu(parentFrame, dataItem, index)
	if not templateKartu then return end
	local kartu = templateKartu:Clone()
	kartu.Name = "Kartu_" .. index
	kartu.LayoutOrder = index
	kartu.Visible = true

	local nama = kartu:FindFirstChild("NamaItem", true)
	local harga = kartu:FindFirstChild("HargaItem", true)
	local gambar = kartu:FindFirstChild("GambarItem", true)
	if nama then nama.Text = dataItem.Nama or "Tanpa Nama" end
	if harga then harga.Text = "\u{E002} " .. (dataItem.Harga or 0) end
	if gambar then
		local img = getImageUrl(dataItem)
		gambar.Image = img
		if img == "" then gambar.BackgroundColor3 = Color3.fromRGB(70,70,70) end
	end

	if SeeItems.kategoriAktif then
		kartu:SetAttribute("Kategori", SeeItems.kategoriAktif)
	end

	kartu.Parent = parentFrame

	local api
	local skripKartu = ambilSkripKartuItem()
	local hover = ambilHoverPreview()

	if skripKartu then
		api = skripKartu.setup(kartu, {
			onStateBerubah = function(stateBaru)
				if stateBaru == skripKartu.STATE.PREVIEW then
					local dp = ambilDialogPreview()
					if dp and dp.adaDialogAktif and dp.adaDialogAktif() then
						if dp.perangkatSentuh and dp.perangkatSentuh() then
							dp.tutup()
							task.defer(function()
								if api and api.tutupDialog then pcall(api.tutupDialog) end
							end)
						end
						return
					end
					if gambar then gambar.Visible = false end
					if hover then
						hover.tampilkan(kartu, {
							Id    = dataItem.Id,
							Nama  = dataItem.Nama,
							Tipe  = dataItem.Tipe,
							Aset  = dataItem.Aset,
						}, kartu:GetAttribute("Kategori"), nil, function()
							if gambar then gambar.Visible = true end
						end)
					elseif gambar then
						gambar.Visible = true
					end
				elseif stateBaru == skripKartu.STATE.DIALOG then
					if gambar then gambar.Visible = true end
					if hover and hover.masukModeDialog then hover.masukModeDialog(kartu) end
				else
					if gambar then gambar.Visible = true end
					if hover and hover.sembunyikan then hover.sembunyikan(kartu) end
				end
			end,
			onTriggerDialog = function()
				panggilBukaDialogKartu(dataItem, kartu)
			end,
		})

		kartu.Destroying:Connect(function()
			pcall(function() skripKartu.bersihkan(kartu) end)
		end)
	end

	kartu.InputBegan:Connect(function(input)
		if input.UserInputType ~= Enum.UserInputType.MouseButton1 then return end
		if api then
			local st = api.getState()
			if st == skripKartu.STATE.PREVIEW or st == skripKartu.STATE.DEFAULT then
				api.bukaDialog()
			end
		else
			panggilBukaDialogKartu(dataItem, kartu)
		end
	end)
end

-- =============================================================================
-- TOMBOL DI PanelDetail.ButtonRow (Try On / Take Off & Buy)
-- =============================================================================
local tombolTryOn, tombolBuy
local tombolSudahDipasang = false

local function perbaruiTombolPanel()
	if not tombolTryOn then return end
	local item = SeeItems.itemAktif
	local ks = ambilKatalogState()
	local aktif = false
	if item and ks and ks.apakahItemAktif then
		local ok, hasil = pcall(ks.apakahItemAktif, item.Id)
		aktif = (ok and hasil) and true or false
	end
	tombolTryOn.Text = aktif and "Take Off" or "Try On"
end

function SeeItems.getApiKartu(kartu)
	local sk = ambilSkripKartuItem()
	if sk and sk.get then return sk.get(kartu) end
	return nil
end

local function pasangTombolPanel(mainFrame)
	if tombolSudahDipasang then return end
	local scroller = mainFrame:FindFirstChild("Scroller")
	local pd = scroller and scroller:FindFirstChild("PanelDetail")
	local kiri = pd and pd:FindFirstChild("PanelKiri")
	local baris = kiri and kiri:FindFirstChild("ButtonRow")
	if not baris then return end

	tombolTryOn = baris:FindFirstChild("TombolTryOn")
	tombolBuy  = baris:FindFirstChild("TombolBuy")
	tombolSudahDipasang = true

	if tombolTryOn then
		tombolTryOn.MouseButton1Click:Connect(function()
			local item = SeeItems.itemAktif
			if not item then return end
			local aksiItem = SeeItems.aksiItem
			if not aksiItem then
				warn("[SeeItems] aksiItem belum terpasang — tombol Try On diabaikan.")
				return
			end
			local ks = ambilKatalogState()
			local aktif = ks and ks.apakahItemAktif and ks.apakahItemAktif(item.Id)
			aksiItem(item, SeeItems.kategoriAktif, aktif and "TakeOff" or "Try")
			task.delay(0.1, perbaruiTombolPanel)
		end)
	end

	if tombolBuy then
		tombolBuy.MouseButton1Click:Connect(function()
			local item = SeeItems.itemAktif
			if not item then return end
			local aksiItem = SeeItems.aksiItem
			if aksiItem then
				aksiItem(item, SeeItems.kategoriAktif, "Buy")
				return
			end
			local idAngka = tonumber(item.Id)
			if idAngka then
				pcall(function() MarketplaceService:PromptPurchase(Players.LocalPlayer, idAngka) end)
			end
		end)
	end

	local ks = ambilKatalogState()
	if ks and ks.StateChanged then
		ks.StateChanged.Event:Connect(function()
			if gui and gui.Enabled then perbaruiTombolPanel() end
		end)
	end

	perbaruiTombolPanel()
end

-- =============================================================================
-- 🆕 FITUR FAVORITED GLOBAL (AvatarEditorService)
-- =============================================================================
local AvatarEditorService = game:GetService("AvatarEditorService")
local cacheFavoritGlobal = {}
local sedangMintaFavorit = {}

-- Format angka jadi 1,250 (opsional, biar rapi)
local function formatAngka(n)
	local s = tostring(n)
	local hasil = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	if hasil:sub(1, 1) == "," then hasil = hasil:sub(2) end
	return hasil
end

-- Ambil favorit global (async). Kalau gagal, return nil.
local function ambilFavoritGlobal(itemId, tipe, callback)
	local kunci = tostring(itemId)

	if cacheFavoritGlobal[kunci] ~= nil then
		return cacheFavoritGlobal[kunci]
	end
	if sedangMintaFavorit[kunci] then
		return nil
	end
	sedangMintaFavorit[kunci] = true

	task.spawn(function()
		local jenisEnum = (tipe == "Bundle") and Enum.AvatarItemType.Bundle or Enum.AvatarItemType.Asset

		-- 🆕 RETRY 3x dengan jeda (mobile kadang gagal di attempt pertama)
		local detail = nil
		for attempt = 1, 3 do
			local ok, hasil = pcall(function()
				return AvatarEditorService:GetItemDetailsAsync(itemId, jenisEnum)
			end)
			if ok and hasil then
				detail = hasil
				print(string.format("[Favorit] ✓ Item %s attempt %d → %s favorit", tostring(itemId), attempt, tostring(hasil.FavoriteCount)))
				break
			else
				warn(string.format("[Favorit] ✗ Item %s attempt %d gagal: %s", tostring(itemId), attempt, tostring(hasil)))
				task.wait(0.3)
			end
		end

		sedangMintaFavorit[kunci] = nil

		if detail and detail.FavoriteCount then
			cacheFavoritGlobal[kunci] = detail.FavoriteCount
			if callback then callback(detail.FavoriteCount) end
		else
			cacheFavoritGlobal[kunci] = -1
			if callback then callback(-1) end
		end
	end)

	return nil
end
-- =============================================================================
-- FUNGSI UTAMA: BUKA
-- =============================================================================
function SeeItems.buka(item, opsi)
	opsi = opsi or {}

	if opsi.dorong then dorongRiwayat() end

	SeeItems.itemAktif = item
	SeeItems.subIdAktif = opsi.subId
	SeeItems.kategoriAktif = opsi.kategori

	pastikanGui()
	if not gui then return end
	local mainFrame = gui:WaitForChild("MainFrame", 3)
	if not mainFrame then return end
	local scroller = mainFrame:WaitForChild("Scroller", 3)
	if not scroller then return end

	pasangTombolPanel(mainFrame)

	pcall(function() scroller.CanvasPosition = Vector2.new(0, 0) end)
	task.spawn(function()
		for _ = 1, 6 do
			task.wait(0.1)
			if not gui or not gui.Enabled then return end
			pcall(function() scroller.CanvasPosition = Vector2.new(0, 0) end)
		end
	end)

	-- CATATAN FAVORITED REAL TIME
	local koneksiFavorited = nil
	local function ambilWishlist()
		local mod = game:GetService("ReplicatedStorage"):FindFirstChild("WishlistState")
		if not mod then return nil end
		local ok, hasil = pcall(require, mod)
		if ok then return hasil end
		return nil
	end

	local hitunganFavorit = {}
	function SeeItems.getJumlahFavorit(itemId)
		return hitunganFavorit[tostring(itemId)] or 0
	end
	function SeeItems.tambahJumlahFavorit(itemId, tambahan)
		local k = tostring(itemId)
		hitunganFavorit[k] = math.max(0, (hitunganFavorit[k] or 0) + (tambahan or 1))
		return hitunganFavorit[k]
	end

	local function perbaruiFavorited(itemSekarang, mainFrameSekarang, attempt)
		attempt = attempt or 1
		if not itemSekarang or not mainFrameSekarang then return end
		local lf = mainFrameSekarang:FindFirstChild("LabelFavorited", true)
		if not lf then
			if attempt < 5 then
				task.wait(0.1)
				return perbaruiFavorited(itemSekarang, mainFrameSekarang, attempt + 1)
			end
			warn("[Favorit] LabelFavorited tidak ditemukan setelah 5 attempt")
			return
		end

		-- Ukuran label (retry jika lebar masih 0 di mobile)
		local panelKanan = lf.Parent
		local tombol3D = panelKanan and panelKanan:FindFirstChild("Tombol3D")
		local lebarPanel = panelKanan and panelKanan.AbsoluteSize.X or 0
		local lebar3D = tombol3D and tombol3D.AbsoluteSize.X or 0

		if lebarPanel > 0 then
			local maksLebar = math.max(80, lebarPanel - 15 - lebar3D - 15 - 8)
			lf.Size = UDim2.new(0, math.min(190, math.floor(maksLebar)), 0, 34)
		elseif attempt < 5 then
			-- 🆕 Mobile: layout belum siap, coba lagi
			task.wait(0.1)
			return perbaruiFavorited(itemSekarang, mainFrameSekarang, attempt + 1)
		end

		local ws = ambilWishlist()
		local favorit = ws and ws.isWishlisted(itemSekarang.Id) or false
		local bintang = lf:FindFirstChild("TextLabel")
		local teks    = lf:FindFirstChild("TeksFavorited")

		if bintang then
			bintang.Text = favorit and "★" or "☆"
			bintang.TextColor3 = favorit and Color3.fromRGB(255, 215, 0) or Color3.fromRGB(255, 255, 255)
		end

		if teks then
			local jumlahLokal = SeeItems.getJumlahFavorit(itemSekarang.Id)
			local jumlahGlobal = ambilFavoritGlobal(itemSekarang.Id, itemSekarang.Tipe, function(jumlahBaru)
				if SeeItems.itemAktif and tostring(SeeItems.itemAktif.Id) == tostring(itemSekarang.Id) then
					pcall(perbaruiFavorited, itemSekarang, mainFrameSekarang)
				end
			end)

			local jumlahAkhir = jumlahLokal
			if jumlahGlobal and jumlahGlobal >= 0 then
				jumlahAkhir = jumlahGlobal
			end

			local kataJml = (jumlahAkhir == 1) and "time" or "times"
			local angkaRapi = formatAngka(jumlahAkhir)

			-- 🆕 Force re-render (trik mobile: set kosong dulu)
			local teksBaru = string.format("%s %s\n%s", angkaRapi, kataJml,
				favorit and "Favorited by you" or "Not favorited")
			teks.Text = ""
			task.defer(function()
				teks.Text = teksBaru
				teks.TextWrapped = true
				teks.TextColor3 = favorit and Color3.fromRGB(255, 215, 0) or Color3.fromRGB(235, 235, 235)
			end)

			print(string.format("[Favorit] Teks diset: %s | Sumber: %s | Attempt: %d",
				teksBaru:gsub("\n", " | "),
				(jumlahGlobal and jumlahGlobal >= 0) and "GLOBAL" or "LOKAL",
				attempt))
		end
	end

	perbaruiFavorited(item, mainFrame)
	if koneksiFavorited then koneksiFavorited:Disconnect() end
	do
		local ws = ambilWishlist()
		if ws and ws.Changed then
			koneksiFavorited = ws.Changed.Event:Connect(function(id, jadiFavorit)
				if id ~= nil then
					SeeItems.tambahJumlahFavorit(id, jadiFavorit and 1 or -1)
				end
				local aktif = SeeItems.itemAktif
				if not aktif or tostring(aktif.Id) ~= tostring(id) then return end
				if not mainFrame or not mainFrame.Parent then return end
				pcall(perbaruiFavorited, aktif, mainFrame)
			end)
		end
	end
	task.spawn(function()
		task.wait(0.1)
		if mainFrame and mainFrame.Parent then
			pcall(perbaruiFavorited, SeeItems.itemAktif, mainFrame)
		end
	end)

	-- PROSES RENDER PANEL & KARTU
	local panelDetail = scroller:FindFirstChild("PanelDetail")
	local panelKiri = panelDetail and panelDetail:FindFirstChild("PanelKiri")
	local panelKanan = panelDetail and panelDetail:FindFirstChild("PanelKanan")
	local wadahRelated = scroller:FindFirstChild("WadahRelated")
	local wadahRec = scroller:FindFirstChild("WadahRecommended")
	local gridRelated = wadahRelated and wadahRelated:FindFirstChild("GridContainer")
	local gridRec = wadahRec and wadahRec:FindFirstChild("GridContainer")

	gui.Enabled = true
	-- 🆕 3D PREVIEW (v3.3)
	local Preview3D = ambilPreview3D()
	local KAT_3D_SKIP = { Kotak_MakeUp = true }
	local ASET_3D_SKIP = { DynamicHead = true, EyelashAccessory = true, EyebrowAccessory = true }
	local KAT_3D_DEFAULT = { Kotak_Body = true, Kotak_Animations = true }
	local ASET_3D_DEFAULT = { EmoteAnimation = true }

	-- =========================================================================
	-- 🆕 r25 — PENGECUALIAN PER SUB-KATEGORI
	--
	--   MASALAH: "Kotak_Body" ada di KAT_3D_DEFAULT, sehingga SEMUA sub-kategori
	--   Body langsung membuka preview 3D. Alur yang benar ("[B]") adalah: panel
	--   dibuka → RenderPreview 2D tampil dulu → pengguna menekan tombol 3D bila
	--   ingin mode 3D. Hanya kategori Animations (dan sub Characters di Body)
	--   yang memang wajar langsung 3D.
	--
	--   SOLUSI: daftar "kategori|subId" yang DIPERBOLEHKAN langsung 3D. Untuk
	--   Kotak_Body, hanya pasangan yang terdaftar di sini yang langsung 3D;
	--   sub lain (Heads/Faces/Torso/Arms/Legs) kembali ke alur 2D dulu.
	--   Kategori lain tidak tersentuh sama sekali.
	-- =========================================================================
	local SUB_3D_DEFAULT = {
		["Kotak_Body|Characters"] = true,
	}

	local kat = SeeItems.kategoriAktif
	local sub = SeeItems.subIdAktif
	local kunciSub = tostring(kat) .. "|" .. tostring(sub)
	local subBoleh3D = SUB_3D_DEFAULT[kunciSub] == true

	local tombol3D = panelKanan and panelKanan:FindFirstChild("Tombol3D")
	local renderPreview = panelKanan and panelKanan:FindFirstChild("RenderPreview")
	local skip3D = KAT_3D_SKIP[kat] or ASET_3D_SKIP[item.Aset or ""]

	-- Kategori yang punya pengecualian sub (saat ini hanya Kotak_Body) TIDAK
	-- lagi memakai default 3D kategori; keputusan diambil dari kunciSub.
	local default3D
	if kat == "Kotak_Body" then
		default3D = subBoleh3D
	else
		default3D = KAT_3D_DEFAULT[kat] or ASET_3D_DEFAULT[item.Aset or ""]
	end

	if Preview3D then
		Preview3D.inisialisasi(panelKanan)
	end

	if tombol3D then
		-- Bersihkan koneksi lama (cegah penumpukan)
		if SeeItems._conn3D then SeeItems._conn3D:Disconnect(); SeeItems._conn3D = nil end

		if skip3D or not Preview3D then
			tombol3D.Visible = false
			if Preview3D then Preview3D.sembunyikan() end
			-- 🆕 r25 — BUG LAMA: cabang ini hanya menyembunyikan viewport 3D tetapi
			-- TIDAK pernah memunculkan kembali RenderPreview. Kalau sebelumnya
			-- pengguna membuka item ber-3D (yang menyetel Visible = false), lalu
			-- pindah ke item kategori Make Up, PanelKanan menjadi KOSONG sama sekali
			-- — tidak ada 3D, tidak ada 2D. Sekarang 2D selalu dipulihkan di sini.
			if renderPreview then renderPreview.Visible = true end
		else
			tombol3D.Visible = true

			-- Fungsi helper untuk set state
			local function aktifkan3D()
				local ok = Preview3D.tampilkan(item, SeeItems.kategoriAktif, SeeItems.subIdAktif)
				if ok then
					tombol3D.Text = "2D"
					if renderPreview then renderPreview.Visible = false end
				else
					warn("[SeeItems] 3D gagal untuk item ini")
				end
			end
			local function aktifkan2D()
				Preview3D.sembunyikan()
				tombol3D.Text = "3D"
				if renderPreview then renderPreview.Visible = true end
			end

			-- Tentukan default
			if default3D then
				aktifkan3D()
			else
				aktifkan2D()
			end

			-- Wire klik tombol
			SeeItems._conn3D = tombol3D.MouseButton1Click:Connect(function()
				if Preview3D.sedangAktif() then
					aktifkan2D()
				else
					aktifkan3D()
				end
			end)
			-- 🆕 r25 — label tombol mengikuti state (2D saat 3D aktif).
			-- (tidak mengubah perilaku, hanya memastikan label tidak basi)
		end
	end
	if panelDetail then updatePanel(item, panelDetail) end
	perbaruiTombolPanel()

	if gridRelated then for _, a in ipairs(gridRelated:GetChildren()) do
			if a:IsA("GuiObject") then a:Destroy() end
		end end
	if gridRec then for _, a in ipairs(gridRec:GetChildren()) do
			if a:IsA("GuiObject") then a:Destroy() end
		end end
	if wadahRelated then wadahRelated.Visible = false end
	if wadahRec then wadahRec.Visible = false end

	if RemoteAmbilRelated then
		task.spawn(function()
			print("[SeeItems] Meminta Related & Recommended...")
			local sukses, relData, recData, pesan = pcall(function()
				return RemoteAmbilRelated:InvokeServer(item)
			end)
			if not sukses then warn("[SeeItems] Invoke gagal:", relData); return end
			if pesan then warn("[SeeItems] Server pesan:", pesan) end
			print("[SeeItems] Server balas | Related:", #(relData or {}), "| Rec:", #(recData or {}))

			if relData and #relData > 0 then
				if wadahRelated then wadahRelated.Visible = true end
				if gridRelated then
					for i, d in ipairs(relData) do renderKartu(gridRelated, d, i) end
				end
			end
			if recData and #recData > 0 then
				if wadahRec then wadahRec.Visible = true end
				if gridRec then
					for i, d in ipairs(recData) do renderKartu(gridRec, d, i) end
				end
			end
		end)
	end

	print("[SeeItems] ✅ Membuka:", item.Nama)
end

function SeeItems.tutup()
	SeeItems.riwayat       = {}
	SeeItems.itemAktif     = nil
	SeeItems.kategoriAktif = nil
	SeeItems.subIdAktif = nil
	if SeeItems._conn3D then SeeItems._conn3D:Disconnect(); SeeItems._conn3D = nil end
	local p3d = ambilPreview3D()
	if p3d then p3d.sembunyikan() end
	if gui then gui.Enabled = false end
end

function SeeItems.kembali()
	local atas = table.remove(SeeItems.riwayat)
	if atas then
		print("[SeeItems] Back ke:", atas.item and atas.item.Nama or "?")
		SeeItems.buka(atas.item, { kategori = atas.kategori })
	else
		print("[SeeItems] Back keluar (riwayat kosong)")
		SeeItems.tutup()
	end
end

return SeeItems