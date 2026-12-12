-- =============================================================================
-- CATATAN VERSI - perbaikan exception argumen 2026-12-01
--
--   - kirimPanel() dipanggil dengan urutan argumen BENAR (assetId, dataItem).
--     Versi sebelumnya menyelipkan nil di posisi assetId, sehingga dataItem
--     menerima slotKey berupa string → pairs() melempar exception.
--   - PanelBridge.lengkapi() kini tahan dataItem yang bukan tabel.
-- =============================================================================
-- =============================================================================
-- CATATAN VERSI - Take Off bawaan persisten 2026-12-01
--
-- Take Off item bawaan sekarang PERSISTEN melintasi respawn DAN rejoin:
--   - Penanda bawaanDibuang dicatat walau penghapusan fisik gagal.
--   - Rekaman menolkan properti itu dan menyimpan daftarnya.
--   - Saat menerapkan rekaman, properti dipaksa nol.
--   - Klien memblokir entri "Bawaan" untuk properti yang bertanda.
--   - Reset mengosongkan penanda (satu-satunya jalan pemulihan).
-- =============================================================================
-- =============================================================================
-- 📡 PANEL BRIDGE — SERVER → CLIENT PANEL UNTUK KAMAR PAS V2
--    ModuleScript di ServerScriptService.Core
-- =============================================================================
--
--  TANGGUNG JAWAB
--    Satu-satunya jalur komunikasi server → client panel item aktif.
--    Modul lain TIDAK PERNAH FireClient langsung — semua lewat sini.
--
--  KEUNTUNGAN vs V1
--    - V1: FireClient tersebar di UtilKamarPas + Dispatcher
--    - V2: satu pintu, mudah diaudit
--    - RemoteEvent di-resolve sekali di init (bukan WaitForChild tiap panggilan)
--    - Bisa di-mock untuk testing (tanpa client sungguhan)
--
--  CARA PAKAI
--    local PanelBridge = require(...Core.PanelBridge)
--    PanelBridge.init({ Logger=..., EventBus=..., CoreRegistry=... })
--
--    PanelBridge.kirim(pemain, "Pasang", "Kotak_Body", 123, dataItem, "bundle:123")
--    PanelBridge.clear(pemain, "Kotak_Body")   -- SapuBersih
--    PanelBridge.clearAll(pemain)              -- SapuSemua
--    PanelBridge.blocky(pemain, true)          -- sinyal blocky
--    PanelBridge.gagal(pemain, 123, "Kotak_Body", "Aset tidak dikenal")
--
--  API PUBLIK
--    PanelBridge.init(deps)
--    PanelBridge.kirim(pemain, aksi, kategori, assetId, dataItem, slotKey, tambahan)
--    PanelBridge.lengkapi(assetId, kategori, dataItem)
--    PanelBridge.clear(pemain, kategori)
--    PanelBridge.clearAll(pemain)
--    PanelBridge.blocky(pemain, aktif)
--    PanelBridge.gagal(pemain, assetId, kategori, pesan)
-- =============================================================================

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local MarketplaceService = game:GetService("MarketplaceService")

local PanelBridge = {}

-- =============================================================================
-- 🔗 DEPENDENSI
-- =============================================================================
local Logger = nil
local EventBus = nil

-- =============================================================================
-- 🗃️ STATE PRIVATE
-- =============================================================================
local remotePanel = nil   -- UpdatePanelItemAktif

-- =============================================================================
-- ⚙️ API: Inisialisasi
-- =============================================================================
function PanelBridge.init(deps)
	deps = deps or {}
	Logger = deps.Logger
	EventBus = deps.EventBus

	-- Resolve RemoteEvent sekali di sini
	local ev = ReplicatedStorage:FindFirstChild("UpdatePanelItemAktif")
	if not ev then
		ev = ReplicatedStorage:WaitForChild("UpdatePanelItemAktif", 5)
	end

	if ev then
		remotePanel = ev
		if Logger then
			Logger.info("PanelBridge", "Diinisialisasi | RemoteEvent ditemukan")
		end
	else
		if Logger then
			Logger.error("PanelBridge",
				"UpdatePanelItemAktif TIDAK DITEMUKAN — panel tidak akan menerima sinyal!")
		end
	end

	return remotePanel ~= nil
end

