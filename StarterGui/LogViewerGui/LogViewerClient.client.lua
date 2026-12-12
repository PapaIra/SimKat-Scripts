-- =============================================================================
-- 📋 LOG VIEWER — CLIENT (LocalScript, anak dari ScreenGui yang berisi
--    LogBox (TextBox) dan SelectAllButton (TextButton))   v2
--
--  Perubahan dari v1:
--   • Tombol SelectAllButton = BEKUKAN + pilih semua. Tekan lagi = lanjut.
--     (v1 bergantung pada FocusLost untuk melanjutkan; kalau kotak non-editable
--      tidak bisa difokuskan, log berhenti selamanya.)
--   • Memilih teks dengan mouse/jari juga membekukan log (v2: saat kotak fokus),
--     jadi pilihan tidak hilang tiba-tiba karena log baru masuk.
--   • Teks disusun ulang paling sering 4x/detik dan pemangkasan tidak lagi
--     menyambung ulang seluruh teks berkali-kali (v1 berat saat log ribuan).
--   • Mengirim sinyal "siap" ke server setelah OnClientEvent terpasang, supaya
--     riwayat server tidak hilang sebelum skrip ini siap.
-- =============================================================================
local LogService        = game:GetService("LogService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players           = game:GetService("Players")

local ADMIN_ID = 11284766122 -- ← GANTI dengan UserId Anda (sama seperti di skrip server)

local gui = script.Parent
if Players.LocalPlayer.UserId ~= ADMIN_ID then
	gui.Enabled = false -- pemain lain tidak melihat penampil log
	return
end

local logBox       = gui:WaitForChild("LogBox")
local selectButton = gui:WaitForChild("SelectAllButton")
print("[LogViewer] tombol ditemukan:", selectButton.ClassName)
local ServerLogEvent = ReplicatedStorage:WaitForChild("ServerLogEvent", 10)

logBox.TextEditable = false
logBox.ClearTextOnFocus = false
logBox.MultiLine = true

local MAX_CHARS = 200000
local baris = {}          -- daftar baris log
local jumlahChar = 0      -- total karakter (termasuk pemisah baris)
local kotor = false       -- ada log baru yang belum ditampilkan
local bekuManual = false  -- dibekukan lewat tombol
local bekuFokus = false   -- dibekukan karena kotak sedang difokuskan

local function dibekukan()
	return bekuManual or bekuFokus
end

local function tambah(teks)
	teks = tostring(teks)
	table.insert(baris, teks)
	jumlahChar = jumlahChar + #teks + 1
	-- pangkas dari depan (murah: hanya mengurangi hitungan)
	local mulai = 1
	while jumlahChar > MAX_CHARS and (#baris - mulai) >= 1 do
		jumlahChar = jumlahChar - (#baris[mulai] + 1)
		mulai = mulai + 1
	end
	if mulai > 1 then
		baris = table.move(baris, mulai, #baris, 1, table.create(#baris - mulai + 1))
	end
	kotor = true
end

-- Tampilkan teks paling sering 4x/detik, dan tidak sama sekali saat dibekukan.
task.spawn(function()
	while gui.Parent do
		task.wait(0.25)
		if kotor and not dibekukan() then
			kotor = false
			logBox.Text = table.concat(baris, "\n")
		end
	end
end)

-- Riwayat log client yang sudah ada
for _, entry in ipairs(LogService:GetLogHistory()) do
	tambah("[CLIENT] " .. entry.message)
end

LogService.MessageOut:Connect(function(pesan)
	tambah("[CLIENT] " .. pesan)
end)

-- Log dari server (dikirim per kelompok baris)
if ServerLogEvent then
	ServerLogEvent.OnClientEvent:Connect(function(teksServer)
		if type(teksServer) == "string" then
			for potong in string.gmatch(teksServer, "[^\n]+") do
				tambah(potong)
			end
		end
	end)
	-- Beri tahu server bahwa client sudah siap menerima riwayat
	ServerLogEvent:FireServer("siap")
else
	tambah("[VIEWER] ServerLogEvent tidak ditemukan di ReplicatedStorage")
end

-- Tombol: bekukan + pilih semua, tekan lagi untuk melanjutkan
selectButton.Activated:Connect(function()
	print("[LogViewer] tombol diklik")
	if bekuManual then
		bekuManual = false
		selectButton.Text = "Select All"
		kotor = true
		return
	end
	bekuManual = true
	selectButton.Text = "Lanjut"
	-- pastikan teks terakhir tampil sebelum dipilih
	logBox.Text = table.concat(baris, "\n")
	kotor = false
	logBox:CaptureFocus()
	task.wait()
	logBox.SelectionStart = 1
	logBox.CursorPosition = #logBox.Text + 1
end)

-- Memilih manual (kotak difokuskan) juga membekukan log
logBox.Focused:Connect(function()
	bekuFokus = true
end)
logBox.FocusLost:Connect(function()
	bekuFokus = false
	kotor = true
end)