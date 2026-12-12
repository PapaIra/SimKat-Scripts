-- =============================================================================
-- CATATAN VERSI - perbaikan Take Off 2026-12-01
--
-- Perubahan:
--   - Pakaian dicocokkan lewat SLOT, bukan id: desc.Pants (asset id 7470255808)
--   -   berbeda dari PantsTemplate (id tekstur 7470255799).
--   - slotTarget disimpulkan dari properti deskripsi bila klien tidak mengirimnya.
-- =============================================================================
-- =============================================================================
-- CATATAN VERSI - sesi perbaikan 2026-11-28 s/d 2026-11-30
-- Konstanta versi modul: v2.0-sprint2b (tidak diubah)
--
-- Perubahan sesi ini:
--   - Pencocokan aksesori HANYA berdasarkan id (dulu juga tipe: bisa menghapus semua tipe sama).
--   - Pengenalan objek lewat penanda DariDeskripsi, MeshPart, dan template pakaian.
--   - potretAwal + potretSlot: memulihkan aksesori/rambut lain yang ikut hilang.
--   - Langkah 5 penyelaras dipindahkan ke hapus() (sebelumnya salah tempat di init()).
-- =============================================================================
-- 🚫 BAWAAN REMOVER — HAPUS ITEM BAWAAN DARI KARAKTER UNTUK KAMAR PAS V2
--    ModuleScript di ServerScriptService.Core
-- =============================================================================
--
--  TANGGUNG JAWAB
--    Menghapus item bawaan (bagian dari avatar asli pemain, bukan Try) dari
--    karakter. Dua jalur:
--      1. Buang dari HumanoidDescription (properti bernama + daftar aksesori)
--      2. Singkirkan objek fisik yang cocok (ESCROW, bukan Destroy — r19)
--
--  KEUNTUNGAN vs V1
--    - V1: ~130 baris di dalam UtilKamarPas
--    - V2: 1 modul khusus
--    - Escrow fisik (r19) jadi jelas: titipkan ke state.fisikAsli
--
--  PENTING (r19)
--    Aksesori yang HANYA ADA SEBAGAI OBJEK FISIK (id palsu "karakter_acc:...")
--    tidak bisa dibangun ulang dari deskripsi. Kalau di-Destroy, Reset TIDAK
--    BISA memulihkannya. Karena itu objek fisik di-ESCROW (Parent = nil,
--    disimpan di state.fisikAsli), bukan di-Destroy.
--
--  CARA PAKAI
--    local BawaanRemover = require(...Core.BawaanRemover)
--    BawaanRemover.init({ Logger=..., ... })
--
--    BawaanRemover.hapus(pemain, karakter, assetId, dataItem)
--
--  API PUBLIK
--    BawaanRemover.init(deps)
--    BawaanRemover.hapus(pemain, karakter, assetId, dataItem) → ok, err
-- =============================================================================

local BawaanRemover = {}

-- =============================================================================
-- 🔗 DEPENDENSI
-- =============================================================================
local Logger = nil
local EventBus = nil
local PlayerStateStore = nil
local SlotResolver = nil
local BaselineManager = nil
local DescriptionManager = nil
local PhysicalInstaller = nil

-- =============================================================================
-- 📋 KONSTANTA
-- =============================================================================
local PROP_DAFTAR_AKSESORI = {
	"HairAccessory", "HatAccessory", "FaceAccessory", "NeckAccessory",
	"ShouldersAccessory", "FrontAccessory", "BackAccessory", "WaistAccessory",
	"EyebrowAccessory", "EyelashAccessory",
}

local PROP_TUNGGAL = {
	"Shirt", "Pants", "GraphicTShirt", "Face",
	"Head", "Torso", "LeftArm", "RightArm", "LeftLeg", "RightLeg",
}

-- Kelas objek fisik → properti deskripsi yang diwakilinya.
-- Dipakai untuk mencocokkan pakaian lewat SLOT (lihat catatan di bawah).
local PAKAIAN_DARI_KELAS = {
	Shirt        = "Shirt",
	Pants        = "Pants",
	ShirtGraphic = "GraphicTShirt",
}

-- =============================================================================
-- 🔧 HELPER
-- =============================================================================
local function bacaProp(desc, prop)
	local sukses, nilai = pcall(function()
		return desc[prop]
	end)
	if sukses then return nilai end
	return nil
end

