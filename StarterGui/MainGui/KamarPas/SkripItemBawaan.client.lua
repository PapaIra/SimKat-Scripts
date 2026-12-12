-- =============================================================================
-- 👕 DETEKSI ULANG ITEM YANG DIKENAKAN (r19)
--    LocalScript di KamarPas
--
--    TUGAS SKRIP INI
--      Menyegarkan entri "Bawaan" di panel dari keadaan karakter SEKARANG.
--      Ia fokus pada BODY PART; pakaian/aksesori ditangani ItemDetector.
--      Skrip ini tidak pernah mengubah karakter — hanya membaca dan mengisi
--      panel.
-- =============================================================================
--
--  PERUBAHAN r19 (perbaikan hasil uji "Try-Take Off dan Panel Aktif")
--
--  3. 🧱 KUNCI "BLOCKY HASIL TAKE OFF" DIBACA DARI KatalogState.
--
--     Gejala: Take Off Full Body John → panel kosong sebentar → ~1 detik
--     kemudian TERISI LAGI 8 entri properti KARAKTER AWAL di atas tubuh
--     Blocky.
--
--     Sebabnya: penjaga lama (fullBody) bergantung pada pemegang "*" di
--     panel. Take Off Full Body membuang pemegang itu lewat SapuBersih,
--     sehingga fullBody = false dan deteksi berjalan penuh memakai
--     deskripsi Karakter Awal.
--
--     Sekarang saat kunci aktif, deteksi dipanggil dengan
--     { hanyaFisik = true } — panel tidak lagi diisi properti Karakter Awal,
--     tetapi aksesori & pakaian fisik yang masih menempel di tubuh Blocky
--     TETAP tampil (memang diinginkan).
--
--     Kunci dibuka oleh KatalogState saat Reset / Try Full Body baru, dan
--     di sini saat CharacterAdded (respawn).
--
--  PERUBAHAN r15 (perbaikan hasil uji F5 lanjutan)
--
--  1. 🔴 adaFullBodyTry() DIPERKETAT — INI PENYEBAB UTAMA PANEL KEPALA AMBRUK.
--     Cadangan lamanya menganggap SETIAP bundle Kotak_Body sebagai Full Body,
--     termasuk bundle KEPALA. Akibatnya Try Dynamic Head menghapus seluruh
--     body part Karakter Awal dari panel ("properti Karakter Awal hilang
--     semua, tinggal thumbnail Head"). Sekarang hanya propertiDesc = "*"
--     (mode TUBUH dari LogicBody) yang dihitung Full Body.
--
--  2. 🔴 sapuBodyPartBawaan() MEMAKAI buangPaksa(), BUKAN hapusItemAktif().
--     hapusItemAktif() menandai item Bawaan sebagai "Dihilangkan" — penanda
--     itu membuat pasangBawaan() melewati item tersebut SELAMANYA, sehingga
--     setelah Take Off kepala panel hanya menampilkan 3 item dan Reset pun
--     tidak mengembalikan properti Karakter Awal secara penuh.
--
--  PERUBAHAN r13
--
--  1. `return` DINI DIHAPUS.
--     Versi lama, saat Full Body Try aktif, menghentikan seluruh deteksi ulang
--     (`return` di dalam task.spawn). Akibatnya selama Full Body Try panel
--     TIDAK PERNAH disegarkan: aksesori yang dilepas tidak hilang dari panel,
--     dan item baru tidak muncul. Sekarang deteksi tetap berjalan, dan hanya
--     body part yang dilewati.
--
--  2. BODY PART YANG DILEWATI DIBATASI PADA YANG SEBENARNYA.
--     Saat Full Body Try aktif, body part yang terdeteksi berasal dari
--     karakter John — bukan milik Karakter Awal. Body part itu sudah dikirim
--     server sebagai item Try (lewat LogicBody), jadi tidak boleh didaftarkan
--     lagi sebagai "Bawaan".
--
--  3. PENYARINGAN MEMAKAI slotKunci/propertiDesc DENGAN BENTUK YANG SAMA
--     seperti KatalogState, sehingga tidak ada lagi entri yang lolos.
-- =============================================================================

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players           = game:GetService("Players")

local KatalogState = require(ReplicatedStorage:WaitForChild("KatalogState"))
local ItemDetector = require(ReplicatedStorage:WaitForChild("ItemDetector"))

local eventResetSelesai  = ReplicatedStorage:WaitForChild("ResetSelesai")
local eventRefreshCermin = ReplicatedStorage:WaitForChild("RefreshCermin")

local player = Players.LocalPlayer

local sedangDeteksi = false
local perluUlang    = false
local adaAntrean    = false

-- =============================================================================
-- 🔧 HELPER
-- =============================================================================
local PROP_BODY_PART = {
	Head = true, Torso = true, LeftArm = true, RightArm = true,
	LeftLeg = true, RightLeg = true,
}

local function propertiBodyPart(item)
	local prop = item.propertiDesc or item.slot
	if prop and PROP_BODY_PART[tostring(prop)] then
		return tostring(prop)
	end
	return nil
end

-- Apakah ada Full Body Try aktif? Kalau ya, body part yang terdeteksi milik
-- karakter Try — bukan milik Karakter Awal.
--
--    ⚠️ PERBAIKAN r15 — CADANGAN LAMA TERLALU LUAS DAN ITU BUG BESAR.
--
--       Versi r14 masih punya cadangan ini:
--
--           if data.sumber == "Try" and data.kategori == "Kotak_Body"
--               and (data.tipe == "Bundle" or data.tipe == "BodyPart") then
--               return true
--
--       Artinya SETIAP bundle Kotak_Body dianggap Full Body — termasuk
--       bundle KEPALA. Akibatnya saat pemain men- Try Dynamic Head:
--         • sapuBodyPartBawaan() menghapus SELURUH body part Karakter Awal
--           dari panel,
--         • deteksi bawaan dilewati sepenuhnya,
--         • panel ambruk jadi 1 item (hanya thumbnail kepala baru) —
--           "properti Karakter Awal hilang semua".
--
--       Sekarang HANYA bundle yang benar-benar menggantikan seluruh tubuh
--       (propertiDesc = "*", dikirim LogicBody mode TUBUH) yang dihitung.
--       Bundle kepala memakai propertiDesc "Face+Head" sehingga TIDAK
--       pernah masuk ke sini.
local function adaFullBodyTry()
	if KatalogState.punyaFullBodyTry and KatalogState.punyaFullBodyTry() then
		return true
	end

	-- Cadangan untuk build yang KatalogState-nya belum punya punyaFullBodyTry().
	-- Kriterianya HARUS sama: hanya penanda "*" / "tubuh".
	for _, data in pairs(KatalogState.getDataItemPerId()) do
		if data.sumber ~= "Dihilangkan" then
			local prop = data.propertiDesc
			if prop == "*" or prop == "tubuh" then
				return true
			end
			local slot = data.slotKunci
			if slot == "desc:*" or slot == "desc:tubuh" then
				return true
			end
		end
	end
	return false
end

-- Buang body part "Bawaan" dari panel (dipakai saat Full Body Try aktif).
--
--    ⚠️ buangPaksa(), BUKAN hapusItemAktif().
--       hapusItemAktif() menandai item Bawaan sebagai "Dihilangkan", dan
--       penanda itu membuat pasangBawaan() MELEWATI item tersebut SELAMANYA
--       — walaupun body part itu masih ada di karakter. Itulah sebabnya
--       setelah Take Off kepala, panel hanya menampilkan 3 item dan Reset
--       pun tidak mengembalikan properti Karakter Awal secara penuh.
--
--       Di sini SERVER yang mengganti avatar, pemain tidak meminta apa pun,
--       jadi tidak ada yang boleh ditandai "dihilangkan".
local function sapuBodyPartBawaan(alas)
	local targetHapus = {}
	for itemId, data in pairs(KatalogState.getDataItemPerId()) do
		if data.sumber == "Bawaan" and data.kategori == "Kotak_Body" then
			if propertiBodyPart(data) then
				table.insert(targetHapus, itemId)
			end
		end
	end

	if #targetHapus > 0 then
		local jumlah = 0
		for _, itemId in ipairs(targetHapus) do
			local berhasil
			if KatalogState.buangPaksa then
				berhasil = KatalogState.buangPaksa(itemId)
			else
				KatalogState.hapusItemAktif(itemId)
				berhasil = true
			end
			if berhasil then jumlah = jumlah + 1 end
		end
		if KatalogState.StateChanged then
			KatalogState.StateChanged:Fire()
		end
		print("[DeteksiItem] (" .. tostring(alas) .. ") body part bawaan dihapus:",
			jumlah, "item")
	end
end

-- =============================================================================
-- 🔍 DETEKSI ULANG
-- =============================================================================
local function deteksiUlang(alas)
	if sedangDeteksi then
		perluUlang = true
		return
	end
	sedangDeteksi = true

	repeat
		perluUlang = false

		local karakter = player.Character
		if karakter and karakter:FindFirstChildOfClass("Humanoid") then
			task.wait(0.35)

			local fullBody = adaFullBodyTry()

			-- =============================================================
			-- 🧱 r19 — TUBUH BLOCKY HASIL TAKE OFF FULL BODY.
			--
			--    Take Off Full Body LANGSUNG memang sengaja meninggalkan tubuh
			--    Blocky. Server menandainya lewat SapuBersih { blocky = true },
			--    yang dipasang sebagai kunci di KatalogState.
			--
			--    Selama kunci aktif, deteksi dijalankan dengan hanyaFisik = true:
			--    deskripsi TIDAK dipakai sama sekali (baik GetAppliedDescription
			--    maupun cadangan Players:GetHumanoidDescriptionFromUserId yang
			--    mengembalikan deskripsi KARAKTER AWAL), dan bagian tubuh tidak
			--    dilaporkan — tubuh Blocky = 0 properti.
			--
			--    Yang TETAP dilaporkan: aksesori & pakaian yang masih
			--    menempel di tubuh Blocky (properti yang terbawa dari
			--    karakter Try) — persis yang diharapkan.
			--
			--    Kunci ini berbasis KEADAAN, bukan waktu, jadi tidak bisa
			--    bocor hanya karena deteksi datang terlambat (gejala lama:
			--    panel kosong sebentar lalu terisi properti Karakter Awal).
			-- =============================================================
			local blockyTakeOff = KatalogState.apakahBlockyTakeOff()

			-- Body part bawaan hanya relevan kalau TIDAK ada Full Body Try.
			if fullBody then
				sapuBodyPartBawaan(alas)
			end

			local daftar = {}

			-- =============================================================
			-- ⛔ FULL BODY TRY AKTIF → PANEL HARUS BERSIH DARI "BAWAAN".
			--
			--    Saat seluruh tubuh diganti bundle Full Body, seluruh
			--    penampilan adalah milik karakter Try. Apa pun yang terbaca
			--    dari karakter pada saat itu bukan item terpisah — dan
			--    menampilkannya membuat properti Karakter Awal bercampur
			--    dengan properti karakter Try (Problem 1).
			--
			--    Item Try kategori lain (topi, rambut, sepatu) TIDAK
			--    tersentuh: pasangBawaan() hanya mengganti entri "Bawaan".
			-- =============================================================
			if not fullBody then
				local hasil = ItemDetector.deteksiSemua(karakter, player, {
					hanyaFisik = blockyTakeOff,
				})

				for _, item in ipairs(hasil) do
					table.insert(daftar, {
						itemId        = item.itemId,
						nama          = item.nama,
						harga         = item.harga,
						gambar        = item.gambar,
						kategori      = item.kategori,
						sumber        = "Bawaan",
						tipe          = item.tipe,
						slot          = item.slot,
						slotKunci     = item.slotKunci,
						accessoryType = item.accessoryType,
						propertiDesc  = item.propertiDesc,
					})
				end
			else
				print("[DeteksiItem] (" .. tostring(alas)
					.. ") Full Body Try aktif — deteksi bawaan dilewati")
			end

			-- ⛔ JANGAN menimpa panel dengan hasil deteksi klien.
			--
			--    Di klien, GetAppliedDescription() SELALU mengembalikan nil
			--    (terbukti lewat pengukuran: ok=true, hasil=nil, sementara
			--    Health/WalkSpeed terbaca normal). Detektor lalu hanya menemukan
			--    objek fisik yang menyimpan ID TEKSTUR, membuangnya, dan
			--    menyimpulkan 0 item.
			--
			--    Akibatnya setiap kali skrip ini berjalan, ia MENGOSONGKAN panel
			--    yang sudah diisi server dengan benar. Itu sebabnya panel tampak
			--    kosong saat join.
			--
			--    SUMBER KEBENARAN: server. Klien hanya menampilkan.
			--    Deteksi tetap dijalankan untuk diagnostik, tetapi hasilnya
			--    TIDAK dipakai mengganti isi panel.
			if #daftar > 0 then
				KatalogState.pasangBawaan(daftar)
			end
			print("[DeteksiItem] (" .. tostring(alas) .. ") terdeteksi:",
				#daftar, "item | FullBodyTry:", tostring(fullBody),
				"| BlockyTakeOff:", tostring(blockyTakeOff),
				"| (hasil tidak mengganti isi panel — server otoritatif)")
		end
	until not perluUlang

	sedangDeteksi = false
end

-- =============================================================================
-- 🚀 TRIGGER AWAL
-- =============================================================================
if player.Character then
	task.spawn(function()
		task.wait(1)
		deteksiUlang("awal")
	end)
end

player.CharacterAdded:Connect(function()
	-- 🧱 r19 — karakter BARU = tubuh normal, bukan Blocky hasil Take Off.
	--    Kunci dibuka supaya deteksi "Bawaan" berjalan seperti semula.
	KatalogState.setBlockyTakeOff(false)
	task.wait(1)
	deteksiUlang("respawn")
end)

-- =============================================================================
-- 📸 SINYAL RESET
-- =============================================================================
eventResetSelesai.OnClientEvent:Connect(function()
	print("[DeteksiItem] Reset selesai — deteksi ulang")
	task.spawn(function()
		deteksiUlang("reset")
	end)
end)

-- =============================================================================
-- 📸 SINYAL PERUBAHAN ITEM
--
--    PENTING: versi lama `return` di sini saat Full Body Try aktif, sehingga
--    deteksi ulang TIDAK PERNAH berjalan selama Full Body Try. Sekarang
--    deteksi tetap dijalankan — penyaringan body part sudah ditangani
--    deteksiUlang().
-- =============================================================================
eventRefreshCermin.OnClientEvent:Connect(function()
	if adaAntrean then return end
	adaAntrean = true
	task.spawn(function()
		task.wait(0.4)
		adaAntrean = false
		deteksiUlang("perubahan server")
	end)
end)

print("[DeteksiItem] Siap (r19 — kunci Blocky hasil Take Off menahan pengisian ulang properti Karakter Awal)")