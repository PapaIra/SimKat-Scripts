-- =============================================================================
-- 🚀 BOOTSTRAP CLIENT — ENTRY POINT CLIENT V2
--    LocalScript di StarterPlayer.StarterPlayerScripts
--
--    Menginisialisasi seluruh modul CLIENT V2:
--      1. ClientLogger       (logging)
--      2. EventBusClient     (pub/sub)
--      3. ClientBridge       (adapter RemoteEvent ↔ EventBus)
--      4. KatalogState       (state container — port dari r19)
--      5. ItemDetector       (deteksi item — port dari r19)
-- =============================================================================

local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- =============================================================================
-- 📁 REFERENSI FOLDER
-- =============================================================================
local coreFolder = ReplicatedStorage:WaitForChild("CoreClient", 10)
if not coreFolder then
	warn("[BootstrapClient] Folder CoreClient/ tidak ditemukan")
	return
end

-- =============================================================================
-- 📦 REQUIRE SEMUA MODUL CLIENT
-- =============================================================================
local function ambilModul(folder, nama)
	local modul = folder:FindFirstChild(nama)
	if not modul then
		warn("[BootstrapClient] ModuleScript tidak ditemukan:", nama)
		return nil
	end
	local sukses, hasil = pcall(require, modul)
	if not sukses then
		warn("[BootstrapClient] Gagal require " .. nama .. ":", hasil)
		return nil
	end
	return hasil
end

local ClientLogger   = ambilModul(coreFolder, "ClientLogger")
local EventBusClient = ambilModul(coreFolder, "EventBusClient")
local ClientBridge   = ambilModul(coreFolder, "ClientBridge")

if not (ClientLogger and EventBusClient and ClientBridge) then
	warn("[BootstrapClient] Satu atau lebih modul CoreClient gagal dimuat")
	return
end

-- KatalogState + ItemDetector ada di root ReplicatedStorage
local KatalogState = ambilModul(ReplicatedStorage, "KatalogState")
local ItemDetector = ambilModul(ReplicatedStorage, "ItemDetector")

if not (KatalogState and ItemDetector) then
	warn("[BootstrapClient] KatalogState atau ItemDetector gagal dimuat")
	return
end

-- =============================================================================
-- 1️⃣ INIT CLIENTLOGGER
-- =============================================================================
ClientLogger.init({ level = "debug", prefix = "[KamarPas-C]" })

-- =============================================================================
-- 2️⃣ INIT EVENTBUSCLIENT
-- =============================================================================
EventBusClient.init({ ClientLogger = ClientLogger })

-- =============================================================================
-- 3️⃣ INIT CLIENTBRIDGE
-- =============================================================================
ClientBridge.init({
	ClientLogger   = ClientLogger,
	EventBusClient = EventBusClient,
})

-- =============================================================================
-- 4️⃣ INIT KATALOGSTATE
-- =============================================================================
KatalogState.init({ ClientLogger = ClientLogger })

-- =============================================================================
-- 5️⃣ INIT ITEMDETECTOR
-- =============================================================================
ItemDetector.init({ ClientLogger = ClientLogger })

-- =============================================================================
-- 6️⃣ SETUP REMOTE EVENT LISTENERS
--    Sekali saja — semua RemoteEvent dari server akan emit ke EventBusClient.
-- =============================================================================
local jumlahRemote = ClientBridge.setupRemoteEvents()

-- =============================================================================
-- 🎨 BANNER
-- =============================================================================
local daftar = {
	{ nama = "ClientLogger",   versi = ClientLogger.VERSI },
	{ nama = "EventBusClient", versi = EventBusClient.VERSI },
	{ nama = "ClientBridge",   versi = ClientBridge.VERSI },
	{ nama = "KatalogState",   versi = KatalogState.VERSI },
	{ nama = "ItemDetector",   versi = ItemDetector.VERSI },
}

ClientLogger.info("BootstrapClient", "═══════════════════════════════════════════════")
ClientLogger.info("BootstrapClient", "🚀 KAMAR PAS V2 — CLIENT LAYER AKTIF")
ClientLogger.info("BootstrapClient", "═══════════════════════════════════════════════")
ClientLogger.info("BootstrapClient", "Modul client:", #daftar)
ClientLogger.info("BootstrapClient", "RemoteEvent terdaftar:", jumlahRemote)
ClientLogger.info("BootstrapClient", "")

for _, entri in ipairs(daftar) do
	ClientLogger.info("BootstrapClient",
		string.format("  • %-16s %s", entri.nama, entri.versi))
end

ClientLogger.info("BootstrapClient", "═══════════════════════════════════════════════")
ClientLogger.info("BootstrapClient", "Bootstrap client selesai.")