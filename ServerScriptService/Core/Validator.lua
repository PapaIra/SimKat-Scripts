-- =============================================================================
-- ✅ VALIDATOR — VALIDASI PAYLOAD DARI CLIENT UNTUK KAMAR PAS V2
--    ModuleScript di ServerScriptService.Core
-- =============================================================================
--
--  TANGGUNG JAWAB
--    Memvalidasi payload yang masuk dari RemoteEvent SEBELUM diproses
--    lebih jauh. Mencegah client nakal mengirim data aneh.
--
--  KEUNTUNGAN vs V1
--    - V1 tidak punya validasi — client bisa kirim payload apa pun
--    - V2 memvalidasi tipe, panjang, isi
--    - Return (ok, err) supaya pemanggil bisa handle
--
--  CARA PAKAI
--    local Validator = require(...Core.Validator)
--    Validator.init({ Logger = Logger })
--
--    local ok, err = Validator.payloadPasang(aksi, assetId, kategori, dataItem)
--    if not ok then
--        Logger.warn("Dispatcher", "Payload tidak valid:", err)
--        return
--    end
--
--  API PUBLIK
--    Validator.init(deps)
--    Validator.payload(aksi, assetId, kategori, dataItem)
--    Validator.payloadPasang(assetId, kategori, dataItem)
--    Validator.payloadLepas(assetId, kategori, dataItem)
--    Validator.payloadReset(dataItem)
--    Validator.aksi(aksi)                 → boolean
--    Validator.assetId(assetId)           → boolean
--    Validator.kategori(kategori)         → boolean
-- =============================================================================

local Validator = {}

-- =============================================================================
-- 🔗 DEPENDENSI
-- =============================================================================
local Logger = nil

-- =============================================================================
-- 📋 KONSTANTA
-- =============================================================================
local AKSI_VALID = {
	["Pasang"] = true,
	["Lepas"]  = true,
	["Reset"]  = true,
}

local KATEGORI_VALID = {
	["Kotak_Clothing"]    = true,
	["Kotak_Hair"]        = true,
	["Kotak_Faces"]       = true,
	["Kotak_Accessories"] = true,
	["Kotak_All_Items"]   = true,
	["Kotak_Animations"]  = true,
	["Kotak_Body"]        = true,
	["Body"]              = true,
	["Bawaan"]            = true,
}

local BATAS_PANJANG_KATEGORI = 50
local BATAS_PANJANG_STRING   = 500

-- =============================================================================
-- ⚙️ API: Inisialisasi
-- =============================================================================
function Validator.init(deps)
	deps = deps or {}
	Logger = deps.Logger

	if Logger then
		Logger.info("Validator", "Diinisialisasi")
	end
	return true
end

-- =============================================================================
-- 🔍 API: Cek Primitif
-- =============================================================================
function Validator.aksi(aksi)
	if type(aksi) ~= "string" then
		return false, "aksi bukan string"
	end
	if not AKSI_VALID[aksi] then
		return false, "aksi tidak dikenal: " .. aksi
	end
	return true
end

function Validator.assetId(assetId)
	if assetId == nil then
		return false, "assetId nil"
	end

	local tipe = type(assetId)
	if tipe ~= "number" and tipe ~= "string" then
		return false, "assetId bukan number/string"
	end

	if tipe == "number" then
		if assetId <= 0 or assetId ~= assetId then  -- cek NaN
			return false, "assetId angka tidak valid: " .. tostring(assetId)
		end
	else
		if assetId == "" then
			return false, "assetId string kosong"
		end
		if #assetId > BATAS_PANJANG_STRING then
			return false, "assetId terlalu panjang"
		end
	end

	return true
end

function Validator.kategori(kategori)
	if type(kategori) ~= "string" then
		return false, "kategori bukan string"
	end
	if kategori == "" then
		return false, "kategori kosong"
	end
	if #kategori > BATAS_PANJANG_KATEGORI then
		return false, "kategori terlalu panjang"
	end
	if not KATEGORI_VALID[kategori] then
		-- Kategori tidak dikenal: izinkan tapi beri catatan
		-- (server yang memutuskan valid atau tidak lewat registry)
		return true, "kategori tidak terdaftar di daftar putih"
	end
	return true
end

function Validator.dataItem(dataItem)
	if dataItem == nil then
		return true  -- opsional
	end
	if type(dataItem) ~= "table" then
		return false, "dataItem bukan table"
	end

	-- Cek field string yang rawan (batasi panjang)
	local fieldString = { "nama", "gambar", "tipe", "sumber", "slot",
		"slotKunci", "accessoryType", "propertiDesc" }
	for _, field in ipairs(fieldString) do
		local v = dataItem[field]
		if v ~= nil then
			if type(v) ~= "string" then
				return false, "dataItem." .. field .. " bukan string"
			end
			if #v > BATAS_PANJANG_STRING then
				return false, "dataItem." .. field .. " terlalu panjang"
			end
		end
	end

	return true
end

-- =============================================================================
-- 🔍 API: Cek Payload Lengkap
-- =============================================================================
function Validator.payload(aksi, assetId, kategori, dataItem)
	local ok, err

	ok, err = Validator.aksi(aksi)
	if not ok then return false, err end

	-- Reset tidak butuh assetId
	if aksi ~= "Reset" then
		ok, err = Validator.assetId(assetId)
		if not ok then return false, err end
	end

	ok, err = Validator.kategori(kategori)
	if not ok then return false, err end

	ok, err = Validator.dataItem(dataItem)
	if not ok then return false, err end

	return true
end

function Validator.payloadPasang(assetId, kategori, dataItem)
	local ok, err

	ok, err = Validator.assetId(assetId)
	if not ok then return false, err end

	ok, err = Validator.kategori(kategori)
	if not ok then return false, err end

	ok, err = Validator.dataItem(dataItem)
	if not ok then return false, err end

	return true
end

function Validator.payloadLepas(assetId, kategori, dataItem)
	-- Sama dengan pasang
	return Validator.payloadPasang(assetId, kategori, dataItem)
end

function Validator.payloadReset(dataItem)
	if dataItem ~= nil then
		local ok, err = Validator.dataItem(dataItem)
		if not ok then return false, err end
	end
	return true
end

-- =============================================================================
-- 🏷️ PENANDA VERSI
-- =============================================================================
Validator.VERSI = "v2.0-sprint1"

return Validator
