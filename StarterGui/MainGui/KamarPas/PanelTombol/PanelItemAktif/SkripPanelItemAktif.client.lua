-- =============================================================================
-- 🎨 SKRIP PANEL ITEM AKTIF — RENDER + KLIK + RESET (r20)
--    LocalScript di KamarPas.PanelTombol.PanelItemAktif
-- =============================================================================
--
--  PERUBAHAN r20
--
--  1. 💄 Kategori Make Up ditambahkan ke PRIORITAS, yaitu urutan tampil kartu
--     di panel. Nomor kategori lain digeser satu; urutannya tidak berubah.
--
--  PERUBAHAN r19 (perbaikan hasil uji "Try-Take Off dan Panel Aktif")
--
--  1. 🧱 Sinyal "SapuBersih" membawa bidang `blocky`.
--
--     Take Off Full Body LANGSUNG (bukan Reset) memang sengaja meninggalkan
--     tubuh Blocky. Server kini mengirim { aksi = "SapuBersih",
--     kategori = "Kotak_Body", blocky = true }, dan handler di sini
--     memanggil KatalogState.setBlockyTakeOff(true).
--
--     Kunci itu menahan deteksi "Bawaan" berikutnya (yang datang ~1 detik
--     kemudian dan membaca deskripsi KARAKTER AWAL) supaya panel TIDAK
--     terisi ulang dengan properti Karakter Awal di atas tubuh Blocky.
-- =============================================================================
--
--  PERUBAHAN r13
--
--  1. HANDLER "SapuSemua" BARU.
--     Dipakai saat avatar diganti total (Full Body) dan saat Reset. Server
--     sudah membuang SELURUH catatan Try-nya, jadi panel harus ikut kosong —
--     kalau tidak, properti Karakter Awal tertinggal di panel bersama properti
--     John (langkah 2 skenario).
--
--  2. "SapuBersih" mengumpulkan target dulu, baru menghapus — supaya tidak
--     mengubah tabel sambil di-iterasi pairs().
--
--  3. Kunci itemId diseragamkan lewat KatalogState.kunciId().
-- =============================================================================

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local KatalogState      = require(ReplicatedStorage:WaitForChild("KatalogState"))
local kotakItemTemplate = ReplicatedStorage:WaitForChild("KotakItemTemplate")
local eventPanel        = ReplicatedStorage:WaitForChild("UpdatePanelItemAktif")

local panelItemAktif    = script.Parent
local itemAktifScroller = panelItemAktif:WaitForChild("ItemAktifScroller")
local mainGui           = script:FindFirstAncestorOfClass("ScreenGui")

-- =============================================================================
-- 🔗 REFERENSI PANEL LAIN
-- =============================================================================
local panelDialogItem = mainGui and mainGui:FindFirstChild("PanelDialogItem")
local skripKotakDialog = panelDialogItem and panelDialogItem:FindFirstChild("SkripKotakDialog")
local bukaDialogItem = skripKotakDialog and skripKotakDialog:WaitForChild("BukaDialogItem", 10)

if not bukaDialogItem then
	warn("[Panel] BukaDialogItem tidak ketemu setelah 10 detik")
end

local panelKonfirmasi = mainGui and mainGui:FindFirstChild("PanelKonfirmasiReset")
local skripKotakKonfirmasi = panelKonfirmasi and panelKonfirmasi:FindFirstChild("SkripKotakKonfirmasi")
local bukaKonfirmasi = skripKotakKonfirmasi and skripKotakKonfirmasi:WaitForChild("BukaKonfirmasiReset", 10)

if not bukaKonfirmasi then
	warn("[Panel] BukaKonfirmasiReset tidak ketemu setelah 10 detik")
end

-- =============================================================================
-- 📊 URUTAN TAMPIL
-- =============================================================================
local PRIORITAS = {
	["Body"]              = 0,
	["Kotak_Body"]        = 1,
	["Kotak_Clothing"]    = 2,
	["Kotak_Hair"]        = 3,
	["Kotak_Faces"]       = 4,
	["Kotak_MakeUp"]      = 5,
	["Kotak_Accessories"] = 6,
	["Kotak_Animations"]  = 7,
	["Kotak_All_Items"]   = 8,
}

local function kunciUrut(itemId, data)
	local prioritas = PRIORITAS[data.kategori or ""] or 90
	return string.format("%03d|%s", prioritas, tostring(data.nama or itemId))
end

