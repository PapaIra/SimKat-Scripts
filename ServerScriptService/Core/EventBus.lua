-- =============================================================================
-- 📡 EVENT BUS — PUB/SUB INTERNAL UNTUK KAMAR PAS V2
--    ModuleScript di ServerScriptService.Core
-- =============================================================================
--
--  TANGGUNG JAWAB
--    Satu-satunya jalur komunikasi antar-modul di V2. Modul A tidak
--    memanggil modul B langsung — A emit event, B listen event.
--
--  KEUNTUNGAN vs V1
--    - Decoupling: Logic tidak perlu tahu siapa yang listen
--    - Testable: event bisa di-mock
--    - Debuggable: semua komunikasi lewat satu jalur
--    - Scalable: tambah listener tanpa ubah emitter
--
--  CARA PAKAI
--    local EventBus = require(...Core.EventBus)
--    EventBus.init()
--
--    local koneksi = EventBus.on("item:added", function(payload)
--        print(payload.itemId)
--    end)
--
--    EventBus.emit("item:added", { itemId = 123 })
--    koneksi:Disconnect()  -- lepas listener
--
--  API PUBLIK
--    EventBus.init()
--    EventBus.on(event, callback)        → koneksi (bisa :Disconnect())
--    EventBus.once(event, callback)      → otomatis lepas setelah 1x
--    EventBus.emit(event, payload)
--    EventBus.off(event, callback)
--    EventBus.clear(event)               → hapus semua listener event
--    EventBus.clearAll()                 → hapus semua listener
--    EventBus.daftarEvent()              → daftar event yang ada listener
--    EventBus.jumlahListener(event)      → integer
--    EventBus.setDebug(aktif)            → log tiap emit
-- =============================================================================

local EventBus = {}

-- =============================================================================
-- 🔗 DEPENDENSI (di-inject lewat init)
-- =============================================================================
local Logger = nil

-- =============================================================================
-- 🗃️ STATE PRIVATE
-- =============================================================================
local listeners = {}   -- [event] = { { callback, koneksi } }
local debugAktif = false

-- =============================================================================
-- 🔌 KONEKSI
-- =============================================================================
local Koneksi = {}
Koneksi.__index = Koneksi

function Koneksi.new(event, callback, id)
	return setmetatable({
		event    = event,
		callback = callback,
		id       = id,
		aktif    = true,
	}, Koneksi)
end

function Koneksi:Disconnect()
	if not self.aktif then return end
	self.aktif = false
	EventBus.off(self.event, self.callback)
end

function Koneksi:isAktif()
	return self.aktif
end

-- =============================================================================
-- ⚙️ API: Inisialisasi
-- =============================================================================
function EventBus.init(deps)
	deps = deps or {}
	Logger = deps.Logger

	if Logger then
		Logger.info("EventBus", "Diinisialisasi")
	end
	return true
end

-- =============================================================================
-- 📡 API: Listener
-- =============================================================================
function EventBus.on(event, callback)
	if type(event) ~= "string" or event == "" then
		if Logger then
			Logger.warn("EventBus", "on() event tidak valid:", tostring(event))
		end
		return nil
	end

	if type(callback) ~= "function" then
		if Logger then
			Logger.warn("EventBus", "on() callback bukan function untuk:", event)
		end
		return nil
	end

	if not listeners[event] then
		listeners[event] = {}
	end

	local id = #listeners[event] + 1
	table.insert(listeners[event], {
		callback = callback,
		id       = id,
	})

	return Koneksi.new(event, callback, id)
end

function EventBus.once(event, callback)
	if type(callback) ~= "function" then
		return nil
	end

	local koneksi
	koneksi = EventBus.on(event, function(payload)
		-- Lepas lebih dulu supaya callback yang error tidak menggantung
		if koneksi then
			koneksi:Disconnect()
		end
		callback(payload)
	end)

	return koneksi
end

function EventBus.off(event, callback)
	local daftar = listeners[event]
	if not daftar then return false end

	for i = #daftar, 1, -1 do
		if daftar[i].callback == callback then
			table.remove(daftar, i)
			if #daftar == 0 then
				listeners[event] = nil
			end
			return true
		end
	end
	return false
end

-- =============================================================================
-- 📡 API: Emitter
-- =============================================================================
function EventBus.emit(event, payload)
	if type(event) ~= "string" then
		if Logger then
			Logger.warn("EventBus", "emit() event tidak valid:", tostring(event))
		end
		return 0
	end

	local daftar = listeners[event]
	if not daftar or #daftar == 0 then
		if debugAktif and Logger then
			Logger.debug("EventBus", "emit (tidak ada listener):", event)
		end
		return 0
	end

	if debugAktif and Logger then
		Logger.debug("EventBus", "emit:", event, "→", #daftar, "listener")
	end

	-- Salin daftar: callback bisa memodifikasi listeners selama iterasi
	local salinan = table.clone(daftar)
	local berhasil = 0

	for _, entri in ipairs(salinan) do
		-- Callback bisa di-disconnect dari dalam
		local masihAda = false
		for _, e in ipairs(listeners[event] or {}) do
			if e.callback == entri.callback then
				masihAda = true
				break
			end
		end
		if not masihAda then
			continue
		end

		local sukses, err = pcall(entri.callback, payload)
		if sukses then
			berhasil = berhasil + 1
		else
			if Logger then
				Logger.error("EventBus",
					"Callback error pada event '" .. event .. "':", err)
			else
				warn("[EventBus] Callback error pada event '" .. event .. "':",
					tostring(err))
			end
		end
	end

	return berhasil
end

-- =============================================================================
-- 🧹 API: Pembersihan
-- =============================================================================
function EventBus.clear(event)
	if listeners[event] then
		listeners[event] = nil
		return true
	end
	return false
end

function EventBus.clearAll()
	listeners = {}
	return true
end

-- =============================================================================
-- 🔍 API: Query
-- =============================================================================
function EventBus.daftarEvent()
	local hasil = {}
	for event in pairs(listeners) do
		table.insert(hasil, event)
	end
	table.sort(hasil)
	return hasil
end

function EventBus.jumlahListener(event)
	local daftar = listeners[event]
	return daftar and #daftar or 0
end

function EventBus.setDebug(aktif)
	debugAktif = aktif == true
end

-- =============================================================================
-- 🏷️ PENANDA VERSI
-- =============================================================================
EventBus.VERSI = "v2.0-sprint1"

return EventBus

