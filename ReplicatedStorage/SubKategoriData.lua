-- =============================================================================
-- 📋 DATA SUB-KATEGORI PER KATEGORI (r16)
--    ModuleScript di ReplicatedStorage
-- =============================================================================
--
--  PERUBAHAN r16
--
--  10. 💄 KATEGORI BARU: Kotak_MakeUp (All, Eyelashes, Eyebrow, Splash,
--      Blush, Lips). Lihat blok "KOTAK_MAKEUP" di bawah — kategori ini
--      TIDAK bisa disaring dengan assetTypes saja, karena hasil pencarian
--      melaporkan semua make up sebagai FaceAccessory.
--
--  PERUBAHAN r15 (perbaikan hasil uji F5 lanjutan)
--
--  6. 🕺 TIPE ASET ANIMASI LOCOMOTION DIHAPUS, DIGANTI EMOTE UGC.
--
--     r14 menambahkan Idle/Walk/Run/Jump/Fall/Climb/Swim/Mood sebagai
--     assetTypes. Dua masalah:
--       • jenis aset itu SELALU dijual dalam paket, sehingga katalog hanya
--         mengembalikannya dengan IncludeOffSale = true — dan yang muncul
--         bukan item yang bisa dipakai pemain;
--       • karena itu itemnya TIDAK BISA DI-TRY, dan memang bukan itu yang
--         dimaksud.
--
--     Sekarang assetTypes-nya EmoteAnimation: emote UGC yang dijual terpisah
--     dan BISA dimainkan (mis. "Cozzy Hug Pose V1", "Spice Watch Me",
--     "Not My Problem Dance"). LogicAnimasi memainkannya saat Try.
--
--  7. 🆕 SUB-KATEGORI "Emote" (tanpa kata kunci) dan "Pose" ditambahkan
--     berdampingan dengan sub-kategori yang sudah ada, supaya emote UGC
--     seperti di atas langsung muncul. "Idle" dan "Walk" dihapus.
--
--  8. includeOffSale TIDAK dipakai lagi di Kotak_Animations: emote UGC
--     dijual normal, dan flag itu hanya menambah item yang tidak relevan.
--
--  9. saringEnum() dipindah ke bagian atas berkas supaya bisa dipakai
--     konstanta animasi juga (sebelumnya hanya dipakai Kotak_Body).
--
--  PERUBAHAN r14
--
--  4. 🎬 PAKET ANIMASI + ASET ANIMASI TUNGGAL DICARI SEKALIGUS.
--     ⚠️ Bagian assetTypes-nya DIGANTI di r15 — lihat butir 6 di atas.
--     Yang tetap berlaku: bundleTypes (paket animasi → thumbnail siluet 2D)
--     dan sub-kategori "Paket Animasi" untuk daftar murni bundle.
--
--  5. 🧍 KOTAK_BODY: sub-kategori "Heads" dan "Faces" ditambahkan.
--     Sebelumnya aset kepala hanya bisa muncul lewat "All". saringEnum()
--     membuang enum yang tidak ada di build Roblox supaya CatalogSearchParams
--     tidak melempar error.
--
--  PRINSIP:
--    - All       → filter eksplisit kategori (semua item kategori)
--    - Trending  → filter kategori + sort favorit
--    - Fresh     → filter kategori + sort terbaru
--    - Budget    → filter kategori + maxHarga
--    - HiddenGems→ filter kategori + keyword random
--    - Spesifik  → filter tipe spesifik
-- =============================================================================

local SubKategoriData = {}

-- =============================================================================
-- 🧰 PENYARING DAFTAR ENUM
--
--    Enum yang tidak ada di build Roblox ini menghasilkan nil, dan SATU nil di
--    dalam daftar filter membuat CatalogSearchParams melempar error — seluruh
--    pencarian kategori itu gagal hanya karena satu nama enum yang tidak
--    dikenal. Dideklarasikan di awal supaya bisa dipakai semua konstanta.
-- =============================================================================
local function saringEnum(daftar)
	local hasil = {}
	for _, nilai in ipairs(daftar) do
		if nilai ~= nil then
			table.insert(hasil, nilai)
		end
	end
	return hasil
