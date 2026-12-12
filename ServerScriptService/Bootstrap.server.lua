-- =============================================================================
-- 🚀 BOOTSTRAP — ENTRY POINT KAMAR PAS V2
--    Script di ServerScriptService
--    Versi: Sprint 3A (FIXED — struktur bersih)
-- =============================================================================
--
--  TANGGUNG JAWAB
--    Menginisialisasi seluruh sistem V2 dengan urutan yang benar.
--    Ini satu-satunya Script yang require modul di folder Core/ dan Services/.
--
--  ALUR (URUTAN WAJIB)
--    1. Require semua modul Core (Sprint 1, 2A, 2B)
--    2. Require modul Services + buat instance (Sprint 3A)
--    3. CoreRegistry.init() — self-bootstrap Logger
--    4. CoreRegistry.register(...) untuk semua modul
--    5. CoreRegistry.startAll() — panggil init() tiap modul secara urut
--    6. Cetak banner
--
--  ⚠️ JANGAN taruh banner di tengah blok register. Semua require dulu,
--     lalu register, lalu startAll, BARU banner di paling bawah.
-- =============================================================================

local ServerScriptService = game:GetService("ServerScriptService")

-- =============================================================================
-- 📁 REFERENSI FOLDER
-- =============================================================================
local coreFolder = ServerScriptService:WaitForChild("Core", 10)
if not coreFolder then
	warn("[Bootstrap] Folder Core/ TIDAK DITEMUKAN di ServerScriptService")
	return
end

local servicesFolder = ServerScriptService:WaitForChild("Services", 10)
if not servicesFolder then
	warn("[Bootstrap] Folder Services/ TIDAK DITEMUKAN di ServerScriptService")
	return
end

-- =============================================================================
-- 📦 HELPER: AMBIL MODUL DARI FOLDER
-- =============================================================================
local function ambilModul(folder, nama)
	local modul = folder:FindFirstChild(nama)
	if not modul then
		warn("[Bootstrap] ModuleScript tidak ditemukan:", nama)
		return nil
	end
	local sukses, hasil = pcall(require, modul)
	if not sukses then
		warn("[Bootstrap] Gagal require " .. nama .. ":", hasil)
		return nil
	end
	return hasil
end

-- =============================================================================
-- 1️⃣ REQUIRE SEMUA MODUL CORE
-- =============================================================================

-- Tier 0 — Sprint 1
local Logger           = ambilModul(coreFolder, "Logger")
local EventBus         = ambilModul(coreFolder, "EventBus")
local PlayerStateStore = ambilModul(coreFolder, "PlayerStateStore")
local Validator        = ambilModul(coreFolder, "Validator")
local CoreRegistry     = ambilModul(coreFolder, "CoreRegistry")

if not (Logger and EventBus and PlayerStateStore and Validator and CoreRegistry) then
	warn("[Bootstrap] Satu atau lebih modul Sprint 1 gagal dimuat — bootstrap dihentikan")
	return
end

-- Tier 2 — Sprint 2A
local SlotResolver     = ambilModul(coreFolder, "SlotResolver")
local AssetLoader      = ambilModul(coreFolder, "AssetLoader")
local BaselineManager  = ambilModul(coreFolder, "BaselineManager")
local PanelBridge      = ambilModul(coreFolder, "PanelBridge")

if not (SlotResolver and AssetLoader and BaselineManager and PanelBridge) then
	warn("[Bootstrap] Satu atau lebih modul Sprint 2A gagal dimuat")
	return
end

-- Tier 3 — Sprint 2B
local PhysicalInstaller  = ambilModul(coreFolder, "PhysicalInstaller")
local DescriptionManager = ambilModul(coreFolder, "DescriptionManager")
local BawaanRemover      = ambilModul(coreFolder, "BawaanRemover")

-- 🆕 Rekaman karakter terakhir (DataStore). Tidak masuk penjaga wajib di atas:
--    kalau modul ini gagal dimuat, sistem lain tetap boleh jalan.
local AvatarTerakhir     = ambilModul(coreFolder, "AvatarTerakhir")

if not (PhysicalInstaller and DescriptionManager and BawaanRemover) then
	warn("[Bootstrap] Satu atau lebih modul Sprint 2B gagal dimuat")
	return
end

-- =============================================================================
-- 2️⃣ REQUIRE SEMUA MODUL SERVICES (Sprint 3A)
-- =============================================================================
local ServiceBase        = ambilModul(servicesFolder, "ServiceBase")
local BodyService        = ambilModul(servicesFolder, "BodyService")
local ClothingService    = ambilModul(servicesFolder, "ClothingService")
local FacesService       = ambilModul(servicesFolder, "FacesService")
local HairService        = ambilModul(servicesFolder, "HairService")
local AccessoriesService = ambilModul(servicesFolder, "AccessoriesService")
local AnimationsService  = ambilModul(servicesFolder, "AnimationsService")
local FeaturedService    = ambilModul(servicesFolder, "FeaturedService")

