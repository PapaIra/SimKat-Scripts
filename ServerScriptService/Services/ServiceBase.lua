-- =============================================================================
-- 🧬 SERVICE BASE — ABSTRACT CLASS UNTUK SEMUA SERVICE KAMAR PAS V2
--    ModuleScript di ServerScriptService.Services
-- =============================================================================
--
--  TANGGUNG JAWAB
--    Mendefinisikan interface + helper umum untuk semua Service kategori.
--    Setiap Service (BodyService, ClothingService, ...) mewarisi class ini.
--
--  KEUNTUNGAN
--    - Interface seragam: semua Service punya apply() + remove()
--    - Helper logging & error handling terpusat
--    - Akses deps terstruktur (self.deps.X)
--    - Bisa di-mock untuk test
--
--  CARA PAKAI
--    local ServiceBase = require(...Services.ServiceBase)
--
--    local BodyService = setmetatable({}, { __index = ServiceBase })
--    BodyService.__index = BodyService
--
--    function BodyService.new(deps)
--        local self = ServiceBase.new("BodyService", deps)
--        return setmetatable(self, BodyService)
--    end
--
--    function BodyService:init()
--        ServiceBase.init(self)   -- panggil parent dulu
--        -- init khusus BodyService
--    end
--
--    function BodyService:apply(pemain, karakter, assetId, dataItem)
--        -- implementasi
--    end
--
--    return BodyService
--
--  API PUBLIK
--    ServiceBase.new(nama, deps)
--    ServiceBase:init()
--    ServiceBase:apply(pemain, karakter, assetId, dataItem)   -- override
--    ServiceBase:remove(pemain, karakter, assetId, dataItem)  -- override
--    ServiceBase:query(pemain)                                -- override (opsional)
--    ServiceBase:getName()                                    -- → nama
--    ServiceBase:getDeps(nama)                                -- → dependensi | nil
--    ServiceBase:log(level, ...)                              -- → logging dengan prefix
--    ServiceBase:pcall(namaOperasi, fn, ...)                  -- → wrapped pcall
-- =============================================================================

local ServiceBase = {}
ServiceBase.__index = ServiceBase

-- =============================================================================
-- 🏗️ KONSTRUKTOR
-- =============================================================================
function ServiceBase.new(nama, deps)
	local self = setmetatable({}, ServiceBase)
	self.nama = nama or "ServiceTanpaNama"
	self.deps = deps or {}
	return self
end

-- =============================================================================
-- ⚙️ LIFECYCLE — override di subclass
-- =============================================================================

-- Dipanggil sekali oleh CoreRegistry.startAll().
function ServiceBase:init()
	-- Override di subclass.
	-- Panggil ServiceBase.init(self) dulu, lalu tambahkan init khusus.
	self:log("debug", "ServiceBase.init() — tidak ada implementasi khusus")
end

-- Dipanggil setiap ada permintaan "Pasang" untuk kategori service ini.
-- WAJIB di-override.
function ServiceBase:apply(pemain, karakter, assetId, dataItem)
	error(string.format(
		"Service '%s' tidak mengimplementasikan apply()",
		tostring(self.nama)
		))
end

-- Dipanggil setiap ada permintaan "Lepas" untuk kategori service ini.
-- WAJIB di-override.
function ServiceBase:remove(pemain, karakter, assetId, dataItem)
	error(string.format(
		"Service '%s' tidak mengimplementasikan remove()",
		tostring(self.nama)
		))
end

-- Opsional. Untuk service yang perlu melaporkan status (mis. jumlah item aktif).
function ServiceBase:query(pemain)
	return nil
end

-- =============================================================================
-- 🔍 API: Info Service
-- =============================================================================
function ServiceBase:getName()
	return self.nama
end

function ServiceBase:getDeps(namaDep)
	return self.deps[namaDep]
end

-- =============================================================================
-- 📝 API: Logging dengan Prefix Service
-- =============================================================================
function ServiceBase:log(level, ...)
	local Logger = self.deps.Logger
	if not Logger then
		-- Fallback: cetak ke Output langsung (seharusnya tidak terjadi)
		if level == "warn" then
			warn("[" .. self.nama .. "]", ...)
		elseif level == "error" then
			warn("[" .. self.nama .. "][ERROR]", ...)
		else
			print("[" .. self.nama .. "]", ...)
		end
		return
	end

	-- Panggil Logger dengan modul = nama service
	local fn = Logger[level]
	if type(fn) == "function" then
		fn(self.nama, ...)
	else
		Logger.info(self.nama, ...)
	end
end

