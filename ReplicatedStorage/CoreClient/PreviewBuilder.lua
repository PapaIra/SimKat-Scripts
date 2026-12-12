-- =============================================================================
-- 🎨 PREVIEW BUILDER — PASANG ITEM KE KARAKTER KLON (Fase B v2)
--    ModuleScript di ReplicatedStorage.CoreClient
--
--    Tugas: memasang item yang sedang di-hover ke KARAKTER KLON milik viewport.
--    Klon dibuat oleh HoverPreview; modul ini tidak menyentuh karakter asli.
--
--    PERUBAHAN v2 — mengikuti aturan yang sudah teruji di server:
--      1. BUNDLE DIBEDAKAN DUA JENIS (seperti BodyService):
--         • tubuh utuh  → deskripsi bundle dipakai UTUH (Karakter A total)
--         • kepala saja → hanya Head (+Face) yang diambil, tubuh/aksesori
--                         karakter baseline TIDAK disentuh
--      2. BAGIAN TUBUH TUNGGAL (Torso / LeftArm / ...) dipasang ke properti
--         HumanoidDescription yang benar — dulu salah jalur sehingga muncul
--         pesan "Asset id ... should reference a Accoutrement Instance".
--      3. TIPE ASET DIKENALI LEBIH DULU (GetProductInfo, di-cache), jadi
--         aksesori, wajah, make up, dan bagian tubuh tidak saling tertukar.
--      4. MAKE UP (tipe 76/77/88/89/90) ditempel sebagai Decal di kepala,
--         persis seperti FacesService: wajah baru menggantikan wajah lama.
--      5. ANIMASI memakai jalur sendiri: emote meminta ID Animation ke server
--         (PreviewInfo), paket animasi memakai IdleAnimation dari bundle-nya.
--         Hasilnya dikembalikan ke HoverPreview untuk dimainkan.
--      6. Aksesori yang sudah ada tetap dipertahankan (menumpuk), kecuali
--         untuk bundle tubuh utuh yang memang mengganti total.
-- =============================================================================

local Players            = game:GetService("Players")
local AssetService       = game:GetService("AssetService")
local MarketplaceService = game:GetService("MarketplaceService")
local ReplicatedStorage  = game:GetService("ReplicatedStorage")

local PreviewInfo = require(script.Parent:WaitForChild("PreviewInfo"))

local PreviewBuilder = {}
PreviewBuilder.VERSI = "v2.0-faseB-v4"

-- =============================================================================
-- 📋 PEMETAAN TIPE ASET
-- =============================================================================
local TIPE_ACC = {
	[8]  = Enum.AccessoryType.Hat,        -- Hat
	[41] = Enum.AccessoryType.Hair,       -- HairAccessory
	[43] = Enum.AccessoryType.Neck,       -- NeckAccessory
	[44] = Enum.AccessoryType.Shoulder,   -- ShoulderAccessory
	[45] = Enum.AccessoryType.Front,      -- FrontAccessory
	[46] = Enum.AccessoryType.Back,       -- BackAccessory
	[47] = Enum.AccessoryType.Waist,      -- WaistAccessory
	[42] = Enum.AccessoryType.Face,       -- FaceAccessory
}

local TIPE_ASET_ACC_NAMA = {
	Hat               = Enum.AccessoryType.Hat,
	HairAccessory     = Enum.AccessoryType.Hair,
	FaceAccessory     = Enum.AccessoryType.Face,
	NeckAccessory     = Enum.AccessoryType.Neck,
	ShoulderAccessory = Enum.AccessoryType.Shoulder,
	FrontAccessory    = Enum.AccessoryType.Front,
	BackAccessory     = Enum.AccessoryType.Back,
	WaistAccessory    = Enum.AccessoryType.Waist,
}

local PETA_KAT_KE_ACC = {
	Kotak_Hair  = Enum.AccessoryType.Hair,
	Kotak_Faces = Enum.AccessoryType.Face,
}

local PETA_SUB_KE_ACC = {
	["Hats"]     = Enum.AccessoryType.Hat,
	["Glasses"]  = Enum.AccessoryType.Face,
	["Neck"]     = Enum.AccessoryType.Neck,
	["Shoulder"] = Enum.AccessoryType.Shoulder,
	["Back"]     = Enum.AccessoryType.Back,
	["Waist"]    = Enum.AccessoryType.Waist,
	["Front"]    = Enum.AccessoryType.Front,
}

-- Tipe aset → properti HumanoidDescription (sama dengan BodyService)
local TIPE_KE_PROP = {
	[17] = "Head",        -- Head
	[79] = "Head",        -- DynamicHead
	[27] = "Torso",
	[28] = "RightArm",
	[29] = "LeftArm",
	[30] = "LeftLeg",
	[31] = "RightLeg",
	[18] = "Face",        -- Decal wajah
	[42] = "FaceAccessory",
}

