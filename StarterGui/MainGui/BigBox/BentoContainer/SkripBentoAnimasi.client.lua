-- =============================================================================
-- 🎬 SKRIP BENTO ANIMASI — SLIDE SAMPEL VARIATIF
-- =============================================================================

local TweenService      = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ambilKatalog = ReplicatedStorage:WaitForChild("AmbilKatalog")
local bento        = script.Parent

-- =============================================================================
-- ⚙️ KONFIGURASI
-- =============================================================================
local DURASI_MASUK   = 1
local DURASI_DIAM    = 4
local DURASI_KELUAR  = 1
local DURASI_FADE    = 0.3
local DELAY_ANTAR    = 0.3
local SAMPEL_PER_SPEC = 3
local PADDING_X      = 8
local PADDING_Y      = 8

-- =============================================================================
-- ⚙️ KONFIGURASI SAMPEL PER KATEGORI (VARIATIF)
-- =============================================================================
local SAMPEL_KATEGORI = {
	["Kotak_Faces"] = {
		{ kategori = "Kotak_Faces", subId = "All" },
		{ kategori = "Kotak_Faces", subId = "All", keyword = "anime" },
		{ kategori = "Kotak_Faces", subId = "All", keyword = "cute" },
		{ kategori = "Kotak_Faces", subId = "All", keyword = "realistic" },
	},
	["Kotak_Clothing"] = {
		{ kategori = "Kotak_Clothing", subId = "All" },
		{ kategori = "Kotak_Clothing", subId = "ClassicShirts" },
		{ kategori = "Kotak_Clothing", subId = "Jacket" },
		{ kategori = "Kotak_Clothing", subId = "All", keyword = "dress" },
		{ kategori = "Kotak_Clothing", subId = "All", keyword = "hoodie" },
	},
	["Kotak_All_Items"] = {
		{ kategori = "Kotak_All_Items", subId = "All" },
		{ kategori = "Kotak_Clothing", subId = "All", keyword = "full body" },
		{ kategori = "Kotak_Accessories", subId = "Back", keyword = "wing" },
		{ kategori = "Kotak_Accessories", subId = "Waist", keyword = "aura" },
		{ kategori = "Kotak_Clothing", subId = "All", keyword = "shoes" },
		{ kategori = "Kotak_Clothing", subId = "Jacket" },
		{ kategori = "Kotak_Hair", subId = "All" },
		{ kategori = "Kotak_Faces", subId = "All" },
	},
	["Kotak_Hair"] = {
		{ kategori = "Kotak_Hair", subId = "All" },
		{ kategori = "Kotak_Hair", subId = "All", keyword = "short" },
		{ kategori = "Kotak_Hair", subId = "All", keyword = "long" },
		{ kategori = "Kotak_Hair", subId = "All", keyword = "anime" },
		{ kategori = "Kotak_Hair", subId = "All", keyword = "curly" },
	},
	["Kotak_Accessories"] = {
		{ kategori = "Kotak_Accessories", subId = "All" },
		{ kategori = "Kotak_Accessories", subId = "Hats" },
		{ kategori = "Kotak_Accessories", subId = "Back", keyword = "wing" },
		{ kategori = "Kotak_Accessories", subId = "Waist", keyword = "aura" },
		{ kategori = "Kotak_Accessories", subId = "Neck" },
		{ kategori = "Kotak_Accessories", subId = "Shoulder" },
	},
	["Kotak_Animations"] = {
		{ kategori = "Kotak_Animations", subId = "All" },
		{ kategori = "Kotak_Animations", subId = "All", keyword = "dance" },
		{ kategori = "Kotak_Animations", subId = "All", keyword = "idle" },
		{ kategori = "Kotak_Animations", subId = "All", keyword = "emote" },
	},
}

-- =============================================================================
-- 🎨 BIKIN SLOT SAMPEL
-- =============================================================================
local function bikinSlotSampel(kotak)
	local existing = kotak:FindFirstChild("SampelSlot")
	if existing then
		return existing, existing:FindFirstChild("Gambar")
	end

	local wadah = Instance.new("Frame")
	wadah.Name = "SampelSlot"
	wadah.BackgroundTransparency = 1
	wadah.Size = UDim2.new(1, -PADDING_X * 2, 1, -PADDING_Y * 2)
	wadah.Position = UDim2.new(0, PADDING_X, 0, PADDING_Y)
	wadah.ClipsDescendants = true
	wadah.ZIndex = 1
	wadah.Parent = kotak

	local img = Instance.new("ImageLabel")
	img.Name = "Gambar"
	img.BackgroundTransparency = 1
	img.Size = UDim2.new(1, 0, 1, 0)
	img.Position = UDim2.new(0, 0, 0, 0)
	img.ScaleType = Enum.ScaleType.Fit
	img.ZIndex = 2
	img.Image = ""
	img.ImageTransparency = 1   -- mulai transparan
	img.Parent = wadah

	kotak.ClipsDescendants = true

	return wadah, img
