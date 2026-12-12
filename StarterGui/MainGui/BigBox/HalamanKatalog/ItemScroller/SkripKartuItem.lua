-- =============================================================================
-- 🎴 SKRIP KARTU ITEM — STATE MACHINE (Fase A — adaptasi r14/r15)
-- =============================================================================
-- ModuleScript di StarterGui/MainGui/BigBox/HalamanKatalog/ItemScroller
-- =============================================================================

local UserInputService = game:GetService("UserInputService")

local SkripKartuItem = {}
SkripKartuItem.VERSI = "v2.0-faseA-r20"

-- =============================================================================
-- 🆕 r20 — AREA HOVER DIPISAH DARI AREA KLIK
-- =============================================================================
-- Sebelumnya hover memakai SELURUH badan kartu (kartu.MouseEnter). Karena jarak
-- antar baris kartu hanya beberapa piksel, memindahkan kursor dari satu baris ke
-- baris berikutnya mudah memicu hover kartu tetangga — preview muncul tanpa
-- sengaja (spam). Sekarang hover hanya aktif di area GAMBAR (KotakGambar).
--
-- Karena tinggi gambar = lebar kartu (lihat RASIO_TINGGI di SkripGrid), sisa
-- tinggi kartu ditambah jarak antar baris membentuk pita kosong yang cukup
-- lebar di antara gambar baris atas dan gambar baris bawah, sehingga hover tidak
-- lagi mudah tersenggol.
--
-- AREA KLIK SENGAJA TIDAK DIUBAH: klik/tap tetap berlaku di seluruh kartu
-- (kartu.InputBegan di SkripClone & SeeItems, dan jalur tap di modul ini).
--
-- Catatan penting: yang dipakai adalah KotakGambar, BUKAN GambarItem. Saat
-- preview tampil, GambarItem disembunyikan (gambar.Visible = false), dan
-- GuiObject yang tidak terlihat tidak menerima event mouse — kalau memakai
-- GambarItem, hover akan berkedip: masuk -> preview -> objek hilang -> keluar ->
-- preview tutup -> masuk lagi.
-- =============================================================================

local DEBOUNCE_HOVER    = 0.25
local DURASI_LONG_PRESS = 1.0
local DURASI_DIAM_TOUCH = 0.25 -- 🆕 Konstanta untuk mobile hold
local TOLERANSI_GESER   = 10   -- 🆕 Konstanta untuk deteksi scroll mobile

local STATE = {
	DEFAULT = "Default",
	PREVIEW = "Preview",
	DIALOG  = "Dialog",
}
SkripKartuItem.STATE = STATE

local dataPerKartu = {}

local function log(...)
	print("[SkripKartuItem]", ...)
end

-- =============================================================================
-- DETEKSI SPECIAL CASE — ANIMATIONS BUNDLE
-- =============================================================================
local function apakahBundleAnimasi(item, kategori)
	if kategori ~= "Kotak_Animations" then return false end
	return item.Tipe == "Bundle"
end
SkripKartuItem.apakahBundleAnimasi = apakahBundleAnimasi