local PETA_NAMA_BAGIAN = {
	{ kata = "left arm",  prop = "LeftArm" },
	{ kata = "right arm", prop = "RightArm" },
	{ kata = "left leg",  prop = "LeftLeg" },
	{ kata = "right leg", prop = "RightLeg" },
	{ kata = "torso",     prop = "Torso" },
	{ kata = "head",      prop = "Head" },
}

local PETA_SUB_KE_PROP = {
	["Torso"]        = "Torso",
	["Head"]         = "Head",
	["Heads"]        = "Head",
	["DynamicHeads"] = "Head",
	["Faces"]        = "Face",
}

local PROP_BAGIAN = {
	Head = true, Torso = true, LeftArm = true, RightArm = true,
	LeftLeg = true, RightLeg = true, Face = true, FaceAccessory = true,
}

-- Tipe aset make up: isinya Decal, bukan Accessory
local TIPE_MAKEUP = { [76] = true, [77] = true, [88] = true, [89] = true, [90] = true }

-- =============================================================================
-- 🔧 CACHE TIPE ASET
-- =============================================================================
local cacheTipe = {}

local function tipeAset(id)
	local angka = tonumber(id)
	if not angka or angka <= 0 then return nil end
	local tersimpan = cacheTipe[angka]
	if tersimpan ~= nil then
		return tersimpan or nil
	end
	local sukses, produk = pcall(function()
		return MarketplaceService:GetProductInfo(angka, Enum.InfoType.Asset)
	end)
	if sukses and produk then
		cacheTipe[angka] = produk.AssetTypeId or false
		return produk.AssetTypeId
	end
	cacheTipe[angka] = false
	return nil
end

local function angkaDari(nilai)
	local angka = tonumber(nilai)
	if angka and angka > 0 then return angka end
	if type(nilai) == "string" then
		return tonumber(string.match(nilai, "%d+"))
	end
	return nil
end

-- =============================================================================
-- 🔧 HELPER DESKRIPSI
-- =============================================================================
local function deskripsiSekarang(humanoid)
	local ok, desc = pcall(function()
		return humanoid:GetAppliedDescription()
	end)
	if ok then return desc end
	return nil
end

local function pakaiDeskripsi(humanoid, desc, label)
	-- 🆕 SATPAM: Cek apakah karakter sudah dihancurkan (misal karena user cepat klik Dialog)
	if not humanoid or not humanoid.Parent then
		return false -- Batalkan dengan tenang, tanpa error
	end

	local ok, err = pcall(function()
		humanoid:ApplyDescription(desc)
	end)

	if not ok then
		-- Hanya print jika karakternya masih ada (bukan karena dihancurkan)
		if humanoid.Parent then
			print("[PreviewBuilder] ApplyDescription gagal (" .. tostring(label) .. "):", tostring(err))
		end
		return false
	end
	return true
end

-- 🆕 Fungsi yang sempat hilang
local function validasiAccs(accs)
	local hasil = {}
	if type(accs) ~= "table" then return hasil end
	for i, acc in ipairs(accs) do
		if type(acc) == "table" and acc.AssetId then
			local entry = {
				AssetId = acc.AssetId,
				AccessoryType = acc.AccessoryType or Enum.AccessoryType.Hat,
			}
			if acc.IsLayered == true then
				entry.IsLayered = true
				entry.Order = acc.Order or i
			end
			table.insert(hasil, entry)
		end
	end
	return hasil
end


local function aksesoriFisik(clone)
	local hasil = {}
	for _, child in ipairs(clone:GetChildren()) do
		if child:IsA("Accessory") then
			local idAngka = tonumber(child:GetAttribute("KamarPasAssetId"))
			if idAngka and idAngka > 0 then
				table.insert(hasil, {
					AssetId = idAngka,
					AccessoryType = child.AccessoryType,
				})
			end
		end
	end
	return hasil
end

local function gabungAksesori(daftar, kandidat)
	local sudah = {}
	for _, acc in ipairs(daftar) do
		sudah[acc.AssetId] = true
	end
	for _, acc in ipairs(kandidat) do
		if acc.AssetId and not sudah[acc.AssetId] then
			local entry = {
				AssetId = acc.AssetId,
				AccessoryType = acc.AccessoryType or Enum.AccessoryType.Hat,
			}
			if acc.IsLayered == true then
				entry.IsLayered = true
				entry.Order = #daftar + 1
			end
			table.insert(daftar, entry)
			sudah[acc.AssetId] = true
		end
	end
end

local function deskripsiPunyaTubuhPenuh(desc)
	if not desc then return false end
	local torso = tonumber(desc.Torso) or 0
	local lengan = (tonumber(desc.LeftArm) or 0) + (tonumber(desc.RightArm) or 0)
	local kaki = (tonumber(desc.LeftLeg) or 0) + (tonumber(desc.RightLeg) or 0)
	return torso > 0 and lengan > 0 and kaki > 0