-- =============================================================================
-- 🎨 RENDER PANEL
-- =============================================================================
local function renderPanel()
	for _, anak in ipairs(itemAktifScroller:GetChildren()) do
		if anak:IsA("ImageButton") and string.match(anak.Name, "^Kotak_") then
			anak:Destroy()
		end
	end

	local InventarisCobaPemain = KatalogState.getSemuaItemAktif()
	local dataItemPerId        = KatalogState.getDataItemPerId()

	local daftar = {}
	for itemId, aktif in pairs(InventarisCobaPemain) do
		local data = dataItemPerId[itemId]
		-- Entri "Dihilangkan" tidak pernah ada di InventarisCobaPemain, jadi
		-- tidak akan pernah ikut ter-render. Ini pengaman tambahan.
		if aktif and data and data.sumber ~= "Dihilangkan" then
			table.insert(daftar, { itemId = itemId, data = data })
		end
	end
	table.sort(daftar, function(a, b)
		return kunciUrut(a.itemId, a.data) < kunciUrut(b.itemId, b.data)
	end)

	for urutan, entri in ipairs(daftar) do
		local itemId = entri.itemId
		local data   = entri.data

		local kotak = kotakItemTemplate:Clone()
		kotak.Name = "Kotak_" .. tostring(itemId)
		kotak.LayoutOrder = urutan
		kotak.Image = data.gambar or ""
		kotak.Visible = true

		local label = kotak:FindFirstChild("Label")
		if label then
			label.Visible = false
		end

		if data.warna then
			kotak.ImageColor3 = data.warna
		else
			kotak.ImageColor3 = Color3.fromRGB(255, 255, 255)
		end

		kotak:SetAttribute("ItemId", itemId)
		kotak:SetAttribute("Nama", data.nama)
		kotak:SetAttribute("Harga", data.harga)
		kotak:SetAttribute("Kategori", data.kategori)
		kotak:SetAttribute("Sumber", data.sumber or "Try")
		kotak:SetAttribute("SlotKunci", data.slotKunci)

		kotak.MouseButton1Click:Connect(function()
			if bukaDialogItem then
				bukaDialogItem:Fire({
					itemId        = itemId,
					kategori      = data.kategori,
					nama          = data.nama,
					harga         = data.harga,
					gambar        = data.gambar,
					sumber        = data.sumber,
					tipe          = data.tipe,
					slot          = data.slot,
					slotKunci     = data.slotKunci,
					accessoryType = data.accessoryType,
					propertiDesc  = data.propertiDesc,
				})
			end
		end)

		kotak.Parent = itemAktifScroller
	end

	print("[Panel] Render:", #daftar, "item aktif")
end

-- =============================================================================
-- 📡 LISTENER — KATALOGSTATE
-- =============================================================================
KatalogState.StateChanged.Event:Connect(renderPanel)

-- =============================================================================
-- 📡 LISTENER — SERVER (OTORITATIF)
-- =============================================================================
eventPanel.OnClientEvent:Connect(function(data)
	if not data then return end

	-- =========================================================================
	-- 🆕 SapuSemua — buang SELURUH item (avatar diganti total / Reset)
	-- =========================================================================
	if data.aksi == "SapuSemua" then
		local jumlah = KatalogState.sapuSemua()
		print("[Panel] SapuSemua — dibuang:", jumlah, "entri")
		return
	end

	-- =========================================================================
	-- SapuBersih — buang semua item kategori tertentu (mis. Kotak_Body)
	--
	--    ⚠️ buangPaksa(), BUKAN hapusItemAktif(). hapusItemAktif() menandai
	--       item Bawaan sebagai "dihilangkan" — padahal di sini SERVER yang
	--       menyapu, pemain tidak meminta apa pun. Dengan penanda itu, item
	--       bawaan tidak akan pernah muncul lagi di panel walaupun masih ada
	--       di karakter (Problem 1 & 3).
	-- =========================================================================
	if data.aksi == "SapuBersih" then
		-- 🧱 r19 — Take Off Full Body LANGSUNG meninggalkan tubuh Blocky.
		--    Pasang kunci supaya deteksi "Bawaan" ~1 detik kemudian TIDAK
		--    mengisi ulang panel dengan properti Karakter Awal.
		if data.blocky == true then
			KatalogState.setBlockyTakeOff(true)
		end

		local targetHapus = {}
		for itemId, dataItem in pairs(KatalogState.getDataItemPerId()) do
			if dataItem.kategori == data.kategori
				and dataItem.sumber ~= "Dihilangkan" then
				table.insert(targetHapus, itemId)
			end
		end
		local jumlah = 0
		for _, itemId in ipairs(targetHapus) do
			if KatalogState.buangPaksa(itemId) then
				jumlah = jumlah + 1
			end
		end
		KatalogState.StateChanged:Fire()
		print("[Panel] SapuBersih — dihapus:", jumlah, "item dari", data.kategori,
			"| blocky:", tostring(data.blocky == true))
		return
	end

	-- =========================================================================
	-- HapusSemuaBodyPart — buang hanya body part
	-- =========================================================================
	if data.aksi == "HapusSemuaBodyPart" then
		local targetHapus = {}
		for itemId, dataItem in pairs(KatalogState.getDataItemPerId()) do
			if dataItem.kategori == "Kotak_Body" then
				local prop = dataItem.propertiDesc or dataItem.slot
				if prop and string.match(tostring(prop),
					"^(Head|Torso|LeftArm|RightArm|LeftLeg|RightLeg)$") then
					table.insert(targetHapus, itemId)
				end
			end
		end
		local jumlah = 0
		for _, itemId in ipairs(targetHapus) do
			if KatalogState.buangPaksa(itemId) then
				jumlah = jumlah + 1
			end
		end
		KatalogState.StateChanged:Fire()
		print("[Panel] HapusSemuaBodyPart — dihapus:", jumlah, "item")
		return
	end

	if data.aksi == "BawaanDibuang" and type(data.bawaanDibuang) == "table" then
		KatalogState.setBawaanDibuang(data.bawaanDibuang)
		print("[Panel] Server konfirmasi BawaanDibuang:", #data.bawaanDibuang, "properti")
		return
	end

	if data.itemId == nil then return end

	-- =========================================================================
	-- ❌ Gagal — server TIDAK berhasil memasang item ini.
	--    Entri optimistis dari SkripClone harus dibuang, kalau tidak panel
	--    menampilkan item "aktif" padahal karakter tidak berubah (Problem 2).
	-- =========================================================================
	if data.aksi == "Gagal" then
		warn("[Panel] Server GAGAL memasang:", data.itemId,
			"| alasan:", tostring(data.pesan))
		KatalogState.hapusItemAktif(data.itemId)
		return
	end

	if data.aksi == "Pasang" then
		print("[Panel] Server konfirmasi Pasang:", data.itemId,
			"| slot:", tostring(data.slotKunci),
			"| nama:", tostring(data.nama),
			"| gambar:", tostring(data.gambar))

		-- KatalogState.setItemAktif() sudah MENGGABUNG dengan data lama,
		-- jadi field yang tidak dikirim server tidak ikut terhapus.
		KatalogState.setItemAktif(data.itemId, {
			nama          = data.nama,
			harga         = data.harga,
			gambar        = data.gambar,
			kategori      = data.kategori,
			tipe          = data.tipe,
			slot          = data.slot,
			slotKunci     = data.slotKunci,
			accessoryType = data.accessoryType,
			propertiDesc  = data.propertiDesc,
			sumber        = data.sumber or "Try",
			-- ✅ Body part turunan bundle Full Body (dikirim LogicBody).
			--    Tanpa diteruskan, KatalogState tidak tahu bahwa entri ini
			--    milik bundle induk — dan entri itu justru menendang induknya
			--    dari panel (tanda centang & tombol Take Off hilang).
			turunan       = data.turunan,
			induk         = data.induk,
		})

	elseif data.aksi == "Lepas" then
		print("[Panel] Server konfirmasi Lepas:", data.itemId)
		KatalogState.hapusItemAktif(data.itemId)
	end
end)

-- =============================================================================
-- 🚀 RENDER AWAL
-- =============================================================================
renderPanel()

-- =============================================================================
-- 🔄 HANDLER TOMBOL RESET
-- =============================================================================
local kamarPas    = mainGui and mainGui:FindFirstChild("KamarPas")
local panelTombol = kamarPas and kamarPas:FindFirstChild("PanelTombol")
local barisTombol = panelTombol and panelTombol:FindFirstChild("BarisTombol")
local tombolReset = barisTombol and barisTombol:FindFirstChild("Tombol4")

if tombolReset then
	tombolReset.MouseButton1Click:Connect(function()
		print("[Reset] Tombol reset diklik — buka konfirmasi")
		if bukaKonfirmasi then
			bukaKonfirmasi:Fire({
				judul = "Reset Karakter?",
				pesan = "Semua item Try akan dilepas dan karakter kembali ke avatar asli. Yakin?",
			})
		else
			warn("[Reset] BukaKonfirmasi tidak ketemu")
		end
	end)
else
	warn("[Reset] Tombol4 tidak ketemu di BarisTombol")
end

print("[SkripPanelItemAktif] Siap (r20 — kategori Make Up ikut diurutkan)")