-- =============================================================================
-- ⚙️ API: Inisialisasi
-- =============================================================================
function BawaanRemover.init(deps)
	deps = deps or {}
	Logger = deps.Logger
	EventBus = deps.EventBus
	PlayerStateStore = deps.PlayerStateStore
	SlotResolver = deps.SlotResolver
	BaselineManager = deps.BaselineManager
	DescriptionManager = deps.DescriptionManager
	PhysicalInstaller = deps.PhysicalInstaller

	if Logger then
		Logger.info("BawaanRemover", "Diinisialisasi")
	end
	return true
end

-- =============================================================================
-- 🚫 API: Hapus Item Bawaan
-- =============================================================================
function BawaanRemover.hapus(pemain, karakter, assetId, dataItem)
	local humanoid = karakter and karakter:FindFirstChildOfClass("Humanoid")
	if not humanoid then return false, "Humanoid tidak ada" end

	-- Garis dasar dirujuk SEBELUM item bawaan dihapus
	BaselineManager.catatGarisDasar(pemain, karakter)

	local idAngka = tonumber(assetId)
	local tipeAksesori = dataItem and dataItem.accessoryType
	local slotDiminta = dataItem and (dataItem.slotKunci or dataItem.slot)

	-- ⚠️ Deskripsi HARUS diambil SEBELUM dipakai. Versi sebelumnya memakai
	--    `desc` di bawah ini padahal variabelnya baru dideklarasikan setelahnya
	--    → "attempt to index nil with 'Pants'" (exception saat Take Off bawaan).
	local sukses, desc = pcall(function()
		return humanoid:GetAppliedDescription()
	end)
	if not (sukses and desc) then return false, "Gagal ambil deskripsi" end

	-- Slot TARGET untuk pencocokan pakaian: "cloth:Pants" → "Pants",
	-- atau langsung "desc:Pants" → "Pants".
	local slotTarget = nil
	if slotDiminta then
		local bersih = tostring(slotDiminta):gsub("^desc:", ""):gsub("^cloth:", "")
		if PAKAIAN_DARI_KELAS[bersih] then
			slotTarget = bersih
		elseif bersih == "Shirt" or bersih == "Pants" or bersih == "GraphicTShirt" then
			slotTarget = bersih
		end
	end

	-- Kalau slot tidak dikirim klien, simpulkan dari properti deskripsi yang
	-- benar-benar memuat id ini. Satu slot = satu pakaian.
	if not slotTarget and idAngka then
		for _, prop in pairs(PAKAIAN_DARI_KELAS) do
			if tonumber(bacaProp(desc, prop)) == idAngka then
				slotTarget = prop
				break
			end
		end
	end

	-- 📸 Potret aksesori SEBELUM apa pun diubah. Dipakai di langkah 4 untuk
	--    memulihkan aksesori yang ikut hilang padahal tidak diminta dilepas.
	local potretAwal = {}
	local potretSlot = {}
	do
		local okPotret, daftarAwal = pcall(function()
			return desc:GetAccessories(true)
		end)
		if okPotret and type(daftarAwal) == "table" then
			potretAwal = daftarAwal
		end

		-- 📸 Nilai slot aksesori juga dipotret. Rambut seperti "Short Wolfcut"
		--    hidup di properti slot (HairAccessory), BUKAN di daftar aksesori.
		--    Melepas item lain bisa ikut menjatuhkannya tanpa terlihat di daftar,
		--    sehingga tanpa potret ini ia tidak akan pernah dipulihkan.
		for _, prop in ipairs(PROP_DAFTAR_AKSESORI) do
			local nilai = bacaProp(desc, prop)
			if nilai ~= nil and tostring(nilai) ~= "" and tostring(nilai) ~= "0" then
				potretSlot[prop] = tostring(nilai)
			end
		end
	end
	local jumlahPulih = 0

	-- Kunci khusus bawaan
	local kunciCatatan = "bawaan:" .. tostring(assetId)

	-- =========================================================================
	-- 1. Buang dari properti bernama
	-- =========================================================================
	local perubahan = {}

	if idAngka then
		for _, prop in ipairs(PROP_DAFTAR_AKSESORI) do
			local isi = bacaProp(desc, prop)
			if isi and tostring(isi) ~= "" and tostring(isi) ~= "0" then
				local sisa = {}
				local kena = false
				for potong in string.gmatch(tostring(isi), "[^,]+") do
					if tonumber(potong) == idAngka then
						kena = true
					else
						table.insert(sisa, potong)
					end
				end
				if kena then
					perubahan[prop] = (#sisa > 0) and table.concat(sisa, ",") or ""
				end
			end
		end

		for _, prop in ipairs(PROP_TUNGGAL) do
			if tonumber(bacaProp(desc, prop)) == idAngka then
				perubahan[prop] = 0
			end
		end
	end

	local ubahProperti = false
	if next(perubahan) ~= nil then
		if DescriptionManager.pasang(
			pemain, karakter, kunciCatatan, "Bawaan", perubahan
			) then
			ubahProperti = true

			-- 🧾 Catat properti yang DIBUANG secara permanen.
			--
			--    Tanpa catatan ini, rekaman deskripsi tetap memuat properti
			--    tersebut (atau klien membacanya lagi dari deskripsi avatar
			--    Roblox), sehingga item baseline yang sudah di-Take Off MUNCUL
			--    KEMBALI di panel setelah rejoin. Hanya Reset yang boleh
			--    mengembalikannya.
			if PlayerStateStore and type(PlayerStateStore.catatBawaanDibuang) == "function" then
				for prop in pairs(perubahan) do
					pcall(function() PlayerStateStore.catatBawaanDibuang(pemain, prop) end)
				end
			end
		end
	end

	-- =========================================================================
	-- 2. Buang dari DAFTAR AKSESORI
	-- =========================================================================
	local ubahAksesori = false
	do
		local suksesDesc2, desc2 = pcall(function()
			return humanoid:GetAppliedDescription()
		end)

		if suksesDesc2 and desc2 then
			local suksesGet, daftar = pcall(function()
				return desc2:GetAccessories(true)
			end)

			if suksesGet and type(daftar) == "table" then
				local sisa = {}
				local kena = false

				for _, entri in ipairs(daftar) do
					local cocok = false

					-- 🔒 HANYA id yang cocok.
					--    Dulu di sini ada pencocokan berdasarkan TIPE aksesori, dan
					--    itu berbahaya: satu Take Off akan membuang SEMUA aksesori
					--    bertipe sama — termasuk aksesori milik karakter Try itu
					--    sendiri (gejala: karakter jadi botak). Take Off harus
					--    melepas aset yang DITUJU saja.
					if idAngka and tonumber(entri.AssetId) == idAngka then
						cocok = true
					end

					if cocok then
						kena = true
					else
						table.insert(sisa, entri)
					end
				end

				if kena then
					local suksesSet = pcall(function()
						desc2:SetAccessories(sisa, true)
					end)
					if suksesSet then
						local suksesApply = pcall(function()
							humanoid:ApplyDescription(desc2)
						end)
						if suksesApply then
							ubahAksesori = true
							PhysicalInstaller.pulihkanSemua(pemain, karakter)
						end
					end
				end
			end
		end
	end

	-- =========================================================================
	-- 3. Singkirkan objek fisik BAWAAN yang cocok (ESCROW, bukan Destroy — r19)
	-- =========================================================================
	local jumlahFisik = 0
	local jumlahTitip = 0
	local stateFisik = PlayerStateStore.get(pemain)

	for _, o in ipairs(karakter:GetChildren()) do
		if not o:GetAttribute("DariKamarPas") then
			local cocok = false

			if idAngka then
				-- (a) Objek yang dibentuk BodyService dari deskripsi membawa id ini.
				if o:GetAttribute("DariDeskripsi") == tostring(idAngka) then
					cocok = true
				end

				-- (b) Cocokkan lewat mesh Handle.
				--     Aset modern memakai Handle bertipe MeshPart, bukan
				--     SpecialMesh. Dulu pemeriksaan ini meleset untuk aset seperti
				--     itu, sehingga objeknya tidak pernah dilepas — panel bilang
				--     "Lepas" tetapi asetnya tetap menempel di karakter.
				if not cocok then
					local handle = o:FindFirstChild("Handle")
					local meshId = nil
					if handle then
						if handle:IsA("MeshPart") then
							meshId = handle.MeshId
						else
							local special = handle:FindFirstChildOfClass("SpecialMesh")
							meshId = special and special.MeshId or nil
						end
					end
					if meshId and meshId ~= "" then
						if tonumber(string.match(meshId, "%d+")) == idAngka then
							cocok = true
						end
					end
				end

				-- (c) PAKAIAN FISIK: id asetnya ada di TEMPLATE, bukan di mesh.
				--
				--     BodyService membentuk ulang baju/celana sebagai objek fisik
				--     (Shirt / Pants / ShirtGraphic). Objek seperti itu tidak punya
				--     Handle maupun mesh, sehingga pemeriksaan (a) dan (b) SELALU
				--     meleset. Akibatnya Take Off entri baseline "tidak berfungsi"
				--     setelah pemain berganti karakter: panel dan deskripsi sudah
				--     bersih, tetapi baju masih terlihat di game dan di Cermin —
				--     baru hilang setelah Respawn, karena karakter dibangun ulang.
				if not cocok then
					local urlTemplate = nil
					if o:IsA("Shirt") then
						urlTemplate = o.ShirtTemplate
					elseif o:IsA("Pants") then
						urlTemplate = o.PantsTemplate
					elseif o:IsA("ShirtGraphic") then
						urlTemplate = o.Graphic
					end

					if urlTemplate and urlTemplate ~= "" then
						if tonumber(string.match(tostring(urlTemplate), "%d+")) == idAngka then
							cocok = true
						end
					end
				end
			end

			if not cocok and slotDiminta then
				if SlotResolver.slotDariObjek(o) == slotDiminta then
					cocok = true
				end
			end

			-- 🧥 PAKAIAN FISIK: cocokkan lewat SLOT, bukan id.
			--
			--    desc.Pants berisi ASSET ID (7470255808), sedangkan objek
			--    Pants.PantsTemplate berisi ID TEKSTUR (7470255799). Dua angka yang
			--    berbeda, jadi pencocokan id SELALU meleset untuk pakaian yang
			--    dibuat engine. Akibatnya Take Off pakaian bawaan menjawab
			--    "tidak ditemukan di avatar" — panel tidak dikabari dan item tetap
			--    tampil walau sudah hilang dari karakter.
			--
			--    Satu slot hanya punya satu pakaian, jadi slot = penanda yang tepat.
			if not cocok then
				local slotProp = PAKAIAN_DARI_KELAS[o.ClassName]
				if slotProp and slotProp == slotTarget then
					cocok = true
				end
			end

			if cocok and (o:IsA("Accessory") or o:IsA("Shirt")
				or o:IsA("Pants") or o:IsA("ShirtGraphic")) then
				-- 🩹 r19 — titipkan, jangan hancurkan
				local slotObjek = SlotResolver.slotDariObjek(o)
				if slotObjek and stateFisik then
					local daftarAsli = stateFisik.fisikAsli[slotObjek]
					if not daftarAsli then
						daftarAsli = {}
						stateFisik.fisikAsli[slotObjek] = daftarAsli
					end
					o.Parent = nil
					table.insert(daftarAsli, o)
					jumlahTitip = jumlahTitip + 1
				else
					o:Destroy()
				end
				jumlahFisik = jumlahFisik + 1
			end
		end
	end

	if not ubahProperti and not ubahAksesori and jumlahFisik == 0 then
		return false, "Item bawaan tidak ditemukan di avatar"
	end

	-- =========================================================================
	-- 4. 🩹 PULIHKAN AKSESORI LAIN YANG IKUT HILANG
	--
	--    Satu aset bisa hidup di tiga perwakilan berbeda: properti slot
	--    (mis. HairAccessory), daftar aksesori, dan objek fisik hasil
	--    ApplyDescription. Memutasi salah satunya bisa ikut menjatuhkan yang
	--    lain — pemain melepas satu item, tetapi karakter kehilangan lebih
	--    banyak (gejala: botak). Apa pun yang HILANG tanpa diminta dipasang
	--    kembali di sini, supaya Take Off hanya menghilangkan yang dituju.
	-- =========================================================================
	if idAngka and #potretAwal > 0 then
		local suksesD3, desc3 = pcall(function()
			return humanoid:GetAppliedDescription()
		end)

		if suksesD3 and desc3 then
			local ok3, sesudah = pcall(function()
				return desc3:GetAccessories(true)
			end)

			if ok3 and type(sesudah) == "table" then
				local masihAda = {}
				for _, entri in ipairs(sesudah) do
					local id = tonumber(entri.AssetId)
					if id then masihAda[id] = true end
				end

				local pulih = {}
				for _, entri in ipairs(potretAwal) do
					local id = tonumber(entri.AssetId)
					if id and id ~= idAngka and not masihAda[id] then
						table.insert(pulih, entri)
						masihAda[id] = true
					end
				end

				if #pulih > 0 then
					local gabung = {}
					for _, entri in ipairs(sesudah) do table.insert(gabung, entri) end
					for _, entri in ipairs(pulih) do table.insert(gabung, entri) end

					local okSet = pcall(function()
						desc3:SetAccessories(gabung, true)
					end)

					if okSet then
						local okApply = pcall(function()
							humanoid:ApplyDescription(desc3)
						end)
						if okApply then
							jumlahPulih = #pulih
							pcall(function()
								PhysicalInstaller.pulihkanSemua(pemain, karakter)
							end)
						end
					end
				end
			end
		end
	end

	-- =========================================================================
	-- 4b. 🩹 PULIHKAN NILAI SLOT AKSESORI YANG IKUT HILANG
	--
	--     Langkah 4 hanya menangani DAFTAR aksesori. Rambut seperti "Short
	--     Wolfcut" hidup di properti slot (HairAccessory), sehingga melepas baju
	--     bisa ikut menjatuhkannya tanpa pernah terpulihkan — pemain melihat
	--     rambutnya hilang padahal hanya baju yang diminta lepas.
	--
	--     Hanya slot yang HILANG dan BUKAN target yang dikembalikan.
	-- =========================================================================
	if idAngka then
		local suksesS, descS = pcall(function()
			return humanoid:GetAppliedDescription()
		end)

		if suksesS and descS then
			local ubahSlot = {}
			local jumlahSlot = 0

			for prop, nilaiAwal in pairs(potretSlot) do
				local sekarang = bacaProp(descS, prop)
				local kosongSekarang = (sekarang == nil)
					or tostring(sekarang) == "" or tostring(sekarang) == "0"

				-- Kalau slot ini yang memang diminta dilepas, jangan dipulihkan
				local idAwal = tonumber(string.match(nilaiAwal, "%d+"))
				local iniTarget = (idAwal == idAngka)
					or (slotDiminta ~= nil and prop == (tostring(slotDiminta):gsub("^desc:", "")))

				if kosongSekarang and not iniTarget then
					ubahSlot[prop] = nilaiAwal
					jumlahSlot = jumlahSlot + 1
				end
			end

			if jumlahSlot > 0 then
				local okPulihSlot = pcall(function()
					for prop, nilai in pairs(ubahSlot) do
						descS[prop] = nilai
					end
				end)

				if okPulihSlot then
					local okApplySlot = pcall(function()
						humanoid:ApplyDescription(descS)
					end)
					if okApplySlot then
						jumlahPulih = jumlahPulih + jumlahSlot
						pcall(function()
							PhysicalInstaller.pulihkanSemua(pemain, karakter)
						end)
					end
				end
			end
		end
	end

	-- =========================================================================
	-- 5. 🧭 SELARASKAN OBJEK FISIK DENGAN DESKRIPSI
	--
	--    Deskripsi adalah SUMBER KEBENARAN TUNGGAL. Setelah item dilepas dari
	--    deskripsi, objek fisik yang masih mewakilinya tidak boleh tertinggal,
	--    dan aksesori yang tercatat tetapi belum berwujud harus dibentuk.
	-- =========================================================================
	local selarasDibentuk, selarasDibuang = 0, 0
	if PhysicalInstaller and type(PhysicalInstaller.selaraskanAksesori) == "function" then
		local okSelaras, a, b = pcall(function()
			return PhysicalInstaller.selaraskanAksesori(pemain, karakter)
		end)

		if okSelaras then
			selarasDibentuk = a or 0
			selarasDibuang = b or 0
		elseif Logger then
			Logger.warn("BawaanRemover", "Selaras aksesori gagal:", tostring(a))
		end
	end

	if Logger then
		Logger.info("BawaanRemover", "Item bawaan dihilangkan:", assetId,
			"| properti:", ubahProperti,
			"| daftar aksesori:", ubahAksesori,
			"| objek fisik:", jumlahFisik,
			"| dititipkan untuk Reset:", jumlahTitip,
			"| aksesori lain dipulihkan:", jumlahPulih,
			"| selaras dibentuk:", selarasDibentuk,
			"| selaras dibuang:", selarasDibuang)
	end

	if EventBus then
		EventBus.emit("bawaan:removed", {
			pemain = pemain,
			assetId = assetId,
			fisikDititip = jumlahTitip,
		})
	end

	return true
end

-- =============================================================================
-- 🏷️ PENANDA VERSI
-- =============================================================================
BawaanRemover.VERSI = "v2.0-sprint2b"

return BawaanRemover