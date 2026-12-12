-- =============================================================================
-- CATATAN VERSI - Take Off bawaan persisten 2026-12-01
--
-- Take Off item bawaan sekarang PERSISTEN melintasi respawn DAN rejoin:
--   - Penanda bawaanDibuang dicatat walau penghapusan fisik gagal.
--   - Rekaman menolkan properti itu dan menyimpan daftarnya.
--   - Saat menerapkan rekaman, properti dipaksa nol.
--   - Klien memblokir entri "Bawaan" untuk properti yang bertanda.
--   - Reset mengosongkan penanda (satu-satunya jalan pemulihan).
-- =============================================================================
-- =============================================================================
-- CATATAN VERSI - sesi perbaikan 2026-11-28 s/d 2026-11-30
-- Konstanta versi modul: v2.0-sprint1 (tidak diubah)
--
-- Perubahan sesi ini:
--   - simpanCadangan/ambilCadangan/adaCadangan: menyelamatkan profil aktif saat respawn.
--   - tanamCadangan(): menanamkan profil dari rekaman saat rejoin.
-- =============================================================================
-- 🗃️ PLAYER STATE STORE — STATE PER-PEMAIN UNTUK KAMAR PAS V2
--    ModuleScript di ServerScriptService.Core
-- =============================================================================
--
--  TANGGUNG JAWAB
--    Menyimpan state per-pemain (registry item, baseline, snapshot, animasi)
--    dalam satu tempat. Semua modul lain mengakses state lewat modul ini,
--    TIDAK PERNAH lewat variabel global.
--
--  KEUNTUNGAN vs V1
--    - Terisolasi per-pemain (tidak ada state global mutable)
--    - Bisa di-test dengan pemain mock
--    - Cleanup otomatis saat PlayerRemoving
--    - Struktur state terdefinisi (bukan dict bebas)
--
--  STRUKTUR STATE (per-pemain)
--    {
--      slot          = {},   -- slotKey → kunci
--      item          = {},   -- kunci → catatan
--      urutan        = {},   -- list kunci (urutan pemasangan)
--      objekKamarPas = {},   -- slotKey → Instance
--      fisikAsli     = {},   -- slotKey → { Instance }
--      template      = {},   -- slotKey → Instance
--      garisDasar    = nil,  -- HumanoidDescription
--      snapshot      = nil,  -- HumanoidDescription
--      animasiAsli   = {},   -- jalur → assetId
--      meta          = {     -- metadata
--        dibuat    = os.time(),
--        terakhir  = os.time(),
--      },
--    }
--
--  CARA PAKAI
--    local Store = require(...Core.PlayerStateStore)
--    Store.init({ Logger = Logger })
--
--    local state = Store.get(pemain)
--    state.item["123"] = { ... }
--
--    Store.clear(pemain)   -- reset state (saat respawn)
--    Store.remove(pemain)  -- buang total (saat leave)
--
--  API PUBLIK
--    Store.init(deps)
--    Store.get(pemain)                    → state (dibuat kalau belum ada)
--    Store.peek(pemain)                   → state | nil (tanpa buat baru)
--    Store.clear(pemain)                  → reset isi, state tetap ada
--    Store.remove(pemain)                 → buang total
--    Store.ada(pemain)                    → boolean
--    Store.jumlahPemain()                 → integer
--    Store.daftarPemain()                 → { pemain }
--    Store.setMeta(pemain, kunci, nilai)
--    Store.getMeta(pemain, kunci)
-- =============================================================================

local Players = game:GetService("Players")

local PlayerStateStore = {}

-- =============================================================================
-- 🔗 DEPENDENSI (di-inject lewat init)
-- =============================================================================
local Logger = nil
local EventBus = nil

-- =============================================================================
-- 🗃️ STATE PRIVATE
-- =============================================================================
local states = {}   -- [pemain] = state