end

-- =============================================================================
-- 📦 AMBIL DESKRIPSI SEBUAH BUNDLE
-- =============================================================================
local function deskripsiBundle(idBundle)
	local okInfo, info = pcall(function()
		return AssetService:GetBundleDetailsAsync(idBundle)
	end)
	if not (okInfo and info) then
		print("[PreviewBuilder] GetBundleDetailsAsync gagal:", idBundle)
		return nil, nil
	end

	local outfitId = nil
	for _, bagian in ipairs(info.Items or {}) do
		if bagian.Type == "UserOutfit" then
			outfitId = bagian.Id
			break
		end
	end
	if not outfitId then
		print("[PreviewBuilder] Bundle tanpa UserOutfit:", idBundle)
		return nil, info
	end

	local okDesc, desc = pcall(function()
		return Players:GetHumanoidDescriptionFromOutfitIdAsync(outfitId)
	end)
	if not (okDesc and desc) then
		print("[PreviewBuilder] GetHumanoidDescriptionFromOutfitIdAsync gagal:", outfitId)
		return nil, info
	end

	return desc, info
end

-- =============================================================================
-- 👕 CLOTHING — PAKAIAN KLASIK & AKSESORI PAKAIAN
--
--    KENAPA TIDAK MEMBUAT INSTANCE SENDIRI LAGI
--    PantsTemplate / ShirtTemplate menuntut ID GAMBAR, sedangkan yang kita
--    punya adalah ID aset pakaian. Menulis "rbxassetid://<idAsetPakaian>"
--    membuat Roblox menolak dengan:
--        ContentId: rbxassetid://... failed due to:
--        Asset type does not match requested type
--    sehingga tidak ada pakaian yang menempel (gejala "item Clothing gagal").
--
--    Jadi aset dimuat server lewat InsertService, instance hasil muatnya
--    (yang sudah membawa template benar) diambil salinannya di sini, lalu
--    dipasang persis seperti Try di game: pakaian klasik MENIMPA yang lama,
--    aksesori pakaian MENUMPUK.
-- =============================================================================
-- =============================================================================
-- 🧵 AKSESORI YANG DIMUAT DARI SERVER (pakaian berlapis & make up)
--    Di server, PhysicalInstaller memulihkan AccessoryType dari nama attachment.
--    Di client, Humanoid:AddAccessory pada pratinjau (WorldModel) TIDAK pernah
--    membuat sambungan untuk aksesori yang dimuat dari cache — akibatnya item
--    melayang jauh di luar kamera. Jadi di sini: tentukan tipenya, coba jalur
--    engine, lalu sambung manual dengan Weld ke attachment tubuh.
-- =============================================================================
local PETA_TIPE_PAKAIAN_ASET = {
	ShirtAccessory      = Enum.AccessoryType.Shirt,
	PantsAccessory      = Enum.AccessoryType.Pants,
	TShirtAccessory     = Enum.AccessoryType.TShirt,
	JacketAccessory     = Enum.AccessoryType.Jacket,
	SweaterAccessory    = Enum.AccessoryType.Sweater,
	ShortsAccessory     = Enum.AccessoryType.Shorts,
	DressSkirtAccessory = Enum.AccessoryType.DressSkirt,
	LeftShoeAccessory   = Enum.AccessoryType.LeftShoe,
	RightShoeAccessory  = Enum.AccessoryType.RightShoe,
	ShoesAccessory      = Enum.AccessoryType.LeftShoe,
}

local PETA_TIPE_PAKAIAN_SUB = {
	Shirts         = Enum.AccessoryType.Shirt,
	ClassicShirts  = Enum.AccessoryType.Shirt,
	Pants          = Enum.AccessoryType.Pants,
	ClassicPants   = Enum.AccessoryType.Pants,
	TShirt         = Enum.AccessoryType.TShirt,
	ClassicTShirts = Enum.AccessoryType.TShirt,
	Jacket         = Enum.AccessoryType.Jacket,
	Sweater        = Enum.AccessoryType.Sweater,
	Shorts         = Enum.AccessoryType.Shorts,
	Dress          = Enum.AccessoryType.DressSkirt,
	Shoes          = Enum.AccessoryType.LeftShoe,
	Eyelashes      = Enum.AccessoryType.Eyelash,
	Eyebrow        = Enum.AccessoryType.Eyebrow,
}