local serviceAktif = {
	ServiceBase        = ServiceBase,
	BodyService        = BodyService,
	ClothingService    = ClothingService,
	FacesService       = FacesService,
	HairService        = HairService,
	AccessoriesService = AccessoriesService,
}

for nama, modul in pairs(serviceAktif) do
	if not modul then
		warn("[Bootstrap] Service gagal dimuat:", nama)
	end
end

-- =============================================================================
-- 3️⃣ INIT COREREGISTRY (self-bootstrap Logger di dalamnya)
-- =============================================================================
CoreRegistry.init()

-- =============================================================================
-- 4️⃣ REGISTER SEMUA MODUL + DEPENDENSI
-- =============================================================================

-- ─── Tier 0 (Sprint 1) ─────────────────────────────────────────────────────
CoreRegistry.register("Logger", Logger, {})

-- ─── Tier 1 (Sprint 1) ─────────────────────────────────────────────────────
CoreRegistry.register("EventBus",         EventBus,         { "Logger" })
CoreRegistry.register("PlayerStateStore", PlayerStateStore, { "Logger", "EventBus" })
CoreRegistry.register("Validator",        Validator,        { "Logger" })

-- ─── Tier 2 (Sprint 2A) ────────────────────────────────────────────────────
CoreRegistry.register("SlotResolver",    SlotResolver,    {})
CoreRegistry.register("AssetLoader",     AssetLoader,     { "Logger" })
CoreRegistry.register("BaselineManager", BaselineManager, { "Logger", "EventBus", "PlayerStateStore" })
CoreRegistry.register("PanelBridge",     PanelBridge,     { "Logger", "EventBus" })

-- ─── Tier 3 (Sprint 2B) ────────────────────────────────────────────────────
CoreRegistry.register("PhysicalInstaller", PhysicalInstaller, {
	"Logger", "EventBus", "PlayerStateStore", "SlotResolver", "AssetLoader", "BaselineManager"
})

CoreRegistry.register("DescriptionManager", DescriptionManager, {
	"Logger", "EventBus", "PlayerStateStore", "SlotResolver",
	"BaselineManager", "PhysicalInstaller"
})

CoreRegistry.register("BawaanRemover", BawaanRemover, {
	"Logger", "EventBus", "PlayerStateStore", "SlotResolver",
	"BaselineManager", "DescriptionManager", "PhysicalInstaller"
})

-- ─── Tier 3b — Rekaman Karakter Terakhir ────────────────────────────────
-- Didaftarkan SETELAH BaselineManager, supaya init() BaselineManager sudah
-- selesai saat modul ini memasang hook CharacterAdded — urutan hook inilah yang
-- menentukan siapa yang mencatat baseline lebih dulu.
if AvatarTerakhir then
	CoreRegistry.register("AvatarTerakhir", AvatarTerakhir, {
		"Logger", "EventBus", "PlayerStateStore", "BaselineManager"
	})
else
	warn("[Bootstrap] AvatarTerakhir tidak dimuat — rekaman karakter terakhir TIDAK aktif")
end

-- ─── Tier 4 (Sprint 3A + 3B — Services) ────────────────────────────────────

-- Deps umum untuk semua service
local depsService = {
	Logger             = Logger,
	EventBus           = EventBus,
	PlayerStateStore   = PlayerStateStore,
	Validator          = Validator,
	CoreRegistry       = CoreRegistry,
	SlotResolver       = SlotResolver,
	AssetLoader        = AssetLoader,
	BaselineManager    = BaselineManager,
	PanelBridge        = PanelBridge,
	PhysicalInstaller  = PhysicalInstaller,
	DescriptionManager = DescriptionManager,
	BawaanRemover      = BawaanRemover,
}

local BodyServiceInstance        = nil
local ClothingServiceInstance    = nil
local FacesServiceInstance       = nil
local HairServiceInstance        = nil
local AccessoriesServiceInstance = nil

if BodyService then
	BodyServiceInstance = BodyService.new(depsService)
	CoreRegistry.register("BodyService", BodyServiceInstance, {})
end

if ClothingService then
	ClothingServiceInstance = ClothingService.new(depsService)
	CoreRegistry.register("ClothingService", ClothingServiceInstance, {})
end

if FacesService then
	FacesServiceInstance = FacesService.new(depsService)
	CoreRegistry.register("FacesService", FacesServiceInstance, {})
end

if HairService then
	HairServiceInstance = HairService.new(depsService)
	CoreRegistry.register("HairService", HairServiceInstance, {})
end

if AccessoriesService then
	AccessoriesServiceInstance = AccessoriesService.new(depsService)
	CoreRegistry.register("AccessoriesService", AccessoriesServiceInstance, {})
end

local AnimationsServiceInstance = nil
local FeaturedServiceInstance   = nil

if AnimationsService then
	AnimationsServiceInstance = AnimationsService.new(depsService)
	CoreRegistry.register("AnimationsService", AnimationsServiceInstance, {})
end

if FeaturedService then
	FeaturedServiceInstance = FeaturedService.new(depsService)
	CoreRegistry.register("FeaturedService", FeaturedServiceInstance, {})