-- =============================================================================
-- 🔧 INTERNAL: Bikin state kosong
-- =============================================================================
local function stateBaru()
	return {
		slot          = {},
		item          = {},
		urutan        = {},
		objekKamarPas = {},
		fisikAsli     = {},
		template      = {},
		garisDasar    = nil,
		snapshot      = nil,
		animasiAsli   = {},
		-- 🧾 Properti yang sudah di-Take Off dari item BAWAAN.
		--    Disimpan di sini agar rekaman deskripsi TIDAK memuatnya lagi —
		--    tanpa ini, item baseline yang sudah dilepas akan kembali saat rejoin
		--    karena rekaman lama (atau deskripsi avatar Roblox) memuatnya.
		bawaanDibuang = {},
		meta          = {
			dibuat   = os.time(),
			terakhir = os.time(),
		},
	}
end

-- =============================================================================
-- ⚙️ API: Inisialisasi
-- =============================================================================
function PlayerStateStore.init(deps)
	deps = deps or {}
	Logger = deps.Logger
	EventBus = deps.EventBus

	if Logger then
		Logger.info("PlayerStateStore", "Diinisialisasi")
	end

	-- Hook otomatis: buang state saat pemain keluar
	Players.PlayerRemoving:Connect(function(pemain)
		PlayerStateStore.remove(pemain)
	end)

	return true
end

-- =============================================================================
-- 📖 API: Akses State
-- =============================================================================
function PlayerStateStore.get(pemain)
	if not pemain then
		if Logger then
			Logger.warn("PlayerStateStore", "get() pemain nil")
		end
		return nil
	end

	local s = states[pemain]
	if not s then
		s = stateBaru()
		states[pemain] = s
		if Logger then
			Logger.debug("PlayerStateStore", "State baru untuk:", pemain.Name)
		end
		if EventBus then
			EventBus.emit("state:created", { pemain = pemain })
		end
	end

	s.meta.terakhir = os.time()
	return s
end

function PlayerStateStore.peek(pemain)
	return states[pemain]
end

function PlayerStateStore.ada(pemain)
	return states[pemain] ~= nil
end

-- =============================================================================
-- 💾 API: Cadangan profil aktif (untuk respawn & rejoin)
--
--    clear() mengganti seluruh isi state. Tanpa cadangan, setiap item yang
--    dipasang lewat KamarPas HILANG saat respawn: deskripsi hanya memuat aset
--    yang memang tercatat di dalamnya, sedangkan item KamarPas hidup sebagai
--    objek fisik + catatan di state. Akibatnya karakter Try kembali tanpa
--    rambut/baju tambahan yang sudah dicoba sebelumnya — dan panel ikut kacau
--    karena tidak ada lagi yang mencatat apa yang sedang dipakai.
--
--    Cadangan ini MENYIMPAN REFERENSI tabel lama, bukan salinannya. clear()
--    hanya mengganti field state dengan tabel kosong, jadi tabel lama tetap
--    utuh selama direferensikan di sini. Template ikut terselamatkan karena
--    objek template diparentkan ke nil (tidak ikut hancur bersama karakter).
--    Cadangan menempel pada state pemain, jadi ikut hilang saat pemain keluar.
-- =============================================================================
function PlayerStateStore.simpanCadangan(pemain)
	local s = states[pemain]
	if not (s and s.item) then return false end

	local ada = false
	for _ in pairs(s.item) do ada = true; break end
	if not ada then return false end

	s.cadangan = {
		item     = s.item,
		slot     = s.slot,
		urutan   = s.urutan,
		template = s.template,
	}
	return true
end

function PlayerStateStore.ambilCadangan(pemain)
	local s = states[pemain]
	if not s then return nil end
	local c = s.cadangan
	s.cadangan = nil
	return c
end