-- Pemulihan tipe dari nama attachment (meniru SlotResolver di server).
local PETA_TIPE_DARI_ATTACHMENT = {
	HatAttachment          = Enum.AccessoryType.Hat,
	HairAttachment         = Enum.AccessoryType.Hair,
	FaceFrontAttachment    = Enum.AccessoryType.Face,
	FaceCenterAttachment   = Enum.AccessoryType.Face,
	NeckAttachment         = Enum.AccessoryType.Neck,
	ShoulderAttachment     = Enum.AccessoryType.Shoulder,
	FrontAttachment        = Enum.AccessoryType.Front,
	BackAttachment         = Enum.AccessoryType.Back,
	WaistFrontAttachment   = Enum.AccessoryType.Waist,
	WaistCenterAttachment  = Enum.AccessoryType.Waist,
	WaistBackAttachment    = Enum.AccessoryType.Waist,
	LeftFootAttachment     = Enum.AccessoryType.LeftShoe,
	RightFootAttachment    = Enum.AccessoryType.RightShoe,
	EyebrowAttachment      = Enum.AccessoryType.Eyebrow,
	EyelashAttachment      = Enum.AccessoryType.Eyelash,
	BodyFrontAttachment    = Enum.AccessoryType.Shirt,
	BodyBackAttachment     = Enum.AccessoryType.Shirt,
}

local function tipePakaianUntuk(item, subId)
	local dariAset = item and PETA_TIPE_PAKAIAN_ASET[item.Aset or ""]
	if dariAset then return dariAset end
	if subId and PETA_TIPE_PAKAIAN_SUB[subId] then return PETA_TIPE_PAKAIAN_SUB[subId] end
	return nil
end

local function cariAttachmentTubuh(karakter, nama)
	for _, bagian in ipairs(karakter:GetDescendants()) do
		if bagian:IsA("BasePart") then
			local att = bagian:FindFirstChild(nama)
			if att and att:IsA("Attachment") then
				return bagian, att
			end
		end
	end
	return nil, nil
end

-- Tempel aksesori secara fisik (Weld), meniru cara engine menyambung aksesori:
-- handle.CFrame * accAtt = bodyAtt.WorldCFrame
local function tempelAksesoriFisik(objek, humanoid)
	local karakter = humanoid and humanoid.Parent
	local handle = objek:FindFirstChild("Handle")
	if not (karakter and handle) then return false end

	local accAtt = handle:FindFirstChildOfClass("Attachment")
	if not accAtt then return false end

	local bagian, bodyAtt = cariAttachmentTubuh(karakter, accAtt.Name)
	if not bodyAtt then return false end

	pcall(function()
		handle.Anchored = false
		handle.Massless = true
		handle.CanCollide = false
	end)

	handle.CFrame = bodyAtt.WorldCFrame * accAtt.CFrame:Inverse()

	local weld = handle:FindFirstChild("KamarPasWeld")
	if not weld then
		weld = Instance.new("Weld")
		weld.Name = "KamarPasWeld"
		weld.Parent = handle
	end
	weld.Part0 = bagian
	weld.Part1 = handle
	weld.C0 = bodyAtt.CFrame
	weld.C1 = accAtt.CFrame
	return true
end

-- Pasang satu aksesori: pulihkan tipe → coba engine → sambung manual bila perlu.
local function pasangAksesori(objek, humanoid, subId, item)
	local handle = objek:FindFirstChild("Handle")
	if not handle then return false end

	if objek.AccessoryType == Enum.AccessoryType.Unknown then
		local accAtt = handle:FindFirstChildOfClass("Attachment")
		local tipe = tipePakaianUntuk(item, subId)
			or (accAtt and PETA_TIPE_DARI_ATTACHMENT[accAtt.Name])
		if tipe then
			pcall(function() objek.AccessoryType = tipe end)
		end
	end

	local ok = pcall(function()
		humanoid:AddAccessory(objek)
	end)
	if not ok then return false end

	-- Engine di client tidak menyambung aksesori hasil muat server → Weld manual.
	if not handle:FindFirstChildWhichIsA("RigidConstraint")
		and not handle:FindFirstChild("KamarPasWeld") then
		tempelAksesoriFisik(objek, humanoid)
	end
	return true
end

local function applyClothing(clone, humanoid, item, kategori, subId)
	local idAngka = angkaDari(item.Id)
	if not idAngka then return false end

	local info = PreviewInfo.minta("pakaian", idAngka)
	if info then
		local isi = PreviewInfo.ambilPakaian(idAngka)
		if isi then
			local dipasang = 0
			for _, objek in ipairs(isi.daftar) do
				if objek:IsA("Accessory") then
					if pasangAksesori(objek, humanoid, subId, item) then
						objek:SetAttribute("KamarPasAssetId", idAngka)
						dipasang = dipasang + 1
					else
						pcall(function() objek:Destroy() end)
					end
				elseif objek:IsA("Shirt") or objek:IsA("Pants") or objek:IsA("ShirtGraphic") then
					-- Pakaian klasik: hanya boleh satu per kelas → timpa
					for _, child in ipairs(clone:GetChildren()) do
						if child.ClassName == objek.ClassName then
							child:Destroy()
						end
					end
					objek.Parent = clone
					dipasang = dipasang + 1
				else
					pcall(function() objek:Destroy() end)
				end
			end
			if dipasang > 0 then return true end
		end
	end

	-- CADANGAN: cara lama (membuat instance sendiri). Tetap dipertahankan
	-- untuk keadaan server tidak menjawab, walau teksturnya bisa ditolak.
	local asetType = item.Aset or ""
	local kelas, templat
	if asetType == "Shirt" then
		kelas, templat = "Shirt", "ShirtTemplate"
	elseif asetType == "Pants" then
		kelas, templat = "Pants", "PantsTemplate"
	elseif asetType == "TShirt" then
		kelas, templat = "ShirtGraphic", "Graphic"
	else
		return false
	end

	for _, child in ipairs(clone:GetChildren()) do
		if child.ClassName == kelas then child:Destroy() end
	end

	local instance = Instance.new(kelas)
	local ok = pcall(function()
		instance[templat] = "rbxassetid://" .. idAngka
	end)
	if not ok then instance:Destroy(); return false end
	instance.Parent = clone
	return true
