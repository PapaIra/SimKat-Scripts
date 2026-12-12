-- =============================================================================
-- 📡 EVENT BUS CLIENT — PUB/SUB INTERNAL UNTUK CLIENT V2
--    ModuleScript di ReplicatedStorage.CoreClient
--
--    Port dari Core/EventBus.lua (server), API IDENTIK.
--    Dipakai untuk komunikasi antar-modul client (ClientState ↔ Panel UI).
-- =============================================================================

local EventBusClient = {}

local ClientLogger = nil

-- =============================================================================
-- 🗃️ STATE PRIVATE
-- =============================================================================
local listeners = {}
local debugAktif = false

-- =============================================================================
-- 🔌 KONEKSI
-- =============================================================================
local Koneksi = {}
Koneksi.__index = Koneksi

function Koneksi.new(event, callback, id)
	return setmetatable({
		event = event,
		callback = callback,
		id = id,
		aktif = true,
	}, Koneksi)
end

function Koneksi:Disconnect()
	if not self.aktif then return end
	self.aktif = false
	EventBusClient.off(self.event, self.callback)
end

function Koneksi:isAktif()
	return self.aktif
end

-- =============================================================================
-- ⚙️ API: Inisialisasi
-- =============================================================================
function EventBusClient.init(deps)
	deps = deps or {}
	ClientLogger = deps.ClientLogger

	if ClientLogger then
		ClientLogger.info("EventBusClient", "Diinisialisasi")
	end
	return true
end

-- =============================================================================
-- 📡 API: Listener
-- =============================================================================
function EventBusClient.on(event, callback)
	if type(event) ~= "string" or event == "" then
		if ClientLogger then
			ClientLogger.warn("EventBusClient", "on() event tidak valid:", tostring(event))
		end
		return nil
	end
	if type(callback) ~= "function" then
		if ClientLogger then
			ClientLogger.warn("EventBusClient", "on() callback bukan function untuk:", event)
		end
		return nil
	end

	if not listeners[event] then
		listeners[event] = {}
	end

	local id = #listeners[event] + 1
	table.insert(listeners[event], { callback = callback, id = id })

	return Koneksi.new(event, callback, id)
end

function EventBusClient.once(event, callback)
	if type(callback) ~= "function" then return nil end

	local koneksi
	koneksi = EventBusClient.on(event, function(payload)
		if koneksi then koneksi:Disconnect() end
		callback(payload)
	end)
	return koneksi
end

function EventBusClient.off(event, callback)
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
function EventBusClient.emit(event, payload)
	if type(event) ~= "string" then
		if ClientLogger then
			ClientLogger.warn("EventBusClient", "emit() event tidak valid:", tostring(event))
		end
		return 0
	end

	local daftar = listeners[event]
	if not daftar or #daftar == 0 then
		if debugAktif and ClientLogger then
			ClientLogger.debug("EventBusClient", "emit (tidak ada listener):", event)
		end
		return 0
	end

	if debugAktif and ClientLogger then
		ClientLogger.debug("EventBusClient", "emit:", event, "→", #daftar, "listener")
	end

	local salinan = table.clone(daftar)
	local berhasil = 0

	for _, entri in ipairs(salinan) do
		-- Cek masih terdaftar (callback bisa di-disconnect dari dalam)
		local masihAda = false
		for _, e in ipairs(listeners[event] or {}) do
			if e.callback == entri.callback then
				masihAda = true
				break
			end
		end
		if not masihAda then continue end

		local sukses, err = pcall(entri.callback, payload)
		if sukses then
			berhasil = berhasil + 1
		elseif ClientLogger then
			ClientLogger.error("EventBusClient",
				"Callback error pada event '" .. event .. "':", err)
		end
	end

	return berhasil
end

-- =============================================================================
-- 🧹 API: Pembersihan
-- =============================================================================
function EventBusClient.clear(event)
	if listeners[event] then
		listeners[event] = nil
		return true
	end
	return false
end

function EventBusClient.clearAll()
	listeners = {}
	return true
end

function EventBusClient.daftarEvent()
	local hasil = {}
	for event in pairs(listeners) do table.insert(hasil, event) end
	table.sort(hasil)
	return hasil
end

function EventBusClient.jumlahListener(event)
	local daftar = listeners[event]
	return daftar and #daftar or 0
end

function EventBusClient.setDebug(aktif)
	debugAktif = aktif == true
end

EventBusClient.VERSI = "v2.0-sprint4a"

return EventBusClient
