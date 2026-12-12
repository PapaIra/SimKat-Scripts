-- =============================================================================
-- ⚙️ CORE REGISTRY — DEPENDENCY INJECTION CONTAINER UNTUK KAMAR PAS V2
--    ModuleScript di ServerScriptService.Core
-- =============================================================================
--
--  TANGGUNG JAWAB
--    Mendaftarkan semua modul V2 beserta dependensinya, dan menyuntikkan
--    (inject) dependensi itu saat modul diambil. Modul TIDAK PERNAH require
--    modul lain langsung — semua lewat CoreRegistry.
--
--  KEUNTUNGAN vs V1
--    - V1: Logic require langsung UtilKamarPas → coupling tinggi
--    - V2: Logic terima deps lewat init() → bisa di-mock untuk test
--    - Lifecycle: init() dipanggil sekali, urut sesuai dependensi
--    - Ganti implementasi tanpa ubah pemakai
--
--  URUTAN REGISTRASI (dependensi dulu, baru pemakai)
--    Tier 0 (tanpa deps):
--      Logger
--    Tier 1 (deps: Logger):
--      EventBus, PlayerStateStore, Validator
--    Tier 2 (deps: Tier 1):
--      SlotResolver, AssetLoader, BaselineManager
--    Tier 3 (deps: Tier 1+2):
--      PhysicalInstaller, DescriptionManager, BawaanRemover, PanelBridge
--    Tier 4 (deps: Tier 2+3):
--      BodyService, ClothingService, HairService, AccessoriesService,
--      FacesService, AnimationsService, FeaturedService
--
--  CARA PAKAI
--    local CoreRegistry = require(...Core.CoreRegistry)
--    CoreRegistry.init()
--
--    CoreRegistry.register("Logger", require(...Logger), {})
--    CoreRegistry.register("EventBus", require(...EventBus), { "Logger" })
--    ...
--    CoreRegistry.startAll()  -- panggil init() semua modul, urut dependensi
--
--    local logger = CoreRegistry.get("Logger")
--
--  API PUBLIK
--    CoreRegistry.init()
--    CoreRegistry.register(nama, modul, deps)
--    CoreRegistry.get(nama)                → modul (lazy init)
--    CoreRegistry.getDeps(nama)            → tabel dependensi
--    CoreRegistry.startAll()               → init() semua modul
--    CoreRegistry.ada(nama)                → boolean
--    CoreRegistry.daftarModul()            → { nama }
--    CoreRegistry.clear()                  → untuk testing
-- =============================================================================

local CoreRegistry = {}

-- =============================================================================
-- 🔗 DEPENDENSI
-- =============================================================================
local Logger = nil

-- =============================================================================
-- 🗃️ STATE PRIVATE
-- =============================================================================
-- registri[nama] = { modul = <ModuleScript result>, deps = { nama = ... }, inited = false }
local registri = {}
local urutanRegistrasi = {}   -- list nama, sesuai urutan register
local sedangInit = false       -- cegah init berulang

-- =============================================================================
-- ⚙️ API: Inisialisasi
-- =============================================================================
function CoreRegistry.init()
	-- Logger adalah modul paling dasar, harus sudah siap sebelum kita bisa
	-- memakainya untuk log. Modul ini di-require langsung di sini karena
	-- CoreRegistry adalah entry point — tidak ada yang bisa inject Logger
	-- ke sini sebelum dirinya siap.
	if not Logger then
		local sukses, hasil = pcall(function()
			local Core = script.Parent
			return require(Core:WaitForChild("Logger", 5))
		end)
		if sukses then
			Logger = hasil
			Logger.info("CoreRegistry", "Diinisialisasi (self-bootstrap Logger)")
		else
			warn("[CoreRegistry] Gagal require Logger:", hasil)
		end
	end
	return true
end

-- =============================================================================
-- 📝 API: Registrasi
-- =============================================================================
function CoreRegistry.register(nama, modul, deps)
	if type(nama) ~= "string" or nama == "" then
		if Logger then
			Logger.warn("CoreRegistry", "register() nama tidak valid")
		end
		return false
	end

	if modul == nil then
		if Logger then
			Logger.warn("CoreRegistry", "register() modul nil untuk:", nama)
		end
		return false
	end

	if registri[nama] then
		if Logger then
			Logger.warn("CoreRegistry", "Modul sudah terdaftar:", nama,
				"— overwrite")
		end
	end

	registri[nama] = {
		modul     = modul,
		deps      = deps or {},
		inited    = false,
		urutan    = #urutanRegistrasi + 1,
	}

	table.insert(urutanRegistrasi, nama)

	if Logger then
		Logger.debug("CoreRegistry", "Terdaftar:", nama,
			"| deps:", table.concat(deps or {}, ", "))
	end

	return true
end

-- =============================================================================
-- 📖 API: Ambil Modul + Suntik Dependensi
-- =============================================================================
function CoreRegistry.get(nama)
	local entri = registri[nama]
	if not entri then
		if Logger then
			Logger.warn("CoreRegistry", "get() modul tidak ada:", nama)
		end
		return nil
	end

	return entri.modul
end

function CoreRegistry.getDeps(nama)
	local entri = registri[nama]
	if not entri then return nil end

	local hasil = {}
	for _, namaDep in ipairs(entri.deps) do
		local dep = registri[namaDep]
		if dep then
			hasil[namaDep] = dep.modul
		else
			if Logger then
				Logger.warn("CoreRegistry", "Dependensi tidak ada:",
					namaDep, "(diminta oleh", nama, ")")
			end
		end
	end
	return hasil