end

-- =============================================================================
-- 🧩 FILTER YANG DIPAKAI BERULANG
--    Konstanta ini HANYA untuk menghindari pengulangan; isinya tidak diubah.
-- =============================================================================

-- Pakaian berlapis (layered clothing) — dipakai Trending/Fresh/Budget/HiddenGems
local CLOTHING_BERLAPIS = {
	Enum.AvatarAssetType.ShirtAccessory,
	Enum.AvatarAssetType.PantsAccessory,
	Enum.AvatarAssetType.JacketAccessory,
	Enum.AvatarAssetType.SweaterAccessory,
	Enum.AvatarAssetType.ShortsAccessory,
	Enum.AvatarAssetType.DressSkirtAccessory,
	Enum.AvatarAssetType.TShirtAccessory,
}

-- Semua jenis aksesori
local SEMUA_AKSESORI = {
	Enum.AvatarAssetType.Hat,
	Enum.AvatarAssetType.HairAccessory,
	Enum.AvatarAssetType.FaceAccessory,
	Enum.AvatarAssetType.NeckAccessory,
	Enum.AvatarAssetType.ShoulderAccessory,
	Enum.AvatarAssetType.FrontAccessory,
	Enum.AvatarAssetType.BackAccessory,
	Enum.AvatarAssetType.WaistAccessory,
}

-- Sub "All" kategori Accessories: ikut menyertakan aksesori pakaian
-- (T-Shirt / Shirt / Jacket) supaya isinya lebih variatif, seperti
-- yang tampil di game referensi.
local AKSESORI_ALL = saringEnum({
	Enum.AvatarAssetType.Hat,
	Enum.AvatarAssetType.HairAccessory,
	Enum.AvatarAssetType.FaceAccessory,
	Enum.AvatarAssetType.NeckAccessory,
	Enum.AvatarAssetType.ShoulderAccessory,
	Enum.AvatarAssetType.FrontAccessory,
	Enum.AvatarAssetType.BackAccessory,
	Enum.AvatarAssetType.WaistAccessory,
	Enum.AvatarAssetType.TShirtAccessory,
	Enum.AvatarAssetType.ShirtAccessory,
	Enum.AvatarAssetType.JacketAccessory,
})



local HAIR_SAJA = { Enum.AvatarAssetType.HairAccessory }

local FACE_DAN_AKSESORI_WAJAH = {
	Enum.AvatarAssetType.Face,
	Enum.AvatarAssetType.FaceAccessory,
}

-- Paket animasi (bundle). Thumbnail-nya SILUET 2D.
local ANIMASI = saringEnum({ Enum.BundleType.Animations })

-- =============================================================================
-- 🕺 EMOTE UGC — ASET EmoteAnimation
--
--    ⚠️ PERBAIKAN r15. Di r14 sub-kategori animasi memakai tipe aset
--       LOCOMOTION (Idle/Walk/Run/Jump/Fall/Climb/Swim/Mood). Itu bukan yang
--       dimaksud, dan jenis aset itu TIDAK BISA DI-TRY: locomotion selalu
--       dijual dalam paket, jadi katalog hanya mengembalikannya kalau
--       IncludeOffSale = true — dan yang muncul pun bukan item yang bisa
--       dipakai pemain.
--
--       Yang benar adalah EMOTE: aset animasi tunggal yang memang dijual
--       terpisah dan bisa dimainkan (mis. "Cozzy Hug Pose V1",
--       "Not My Problem Dance", "I got that feeling"). Jenis asetnya
--       EmoteAnimation.
--
--    IncludeOffSale TIDAK dipakai lagi: emote UGC dijual normal, dan
--    menyalakan flag itu hanya menambah item yang tidak relevan.
--
--    LogicAnimasi mengenali jenis aset ini dan memainkan animasinya saat Try
--    (lihat LogicAnimasi._pasangEmote).
-- =============================================================================
local EMOTE = saringEnum({ Enum.AvatarAssetType.EmoteAnimation })