end

-- =============================================================================
-- 🙂 WAJAH / MAKE UP (DECAL DI KEPALA)
-- =============================================================================
local function applyDekalKepala(clone, idTekstur, nama)
	local head = clone:FindFirstChild("Head")
	if not (head and idTekstur) then return false end

	for _, child in ipairs(head:GetChildren()) do
		if child:IsA("Decal") and (child.Name == "face" or child.Name == nama) then
			child:Destroy()
		end
	end

	local dekal = Instance.new("Decal")
	dekal.Name = nama or "face"
	dekal.Texture = "rbxassetid://" .. tostring(idTekstur)
	dekal.Parent = head
	return true
end

local function applyMakeup(clone, humanoid, item, subId)
	local idAngka = angkaDari(item.Id)
	if not idAngka then return false end

	-- Isi aset make up hanya terbaca di server (Decal atau Accessory).
	local info = PreviewInfo.minta("makeup", idAngka)
	if not info then
		print("[PreviewBuilder] Isi make up tidak terbaca:", idAngka)
		return false
	end

	-- (a) Decal → ditempel di kepala, menggantikan wajah lama.
	if info.jenis == "decal" and info.id then
		return applyDekalKepala(clone, info.id, "face")
	end

	-- (b) Aksesori fisik (bulu mata / alis) → dipasang seperti FacesService.
	if info.jenis == "aksesori" then
		local acc = PreviewInfo.ambilAksesori(idAngka)
		if not acc then
			print("[PreviewBuilder] Aksesori make up belum siap:", idAngka)
			return false
		end
		if not pasangAksesori(acc, humanoid, subId, item) then
			pcall(function() acc:Destroy() end)
			return false
		end
		acc:SetAttribute("KamarPasAssetId", idAngka)
		return true
	end

	return false
end

-- =============================================================================
-- 🧍 BAGIAN TUBUH TUNGGAL
-- =============================================================================
local function propertiBagian(item, subId, tipe)
	if tipe and TIPE_KE_PROP[tipe] then
		local prop = TIPE_KE_PROP[tipe]
		if PROP_BAGIAN[prop] then return prop end
	end

	local teks = string.lower(tostring(item.Nama or ""))
	for _, peta in ipairs(PETA_NAMA_BAGIAN) do
		if string.find(teks, peta.kata, 1, true) then
			return peta.prop
		end
	end

	if subId and PETA_SUB_KE_PROP[subId] then
		return PETA_SUB_KE_PROP[subId]
	end
	return nil
end

	local function applyBodyPart(clone, humanoid, item, subId, tipe)
		-- 🆕 SATPAM
		if not clone or not clone.Parent then return false end

		local idAngka = angkaDari(item.Id)
		if not idAngka then return false end
	

	local prop = propertiBagian(item, subId, tipe)
	if not prop then return false end

	-- Kepala hanya boleh dari aset bertipe Head/DynamicHead (seperti BodyService)
	if prop == "Head" and tipe and tipe ~= 17 and tipe ~= 79 then
		print("[PreviewBuilder] Dilewati — bukan aset kepala:", item.Nama, "tipe:", tostring(tipe))
		return false
	end

	local desc = deskripsiSekarang(humanoid)
	if not desc then return false end

	local okSet = pcall(function()
		desc[prop] = idAngka
	end)
	if not okSet then return false end

	return pakaiDeskripsi(humanoid, desc, "bagian tubuh " .. prop)
end

-- =============================================================================
-- 🎩 AKSESORI
-- =============================================================================
local function accessoryType(item, kategori, subId, tipe)
	if tipe and TIPE_ACC[tipe] then return TIPE_ACC[tipe] end
	local nama = item.Aset or ""
	if TIPE_ASET_ACC_NAMA[nama] then return TIPE_ASET_ACC_NAMA[nama] end
	if PETA_KAT_KE_ACC[kategori] then return PETA_KAT_KE_ACC[kategori] end
	if subId and PETA_SUB_KE_ACC[subId] then return PETA_SUB_KE_ACC[subId] end
	return nil