end

-- =============================================================================
-- 🖼️ FORMAT GAMBAR
-- =============================================================================
local function alamatGambar(item)
	local tipe = (item.Tipe == "Bundle") and "BundleThumbnail" or "Asset"
	return string.format("rbxthumb://type=%s&id=%d&w=150&h=150", tipe, item.Id)
end

-- =============================================================================
-- 🎬 ANIMASI SLIDE + FADE
-- =============================================================================
local function tampilkanSampel(wadah, img, gambar)
	-- Set gambar + transparan
	img.Image = gambar
	img.ImageTransparency = 1

	-- FASE 0: Fade in (0.3s)
	TweenService:Create(
		img,
		TweenInfo.new(DURASI_FADE, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ ImageTransparency = 0 }
	):Play()

	-- FASE 1: Slide masuk dari kanan (1s)
	wadah.Position = UDim2.new(1, 0, 0, PADDING_Y)
	local tweenMasuk = TweenService:Create(
		wadah,
		TweenInfo.new(DURASI_MASUK, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Position = UDim2.new(0, PADDING_X, 0, PADDING_Y) }
	)
	tweenMasuk:Play()
	tweenMasuk.Completed:Wait()

	-- FASE 2: Diam (4s)
	task.wait(DURASI_DIAM)

	-- FASE 3: Slide keluar ke kiri (1s)
	local tweenKeluar = TweenService:Create(
		wadah,
		TweenInfo.new(DURASI_KELUAR, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
		{ Position = UDim2.new(-1, 0, 0, PADDING_Y) }
	)
	tweenKeluar:Play()
	tweenKeluar.Completed:Wait()

	-- FASE 4: Fade out (0.3s)
	local tweenFade = TweenService:Create(
		img,
		TweenInfo.new(DURASI_FADE, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
		{ ImageTransparency = 1 }
	)
	tweenFade:Play()
	tweenFade.Completed:Wait()
end

-- =============================================================================
-- 🔄 AMBIL SAMPEL (CACHE)
-- =============================================================================
local cacheSampel = {}

local function ambilSampel(kategori, subId, keyword)
	local kunci = kategori .. "::" .. (subId or "All") .. "::" .. (keyword or "")
	if cacheSampel[kunci] then return cacheSampel[kunci] end

	local berhasil, jawaban = pcall(function()
		return ambilKatalog:InvokeServer(kategori, subId, "Baru", keyword)
	end)

	if berhasil and jawaban and jawaban.ok then
		cacheSampel[kunci] = jawaban.data
		return jawaban.data
	end
	return {}
end

-- =============================================================================
-- 🔄 LOOP PER KOTAK
-- =============================================================================
local function mulaiLoopKotak(kotak)
	local kategori = kotak.Name
	if not string.match(kategori, "^Kotak_") then return end

	local daftarSpek = SAMPEL_KATEGORI[kategori] or { { kategori = kategori, subId = "All" } }
	local wadah, img = bikinSlotSampel(kotak)

	task.spawn(function()
		while kotak.Parent do
			for _, spek in ipairs(daftarSpek) do
				local dataSampel = ambilSampel(spek.kategori, spek.subId, spek.keyword)

				if #dataSampel > 0 then
					local jumlah = math.min(SAMPEL_PER_SPEC, #dataSampel)
					for i = 1, jumlah do
						local item = dataSampel[i]
						tampilkanSampel(wadah, img, alamatGambar(item))
						task.wait(DELAY_ANTAR)
					end
				end
			end
		end
	end)
end

-- =============================================================================
-- 🚀 INIT
-- =============================================================================
for _, kotak in ipairs(bento:GetChildren()) do
	if string.match(kotak.Name, "^Kotak_") then
		mulaiLoopKotak(kotak)
		print("[BentoAnimasi] Loop dimulai:", kotak.Name)
	end
end

print("[BentoAnimasi] Siap menjalankan slide sampel variatif.")
