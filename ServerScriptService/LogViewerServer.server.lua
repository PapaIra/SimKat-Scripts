-- =============================================================================
-- 📋 LOG VIEWER — SERVER (Script di ServerScriptService)   v2
--
--  Perubahan dari v1:
--   • Pesan dikirim dalam KELOMPOK (satu FireClient berisi banyak baris, tiap
--     0,3 detik), bukan satu RemoteEvent per pesan. Ini mencegah antrean
--     remote penuh dan pesan yang jatuh saat log ramai.
--   • Riwayat dikirim hanya setelah client mengirim sinyal "siap", sehingga
--     tidak hilang karena client belum memasang OnClientEvent (dan berfungsi
--     juga di Studio, saat PlayerAdded tidak menyala untuk pemain yang sudah
--     ada).
--   • Riwayat dibatasi 300 pesan terakhir.
-- =============================================================================
local LogService        = game:GetService("LogService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players           = game:GetService("Players")

local ServerLogEvent = ReplicatedStorage:WaitForChild("ServerLogEvent")

local ADMIN_ID = 11284766122 -- ← GANTI dengan UserId Anda (sama seperti di LocalScript)

local MAKS_RIWAYAT   = 300
local MAKS_ANTREAN   = 600
local MAKS_PER_KIRIM = 8000 -- karakter per FireClient
local JEDA_KIRIM     = 0.3

local antrean = {}
local adminSiap = false

local function adminAktif()
	return Players:GetPlayerByUserId(ADMIN_ID)
end

local function masukAntrean(teks)
	if #antrean >= MAKS_ANTREAN then table.remove(antrean, 1) end
	table.insert(antrean, "[SERVER] " .. teks)
end

-- Kirim isi antrean ke admin dalam potongan <= MAKS_PER_KIRIM karakter
local function kirimAntrean(admin)
	local potongan, ukuran = {}, 0
	local function kirim()
		if #potongan > 0 then
			ServerLogEvent:FireClient(admin, table.concat(potongan, "\n"))
			potongan, ukuran = {}, 0
		end
	end
	for _, baris in ipairs(antrean) do
		if ukuran + #baris + 1 > MAKS_PER_KIRIM then kirim() end
		table.insert(potongan, baris)
		ukuran = ukuran + #baris + 1
	end
	kirim()
	antrean = {}
end

-- Client melapor siap → kirim riwayat, lalu pesan baru mengalir lewat antrean
ServerLogEvent.OnServerEvent:Connect(function(pemain, pesan)
	if pemain.UserId ~= ADMIN_ID then return end
	if pesan ~= "siap" then return end

	local riwayat = LogService:GetLogHistory()
	local mulai = math.max(1, #riwayat - MAKS_RIWAYAT + 1)
	for i = mulai, #riwayat do
		masukAntrean(riwayat[i].message)
	end
	adminSiap = true
end)

LogService.MessageOut:Connect(function(pesan)
	masukAntrean(pesan)
end)

-- Pengirim berkala
task.spawn(function()
	while true do
		task.wait(JEDA_KIRIM)
		if adminSiap and #antrean > 0 then
			local admin = adminAktif()
			if admin then
				kirimAntrean(admin)
			else
				adminSiap = false -- admin keluar; tunggu "siap" berikutnya
			end
		end
	end
end)

Players.PlayerRemoving:Connect(function(pemain)
	if pemain.UserId == ADMIN_ID then
		adminSiap = false
		antrean = {}
	end
end)
