-- =============================================================================
-- CATATAN VERSI - putaran 2026-11-30 (lanjutan)
--
-- Perubahan pada putaran ini:
--   - Fallback Enum.InfoType.Bundle: nama bundle (sepatu, paket animasi) kini terbaca.
-- =============================================================================
-- =============================================================================
-- CATATAN VERSI - sesi perbaikan 2026-11-28 s/d 2026-11-30
-- Konstanta versi modul: v1.0 (tidak diubah)
--
-- Perubahan sesi ini:
--   - Modul baru: nama, tipe, dan harga aset dari MarketplaceService, dengan cache.
-- =============================================================================
-- 🏷️ INFO ASET — NAMA, TIPE, HARGA
--
--    Panel Item Aktif harus menyebut item dengan identitas aslinya, bukan label
--    generik seperti "Rambut Bawaan". Data itu HANYA bisa diambil di server:
--    MarketplaceService:GetProductInfo tidak boleh dipanggil dari klien.
--
--    Karena itu semua metadata dikumpulkan di sini, dengan cache per asset id.
--    Tanpa cache, satu kali pemulihan profil bisa memanggil API puluhan kali
--    (bundle + 6 body part + aset terbawa + barang KamarPas + bagian animasi),
--    dan itu berisiko kena batas laju Roblox.
--
--    Modul ini TIDAK didaftarkan di Bootstrap: tidak punya init() dan tidak
--    menyimpan state pemain, jadi cukup di-require saat dibutuhkan.
-- =============================================================================
local MarketplaceService = game:GetService("MarketplaceService")

local InfoAset = {}
InfoAset.VERSI = "v1.0"

local BATAS_CACHE = 400
local cache = {}
local jumlahCache = 0

-- AssetTypeId Roblox → label yang mudah dibaca pemain
local NAMA_TIPE = {
	[2] = "T-Shirt",
	[8] = "Topi",
	[11] = "Baju",
	[12] = "Celana",
	[17] = "Kepala",
	[18] = "Wajah",
	[19] = "Alat",
	[41] = "Rambut",
	[42] = "Aksesori Wajah",
	[43] = "Aksesori Leher",
	[44] = "Aksesori Bahu",
	[45] = "Aksesori Depan",
	[46] = "Aksesori Belakang",
	[47] = "Aksesori Pinggang",
	[61] = "Emote",
	[64] = "Kaos 3D",
	[65] = "Kemeja 3D",
	[66] = "Celana 3D",
	[67] = "Jaket",
	[68] = "Sweater",
	[69] = "Celana Pendek",
	[70] = "Sepatu Kiri",
	[71] = "Sepatu Kanan",
	[72] = "Dress / Rok",
	[79] = "Dynamic Head",
}

-- Status harga mengikuti gaya yang sudah dipakai BodyService & AnimationsService
local function labelHarga(produk)
	if type(produk) ~= "table" then return nil end

	-- ⚠️ Bundle sering mengembalikan IsForSale = nil. Itu BUKAN "Off Sale" —
	--    harganya hanya TIDAK DIKETAHUI. Mengarang status membuat item berbayar
	--    tampil sebagai "Off Sale"/"Free" di panel.
	if produk.IsForSale == nil then
		return nil
	end
	if produk.IsForSale ~= true then
		return "Off Sale"
	end

	local harga = tonumber(produk.PriceInRobux) or 0
	if harga <= 0 then return "Free" end
	return "\u{E002} " .. tostring(harga)
end

function InfoAset.ambil(assetId)
	local id = tonumber(assetId)
	if not (id and id > 0) then return nil end

	local ada = cache[id]
	if ada then return ada end

	local ok, produk = pcall(function()
		return MarketplaceService:GetProductInfo(id, Enum.InfoType.Asset)
	end)

	-- 🎁 Banyak "item" di katalog sebenarnya BUNDLE (sepatu, paket animasi,
	--    pose). GetProductInfo dengan InfoType.Asset gagal untuk id seperti itu,
	--    sehingga namanya jatuh ke cadangan generik ("Paket Animasi <id>").
	--    Coba sekali lagi sebagai Bundle sebelum menyerah.
	if not (ok and type(produk) == "table" and type(produk.Name) == "string") then
		local okB, produkB = pcall(function()
			return MarketplaceService:GetProductInfo(id, Enum.InfoType.Bundle)
		end)
		if okB and type(produkB) == "table" and type(produkB.Name) == "string" then
			produk = produkB
			ok = true
		end
	end

	local hasil
	if ok and type(produk) == "table" then
		hasil = {
			id    = id,
			nama  = (type(produk.Name) == "string") and produk.Name or nil,
			tipe  = NAMA_TIPE[tonumber(produk.AssetTypeId) or 0] or "Aset",
			harga = labelHarga(produk),
			terjual = produk.IsForSale == true,
		}
	else
		-- Kegagalan API tidak boleh menggagalkan pemuatan panel; cukup
		-- catat bahwa namanya tidak diketahui.
		hasil = { id = id, nama = nil, tipe = "Aset", harga = nil, terjual = false }
	end

	if jumlahCache >= BATAS_CACHE then
		cache = {}
		jumlahCache = 0
	end
	cache[id] = hasil
	jumlahCache = jumlahCache + 1

	return hasil
end

-- Nama asli, atau cadangan bila API tidak menjawab
function InfoAset.nama(assetId, cadangan)
	local info = InfoAset.ambil(assetId)
	if info and info.nama then return info.nama end
	return cadangan
end

-- Paket field siap tempel untuk dataItem panel
function InfoAset.lengkap(assetId, cadanganNama, cadanganTipe)
	local info = InfoAset.ambil(assetId)
	if not info then
		return { nama = cadanganNama, tipe = cadanganTipe or "Aset" }
	end
	return {
		nama        = info.nama or cadanganNama,
		tipe        = info.tipe or cadanganTipe or "Aset",
		harga       = info.harga,
		statusLabel = info.harga,
	}
end

InfoAset.labelHarga = labelHarga

return InfoAset