-- =============================================================================
-- SETUP SATU KARTU
-- =============================================================================
function SkripKartuItem.setup(kartu, opsi)
	opsi = opsi or {}
	if dataPerKartu[kartu] then
		return dataPerKartu[kartu].api
	end

	local data = {
		kartu           = kartu,
		state           = STATE.DEFAULT,
		opsi            = opsi,
		timerHover      = nil,
		timerLongPress  = nil,
		timerDiam       = nil, -- 🆕 Inisialisasi untuk mobile
		posisiAwalTouch = nil, -- 🆕 Inisialisasi untuk mobile
		tokenDiam       = 0,   -- 🆕 Inisialisasi untuk mobile
		sedangHover     = false,
		sentuhanAktif   = false,
		isMobile        = UserInputService.TouchEnabled and not UserInputService.MouseEnabled,
		koneksi         = {},
	}

	local api = {}

	function api.getState()
		return data.state
	end

	function api.setState(stateBaru)
		if data.state == stateBaru then return end
		local stateLama = data.state
		data.state = stateBaru
		log("State:", stateLama, "→", stateBaru)
		if opsi.onStateBerubah then
			pcall(opsi.onStateBerubah, stateBaru, stateLama)
		end
	end

	function api.reset()
		if data.timerHover then
			task.cancel(data.timerHover)
			data.timerHover = nil
		end
		if data.timerLongPress then
			task.cancel(data.timerLongPress)
			data.timerLongPress = nil
		end
		if data.timerDiam then
			task.cancel(data.timerDiam)
			data.timerDiam = nil
		end
		data.sedangHover = false
		data.sentuhanAktif = false
		data.posisiAwalTouch = nil
		api.setState(STATE.DEFAULT)
	end

	function api.tutupDialog()
		api.reset()
	end

	function api.triggerAksi(namaAksi)
		if opsi.onTriggerAksi then
			pcall(opsi.onTriggerAksi, namaAksi)
		end
	end

	function api.bukaDialogBesar()
		if opsi.onBukaDialogBesar then
			pcall(opsi.onBukaDialogBesar)
		end
	end

	function api.bukaDialog()
		if data.state == STATE.DIALOG then return end
		api.setState(STATE.DIALOG)
		if opsi.onTriggerDialog then
			local ok, err = pcall(opsi.onTriggerDialog)
			if not ok then
				warn("[SkripKartuItem] onTriggerDialog error:", tostring(err))
			end
		else
			warn("[SkripKartuItem] onTriggerDialog KOSONG/TIDAK DISET!")
		end
	end

	data.api = api
	dataPerKartu[kartu] = data

	-- === DESKTOP: hover ===
	-- 🆕 r20 — hover hanya di area gambar, bukan seluruh kartu.
	-- KotakGambar dipakai, bukan GambarItem (alasannya di kepala berkas).
	-- Kalau KotakGambar tidak ada, jatuh kembali ke kartu supaya aman.
	local areaHover = kartu:FindFirstChild("KotakGambar", true) or kartu
	data.areaHover = areaHover

	table.insert(data.koneksi, areaHover.MouseEnter:Connect(function()
		if data.isMobile then return end
		data.sedangHover = true
		if data.timerHover then task.cancel(data.timerHover) end
		data.timerHover = task.delay(DEBOUNCE_HOVER, function()
			if data.sedangHover and data.state == STATE.DEFAULT then
				api.setState(STATE.PREVIEW)
			end
		end)
	end))

	table.insert(data.koneksi, areaHover.MouseLeave:Connect(function()
		if data.isMobile then return end
		data.sedangHover = false
		if data.timerHover then
			task.cancel(data.timerHover)
			data.timerHover = nil
		end
		if data.state == STATE.PREVIEW then
			api.setState(STATE.DEFAULT)
		end
	end))

	-- === MOBILE: Sentuh-diam & Tap ===
	if data.isMobile then
		table.insert(data.koneksi, kartu.InputBegan:Connect(function(input)
			if input.UserInputType ~= Enum.UserInputType.Touch then return end

			-- 🆕 Jika sudah di state PREVIEW, tap kedua membuka Dialog
			if data.state == STATE.PREVIEW then
				api.bukaDialog()
				return
			end

			if data.state ~= STATE.DEFAULT then return end

			data.posisiAwalTouch = input.Position
			data.tokenDiam = data.tokenDiam + 1
			local tokenSaya = data.tokenDiam

			-- 🆕 r20 — penghitung "sentuh-diam" (PREVIEW) hanya dipasang kalau jari
			-- mendarat di AREA GAMBAR. Usapan di ItemScroller jadi tidak memicu
			-- preview. posisiAwalTouch tetap diisi di atas, supaya tap cepat tetap
			-- membuka Dialog dari SELURUH kartu (lihat InputEnded).
			local area = data.areaHover or kartu
			local pos, abs, ukuran = input.Position, area.AbsolutePosition, area.AbsoluteSize
			local diAreaGambar = (pos.X >= abs.X and pos.X <= abs.X + ukuran.X
				and pos.Y >= abs.Y and pos.Y <= abs.Y + ukuran.Y)

			if data.timerDiam then task.cancel(data.timerDiam) end
			if diAreaGambar then
				data.timerDiam = task.delay(DURASI_DIAM_TOUCH, function()
					if tokenSaya == data.tokenDiam and data.posisiAwalTouch ~= nil then
						api.setState(STATE.PREVIEW)
					end
				end)
			else
				data.timerDiam = nil
			end
		end))

		table.insert(data.koneksi, kartu.InputChanged:Connect(function(input)
			if input.UserInputType ~= Enum.UserInputType.Touch then return end
			if not data.posisiAwalTouch then return end

			local jarak = (input.Position - data.posisiAwalTouch).Magnitude
			if jarak > TOLERANSI_GESER then
				data.tokenDiam = data.tokenDiam + 1
				data.posisiAwalTouch = nil
				if data.timerDiam then
					task.cancel(data.timerDiam)
					data.timerDiam = nil
				end
			end
		end))

		table.insert(data.koneksi, kartu.InputEnded:Connect(function(input)
			if input.UserInputType ~= Enum.UserInputType.Touch then return end

			-- 🆕 TAP CEPAT: Jika jari diangkat sebelum 0.25 detik, buka Dialog
			if data.posisiAwalTouch and data.state == STATE.DEFAULT then
				data.tokenDiam = data.tokenDiam + 1
				data.posisiAwalTouch = nil
				if data.timerDiam then
					task.cancel(data.timerDiam)
					data.timerDiam = nil
				end
				api.bukaDialog() -- Tap cepat = Dialog
			end
			data.posisiAwalTouch = nil
		end))
	end

	return api -- 🆕 Mengembalikan API
end -- 🆕 PENUTUP FUNGSI SETUP

function SkripKartuItem.get(kartu)
	local data = dataPerKartu[kartu]
	return data and data.api
end

function SkripKartuItem.bersihkan(kartu)
	local data = dataPerKartu[kartu]
	if not data then return end
	for _, k in ipairs(data.koneksi) do
		pcall(function() k:Disconnect() end)
	end
	if data.timerHover then task.cancel(data.timerHover) end
	if data.timerLongPress then task.cancel(data.timerLongPress) end
	if data.timerDiam then task.cancel(data.timerDiam) end
	dataPerKartu[kartu] = nil
end

return SkripKartuItem