end

-- =============================================================================
-- 🚀 API: Init Semua Modul (Urut Registrasi)
-- =============================================================================
function CoreRegistry.startAll()
	if sedangInit then
		if Logger then
			Logger.warn("CoreRegistry", "startAll() sedang berjalan — diabaikan")
		end
		return false
	end
	sedangInit = true

	local berhasil = 0
	local gagal = 0

	-- ⚠️ Satu modul bisa terdaftar dengan BEBERAPA nama (alias).
	--    Bootstrap sekarang TIDAK lagi memakai alias Logic* (sudah dihapus),
	--    tapi penjaga ini tetap dipertahankan sebagai jaring pengaman:
	--    kalau suatu saat sebuah instance didaftarkan dengan dua nama,
	--    init() tidak boleh dipanggil DUA KALI untuk instance yang sama —
	--    kontrak modul ini (lihat header: "init() dipanggil sekali")
	--    mengharuskannya sekali.
	--    Penjaga ini di-key oleh TABEL modul, bukan nama registrasi.
	local sudahInit = {}

	for _, nama in ipairs(urutanRegistrasi) do
		local entri = registri[nama]
		if entri and not entri.inited then
			-- Lewati kalau modul ini sudah di-init lewat nama alias lain.
			if sudahInit[entri.modul] then
				entri.inited = true
				berhasil = berhasil + 1
				if Logger then
					Logger.debug("CoreRegistry", "Alias dari modul yang sudah init:",
						nama)
				end

				continue
			end

			-- Cek dependensi dulu
			local depsSiap = true
			for _, namaDep in ipairs(entri.deps) do
				local dep = registri[namaDep]
				if not dep or not dep.inited then
					depsSiap = false
					if Logger then
						Logger.warn("CoreRegistry", "Dependensi belum siap:",
							namaDep, "untuk", nama)
					end
					break
				end
			end

			if depsSiap and type(entri.modul.init) == "function" then
				local depsTabel = CoreRegistry.getDeps(nama)
				local sukses, err

				-- ⚠️ Ada DUA gaya modul yang terdaftar di sini:
				--
				--   • Modul Core (tabel biasa, mis. Logger/AssetLoader)
				--       init(config)  → dipanggil dengan TITIK
				--       `config` diisi tabel dependensi.
				--
				--   • Instance Service (hasil ServiceBase.new, mis. BodyService)
				--       init()        → WAJIB dipanggil dengan TITIK DUA
				--       karena butuh `self` untuk mengakses self.deps/self.nama.
				--
				-- Memanggil instance dengan titik (pcall(inst.init, depsTabel))
				-- membuat `self` = depsTabel, sehingga self:log() gagal dengan
				-- "attempt to call missing method 'log' of table".
				--
				-- Deteksi instance: ServiceBase.new() SELALU mengisi .nama & .deps,
				-- sedangkan modul Core tidak punya keduanya.
				if type(entri.modul.nama) == "string"
					and type(entri.modul.deps) == "table" then
					sukses, err = pcall(function()
						return entri.modul:init(depsTabel)
					end)
				else
					sukses, err = pcall(entri.modul.init, depsTabel)
				end

				if sukses then
					entri.inited = true
					sudahInit[entri.modul] = true
					berhasil = berhasil + 1
					if Logger then
						Logger.debug("CoreRegistry", "Init OK:", nama)
					end
				else
					gagal = gagal + 1
					if Logger then
						Logger.error("CoreRegistry",
							"Init GAGAL:", nama, "→", tostring(err))
					end
				end
			elseif type(entri.modul.init) ~= "function" then
				-- Modul tanpa init() — dianggap siap
				entri.inited = true
				sudahInit[entri.modul] = true
				berhasil = berhasil + 1
				if Logger then
					Logger.debug("CoreRegistry", "Modul tanpa init():", nama)
				end
			else
				gagal = gagal + 1
			end
		elseif entri and entri.inited then
			berhasil = berhasil + 1
		end
	end

	sedangInit = false

	if Logger then
		Logger.info("CoreRegistry", "startAll selesai —",
			berhasil, "berhasil,", gagal, "gagal")
	end

	return gagal == 0, berhasil, gagal
end

-- =============================================================================
-- 🔍 API: Query
-- =============================================================================
function CoreRegistry.ada(nama)
	return registri[nama] ~= nil
end

function CoreRegistry.daftarModul()
	local hasil = table.clone(urutanRegistrasi)
	return hasil
end

function CoreRegistry.daftarModulInited()
	local hasil = {}
	for nama, entri in pairs(registri) do
		if entri.inited then
			table.insert(hasil, nama)
		end
	end
	table.sort(hasil)
	return hasil
end

-- =============================================================================
-- 🧹 API: Clear (untuk testing)
-- =============================================================================
function CoreRegistry.clear()
	registri = {}
	urutanRegistrasi = {}
	sedangInit = false
	if Logger then
		Logger.debug("CoreRegistry", "Registry dibersihkan")
	end
end

-- =============================================================================
-- 🏷️ PENANDA VERSI
-- =============================================================================
CoreRegistry.VERSI = "v2.0-sprint1"

return CoreRegistry