end

local function applyAccessory(clone, humanoid, item, kategori, subId, tipe)
	-- 🆕 SATPAM
	if not clone or not clone.Parent then return false end

	local idAngka = tonumber(item.Id)
	local idAngka = angkaDari(item.Id)
	if not idAngka then return false end

	-- Wajah non-decal (tipe 42) dipasang lewat properti deskripsi.
	if tipe == 42 or item.Aset == "FaceAccessory" then
		local desc = deskripsiSekarang(humanoid)
		if not desc then return false end
		local okSet = pcall(function() desc.FaceAccessory = idAngka end)
		if not okSet then return false end
		return pakaiDeskripsi(humanoid, desc, "aksesori wajah")
	end

	local accType = accessoryType(item, kategori, subId, tipe)
	if not accType then
		return false
	end

	local desc = deskripsiSekarang(humanoid)
	if not desc then return false end

	local accs = validasiAccs(desc:GetAccessories(true))
	gabungAksesori(accs, aksesoriFisik(clone))

	local sudah = false
	for _, acc in ipairs(accs) do
		if acc.AssetId == idAngka then sudah = true; break end
	end
	if not sudah then
		table.insert(accs, { AssetId = idAngka, AccessoryType = accType })
	end

	local okSet, errSet = pcall(function()
		desc:SetAccessories(accs, true)
	end)
	if not okSet then
		print("[PreviewBuilder] SetAccessories gagal:", tostring(errSet))
		return false
	end

	return pakaiDeskripsi(humanoid, desc, "aksesori")
end

-- =============================================================================
-- 🧬 BUNDLE — TUBUH UTUH / KEPALA SAJA / TAMBAL PART
--    Klasifikasi di bawah MENIRU BodyService:_klasifikasiBundle di server,
--    supaya pratinjau hover berperilaku sama dengan Try di game:
--      • TUBUH  → ganti total (deskripsi bundle dipakai utuh)
--      • KEPALA → hanya Head (+Face); wajah & rambut lama dibersihkan
--      • TAMBAL → hanya bagian tubuh yang memang ada di bundle
-- =============================================================================
local PETA_BODY_PART_PERSIS = {
	["Head"]      = "Head",
	["Torso"]     = "Torso",
	["Left Arm"]  = "LeftArm",
	["Right Arm"] = "RightArm",
	["Left Leg"]  = "LeftLeg",
	["Right Leg"] = "RightLeg",
}

local function propertiDariNamaItem(nama)
	if type(nama) ~= "string" then return nil end
	local persis = PETA_BODY_PART_PERSIS[nama]
	if persis then return persis end
	local teks = string.lower(nama)
	for _, peta in ipairs(PETA_NAMA_BAGIAN) do
		if string.find(teks, peta.kata, 1, true) then
			return peta.prop
		end
	end
	return nil
end

local function asetAdalahKepala(id)
	local tipe = tipeAset(id)
	if tipe == nil then return nil end
	return tipe == 17 or tipe == 79
end

local function ambilProperti(desc, prop)
	local ok, nilai = pcall(function() return desc[prop] end)
	if ok then return nilai end
	return nil
end

local function klasifikasiBundle(jenisBundle, info, descOutfit)
	if jenisBundle == "DynamicHead" or jenisBundle == "DynamicHeadAvatar" then
		return "KEPALA"
	end

	local adaTubuh, adaKepala = false, false
	for _, bagian in ipairs(info.Items or {}) do
		local prop = propertiDariNamaItem(bagian.Name)
		if prop == "Head" then
			adaKepala = true
		elseif prop then
			adaTubuh = true
		end
	end

	if adaTubuh then
		if deskripsiPunyaTubuhPenuh(descOutfit) then return "TUBUH" end
		return "TAMBAL"
	end

	if adaKepala then return "KEPALA" end

	if descOutfit then
		if deskripsiPunyaTubuhPenuh(descOutfit) then return "TUBUH" end
		if (tonumber(ambilProperti(descOutfit, "Head")) or 0) > 0 then
			return "KEPALA"
		end
	end

	return "TAMBAL"
end

-- Kepala baru membawa wajahnya sendiri → decal wajah & rambut lama dilepas,
-- persis seperti BodyService r14.
local function pasangKepala(desc, descOutfit, info)
	local perubahan = {}

	local headVal = descOutfit and tonumber(ambilProperti(descOutfit, "Head")) or 0
	if headVal > 0 then perubahan.Head = headVal end

	if not perubahan.Head then
		for _, bagian in ipairs(info.Items or {}) do
			if bagian.Type == "Asset" and bagian.Id
				and asetAdalahKepala(bagian.Id) ~= false then
				perubahan.Head = bagian.Id
				break
			end
		end
	end

	if not perubahan.Head then return false end

	local faceVal = descOutfit and ambilProperti(descOutfit, "Face")
	if faceVal and faceVal ~= 0 and faceVal ~= "" then
		perubahan.Face = faceVal
	else
		perubahan.Face = 0
	end

	local hairVal = descOutfit and ambilProperti(descOutfit, "HairAccessory")
	if hairVal and hairVal ~= 0 and hairVal ~= "" then
		perubahan.HairAccessory = hairVal
	else
		perubahan.HairAccessory = 0
	end

	for prop, nilai in pairs(perubahan) do
		pcall(function() desc[prop] = nilai end)
	end
	return true
