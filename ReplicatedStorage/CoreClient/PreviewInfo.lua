-- =============================================================================
-- 🔎 PREVIEW INFO — SISI CLIENT (cache + pemanggil remote)
--    ModuleScript di ReplicatedStorage.CoreClient
--
--    Dipakai PreviewBuilder untuk menanyakan isi sebuah aset katalog:
--      • "emote"  → ID Animation di dalam aset emote
--      • "makeup" → { jenis = "decal", id = <tekstur> }
--                    atau { jenis = "aksesori" } — instance-nya bisa diambil
--                    dengan PreviewInfo.ambilAksesori(id)
--
--    Kalau server belum siap, fungsi mengembalikan nil dan pratinjau tetap
--    berjalan tanpa bagian itu (tidak error).
-- =============================================================================

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PreviewInfo = {}
PreviewInfo.VERSI = "v2.0-faseB-v3"

local BATAS_TUNGGU = 4      -- detik
local cache = {}
local remote = nil

local function ambilRemote()
	if remote and remote.Parent then return remote end
	local ada = ReplicatedStorage:FindFirstChild("PreviewInfoRemote")
	if ada then remote = ada end
	return remote
end

function PreviewInfo.minta(jenis, id)
	local angka = tonumber(id)
	if not angka or angka <= 0 then return nil end

	local kunci = tostring(jenis) .. ":" .. tostring(angka)
	local tersimpan = cache[kunci]
	if tersimpan ~= nil then
		if tersimpan == false then return nil end
		return tersimpan
	end

	local r = ambilRemote()
	if not r then return nil end

	local selesai, hasil = false, nil
	task.spawn(function()
		local ok, nilai = pcall(function()
			return r:InvokeServer(jenis, angka)
		end)
		if ok and type(nilai) == "table" then hasil = nilai end
		selesai = true
	end)

	local tenggat = os.clock() + BATAS_TUNGGU
	while not selesai and os.clock() < tenggat do
		task.wait(0.05)
	end

	if not selesai then return nil end

	cache[kunci] = hasil or false
	return hasil
end

-- Ambil SALINAN aksesori fisik yang sudah disiapkan server.
function PreviewInfo.ambilAksesori(id)
	local folder = ReplicatedStorage:FindFirstChild("PreviewAssetCache")
	if not folder then return nil end
	local asli = folder:FindFirstChild(tostring(id))
	if not asli then return nil end
	local ok, klon = pcall(function() return asli:Clone() end)
	if ok then return klon end
	return nil
end

-- Ambil SALINAN pakaian yang sudah disiapkan server.
-- Hasil: { kelas = "Pants"/"Shirt"/"ShirtGraphic"/"Accessory", daftar = { Instance } }
function PreviewInfo.ambilPakaian(id)
	local folder = ReplicatedStorage:FindFirstChild("PreviewAssetCache")
	if not folder then return nil end
	local asli = folder:FindFirstChild(tostring(id))
	if not asli then return nil end

	local hasil = {
		kelas = asli:GetAttribute("Kelas"),
		daftar = {},
	}
	for _, anak in ipairs(asli:GetChildren()) do
		local ok, klon = pcall(function() return anak:Clone() end)
		if ok and klon then
			table.insert(hasil.daftar, klon)
		end
	end
	if #hasil.daftar == 0 then return nil end
	return hasil
end

return PreviewInfo
