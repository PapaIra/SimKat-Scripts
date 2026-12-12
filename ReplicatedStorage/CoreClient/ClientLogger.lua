-- =============================================================================
-- 📝 CLIENT LOGGER — LOGGING BERLEVEL UNTUK CLIENT V2
--    ModuleScript di ReplicatedStorage.CoreClient
--
--    Port dari Core/Logger.lua (server) dengan penyesuaian:
--      • Prefix default: "[KamarPas-C]"
--      • API IDENTIK dengan server Logger
-- =============================================================================

local ClientLogger = {}

local LEVEL_ANGKA = {
	debug = 1, info = 2, warn = 3, error = 4, off = 5,
}

local state = {
	level  = "debug",
	prefix = "[KamarPas-C]",
	aktif  = true,
}

local stat = { debug = 0, info = 0, warn = 0, error = 0 }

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
			table.insert(bagian, "<table:" .. tostring(v) .. ">")
		elseif tipe == "nil" then
			table.insert(bagian, "nil")
		else
			table.insert(bagian, "<" .. tipe .. ">")
		end
	end

	local pesan = table.concat(bagian, " ")
	return string.format("%s [%s] [%s] %s",
		state.prefix, string.upper(level), tostring(modul), pesan)
end

-- =============================================================================
-- ⚙️ API: Konfigurasi
-- =============================================================================
function ClientLogger.init(config)
	config = config or {}
	if config.level and LEVEL_ANGKA[config.level] then
		state.level = config.level
	end
	if config.prefix ~= nil then
		state.prefix = tostring(config.prefix)
	end
	if config.aktif ~= nil then
		state.aktif = config.aktif == true
	end
	return true
end

function ClientLogger.setLevel(level)
	if not LEVEL_ANGKA[level] then return false end
	state.level = level
	return true
end

function ClientLogger.getLevel() return state.level end
function ClientLogger.setAktif(aktif) state.aktif = aktif == true end

function ClientLogger.getStatistik()
	return { debug = stat.debug, info = stat.info, warn = stat.warn, error = stat.error }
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
-- 📝 API PUBLIK
-- =============================================================================
function ClientLogger.debug(modul, ...)
	if not boleh("debug") then return end
	stat.debug = stat.debug + 1
	print(format(modul, "debug", ...))
end

function ClientLogger.info(modul, ...)
	if not boleh("info") then return end
	stat.info = stat.info + 1
	print(format(modul, "info", ...))
end

function ClientLogger.warn(modul, ...)
	if not boleh("warn") then return end
	stat.warn = stat.warn + 1
	warn(format(modul, "warn", ...))
end

function ClientLogger.error(modul, ...)
	if not boleh("error") then return end
	stat.error = stat.error + 1
	warn(format(modul, "error", ...))
end

ClientLogger.VERSI = "v2.0-sprint4a"

return ClientLogger