-- Filter gabungan: paket animasi (siluet 2D) + emote UGC.
-- Dipakai sebagai field entri sub-kategori:
--     bundleTypes = ANIMASI, assetTypes = EMOTE
local ANIMASI_GABUNGAN = { bundleTypes = ANIMASI, assetTypes = EMOTE }

-- =============================================================================
-- 👕 KOTAK_CLOTHING
-- =============================================================================

local SARING_CLOTHING = {
	"%f[%a]israel%f[%A]",
	"%f[%a]pride%f[%A]",
	"%f[%a]gay%f[%A]",
	"%f[%a]lesbian%f[%A]",
	"%f[%a]trans%f[%A]",
	"%f[%a]bi%f[%A]",
	"%f[%a]lgbt%f[%A]",
}
SubKategoriData["Kotak_Clothing"] = {
	{ id = "All",            nama = "All", 
		saringBuang= SARING_CLOTHING},

	{ id = "Trending",       nama = "Trending",
		assetTypes = CLOTHING_BERLAPIS,
		sortType = "Relevance",
		saringBuang = SARING_CLOTHING},

	{ id = "Fresh",          nama = "Fresh",
		assetTypes = CLOTHING_BERLAPIS,
		sortType = "RecentlyCreated",
		saringBuang = SARING_CLOTHING },

	{ id = "Budget",         nama = "Budget",
		assetTypes = CLOTHING_BERLAPIS,
		maxHarga = 50,
		saringBuang = SARING_CLOTHING},

	{ id = "HiddenGems",     nama = "Hidden Gems",
		assetTypes = CLOTHING_BERLAPIS,
		kataKunciList = {
			"corset", "longdress", "gyaru", "minimalis",
			"streetwear", "vintage", "cyberpunk", "aesthetic",
			"y2k", "grunge", "cottagecore", "punk",
			"gothic", "boho", "preppy", "emo",
			"pastel", "retro", "hip hop",
			"techwear", "dark academia", "light academia",
			"fairycore", "royalcore", "kawaii", "harajuku",
			"steampunk", "military", "sporty", "formal",
			"outer", "blazer", "vest", "bikini",
		}, 
		saringBuang = SARING_CLOTHING},

	{ id = "ClassicShirts",  nama = "Classic Shirts",
		assetTypes = { Enum.AvatarAssetType.Shirt }, 
		saringBuang = SARING_CLOTHING},
	{ id = "ClassicPants",   nama = "Classic Pants",
		assetTypes = { Enum.AvatarAssetType.Pants }, 
		saringBuang = SARING_CLOTHING},
	{ id = "ClassicTShirts", nama = "Classic T-Shirts",
		assetTypes = { Enum.AvatarAssetType.TShirt }, 
		saringBuang = SARING_CLOTHING},

	{ id = "Shirts",         nama = "Shirts",
		assetTypes = { Enum.AvatarAssetType.ShirtAccessory },
		saringBuang = SARING_CLOTHING},
	{ id = "Pants",          nama = "Pants",
		assetTypes = { Enum.AvatarAssetType.PantsAccessory }, 
		saringBuang = SARING_CLOTHING},
	{ id = "Jacket",         nama = "Jacket",
		assetTypes = { Enum.AvatarAssetType.JacketAccessory }, 
		saringBuang = SARING_CLOTHING},
	{ id = "Sweater",        nama = "Sweater",
		assetTypes = { Enum.AvatarAssetType.SweaterAccessory }, 
		saringBuang = SARING_CLOTHING},
	{ id = "Shorts",         nama = "Shorts",
		assetTypes = { Enum.AvatarAssetType.ShortsAccessory }, 
		saringBuang = SARING_CLOTHING},
	{ id = "Dress",          nama = "Dress",
		assetTypes = { Enum.AvatarAssetType.DressSkirtAccessory }, 
		saringBuang = SARING_CLOTHING},
	{ id = "TShirt",         nama = "T-Shirt",
		assetTypes = { Enum.AvatarAssetType.TShirtAccessory }, 
		saringBuang = SARING_CLOTHING},
	{ id = "Shoes",          nama = "Shoes",
		bundleTypes = { Enum.BundleType.Shoes }, 
		saringBuang = SARING_CLOTHING},
}