-- Menanam cadangan yang datang dari LUAR server ini — yaitu dari rekaman yang
-- dibaca ulang setelah rejoin. Bentuknya sama dengan simpanCadangan().
function PlayerStateStore.tanamCadangan(pemain, barang, bagianAnimasi, bawaanDibuang)
	if not (pemain and type(barang) == "table") then return false end

	local s = states[pemain] or PlayerStateStore.get(pemain)
	if not s then return false end

	s.cadangan = {
		item     = barang.item or {},
		slot     = barang.slot or {},
		urutan   = barang.urutan or {},
		template = {},
	}

	-- Bagian animasi disimpan di STATE, bukan di cadangan: state.bagianAnimasi
	-- dibaca langsung oleh AnimationsService dan oleh replay panel.
	if type(bagianAnimasi) == "table" and next(bagianAnimasi) ~= nil then
		s.bagianAnimasi = bagianAnimasi
	end

	-- 🧾 Properti bawaan yang sudah dibuang saat sesi sebelumnya juga dipulihkan,
	--    supaya item baseline itu TIDAK muncul lagi setelah rejoin.
	if type(bawaanDibuang) == "table" then
		for prop, nilai in pairs(bawaanDibuang) do
			if nilai == true then
				s.bawaanDibuang[prop] = true
			end
		end
	end

	return true
end

-- =============================================================================
-- 🧾 API: Catat / Baca properti bawaan yang sudah dibuang
-- =============================================================================
function PlayerStateStore.catatBawaanDibuang(pemain, prop)
	local s = states[pemain]
	if not (s and prop) then return false end
	s.bawaanDibuang = s.bawaanDibuang or {}
	s.bawaanDibuang[tostring(prop)] = true
	return true
end

function PlayerStateStore.bawaanDibuang(pemain)
	local s = states[pemain]
	return s and s.bawaanDibuang or {}
end

function PlayerStateStore.adaCadangan(pemain)
	local s = states[pemain]
	return s ~= nil and s.cadangan ~= nil
end

-- =============================================================================
-- 🧹 API: Pembersihan
-- =============================================================================
-- Reset ISI state, tapi state tetap ada (untuk respawn).
-- Garis dasar & snapshot IKUT dibuang karena avatar baru = baseline baru.
function PlayerStateStore.clear(pemain)
	local s = states[pemain]
	if not s then return false end

	s.slot          = {}
	s.item          = {}
	s.urutan        = {}
	s.objekKamarPas = {}
	s.fisikAsli     = {}
	s.template      = {}
	s.garisDasar    = nil
	s.snapshot      = nil
	s.animasiAsli   = {}
	s.meta.terakhir = os.time()

	if Logger then
		Logger.info("PlayerStateStore", "State dibersihkan untuk:",
			pemain and pemain.Name or "?")
	end
	if EventBus then
		EventBus.emit("state:cleared", { pemain = pemain })
	end

	return true
end

-- Buang state TOTAL (untuk leave).
function PlayerStateStore.remove(pemain)
	local s = states[pemain]
	if not s then return false end

	states[pemain] = nil

	if Logger then
		Logger.info("PlayerStateStore", "State dibuang untuk:",
			pemain and pemain.Name or "?")
	end
	if EventBus then
		EventBus.emit("state:removed", { pemain = pemain })
	end

	return true
end

-- =============================================================================
-- 🔍 API: Query
-- =============================================================================
function PlayerStateStore.jumlahPemain()
	local n = 0
	for _ in pairs(states) do
		n = n + 1
	end
	return n
end

function PlayerStateStore.daftarPemain()
	local hasil = {}
	for pemain in pairs(states) do
		table.insert(hasil, pemain)
	end
	return hasil
end

-- =============================================================================
-- 🏷️ API: Meta
-- =============================================================================
function PlayerStateStore.setMeta(pemain, kunci, nilai)
	local s = states[pemain]
	if not s then return false end
	if not s.meta then s.meta = {} end
	s.meta[kunci] = nilai
	return true
end

function PlayerStateStore.getMeta(pemain, kunci)
	local s = states[pemain]
	if not s or not s.meta then return nil end
	return s.meta[kunci]
end

-- =============================================================================
-- 🏷️ PENANDA VERSI
-- =============================================================================
PlayerStateStore.VERSI = "v2.0-sprint1"

return PlayerStateStore