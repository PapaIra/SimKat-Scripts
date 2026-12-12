-- =============================================================================
-- 📝 LOGGER — LOGGING BERLEVEL UNTUK KAMAR PAS V2
--    ModuleScript di ServerScriptService.Core
-- =============================================================================
--
--  TANGGUNG JAWAB
--    Satu-satunya jalur logging di V2. Semua modul lain memakai Logger,
--    TIDAK PERNAH print/warn langsung.
--
--  KEUNTUNGAN vs V1
--    - Level: debug/info/warn/error — bisa di-toggle
--    - Prefix modul: "[BodyService] ..." otomatis
--    - Format konsisten
--    - Bisa dimatikan saat produksi (level = "warn")
--    - Bisa diredirect (mis. ke file / analytics) di masa depan
--
--  CARA PAKAI
--    local Logger = require(...Core.Logger)
--    Logger.init({ level = "debug", prefix = "[KamarPas]" })
--    Logger.info("BodyService", "Bundle", 123, "terpasang")
--    Logger.warn("AssetLoader", "Gagal memuat", 456)
--    Logger.error("Panel", "Crash:", err)
--
--  LEVEL
--    "debug"  → semua tampil (default di Studio)
--    "info"   → info + warn + error
--    "warn"   → warn + error saja (default produksi)
--    "error"  → error saja
--    "off"    → tidak ada output
--
--  API PUBLIK
--    Logger.init(config)
--    Logger.setLevel(level)
--    Logger.getLevel()
--    Logger.debug(modul, ...)
--    Logger.info(modul, ...)
--    Logger.warn(modul, ...)
--    Logger.error(modul, ...)
-- =============================================================================

local Logger = {}

-- =============================================================================
-- 🗃️ STATE PRIVATE
-- =============================================================================
local LEVEL_ANGKA = {
	debug = 1,
	info  = 2,
	warn  = 3,
	error = 4,
	off   = 5,
}

local state = {
	level    = "debug",          -- default: paling verbose
	prefix   = "[KamarPas]",     -- prefix global
	aktif    = true,             -- master switch
}

-- Statistik (berguna untuk debugging performa)
local stat = {
	debug = 0, info = 0, warn = 0, error = 0,
}

-- =============================================================================
-- 🔧 INTERNAL: Format pesan
-- =============================================================================
local function format(modul, level, ...)
	local jumlah = select("#", ...)
	local bagian = {}

	for i = 1, jumlah do
		local v = select(i, ...)
		local tipe = typeof(v)

		if tipe == "string" then
			table.insert(bagian, v)
		elseif tipe == "number" or tipe == "boolean" then
			table.insert(bagian, tostring(v))
		elseif tipe == "Instance" then
			table.insert(bagian, v:GetFullName())
		elseif tipe == "table" then
			-- Coba tampilkan sebagai string ringkas
			local sukses, teks = pcall(function()
				return "<table:" .. tostring(v) .. ">"
			end)
			table.insert(bagian, sukses and teks or "<table>")
		elseif tipe == "nil" then
			table.insert(bagian, "nil")
		else
			table.insert(bagian, "<" .. tipe .. ">")
		end
	end

	local pesan = table.concat(bagian, " ")
	local tagLevel = string.upper(level)

	return string.format("%s [%s] [%s] %s",
		state.prefix, tagLevel, tostring(modul), pesan)
end

-- =============================================================================
-- ⚙️ API: Konfigurasi
-- =============================================================================
function Logger.init(config)
	config = config or {}

	if config.level ~= nil then
		if LEVEL_ANGKA[config.level] then
			state.level = config.level
		else
			warn("[Logger] Level tidak dikenal:", config.level,
				"— memakai default 'debug'")
			state.level = "debug"
		end
	end

	if config.prefix ~= nil then
		state.prefix = tostring(config.prefix)
	end

	if config.aktif ~= nil then
		state.aktif = config.aktif == true
	end

	return true
end

function Logger.setLevel(level)
	if not LEVEL_ANGKA[level] then
		return false
	end
	state.level = level
	return true
end

function Logger.getLevel()
	return state.level
end

function Logger.setAktif(aktif)
	state.aktif = aktif == true
end

function Logger.getStatistik()
	return {
		debug = stat.debug,
		info  = stat.info,
		warn  = stat.warn,
		error = stat.error,
	}
end

function Logger.resetStatistik()
	stat.debug = 0
	stat.info  = 0
	stat.warn  = 0
	stat.error = 0
end

-- =============================================================================
-- 📝 INTERNAL: Cek level
-- =============================================================================
local function boleh(level)
	if not state.aktif then return false end
	local batas = LEVEL_ANGKA[state.level] or 1
	local ini   = LEVEL_ANGKA[level] or 1
	return ini >= batas
end

-- =============================================================================
-- 📝 API PUBLIK: Logging
-- =============================================================================
function Logger.debug(modul, ...)
	if not boleh("debug") then return end
	stat.debug = stat.debug + 1
	print(format(modul, "debug", ...))
end

function Logger.info(modul, ...)
	if not boleh("info") then return end
	stat.info = stat.info + 1
	print(format(modul, "info", ...))
end

function Logger.warn(modul, ...)
	if not boleh("warn") then return end
	stat.warn = stat.warn + 1
	warn(format(modul, "warn", ...))
end

function Logger.error(modul, ...)
	if not boleh("error") then return end
	stat.error = stat.error + 1

	-- Error selalu sertakan traceback kalau argumen terakhir Error object
	local jumlah = select("#", ...)
	local args = { ... }
	local terakhir = args[jumlah]

	if typeof(terakhir) == "string" and string.find(terakhir, "\n", 1, true) then
		-- Sudah ada traceback di string — tampilkan apa adanya
		warn(format(modul, "error", ...))
	else
		warn(format(modul, "error", ...))
		-- Traceback dari level pemanggil
		local trace = debug.traceback("", 2)
		if trace and trace ~= "" then
			warn(trace)
		end
	end
end

-- =============================================================================
-- 🏷️ PENANDA VERSI
-- =============================================================================
Logger.VERSI = "v2.0-sprint1"

return Logger