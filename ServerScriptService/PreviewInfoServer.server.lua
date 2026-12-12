-- =============================================================================
-- 🔎 PREVIEW INFO — PENYELESAI ASET UNTUK PRATINJAU (server)
--    Script di ServerScriptService.
--
--    Kenapa perlu server? Ada tiga hal yang hanya boleh dibaca di server:
--      1. EMOTE (tipe 61) — asetnya membungkus objek Animation; ID animasi
--         yang sebenarnya ada di dalamnya.
--      2. MAKE UP DECAL (tipe 88/89/90) — asetnya membungkus Decal.
--      3. AKSESORI FISIK (tipe 76/77, bulu mata & alis) — asetnya membungkus
--         Accessory + MeshPart, bukan Decal, dan bukan properti deskripsi.
--         Instance-nya disiapkan di folder ReplicatedStorage.PreviewAssetCache
--         supaya client bisa mengambil SALINANNYA untuk viewport.
--
--    Skrip ini TIDAK memasang apa pun ke karakter dan TIDAK mengubah state.
--    Semua pemasangan tetap di client (PreviewBuilder), pada karakter klon.
-- =============================================================================

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local InsertService     = game:GetService("InsertService")

local NAMA_REMOTE   = "PreviewInfoRemote"
local NAMA_FOLDER   = "PreviewAssetCache"
local BATAS_CACHE   = 24

local remote = ReplicatedStorage:FindFirstChild(NAMA_REMOTE)
if not remote then
	remote = Instance.new("RemoteFunction")
	remote.Name = NAMA_REMOTE
	remote.Parent = ReplicatedStorage
end

local folder = ReplicatedStorage:FindFirstChild(NAMA_FOLDER)
if not folder then
	folder = Instance.new("Folder")
	folder.Name = NAMA_FOLDER
	folder.Parent = ReplicatedStorage
end

local cache = {}   -- ["jenis:id"] = tabel hasil | false

-- =============================================================================
-- 🔧 PEMBANTU
-- =============================================================================
local function angkaDari(nilai)
	if type(nilai) == "string" then
		return tonumber(string.match(nilai, "%d+"))
	end
	return tonumber(nilai)
end

local function rapikanCache()
	local isi = folder:GetChildren()
	if #isi <= BATAS_CACHE then return end
	table.sort(isi, function(a, b)
		return (tonumber(a:GetAttribute("Waktu")) or 0) < (tonumber(b:GetAttribute("Waktu")) or 0)
	end)
	for i = 1, #isi - BATAS_CACHE do
		isi[i]:Destroy()
	end
end

-- =============================================================================
-- 🔧 ASET ANIMASI → ID ANIMASI DI DALAMNYA
--
--    Satu aset animasi (emote maupun paket) membungkus satu atau beberapa
--    objek Animation. Untuk paket R15/R6 bisa ada lebih dari satu — semuanya
--    dikirim, client mencoba satu per satu.
-- =============================================================================
local function siapkanAnimasi(id)
	local ok, model = pcall(function()
		return InsertService:LoadAsset(id)
	end)
	if not (ok and model) then return nil end

	local semua = {}
	for _, isi in ipairs(model:GetDescendants()) do
		if isi:IsA("Animation") then
			local angka = angkaDari(isi.AnimationId)
			if angka and angka > 0 then
				table.insert(semua, angka)
			end
		end
	end

	pcall(function() model:Destroy() end)

	if #semua == 0 then return nil end
	return { jenis = "animasi", id = semua[1], semua = semua }
end

-- =============================================================================
-- 🔧 MAKE UP → DEKAL ATAU AKSESORI FISIK
-- =============================================================================
local function siapkanMakeup(id)
	local ok, model = pcall(function()
		return InsertService:LoadAsset(id)
	end)
	if not (ok and model) then return nil end

	local hasil = nil

	-- (a) Kalau isinya Decal, cukup kirim ID teksturnya.
	local dekal = model:FindFirstChildWhichIsA("Decal", true)
	if dekal then
		local tekstur = angkaDari(dekal.Texture)
		if tekstur and tekstur > 0 then
			hasil = { jenis = "decal", id = tekstur }
		end
	end

	-- (b) Kalau isinya Accessory (bulu mata / alis), simpan instance-nya
	--     supaya client bisa mengambil salinan untuk karakter klon.
	if not hasil then
		local acc = model:FindFirstChildWhichIsA("Accessory", true)
		if acc then
			local simpan = nil
			local sudah = folder:FindFirstChild(tostring(id))
			if sudah then
				simpan = sudah
			else
				local okClone, klon = pcall(function() return acc:Clone() end)
				if okClone and klon then
					klon.Name = tostring(id)
					klon:SetAttribute("Waktu", os.clock())
					klon.Parent = folder
					simpan = klon
				end
			end
			if simpan then
				hasil = { jenis = "aksesori" }
			end
		end
	end

	pcall(function() model:Destroy() end)
	rapikanCache()
	return hasil