end

local function tambalPart(desc, descOutfit, info)
	local perubahan = {}
	local adaHeadBaru = false

	for _, bagian in ipairs(info.Items or {}) do
		if bagian.Type == "Asset" and bagian.Id then
			local prop = propertiDariNamaItem(bagian.Name)
			-- Kepala hanya boleh dari aset bertipe Head (17) / DynamicHead (79)
			if prop == "Head" and asetAdalahKepala(bagian.Id) == false then
				prop = nil
			end
			if prop then
				perubahan[prop] = bagian.Id
				if prop == "Head" then adaHeadBaru = true end
			end
		end
	end

	if descOutfit then
		if not perubahan.Head then
			local headVal = tonumber(ambilProperti(descOutfit, "Head")) or 0
			if headVal > 0 then
				perubahan.Head = headVal
				adaHeadBaru = true
			end
		end
		if not perubahan.Face then
			local faceVal = ambilProperti(descOutfit, "Face")
			if faceVal and faceVal ~= 0 and faceVal ~= "" then
				perubahan.Face = faceVal
			end
		end
	end

	if adaHeadBaru and perubahan.Face == nil then
		perubahan.Face = 0
	end

	if next(perubahan) == nil then return false end

	for prop, nilai in pairs(perubahan) do
		pcall(function() desc[prop] = nilai end)
	end
	return true
end

local function applyBundle(clone, humanoid, item, kategori)
	-- 🆕 SATPAM
	if not clone or not clone.Parent then return false end

	local idAngka = tonumber(item.Id)
	local idAngka = angkaDari(item.Id)
	if not idAngka then return false end

	local descBundle, info = deskripsiBundle(idAngka)
	if not (descBundle and info) then return false end

	local jenisBundle = (info.BundleType and info.BundleType.Name) or "BodyParts"

	-- Paket animasi yang BundleType-nya salah lapor → biar jalur animasi
	-- yang menangani (sama seperti cadangan di BodyService langkah 6).
	if jenisBundle == "Animations" then
		return false
	end

	local mode = klasifikasiBundle(jenisBundle, info, descBundle)

	-- 1) TUBUH — karakter diganti TOTAL
	if mode == "TUBUH" then
		local accs = validasiAccs(descBundle:GetAccessories(true))
		pcall(function() descBundle:SetAccessories(accs, true) end)
		if pakaiDeskripsi(humanoid, descBundle, "karakter utuh") then
			return true
		end
		mode = "TAMBAL"
	end

	local desc = deskripsiSekarang(humanoid)
	if not desc then return false end

	-- 2) KEPALA — hanya Head (+Face), rambut & wajah lama dibersihkan
	if mode == "KEPALA" then
		if not pasangKepala(desc, descBundle, info) then
			print("[PreviewBuilder] Bundle kepala tanpa aset Head:", item.Nama)
			return false
		end
		return pakaiDeskripsi(humanoid, desc, "kepala")
	end

	-- 3) TAMBAL PART — hanya bagian yang ada di bundle
	if not tambalPart(desc, descBundle, info) then
		print("[PreviewBuilder] Bundle tanpa perubahan:", item.Nama)
		return false
	end
	return pakaiDeskripsi(humanoid, desc, "tambal part")
end

-- =============================================================================
-- 🕺 ANIMASI
-- =============================================================================
function PreviewBuilder.animasiUntukItem(item, kategori)
	local tipe = item.Tipe or ""
	local asetType = item.Aset or ""
	local idAngka = angkaDari(item.Id)
	if not idAngka then return nil end

	-- Emote: ID animasi sebenarnya ada DI DALAM aset emote.
	if asetType == "EmoteAnimation" then
		local info = PreviewInfo.minta("animasi", idAngka)
		if info and info.semua and #info.semua > 0 then
			return info.semua
		end
		return nil
	end

	-- Paket animasi: field animasi pada deskripsi bundle juga merupakan ASET
	-- pembungkus, jadi ID di dalamnya harus diselesaikan dulu (sama seperti
	-- emote). Daftar ID dikembalikan supaya client bisa mencoba satu per satu.
	if tipe == "Bundle" then
		local desc = deskripsiBundle(idAngka)
		if desc then
			for _, prop in ipairs({ "IdleAnimation", "WalkAnimation", "RunAnimation" }) do
				local nilai = tonumber(desc[prop]) or 0
				if nilai > 0 then
					local info = PreviewInfo.minta("animasi", nilai)
					if info and info.semua and #info.semua > 0 then
						return info.semua
					end
				end
			end
		end
		return nil
	end

	return nil