-- =============================================================================
-- 👒 KOTAK_ACCESSORIES
-- =============================================================================
local SARING_AKSESORI = {
	"%f[%a]israel%f[%A]",
	"%f[%a]pride%f[%A]",
	"%f[%a]gay%f[%A]",
	"%f[%a]lesbian%f[%A]",
	"%f[%a]trans%f[%A]",
	"%f[%a]bi%f[%A]",
	"%f[%a]lgbt%f[%A]",
}

SubKategoriData["Kotak_Accessories"] = {
	{ id = "All",           nama = "All",
		assetTypes = AKSESORI_ALL,
		sortType = "RecentlyCreated",
		awalanRoblox = 1,
		maksPerKreator = 2,
		saringBuang = SARING_AKSESORI },

	{ id = "Trending",      nama = "Trending",
		assetTypes = SEMUA_AKSESORI,
		sortType = "Relevance",
		saringBuang = SARING_AKSESORI },

	{ id = "Fresh",         nama = "Fresh",
		assetTypes = SEMUA_AKSESORI,
		sortType = "RecentlyCreated",
		saringBuang = SARING_AKSESORI },

	{ id = "Budget",        nama = "Budget",
		assetTypes = SEMUA_AKSESORI,
		maxHarga = 50,
		saringBuang = SARING_AKSESORI },

	{ id = "JustForYou",    nama = "For You",
		assetTypes = SEMUA_AKSESORI,
		kataKunciList = {
			"wings", "aura", "halo", "crown",
			"headset", "antenna", "horn", "tail",
			"sword", "shield", "staff", "wand",
			"mask", "tiara", "veil",
			"chain", "pendant", "gem", "crystal",
			"ear", "elf", "demon", "angel",
			"cyber", "neon", "glow", "magic",
		},
		saringBuang = SARING_AKSESORI },

	{ id = "Hats",          nama = "Hats",
		assetTypes = { Enum.AvatarAssetType.Hat },
		saringBuang = SARING_AKSESORI },
	{ id = "Glasses",       nama = "Glasses",
		assetTypes = { Enum.AvatarAssetType.FaceAccessory },
		kataKunci = "glasses",
		saringBuang = SARING_AKSESORI },
	{ id = "Neck",          nama = "Neck",
		assetTypes = { Enum.AvatarAssetType.NeckAccessory },
		saringBuang = SARING_AKSESORI },
	{ id = "Shoulder",      nama = "Shoulder",
		assetTypes = { Enum.AvatarAssetType.ShoulderAccessory },
		saringBuang = SARING_AKSESORI },
	{ id = "Back",          nama = "Back",
		assetTypes = { Enum.AvatarAssetType.BackAccessory },
		saringBuang = SARING_AKSESORI },
	{ id = "Waist",         nama = "Waist",
		assetTypes = { Enum.AvatarAssetType.WaistAccessory },
		saringBuang = SARING_AKSESORI },
	{ id = "Front",         nama = "Front",
		assetTypes = { Enum.AvatarAssetType.FrontAccessory },
		saringBuang = SARING_AKSESORI },

	{ id = "Aura",        nama = "Aura",
		assetTypes = SEMUA_AKSESORI,
		kataKunciCari = {
			"aura", "glow", "glowing", "shimmer", "halo",
			"neon", "radiant", "sparkling", "glitter", "aurora",
		},
		saringBuang = SARING_AKSESORI },
}