-- =============================================================================
-- 🧩 API: Lengkapi Data Item
--    Mengisi nama, harga, gambar, tipe kalau belum ada.
-- =============================================================================
function PanelBridge.lengkapi(assetId, kategori, dataItem)
	local hasil = {}

	-- 🛡️ TAHAN SALAH URUT ARGUMEN.
	--    Signature kirimPanel adalah (pemain, aksi, assetId, dataItem, slotKey,
	--    tambahan). Kalau ada pemanggil yang menggeser posisi, dataItem bisa
	--    berisi STRING (mis. id) dan pairs() akan melempar exception:
	--    "invalid argument #1 to 'pairs' (table expected, got string)".
	--    Lebih baik diabaikan daripada menjatuhkan seluruh pemasangan.
	if type(dataItem) == "table" then
		for k, v in pairs(dataItem) do
			hasil[k] = v
		end
	elseif type(dataItem) == "string" or type(dataItem) == "number" then
		-- Kemungkinan slotKey yang terselip; jangan dipakai sebagai data.
		if hasil.slotKunci == nil then
			hasil.slotKunci = tostring(dataItem)
		end
	end

	local idAngka = tonumber(assetId)
	if not idAngka or idAngka <= 0 then
		return hasil
	end

	local kurangNama   = (hasil.nama == nil or hasil.nama == "")
	local kurangHarga  = (hasil.harga == nil or hasil.harga == "")
	local kurangGambar = (hasil.gambar == nil or hasil.gambar == "")

	-- Apakah item ini bundle?
	local pakaiBundle
	if hasil.tipe == "Bundle" then
		pakaiBundle = true
	elseif hasil.tipe == "Asset" or hasil.tipe == "BodyPart" then
		pakaiBundle = false
	else
		pakaiBundle = (kategori == "Kotak_Body") or (kategori == "Kotak_Animations")
	end

	-- Nama + harga
	if kurangNama or kurangHarga then
		local info = nil
		if pakaiBundle then
			local sukses, hasilInfo = pcall(function()
				return MarketplaceService:GetProductInfo(idAngka, Enum.InfoType.Bundle)
			end)
			if sukses then info = hasilInfo end
		end
		if not info then
			local sukses, hasilInfo = pcall(function()
				return MarketplaceService:GetProductInfo(idAngka, Enum.InfoType.Asset)
			end)
			if sukses then info = hasilInfo end
		end

		if info then
			if kurangNama and info.Name then
				hasil.nama = info.Name
			end
			if kurangHarga then
				local harga = info.PriceInRobux or 0
				hasil.harga = (harga == 0) and "Free" or ("\u{E002} " .. tostring(harga))
			end
		end
	end

	-- Gambar thumbnail
	if kurangGambar then
		local tipeThumb = pakaiBundle and "BundleThumbnail" or "Asset"
		hasil.gambar = string.format("rbxthumb://type=%s&id=%d&w=420&h=420",
			tipeThumb, idAngka)
	end

	if hasil.tipe == nil then
		hasil.tipe = pakaiBundle and "Bundle" or "Asset"
	end

	return hasil
end

-- =============================================================================
-- 📡 API: Kirim ke Panel
-- =============================================================================
function PanelBridge.kirim(pemain, aksi, kategori, assetId, dataItem, slotKey, tambahan)
	if not remotePanel then
		if Logger then
			Logger.warn("PanelBridge", "RemoteEvent tidak tersedia — tidak bisa kirim")
		end
		return false
	end

	local payload = {
		aksi      = aksi,
		kategori  = kategori,
		itemId    = assetId,
		slotKunci = slotKey,
	}

	local lengkap = PanelBridge.lengkapi(assetId, kategori, dataItem)
	payload.nama          = lengkap.nama
	payload.harga         = lengkap.harga
	payload.gambar        = lengkap.gambar
	payload.tipe          = lengkap.tipe
	payload.slot          = lengkap.slot
	payload.accessoryType = lengkap.accessoryType
	payload.sumber        = lengkap.sumber
	payload.propertiDesc  = lengkap.propertiDesc

	if tambahan then
		for k, v in pairs(tambahan) do
			payload[k] = v
		end
	end

	local sukses, err = pcall(function()
		remotePanel:FireClient(pemain, payload)
	end)

	if not sukses then
		if Logger then
			Logger.error("PanelBridge", "FireClient gagal:", err)
		end
		return false
	end

	if Logger then
		Logger.debug("PanelBridge", "Kirim:", aksi, "| item:", tostring(assetId),
			"| slot:", tostring(slotKey))
	end

	if EventBus then
		EventBus.emit("panel:sync", {
			pemain = pemain,
			payload = payload,
		})
	end

	return true
end

-- =============================================================================
-- 🧹 API: Clear
-- =============================================================================
function PanelBridge.clear(pemain, kategori)
	return PanelBridge.kirim(pemain, "SapuBersih", kategori, nil, nil, nil, {
		blocky = true,  -- sinyal blocky (default: true, sesuai r19)
	})
end

-- =============================================================================
-- 🧾 API: Kirim daftar bawaan yang sudah di-Take Off
--    Klien memakainya untuk memblokir entri "Bawaan" agar tidak muncul lagi.
-- =============================================================================
function PanelBridge.bawaanDibuang(pemain, daftar)
	local bersih = {}
	if type(daftar) == "table" then
		for prop, nilai in pairs(daftar) do
			if nilai == true then table.insert(bersih, tostring(prop)) end
		end
	end
	return PanelBridge.kirim(pemain, "BawaanDibuang", nil, nil, nil, nil, {
		bawaanDibuang = bersih,
	})
end

function PanelBridge.clearAll(pemain)
	return PanelBridge.kirim(pemain, "SapuSemua", nil, nil, nil, nil)
end

-- =============================================================================
-- 🧱 API: Sinyal Blocky
-- =============================================================================
function PanelBridge.blocky(pemain, aktif)
	return PanelBridge.kirim(pemain, "SapuBersih", "Kotak_Body", nil, nil, nil, {
		blocky = aktif == true,
	})
end

-- =============================================================================
-- ❌ API: Sinyal Gagal
-- =============================================================================
function PanelBridge.gagal(pemain, assetId, kategori, pesan)
	return PanelBridge.kirim(pemain, "Gagal", kategori, assetId, nil, nil, {
		pesan = pesan or "Item tidak dapat dipasang",
	})
end

-- =============================================================================
-- 🏷️ PENANDA VERSI
-- =============================================================================
PanelBridge.VERSI = "v2.0-sprint2a"

return PanelBridge