-- =============================================================================
-- 🛡️ API: pcall dengan Error Boundary
--
--    Membungkus pcall biasa, tapi:
--      - Memberi prefix nama service pada pesan error
--      - Mengirim event "service:error" lewat EventBus
--      - Memudahkan debugging (traceback tetap ada)
--
--    CARA PAKAI
--      local sukses, hasil = self:pcall("apply", function()
--          return self:_applyInternal(pemain, karakter, assetId, dataItem)
--      end)
-- =============================================================================
function ServiceBase:pcall(namaOperasi, fn, ...)
	local args = { ... }
	local sukses, hasil = pcall(function()
		return fn(table.unpack(args))
	end)

	if not sukses then
		self:log("error", string.format(
			"Error di '%s': %s",
			tostring(namaOperasi),
			tostring(hasil)
			))

		-- Kabari EventBus kalau ada
		local EventBus = self.deps.EventBus
		if EventBus then
			EventBus.emit("service:error", {
				service = self.nama,
				operasi = namaOperasi,
				err = hasil,
			})
		end
	end

	return sukses, hasil
end

-- =============================================================================
-- 🔧 HELPER: Akses cepat ke deps yang sering dipakai
--
--    Berguna untuk mempersingkat kode di subclass. Contoh:
--      local Logger = self:Logger()
--      Logger.info("BodyService", "pesan")
--
--    Atau langsung pakai:
--      self:kirimPanel(pemain, ...)  -- shorthand untuk PanelBridge.kirim()
-- =============================================================================

function ServiceBase:Logger()
	return self.deps.Logger
end

function ServiceBase:EventBus()
	return self.deps.EventBus
end

function ServiceBase:PlayerStateStore()
	return self.deps.PlayerStateStore
end

function ServiceBase:SlotResolver()
	return self.deps.SlotResolver
end

function ServiceBase:PhysicalInstaller()
	return self.deps.PhysicalInstaller
end

function ServiceBase:DescriptionManager()
	return self.deps.DescriptionManager
end

function ServiceBase:BaselineManager()
	return self.deps.BaselineManager
end

function ServiceBase:PanelBridge()
	return self.deps.PanelBridge
end

function ServiceBase:AssetLoader()
	return self.deps.AssetLoader
end

-- =============================================================================
-- 🎯 HELPER: Kirim Panel dengan Kategori Service
--
--    Mempermudah pemanggilan PanelBridge.kirim() dengan kategori service.
--    Subclass harus punya field `self.kategori` (string).
--
--    CARA PAKAI
--      -- Di constructor subclass:
--      self.kategori = "Kotak_Body"
--
--      -- Di apply():
--      self:kirimPanel(pemain, "Pasang", assetId, dataItem, slotKey)
-- =============================================================================
function ServiceBase:kirimPanel(pemain, aksi, assetId, dataItem, slotKey, tambahan)
	local PanelBridge = self.deps.PanelBridge
	if not PanelBridge then
		self:log("warn", "PanelBridge tidak tersedia — tidak bisa kirim panel")
		return false
	end

	local kategori = self.kategori
	if not kategori then
		self:log("warn", "self.kategori belum di-set — pakai nama service")
		kategori = self.nama
	end

	return PanelBridge.kirim(pemain, aksi, kategori, assetId, dataItem, slotKey, tambahan)
end

-- =============================================================================
-- 🎯 HELPER: Ambil Registry State untuk Pemain
--
--    Shorthand untuk PlayerStateStore.get(pemain).
-- =============================================================================
function ServiceBase:state(pemain)
	local Store = self.deps.PlayerStateStore
	if not Store then return nil end
	return Store.get(pemain)
end

-- =============================================================================
-- 🎯 HELPER: Cari Service Lain (untuk Cross-Service Call)
--
--    Dipakai jika ClothingService perlu delegasi ke BodyService untuk bundle.
--    CoreRegistry diakses lewat `self.deps.CoreRegistry`.
--
--    CARA PAKAI
--      local BodyService = self:service("BodyService")
--      if BodyService then
--          return BodyService:apply(pemain, karakter, assetId, dataItem)
--      end
-- =============================================================================
function ServiceBase:service(namaService)
	local CoreRegistry = self.deps.CoreRegistry
	if not CoreRegistry then
		self:log("warn", "CoreRegistry tidak tersedia — tidak bisa cari service:",
			tostring(namaService))
		return nil
	end
	return CoreRegistry.get(namaService)
end

-- =============================================================================
-- 🏷️ PENANDA VERSI
-- =============================================================================
ServiceBase.VERSI = "v2.0-sprint3a"

return ServiceBase