-- =============================================================================
-- 💇 KOTAK_HAIR
-- =============================================================================
SubKategoriData["Kotak_Hair"] = {
	{ id = "All",           nama = "All",
		assetTypes = HAIR_SAJA,
		sortType = "MostFavorited",
		awalanRoblox = 1,
		maksPerKreator = 5 },

	{ id = "Colorful",      nama = "Colorful",
		assetTypes = HAIR_SAJA,
		kataKunci = "colorful" },

	{ id = "Fresh",         nama = "Fresh",
		assetTypes = HAIR_SAJA,
		sortType = "RecentlyCreated" },

	{ id = "Glow",          nama = "Glow",
		assetTypes = HAIR_SAJA,
		kataKunci = "glow" },

	{ id = "HiddenGems",    nama = "Hidden Gems",
		assetTypes = HAIR_SAJA,
		kataKunciList = {
			"fluffy", "messy", "wavy", "curly",
			"anime", "kawaii", "emo", "punk",
			"vintage", "retro", "y2k", "fairy",
			"wolf cut", "bob", "pixie", "braids",
			"long", "short", "medium", "ponytail",
			"space buns", "twin tails", "hime", "gothic",
		} },

	{ id = "Short",         nama = "Short",
		assetTypes = HAIR_SAJA,
		kataKunci = "short hair" },
	{ id = "Long",          nama = "Long",
		assetTypes = HAIR_SAJA,
		kataKunci = "long hair" },
	{ id = "Anime",         nama = "Anime",
		assetTypes = HAIR_SAJA,
		kataKunci = "anime hair" },
	{ id = "Curly",         nama = "Curly",
		assetTypes = HAIR_SAJA,
		kataKunci = "curly hair" },
	{ id = "Straight",      nama = "Straight",
		assetTypes = HAIR_SAJA,
		kataKunci = "straight hair" },
}

-- =============================================================================
-- 😊 KOTAK_FACES  (r17)
--
--    "All" dan "Trending" LAMA DIHAPUS — isinya nyaris sama (pemborosan) dan
--    bercampur aksesori wajah, kacamata, bagian wajah, hidung, rambut, kumis,
--    pita, dan hiasan rambut.
--
--    "All" sekarang berisi DYNAMIC HEADS yang dipindahkan dari kategori Body.
--    Perilaku Try / Take Off TIDAK berubah: keduanya bundle, rutenya tetap
--    Dispatcher → BodyService, dan Take Off tetap lewat registry.
-- =============================================================================
SubKategoriData["Kotak_Faces"] = {
	{ id = "All",           nama = "All",
		bundleTypes = { Enum.BundleType.DynamicHead },
		includeOffSale = true },

	{ id = "Fresh",         nama = "Fresh",
		assetTypes = FACE_DAN_AKSESORI_WAJAH,
		sortType = "RecentlyCreated" },

	{ id = "Budget",        nama = "Budget",
		assetTypes = FACE_DAN_AKSESORI_WAJAH,
		maxHarga = 70 },

	{ id = "HiddenGems",    nama = "Hidden Gems",
		assetTypes = FACE_DAN_AKSESORI_WAJAH,
		kataKunciList = {
			"anime", "cute", "realistic", "kawaii",
			"kpop", "gothic", "emo", "y2k",
			"fairy", "vampire", "cyber", "mask",
			"unique", "dark", "light", "pastel",
			"doll", "creepy", "spooky", "fantasy",
		} },

	{ id = "Anime",         nama = "Anime",
		assetTypes = FACE_DAN_AKSESORI_WAJAH,
		kataKunci = "anime face" },
	{ id = "Cute",          nama = "Cute",
		assetTypes = FACE_DAN_AKSESORI_WAJAH,
		kataKunci = "cute face" },
	{ id = "Realistic",     nama = "Realistic",
		assetTypes = FACE_DAN_AKSESORI_WAJAH,
		kataKunci = "realistic face" },
}