end

-- =============================================================================
-- 🚀 PUBLIK: BANGUN
--    Mengembalikan tabel: { ok = boolean, jenis = string, animasi = number? }
-- =============================================================================
function PreviewBuilder.bangun(clone, humanoid, item, kategori, subId)
	local hasil = { ok = false, jenis = "tidak-dikenal", animasi = nil }
	if not (clone and humanoid and item) then return hasil end

	local asetType = item.Aset or ""
	local tipeItem = item.Tipe or ""
	local tipe = tipeAset(item.Id)

	-- 1) ANIMASI — tidak mengubah karakter, hanya mengembalikan ID untuk diputar
	if asetType == "EmoteAnimation"
		or (tipeItem == "Bundle" and (kategori == "Kotak_Animations" or kategori == "Animations")) then
		hasil.ok = true
		hasil.jenis = "animasi"
		hasil.animasi = PreviewBuilder.animasiUntukItem(item, kategori)
		return hasil
	end

	-- 2) BUNDLE
	if tipeItem == "Bundle" then
		hasil.jenis = "bundle"
		hasil.ok = applyBundle(clone, humanoid, item, kategori)
		if not hasil.ok then
			-- Cadangan (meniru BodyService langkah 6): sebagian paket animasi
			-- melaporkan BundleType = BodyParts, jadi jalur tubuh tidak
			-- menghasilkan apa pun. Coba jalur animasi sebelum menyerah.
			local daftarAnim = PreviewBuilder.animasiUntukItem(item, kategori)
			if daftarAnim and #daftarAnim > 0 then
				hasil.ok = true
				hasil.jenis = "animasi"
				hasil.animasi = daftarAnim
			end
		end
		return hasil
	end

	-- 3) CLOTHING CLASSIC + CLOTHING-ACCESSORY
	--    Shirt/Pants/TShirt di SEMUA kategori.
	--    Clothing-Accessory (JacketAccessory, SweaterAccessory, dll) juga
	--    lewat jalur ini MESKIPUN muncul di All Items, bukan cuma di
	--    Kotak_Clothing. Tanpa ini, item tersebut gagal di All Items karena
	--    jatuh ke jalur aksesori biasa yang tidak kenal tipe clothing-accessory.
	local TIPE_CLOTHING_ACC = {
		ShirtAccessory      = true,
		PantsAccessory      = true,
		TShirtAccessory     = true,
		JacketAccessory     = true,
		SweaterAccessory    = true,
		ShortsAccessory     = true,
		DressSkirtAccessory = true,
		LeftShoeAccessory   = true,
		RightShoeAccessory  = true,
		ShoesAccessory      = true,
	}
	if asetType == "Shirt" or asetType == "Pants" or asetType == "TShirt"
		or TIPE_CLOTHING_ACC[asetType]
		or (kategori == "Kotak_Clothing" and tipeItem ~= "Bundle") then
		hasil.jenis = "clothing"
		hasil.ok = applyClothing(clone, humanoid, item, kategori, subId)
		return hasil
	end

	-- 4) MAKE UP (Decal di kepala)
	if (tipe and TIPE_MAKEUP[tipe]) or asetType == "EyelashAccessory" or asetType == "EyebrowAccessory" then
		hasil.jenis = "makeup"
		hasil.ok = applyMakeup(clone, humanoid, item, subId)
		return hasil
	end

	-- 5) BAGIAN TUBUH TUNGGAL
	if (tipe and TIPE_KE_PROP[tipe])
		or asetType == "Head" or asetType == "Torso"
		or asetType == "LeftArm" or asetType == "RightArm"
		or asetType == "LeftLeg" or asetType == "RightLeg" then
		hasil.jenis = "bagian tubuh"
		hasil.ok = applyBodyPart(clone, humanoid, item, subId, tipe)
		if not hasil.ok then
			-- tipe tidak dikenal tapi namanya jelas: tetap coba
			hasil.ok = applyBodyPart(clone, humanoid, item, subId, nil)
		end
		return hasil
	end

	-- 6) WAJAH DECAL
	if asetType == "Face" or tipe == 18 then
		hasil.jenis = "wajah"
		local idAngka = angkaDari(item.Id)
		hasil.ok = idAngka and applyDekalKepala(clone, idAngka, "face") or false
		return hasil
	end

	-- 7) AKSESORI (termasuk Hair, Hats, Glasses, Neck, Back, Waist, Aura)
	hasil.jenis = "aksesori"
	hasil.ok = applyAccessory(clone, humanoid, item, kategori, subId, tipe)
	return hasil
end

return PreviewBuilder