end

-- =============================================================================
-- 5️⃣ START ALL — panggil init() tiap modul secara urut
-- =============================================================================
local sukses, berhasil, gagal = CoreRegistry.startAll()

-- =============================================================================
-- 6️⃣ BANNER V2 (DI PALING BAWAH — setelah semua register & startAll)
-- =============================================================================
local SPRINT_AKTIF = "3C"
local daftarInited = CoreRegistry.daftarModulInited()

Logger.info("Bootstrap", "═══════════════════════════════════════════════")
Logger.info("Bootstrap", "🚀 KAMAR PAS V2 — SPRINT " .. SPRINT_AKTIF .. " AKTIF")
Logger.info("Bootstrap", "═══════════════════════════════════════════════")
Logger.info("Bootstrap", "Modul aktif:", #daftarInited,
	"(" .. table.concat(daftarInited, ", ") .. ")")
Logger.info("Bootstrap", "")

-- Sprint 1
Logger.info("Bootstrap", "📦 SPRINT 1 — Core Foundation")
Logger.info("Bootstrap", "  • Logger            " .. tostring(Logger.VERSI))
Logger.info("Bootstrap", "  • EventBus          " .. tostring(EventBus.VERSI))
Logger.info("Bootstrap", "  • PlayerStateStore  " .. tostring(PlayerStateStore.VERSI))
Logger.info("Bootstrap", "  • Validator         " .. tostring(Validator.VERSI))
Logger.info("Bootstrap", "  • CoreRegistry      " .. tostring(CoreRegistry.VERSI))
Logger.info("Bootstrap", "")

-- Sprint 2A
Logger.info("Bootstrap", "📦 SPRINT 2A — Infrastructure Dasar")
Logger.info("Bootstrap", "  • SlotResolver      " .. tostring(SlotResolver.VERSI))
Logger.info("Bootstrap", "  • AssetLoader       " .. tostring(AssetLoader.VERSI))
Logger.info("Bootstrap", "  • BaselineManager   " .. tostring(BaselineManager.VERSI))
Logger.info("Bootstrap", "  • PanelBridge       " .. tostring(PanelBridge.VERSI))
Logger.info("Bootstrap", "")

-- Sprint 2B
Logger.info("Bootstrap", "📦 SPRINT 2B — Infrastructure Berat")
Logger.info("Bootstrap", "  • PhysicalInstaller  " .. tostring(PhysicalInstaller.VERSI))
Logger.info("Bootstrap", "  • DescriptionManager " .. tostring(DescriptionManager.VERSI))
Logger.info("Bootstrap", "  • BawaanRemover      " .. tostring(BawaanRemover.VERSI))
Logger.info("Bootstrap", "")

-- Sprint 3A
Logger.info("Bootstrap", "📦 SPRINT 3A — Service Layer (Awal)")
if BodyService then
	Logger.info("Bootstrap", "  • BodyService        " .. tostring(BodyService.VERSI))
else
	Logger.info("Bootstrap", "  • BodyService        (TIDAK AKTIF)")
end

-- Sprint 3B
Logger.info("Bootstrap", "📦 SPRINT 3B — Service Layer (Sederhana)")
if ClothingService then
	Logger.info("Bootstrap", "  • ClothingService    " .. tostring(ClothingService.VERSI))
else
	Logger.info("Bootstrap", "  • ClothingService    (TIDAK AKTIF)")
end
if FacesService then
	Logger.info("Bootstrap", "  • FacesService       " .. tostring(FacesService.VERSI))
else
	Logger.info("Bootstrap", "  • FacesService       (TIDAK AKTIF)")
end
if HairService then
	Logger.info("Bootstrap", "  • HairService        " .. tostring(HairService.VERSI))
else
	Logger.info("Bootstrap", "  • HairService        (TIDAK AKTIF)")
end
if AccessoriesService then
	Logger.info("Bootstrap", "  • AccessoriesService " .. tostring(AccessoriesService.VERSI))
else
	Logger.info("Bootstrap", "  • AccessoriesService (TIDAK AKTIF)")
end

-- Sprint 3C
Logger.info("Bootstrap", "📦 SPRINT 3C — Service Layer (Kompleks)")
if AnimationsService then
	Logger.info("Bootstrap", "  • AnimationsService  " .. tostring(AnimationsService.VERSI))
else
	Logger.info("Bootstrap", "  • AnimationsService  (TIDAK AKTIF)")
end
if FeaturedService then
	Logger.info("Bootstrap", "  • FeaturedService    " .. tostring(FeaturedService.VERSI))
else
	Logger.info("Bootstrap", "  • FeaturedService    (TIDAK AKTIF)")
end

Logger.info("Bootstrap", "═══════════════════════════════════════════════")

if not sukses then
	Logger.warn("Bootstrap", "Ada", gagal, "modul yang gagal init — cek log di atas")
else
	Logger.info("Bootstrap", "Semua modul init berhasil.")
end

Logger.info("Bootstrap", "Bootstrap selesai.")