-- =============================================================================
-- 🎬 KOTAK_ANIMATIONS
-- =============================================================================
--  DUA jenis item berdampingan:
--    • PAKET ANIMASI (bundle)  → thumbnail SILUET 2D,
--    • EMOTE UGC (aset)        → dapat dimainkan saat Try.
--
--  Sub-kategori "Paket Animasi" sengaja HANYA memakai bundleTypes supaya
--  daftarnya murni siluet. Sebaliknya "Emote" dan "Pose" hanya memakai
--  assetTypes supaya daftarnya murni emote yang bisa dicoba.
--
--  ⚠️ Tipe aset LOCOMOTION (Idle/Walk/Run/Jump/Fall/Climb/Swim/Mood) sudah
--     DIHAPUS. Jenis itu selalu dijual dalam paket sehingga tidak bisa di-Try,
--     dan bukan itu yang dimaksud.
-- =============================================================================
SubKategoriData["Kotak_Animations"] = {
	-- "All" dan "Trending" LAMA DIGABUNG (r18): isinya nyaris sama sehingga
	-- satu tab terbuang percuma. Sekarang satu tab "All & Trend" memakai
	-- parameter pencarian milik "All" (tanpa sortType khusus).
	{ id = "All",           nama = "All & Trend",
		bundleTypes = ANIMASI_GABUNGAN.bundleTypes,
		assetTypes  = ANIMASI_GABUNGAN.assetTypes },

	{ id = "Fresh",         nama = "Fresh",
		bundleTypes = ANIMASI_GABUNGAN.bundleTypes,
		assetTypes  = ANIMASI_GABUNGAN.assetTypes,
		sortType = "RecentlyCreated" },

	{ id = "Budget",        nama = "Budget",
		bundleTypes = ANIMASI_GABUNGAN.bundleTypes,
		assetTypes  = ANIMASI_GABUNGAN.assetTypes,
		maxHarga = 50 },

	{ id = "HiddenGems",    nama = "Hidden Gems",
		bundleTypes = ANIMASI_GABUNGAN.bundleTypes,
		assetTypes  = ANIMASI_GABUNGAN.assetTypes,
		kataKunciList = {
			"funny", "cool", "cute", "anime",
			"kawaii", "hip hop", "kpop", "meme",
			"celebrate", "wave", "pose", "floss",
		} },

	-- =========================================================================
	-- 🆕 EMOTE UGC — PARAMETER PENCARIAN BARU
	--
	--    Inilah parameter yang memunculkan emote UGC seperti "Cozzy Hug Pose
	--    V1", "Spice Watch Me", "Not My Problem Dance", dan sejenisnya.
	--    Tanpa kata kunci: seluruh emote yang sedang dijual ikut tampil,
	--    diurutkan berdasarkan relevansi.
	-- =========================================================================
	{ id = "Emote",         nama = "Emote",
		assetTypes = EMOTE,
		sortType = "Relevance" },

	{ id = "Dance",         nama = "Dance",
		assetTypes = EMOTE,
		kataKunci = "dance" },

	{ id = "Pose",          nama = "Pose",
		assetTypes = EMOTE,
		kataKunci = "pose" },

	-- =========================================================================
	-- 🎞️ PAKET ANIMASI — KHUSUS BUNDLE, THUMBNAIL SILUET
	--
	--    Sub-kategori ini SENGAJA hanya memakai bundleTypes supaya daftarnya
	--    murni paket animasi (thumbnail siluet 2D), tanpa bercampur emote.
	--    Cocok untuk pemain yang memang mencari satu paket gerak lengkap.
	-- =========================================================================
	{ id = "Paket",         nama = "Paket Animasi",
		bundleTypes = ANIMASI,
		sortType = "Relevance" },
}

