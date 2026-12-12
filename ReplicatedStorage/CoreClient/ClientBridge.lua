-- =============================================================================
-- 📡 CLIENT BRIDGE — ADAPTER REMOTEEVENT ↔ EVENTBUS CLIENT
--    ModuleScript di ReplicatedStorage.CoreClient
--
--    TANGGUNG JAWAB
--      Menjembatani RemoteEvent dari server ke EventBus client.
--      Modul client TIDAK PERNAH subscribe RemoteEvent langsung — semua
--      lewat EventBus.
--
--    CATATAN VARARG
--      Lua TIDAK mengizinkan `...` di dalam closure bersarang. Semua vararg
--      di-capture dengan table.pack() lalu dipakai dengan table.unpack().
-- =============================================================================

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ClientBridge = {}

-- =============================================================================
-- 🔗 DEPENDENSI
-- =============================================================================
local ClientLogger = nil
local EventBusClient = nil

-- =============================================================================
-- 🗃️ STATE PRIVATE
-- =============================================================================
local remoteTerdaftar = {}

-- =============================================================================
-- 📋 KONFIGURASI REMOTE
-- =============================================================================
local PETA_REMOTE_DARI_SERVER = {
	UpdatePanelItemAktif = "panel:pesan",
	RefreshCermin        = "mirror:refresh",
	ResetSelesai         = "reset:selesai",
	AnimasiTerapkan      = "animasi:terapkan",
}

-- =============================================================================
-- ⚙️ API: Inisialisasi
-- =============================================================================
function ClientBridge.init(deps)
	deps = deps or {}
	ClientLogger = deps.ClientLogger
	EventBusClient = deps.EventBusClient

	if ClientLogger then
		ClientLogger.info("ClientBridge", "Diinisialisasi")
	end
	return true
end

-- =============================================================================
-- 📡 API: Setup RemoteEvent Listeners
-- =============================================================================
function ClientBridge.setupRemoteEvents()
	local jumlah = 0

	for namaRemote, namaEventBus in pairs(PETA_REMOTE_DARI_SERVER) do
		local remote = ReplicatedStorage:FindFirstChild(namaRemote)
		if not remote then
			remote = ReplicatedStorage:WaitForChild(namaRemote, 5)
		end

		if remote and remote:IsA("RemoteEvent") then
			remote.OnClientEvent:Connect(function(paket1, paket2, paket3, paket4, paket5)
				-- Forward semua argumen sebagai payload.
				-- Pakai parameter eksplisit (bukan vararg) supaya aman
				-- di dalam closure dan bisa dibedakan jumlahnya.
				local jumlahArg = 0
				if paket1 ~= nil then jumlahArg = 1 end
				if paket2 ~= nil then jumlahArg = 2 end
				if paket3 ~= nil then jumlahArg = 3 end
				if paket4 ~= nil then jumlahArg = 4 end
				if paket5 ~= nil then jumlahArg = 5 end

				local payload
				if jumlahArg == 0 then
					payload = nil
				elseif jumlahArg == 1 then
					payload = paket1
				else
					payload = { paket1, paket2, paket3, paket4, paket5 }
					-- Buang trailing nil
					for i = 5, 1, -1 do
						if payload[i] == nil then
							table.remove(payload, i)
						else
							break
						end
					end
				end

				EventBusClient.emit(namaEventBus, payload)
			end)

			remoteTerdaftar[namaRemote] = {
				instance = remote,
				eventBus = namaEventBus,
			}

			jumlah = jumlah + 1

			if ClientLogger then
				ClientLogger.debug("ClientBridge",
					"RemoteEvent terdaftar:", namaRemote, "→", namaEventBus)
			end
		else
			if ClientLogger then
				ClientLogger.warn("ClientBridge",
					"RemoteEvent tidak ditemukan:", namaRemote)
			end
		end
	end

	if ClientLogger then
		ClientLogger.info("ClientBridge",
			"Setup selesai —", jumlah, "remote terdaftar")
	end

	return jumlah
end

-- =============================================================================
-- 📡 API: Kirim ke Server
--    Pakai table.pack + table.unpack supaya `...` bisa dipakai di closure.
-- =============================================================================
function ClientBridge.kirimServer(namaRemote, ...)
	local remote = ReplicatedStorage:FindFirstChild(namaRemote)
	if not (remote and remote:IsA("RemoteEvent")) then
		if ClientLogger then
			ClientLogger.warn("ClientBridge",
				"kirimServer: remote tidak ada:", namaRemote)
		end
		return false
	end

	-- ✅ Tangkap vararg ke tabel
	local args = table.pack(...)

	local sukses, err = pcall(function()
		remote:FireServer(table.unpack(args, 1, args.n))
	end)

	if not sukses then
		if ClientLogger then
			ClientLogger.error("ClientBridge",
				"kirimServer gagal:", namaRemote, "→", err)
		end
		return false
	end

	return true
end

-- =============================================================================
-- 🔍 API: Debug
-- =============================================================================
function ClientBridge.daftarRemote()
	local hasil = {}
	for nama, entri in pairs(remoteTerdaftar) do
		table.insert(hasil, {
			nama = nama,
			eventBus = entri.eventBus,
		})
	end
	table.sort(hasil, function(a, b) return a.nama < b.nama end)
	return hasil
end

ClientBridge.VERSI = "v2.0-sprint4a"

return ClientBridge