end

-- =============================================================================
-- 👕 PAKAIAN → INSTANCE SIAP PAKAI (Shirt / Pants / ShirtGraphic / Accessory)
--
--    PENTING: untuk pakaian klasik, PantsTemplate/ShirtTemplate harus diisi
--    ID GAMBAR yang dibungkus asetnya, BUKAN ID aset pakaiannya. Menulis
--    "rbxassetid://<idAsetPakaian>" langsung membuat Roblox menolak:
--        ContentId: rbxassetid://... failed due to:
--        Asset type does not match requested type
--    karena PantsTemplate menuntut aset gambar.
--
--    Karena itu aset dimuat lewat InsertService (server saja), lalu instance
--    hasil muatnya (yang sudah membawa template benar) disalin ke folder cache
--    supaya client tinggal memasangnya pada karakter klon.
-- =============================================================================
local KELAS_PAKAIAN = { "Shirt", "Pants", "ShirtGraphic" }

local function siapkanPakaian(id)
	local ok, model = pcall(function()
		return InsertService:LoadAsset(id)
	end)
	if not (ok and model) then return nil end

	-- (a) Pakaian klasik: cari instance bernama kelasnya
	local kelas = nil
	local objekKlasik = nil
	for _, namaKelas in ipairs(KELAS_PAKAIAN) do
		local objek = model:FindFirstChildOfClass(namaKelas)
		if objek then
			kelas = namaKelas
			objekKlasik = objek
			break
		end
	end

	-- (b) Selain itu: aksesori (termasuk layered clothing yang terbungkus Model)
	local daftar = {}
	if objekKlasik then
		table.insert(daftar, objekKlasik)
	else
		for _, isi in ipairs(model:GetDescendants()) do
			if isi:IsA("Accessory") then
				table.insert(daftar, isi)
			end
		end
	end

	if #daftar == 0 then
		pcall(function() model:Destroy() end)
		return nil
	end

	-- Simpan salinan di folder cache (satu folder per ID)
	local sudah = folder:FindFirstChild(tostring(id))
	if sudah then sudah:Destroy() end

	local wadah = Instance.new("Folder")
	wadah.Name = tostring(id)
	wadah:SetAttribute("Waktu", os.clock())
	wadah:SetAttribute("Kelas", kelas or "Accessory")

	local jumlah = 0
	for _, objek in ipairs(daftar) do
		local okClone, klon = pcall(function() return objek:Clone() end)
		if okClone and klon then
			klon.Parent = wadah
			jumlah = jumlah + 1
		end
	end

	if jumlah == 0 then
		wadah:Destroy()
		pcall(function() model:Destroy() end)
		return nil
	end

	wadah.Parent = folder
	pcall(function() model:Destroy() end)
	rapikanCache()

	return {
		jenis = objekKlasik and "klasik" or "aksesori",
		kelas = kelas,
		jumlah = jumlah,
	}
end

-- =============================================================================
-- 📬 PENANGANAN PERMINTAAN
-- =============================================================================
remote.OnServerInvoke = function(_pemain, jenis, id)
	local angka = angkaDari(id)
	if not angka or angka <= 0 then return nil end
	-- "emote" diterima sebagai nama lama supaya pemanggil versi sebelumnya
	-- tetap berjalan.
	local dikenali = (jenis == "animasi" or jenis == "emote")
		or jenis == "makeup" or jenis == "pakaian"
	if not dikenali then return nil end

	local kunci = tostring(jenis) .. ":" .. tostring(angka)
	local tersimpan = cache[kunci]
	if tersimpan ~= nil then
		if tersimpan == false then return nil end
		return tersimpan
	end

	local hasil
	if jenis == "makeup" then
		hasil = siapkanMakeup(angka)
	elseif jenis == "pakaian" then
		hasil = siapkanPakaian(angka)
	else
		hasil = siapkanAnimasi(angka)
	end

	cache[kunci] = hasil or false
	return hasil
end

print("[PreviewInfo] siap — emote, paket animasi, make up, pakaian, dan aksesori fisik untuk pratinjau hover")