-- =============================================================================
-- ⭐ KOTAK_ALL_ITEMS
--
--    CATATAN: "All" SENGAJA tanpa filter — kategorinya memang "semua item",
--    jadi menyaringnya justru melanggar maksudnya.
-- =============================================================================
local SARING_ALL_ITEMS = {
	"%f[%a]israel%f[%A]",
	"%f[%a]pride%f[%A]",
	"%f[%a]gay%f[%A]",
	"%f[%a]lesbian%f[%A]",
	"%f[%a]trans%f[%A]",
	"%f[%a]bi%f[%A]",
	"%f[%a]lgbt%f[%A]",
}
SubKategoriData["Kotak_All_Items"] = {
	{ id = "All",           nama = "All",
		sortType = "RecentlyCreated",
		awalanRoblox = 3,
		maksPerKreator = 2,
		saringBuang = SARING_ALL_ITEMS },

	{ id = "Trending",      nama = "Trending",
		sortType = "Relevance",
		saringBuang = SARING_ALL_ITEMS },

	{ id = "Fresh",         nama = "Fresh",
		sortType = "RecentlyCreated",
		saringBuang = SARING_ALL_ITEMS },

	{ id = "Budget",        nama = "Budget",
		maxHarga = 50,
		saringBuang = SARING_ALL_ITEMS },

	{ id = "HiddenGems",    nama = "Hidden Gems",
		kataKunciList = {
			"funny", "cool", "cute", "anime",
			"wings", "aura", "halo", "crown",
			"kawaii", "cyberpunk", "y2k",
			"vintage", "retro", "gothic", "emo",
			"fairy", "magic", "neon", "glow",
			"unique", "rare", "exclusive", "y2k"
		},
		saringBuang = SARING_ALL_ITEMS },
}

-- =============================================================================
-- 🧍 KOTAK_BODY  (r17)
--
--    SUB-KATEGORI "All" DIHAPUS. Dulu isinya campuran (bundle + aset bagian
--    tubuh) sehingga tumpang tindih dengan sub lain dan tidak jelas maksudnya.
--    "Dynamic Heads" DIPINDAH ke kategori Faces dan sekarang bernama "All".
--
--    Hasilnya setiap tab di sini berisi satu jenis yang tegas:
--      • Characters → bundle Body Parts (karakter utuh), sama seperti game
--        referensi — tanpa kacamata / wajah / aksesori yang nyasar masuk.
--      • Heads / Faces / Torso / Arms / Legs → aset bagian tubuh tunggal.
--        Torso/Arms/Legs tetap menyertakan offsale karena aset bagian tubuh
--        lama hanya muncul dengan flag itu; yang dibuang adalah aset GENERIK
--        (lihat NAMA_BAGIAN_UMUM di SkripAmbilKatalog).
-- =============================================================================

-- Hanya jenis yang benar-benar ada di build Roblox ini yang dimasukkan.
-- (saringEnum() sudah dideklarasikan di bagian atas berkas.)

-- Bagian kepala: aset Head biasa + Dynamic Head.
-- Dynamic Head selalu dijual dalam paket, jadi includeOffSale wajib.
local ASET_KEPALA = saringEnum({
	Enum.AvatarAssetType.Head,
	Enum.AvatarAssetType.DynamicHead,
})

local ASET_WAJAH = saringEnum({
	Enum.AvatarAssetType.Face,
	Enum.AvatarAssetType.FaceAccessory,
})

SubKategoriData["Kotak_Body"] = {
	{ id = "Characters",    nama = "Characters",
		bundleTypes = { Enum.BundleType.BodyParts },
		sorType= "RecentlyCreated",
		includeOffSale = false },

	{ id = "Heads",         nama = "Heads",
		assetTypes = ASET_KEPALA,
		includeOffSale = true },

	{ id = "Faces",         nama = "Faces",
		assetTypes = ASET_WAJAH,
		includeOffSale = true },

	{ id = "Torso",         nama = "Torso",
		assetTypes = { Enum.AvatarAssetType.Torso },
		includeOffSale = true },

	{ id = "Arms",          nama = "Arms",
		assetTypes = {
			Enum.AvatarAssetType.LeftArm,
			Enum.AvatarAssetType.RightArm,
		},
		includeOffSale = true },

	{ id = "Legs",          nama = "Legs",
		assetTypes = {
			Enum.AvatarAssetType.LeftLeg,
			Enum.AvatarAssetType.RightLeg,
		},
		includeOffSale = true },
}

-- =============================================================================
-- 💄 KOTAK_MAKEUP
--
--   Kategori ini TIDAK bisa disaring dengan assetTypes saja.
--
--   Hasil CatalogSearch melaporkan SEMUA aset make up sebagai
--   FaceAccessory (42), walaupun tipe aslinya berbeda:
--       • bibir / blush / coretan / riasan wajah → 42 FaceAccessory
--       • alis                                   → 76 EyebrowAccessory
--       • bulu mata                              → 77 EyelashAccessory
--   Jadi penyaringan dilakukan DUA lapis:
--       1. assetTypes  → membatasi ke tiga jenis aksesori wajah,
--       2. saringNama  → pola nama (Lua pattern, diuji pada nama huruf kecil).
--
--   saringNama hanya AKTIF kalau sub-kategori mendeklarasikannya, sehingga
--   kategori lain tidak terpengaruh sama sekali.
--
--   Karena pemisahnya pola nama, satu item bisa muncul di beberapa
--   sub-kategori sekaligus (mis. "Macho Mustache Lips" masuk Lips dan
--   Splash). Itu memang disengaja.
-- =============================================================================

-- =============================================================================
-- 💄 TIPE ASET MAKE UP
--
--    Temuan dari game referensi: item make up di sana BERTIPE 88/89/90 —
--    Face Makeup, Lip Makeup, Eye Makeup — bukan FaceAccessory.
--
--    Itu bukan sekadar label. Roblox merender tipe-tipe ini di atas kepala
--    standar, sehingga thumbnail-nya SELALU bergaya wajah. Hasil pengukuran
--    kepadatan pinggiran (150x150):
--        LipMakeup  -> pinggiran 85%, isi 100%   (10/10 item)
--        EyeMakeup  -> pinggiran 89%, isi 100%   (10/10 item)
--        FaceMakeup -> pinggiran 14%, isi  63%   (angka identik semua item)
--
--    Bandingkan dengan FaceAccessory: pinggiran 0–14%, potongan aset di
--    latar kosong. Itulah sebabnya Lips/Blush versi lama terlihat beda dari
--    game referensi.
--
--    Karena TIPE sudah memisahkan, pola nama tidak dipakai lagi di sini:
--    filter nama justru membuang item sah seperti "Vampire Fangs" (Lips)
--    atau "Bear Claw Scar" (Eyes). FaceAccessory juga sengaja tidak ikut,
--    supaya daftar make up murni makeup 3D.
-- =============================================================================
local ASET_MAKEUP = saringEnum({
	Enum.AvatarAssetType.EyebrowAccessory,
	Enum.AvatarAssetType.EyelashAccessory,
	Enum.AvatarAssetType.FaceMakeup,
	Enum.AvatarAssetType.LipMakeup,
	Enum.AvatarAssetType.EyeMakeup,
})

local SARING_MAKEUP = {
	"%f[%a]israel%f[%A]",
	"%f[%a]pride%f[%A]",
	"%f[%a]gay%f[%A]",
	"%f[%a]lesbian%f[%A]",
}

SubKategoriData["Kotak_MakeUp"] = {
	{ id = "All",         nama = "All",
		assetTypes = ASET_MAKEUP,
		saringBuang = SARING_MAKEUP },

	{ id = "Eyelashes",   nama = "Eyelashes",
		assetTypes = saringEnum({ Enum.AvatarAssetType.EyelashAccessory }),
		saringBuang = SARING_MAKEUP },

	{ id = "Eyebrow",     nama = "Eyebrow",
		assetTypes = saringEnum({ Enum.AvatarAssetType.EyebrowAccessory }),
		saringBuang = SARING_MAKEUP },

	{ id = "Eyes",        nama = "Eyes",
		assetTypes = saringEnum({ Enum.AvatarAssetType.EyeMakeup }),
		saringBuang = SARING_MAKEUP },

	{ id = "SplashBlush", nama = "Splash & Blush",
		assetTypes = saringEnum({ Enum.AvatarAssetType.FaceMakeup }),
		saringBuang = SARING_MAKEUP },

	{ id = "Lips",        nama = "Lips",
		assetTypes = saringEnum({ Enum.AvatarAssetType.LipMakeup }),
		saringBuang = SARING_MAKEUP },
}

return SubKategoriData