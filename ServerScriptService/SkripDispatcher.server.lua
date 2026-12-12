-- =============================================================================
-- CATATAN VERSI - Take Off bawaan persisten 2026-12-01
--
-- Take Off item bawaan sekarang PERSISTEN melintasi respawn DAN rejoin:
--   - Penanda bawaanDibuang dicatat walau penghapusan fisik gagal.
--   - Rekaman menolkan properti itu dan menyimpan daftarnya.
--   - Saat menerapkan rekaman, properti dipaksa nol.
--   - Klien memblokir entri "Bawaan" untuk properti yang bertanda.
--   - Reset mengosongkan penanda (satu-satunya jalan pemulihan).
-- =============================================================================
-- =============================================================================
-- CATATAN VERSI - perbaikan Take Off 2026-12-01
--
-- Perubahan:
--   - Bila penghapusan fisik gagal, panel & rekaman TETAP dibersihkan.
--   -   Dulu panel tidak dikabari sehingga item kembali muncul setelah respawn.
-- =============================================================================
-- =============================================================================
-- CATATAN VERSI - putaran 2026-11-30 (lanjutan)
--
-- Perubahan pada putaran ini:
--   - Rekaman diperbarui pada SEMUA jalur Lepas, bukan hanya jalur bawaan.
-- =============================================================================
-- =============================================================================
-- CATATAN VERSI - sesi perbaikan 2026-11-28 s/d 2026-11-30
-- Konstanta versi modul: v2.0-sprint5c (tidak diubah)
--
-- Perubahan sesi ini:
--   - Lepas tanpa catatan service dialihkan ke BawaanRemover (dulu dilewati diam-diam).
--   - Rekaman diperbarui setelah pelepasan bawaan (lepas:bawaan).
--   - simpan() menerima dataItem + assetId untuk menandai bundle.
--   - Panel tidak lagi dikosongkan di respawn; keputusan di AvatarTerakhir.
--   - Refresh Cermin diulang 1 detik setelah pelepasan.
--   - Cadangan profil disimpan sebelum state dibersihkan.
-- =============================================================================
-- 🖥️ SKRIP DISPATCHER — ROUTER SERVER KAMAR PAS V2
--    Script di ServerScriptService
--
--    Port dari SkripDispatcher r13.3 dengan adaptasi V2:
--      • Terima payload dari RemoteEvent "AmbilBajuLive"
--      • Validasi via Core/Validator
--      • Route ke Service V2 via CoreRegistry
--      • Handle Reset via DescriptionManager + BaselineManager + AnimationsService
--      • Handle Lepas item bawaan via BawaanRemover
--      • Handle Lepas item Try via Service:remove()
--
--    KOMPATIBILITAS
--      • Menerima payload PERSIS seperti V1 (SkripClone, SkripKotakDialog)
--      • Mengirim balasan PERSIS seperti V1 (via PanelBridge V2)
--      • Script UI V1 (SkripPanelItemAktif, SkripItemBawaan) tetap jalan
--        tanpa perubahan — mereka hanya butuh RemoteEvent + KatalogState
--
--    ALUR
--      1. Client FireServer("Pasang"|"Lepas"|"Reset", assetId, kategori, dataItem)
--      2. Dispatcher validasi payload
--      3. Route ke Service yang tepat via PETA_KATEGORI
--      4. Service panggil PanelBridge.kirim() → client update panel
--      5. Client kirim RefreshCermin → cermin refresh
-- =============================================================================

local Players             = game:GetService("Players")
local ReplicatedStorage   = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

-- =============================================================================
-- 🔗 AKSES MODUL CORE V2
-- =============================================================================
local coreFolder = ServerScriptService:WaitForChild("Core", 10)
if not coreFolder then
	warn("[Dispatcher] Folder Core/ tidak ditemukan — bootstrap gagal")
	return
end

local function ambilCore(nama)
	local modul = coreFolder:FindFirstChild(nama)
	if not modul then
		warn("[Dispatcher] Modul Core tidak ditemukan:", nama)
		return nil
	end
	local sukses, hasil = pcall(require, modul)
	if not sukses then
		warn("[Dispatcher] Gagal require " .. nama .. ":", hasil)
		return nil
	end
	return hasil
end

local CoreRegistry = ambilCore("CoreRegistry")
local Logger       = ambilCore("Logger")
local Validator    = ambilCore("Validator")
local EventBus     = ambilCore("EventBus")

-- 🆕 Rekaman karakter terakhir. Opsional: kalau modul tidak ada, fitur mati
--    dan seluruh alur Pasang/Reset tetap berjalan seperti sebelumnya.
local AvatarTerakhir = ambilCore("AvatarTerakhir")

if not (CoreRegistry and Logger and Validator) then
	warn("[Dispatcher] Modul Core wajib tidak lengkap — dispatcher dihentikan")
	return
end

-- Tunggu Bootstrap server selesai init semua modul
-- (Bootstrap dijalankan paralel — kita perlu delay kecil)
task.wait(0.5)

-- =============================================================================
-- 🔗 AMBIL INSTANCE SERVICE DARI COREREGISTRY
-- =============================================================================
local function svc(nama)
	local s = CoreRegistry.get(nama)
	if not s then
		Logger.warn("Dispatcher", "Service tidak ditemukan:", nama)
	end
	return s
end

-- =============================================================================
-- 📋 PETA KATEGORI → SERVICE
-- =============================================================================
local PETA_KATEGORI = {
	["Kotak_Body"]        = "BodyService",
	["Body"]              = "BodyService",
	["Kotak_Clothing"]    = "ClothingService",
	["Kotak_Faces"]       = "FacesService",
	["Kotak_Hair"]        = "HairService",
	["Kotak_Accessories"] = "AccessoriesService",
	["Kotak_Animations"]  = "AnimationsService",
	["Kotak_All_Items"]   = "FeaturedService",
	-- 💄 Make Up dipasang sebagai AKSESORI FISIK lewat FacesService.
	--    HumanoidDescription build ini tidak punya EyebrowAccessory /
	--    EyelashAccessory (dibuktikan: "not a valid member"), jadi bulu mata
	--    & alis hanya bisa masuk sebagai Accessory. Slot-nya ditentukan
	--    AttachmentPoint (FaceFrontAttachment / EyebrowAttachment /
	--    EyelashAttachment), dan PhysicalInstaller otomatis mengganti
	--    penghuni slot yang sama — persis "saling menggantikan per slot".
	["Kotak_MakeUp"]      = "FacesService",
}

-- =============================================================================
-- 🔀 ROUTING SAAT PASANG
--    Aturan dari V1 r13:
--      1. Tipe "BodyPart" → LogicBody (kini BodyService)
--      2. Tipe "Bundle"   → LogicBody (kecuali Animasi)
--      3. Kategori        → PETA_KATEGORI
-- =============================================================================
local function pilihServicePasang(kategori, dataItem)
	-- Bagian tubuh tunggal → BodyService
	if dataItem and dataItem.tipe == "BodyPart" then
		return "BodyService", svc("BodyService")
	end

	-- Bundle → BodyService (kecuali Animasi)
	if dataItem and dataItem.tipe == "Bundle" and kategori ~= "Kotak_Animations" then
		return "BodyService", svc("BodyService")
	end

	local nama = PETA_KATEGORI[kategori]
	if not nama then
		return nil, nil
	end
	return nama, svc(nama)
end

-- =============================================================================
-- 🔀 ROUTING SAAT LEPAS
--    Sumber kebenaran = registry (PlayerStateStore), bukan kategori client.
-- =============================================================================
local function pilihServiceLepas(pemain, kategori, assetId)
	local Store = CoreRegistry.get("PlayerStateStore")
	local catatan = Store and Store.peek(pemain)
		and Store.peek(pemain).item[tostring(assetId)] or nil

	local kategoriEfektif = kategori
	if catatan and catatan.kategori then
		kategoriEfektif = catatan.kategori
	end

	local nama = PETA_KATEGORI[kategoriEfektif]
	local service = nama and svc(nama) or nil

	return nama, service, kategoriEfektif, catatan ~= nil,
		catatan and catatan.kategori
end

-- =============================================================================
-- 📡 REMOTE EVENT
-- =============================================================================
local eventAmbilBaju = ReplicatedStorage:WaitForChild("AmbilBajuLive", 10)
if not eventAmbilBaju then
	warn("[Dispatcher] RemoteEvent AmbilBajuLive tidak ditemukan — dispatcher dihentikan")
	return
end

-- Event notifikasi (pastikan ada; kalau tidak, buat)
local function ambilAtauBuatEvent(nama)
	local ev = ReplicatedStorage:FindFirstChild(nama)
	if ev then return ev end
	ev = Instance.new("RemoteEvent")
	ev.Name = nama
	ev.Parent = ReplicatedStorage
	Logger.info("Dispatcher", "RemoteEvent \"" .. nama .. "\" dibuat")
	return ev
end

local eventRefreshCermin = ambilAtauBuatEvent("RefreshCermin")
local eventResetSelesai  = ambilAtauBuatEvent("ResetSelesai")

-- Kapan Cermin diminta menyalin ulang SETELAH item bawaan dilepas.
local JEDA_CERMIN_LEPAS = 1.0

-- =============================================================================
-- 📡 HANDLER UTAMA
-- =============================================================================
eventAmbilBaju.OnServerEvent:Connect(function(pemain, aksi, assetId, kategori, dataItem)
	Logger.debug("Dispatcher", "Terima:", pemain.Name, tostring(aksi),
		tostring(assetId), tostring(kategori))

	Logger.debug("Dispatcher", "  tipe:", tostring(dataItem and dataItem.tipe),
		"| slotKunci:", tostring(dataItem and dataItem.slotKunci),
		"| sumber:", tostring(dataItem and dataItem.sumber))

	local karakter = pemain.Character
	if not karakter or not karakter:FindFirstChild("Humanoid") then
		Logger.warn("Dispatcher", "Karakter tidak valid untuk:", pemain.Name)
		return
	end

	-- =========================================================================
	-- 🔄 RESET — kembali ke KARAKTER AWAL
	-- =========================================================================
	if aksi == "Reset" then
		Logger.info("Dispatcher", "Reset dimulai untuk:", pemain.Name)
		EventBus.emit("reset:started", { pemain = pemain })

		local BaselineMgr = svc("BaselineManager")
		local PanelBridge = svc("PanelBridge")
		local AnimSvc     = svc("AnimationsService")

		-- 0. LEPASKAN SEMUA ITEM TRY (FISIK + DESKRIPSI) — WAJIB SEBELUM RESTORE
		--
		--    Kenapa perlu: item Clothing / Faces / Accessories / Hair dipasang
		--    sebagai OBJEK FISIK (Accessory / Shirt / Pants / ShirtGraphic)
		--    bertanda "DariKamarPas", BUKAN sebagai properti HumanoidDescription.
		--    Tanpa langkah ini, Reset hanya mengembalikan deskripsi sehingga
		--    BaselineManager.cocok() menganggap "deskripsi sudah sama" lalu
		--    melewati ApplyDescription — akibatnya objek Try tetap menempel.
		--
		--    tanpaRestore = false → jalur Lepas normal (persis seperti Take Off):
		--    objek Try di-Destroy, objek asli hasil escrow dipasang kembali,
		--    properti deskripsi dikembalikan ke rekaman asalnya.
		local DescMgr = svc("DescriptionManager")
		if DescMgr and type(DescMgr.hapusSemuaCatatan) == "function" then
			local suksesLepas, jumlahLepas = pcall(function()
				return DescMgr.hapusSemuaCatatan(pemain, karakter, false)
			end)
			if suksesLepas then
				Logger.info("Dispatcher",
					"Reset — catatan Try dilepas:", tostring(jumlahLepas))
			else
				Logger.warn("Dispatcher",
					"hapusSemuaCatatan error:", tostring(jumlahLepas))
			end
		else
			Logger.warn("Dispatcher",
				"DescriptionManager tidak tersedia — objek Try tidak dilepas")
		end

		-- 🧾 RESET mengembalikan item bawaan yang pernah di-Take Off.
		--
		--    Penanda "bawaanDibuang" membuat Take Off bertahan melintasi respawn
		--    dan rejoin. Reset adalah SATU-SATUNYA jalan untuk mengembalikannya,
		--    jadi penandanya harus dibersihkan di sini.
		local StoreR = svc("PlayerStateStore")
		if StoreR and StoreR.peek then
			local stR = StoreR.peek(pemain)
			if stR then
				stR.bawaanDibuang = {}

				-- Reset must also drop the Try-only bookkeeping that lives
				-- outside state.item. Otherwise kirimProfilLengkap() below
				-- re-sends animation packs / bundle items that are already gone.
				stR.bagianAnimasi = {}
				stR.itemBundle = {}

				Logger.info("Dispatcher",
					"Reset — penanda bawaan dihapus, item bawaan kembali aktif")
			end
		end

		-- 1. Kembalikan avatar dari garis dasar
		local cocokGarisDasar = false
		if BaselineMgr then
			local sukses, err = pcall(function()
				return BaselineMgr.restore(pemain, karakter, false)
			end)
			if sukses then
				cocokGarisDasar = true
			else
				Logger.warn("Dispatcher", "BaselineManager.restore error:", err)
			end
		end

		-- 2. Kembalikan animasi ke animasi ASLI
		if AnimSvc and type(AnimSvc.kirimAnimasiAsli) == "function" then
			local sukses, hasil = pcall(function()
				return AnimSvc:kirimAnimasiAsli(pemain)
			end)
			if not sukses then
				Logger.warn("Dispatcher", "kirimAnimasiAsli error:", hasil)
			elseif not hasil then
				Logger.debug("Dispatcher",
					"Snapshot animasi tidak tersedia — cermin pakai folder Animate")
			end
		end

		-- 3. Kirim profil BASELINE ke panel (bukan sekadar mengosongkannya).
		--
		--    Dulu di sini hanya clearAll(), sehingga setelah Reset panel
		--    benar-benar KOSONG sampai pemain respawn. Pemain melihat panel
		--    kosong padahal karakternya sudah kembali ke profil awal.
		--
		--    Jalur C: server otoritatif. Klien tidak mendeteksi sendiri
		--    (GetAppliedDescription() di klien selalu nil), jadi server harus
		--    MENGIRIM daftar baseline hasil restore.
		if PanelBridge then
			PanelBridge.clearAll(pemain)
		end

		local BSvcR = svc("BodyService")
		if BSvcR and type(BSvcR.kirimProfilLengkap) == "function" then
			local okDesc, descBase = pcall(function()
				local hum = karakter and karakter:FindFirstChildOfClass("Humanoid")
				return hum and hum:GetAppliedDescription()
			end)

			if okDesc and descBase then
				local p = {}
				for _, namaProp in ipairs({
					"Head", "Torso", "LeftArm", "RightArm", "LeftLeg", "RightLeg",
					"Shirt", "Pants", "GraphicTShirt", "Face", "HairAccessory",
				}) do
					local okV, nilai = pcall(function() return descBase[namaProp] end)
					if okV and nilai ~= nil then p[namaProp] = nilai end
				end

				local rekamanBase = { prop = p, waktu = os.time() }
				local okKirim = pcall(function()
					BSvcR:kirimProfilLengkap(pemain, karakter, rekamanBase, {})
				end)

				if okKirim then
					Logger.info("Dispatcher", "Reset — profil baseline dikirim ke panel")
				else
					Logger.warn("Dispatcher", "Reset — gagal mengirim profil baseline")
				end
			end
		end

		-- 4. Kabari client
		if eventResetSelesai and eventResetSelesai:IsA("RemoteEvent") then
			eventResetSelesai:FireClient(pemain)
		end
		eventRefreshCermin:FireClient(pemain)

		-- 🆕 Reset = kembali ke avatar Roblox asli, jadi rekaman karakter
		--    terakhir DIHAPUS. Tanpa ini, pemain akan kembali ke karakter Try
		--    begitu ia keluar lalu masuk lagi — Reset jadi tidak lengket.
		if AvatarTerakhir and type(AvatarTerakhir.hapus) == "function" then
			pcall(function() AvatarTerakhir.hapus(pemain) end)
		end

		EventBus.emit("reset:finished", { pemain = pemain, cocok = cocokGarisDasar })
		Logger.info("Dispatcher", "Reset selesai untuk:", pemain.Name)
		return
	end

	-- =========================================================================
	-- ✅ PASANG
	-- =========================================================================
	if aksi == "Pasang" then
		if not assetId then
			Logger.warn("Dispatcher", "assetId nil untuk Pasang")
			return
		end

		-- Validasi payload
		local ok, err = Validator.payloadPasang(assetId, kategori, dataItem)
		if not ok then
			Logger.warn("Dispatcher", "Payload Pasang tidak valid:", err)
			local PanelBridge = svc("PanelBridge")
			if PanelBridge then
				PanelBridge.gagal(pemain, assetId, kategori, "Payload tidak valid: " .. tostring(err))
			end
			return
		end

		local namaService, service = pilihServicePasang(kategori, dataItem)
		if not service then
			Logger.warn("Dispatcher", "Tidak ada service untuk Pasang. Kategori:",
				tostring(kategori), "Tipe:", tostring(dataItem and dataItem.tipe))
			return
		end

		local sukses, err, berhasilPasang = pcall(function()
			return service:apply(pemain, karakter, assetId, dataItem)
		end)

		if not sukses then
			Logger.error("Dispatcher", "Error di " .. tostring(namaService) .. ":apply:", err)
			local PanelBridge = svc("PanelBridge")
			if PanelBridge then
				PanelBridge.gagal(pemain, assetId, kategori, tostring(err))
			end
			return
		end

		-- Service bisa kembalikan false = item TIDAK terpasang
		if berhasilPasang == false then
			Logger.warn("Dispatcher", tostring(namaService), "melaporkan GAGAL memasang",
				tostring(assetId))
			local PanelBridge = svc("PanelBridge")
			if PanelBridge then
				PanelBridge.gagal(pemain, assetId, kategori, "Item tidak dapat dipasang")
			end
			return
		end

		-- 🆕 Setiap pemasangan BERHASIL memperbarui rekaman karakter terakhir.
		--    Ditulis dengan jeda (debounce) supaya kuota tulis DataStore aman
		--    walau pemain memasang banyak item berturut-turut.
		if AvatarTerakhir and type(AvatarTerakhir.simpan) == "function" then
			pcall(function()
				AvatarTerakhir.simpan(pemain, karakter, "pasang:" .. tostring(kategori), dataItem, assetId)
			end)
		end

		eventRefreshCermin:FireClient(pemain)

		-- (Removed: a misplaced "lepas:" save lived here and caused a double
		--  DataStore write on every successful Try.)

		return
	end
	
	

	-- =========================================================================
	-- 🗑️ LEPAS
	-- =========================================================================
	if aksi == "Lepas" then
		if not assetId then
			Logger.warn("Dispatcher", "assetId nil untuk Lepas")
			return
		end

		local Store = svc("PlayerStateStore")
		local catatan = Store and Store.peek(pemain)
			and Store.peek(pemain).item[tostring(assetId)] or nil

		-- =====================================================================
		-- 🚫 TANPA CATATAN → BawaanRemover, bukan Service kategori
		--
		--    Semua Service kategori mencari CATATAN lebih dulu; tanpa catatan
		--    tidak ada satu pun yang bisa melepas item. Ini terjadi pada aset
		--    milik pemain yang ikut terbawa ke karakter Try: label dari klien
		--    bisa "Try" walau asetnya bawaan, sehingga dulu percabangan ini
		--    terlewat dan item dilewati ("Item ... tidak ada — dilewati") —
		--    Take Off tampak tidak berfungsi padahal panel sudah berubah.
		-- =====================================================================
		if not catatan then
			local BawaanRemover = svc("BawaanRemover")
			local PanelBridge   = svc("PanelBridge")

			if BawaanRemover and PanelBridge then
				local sukses, hasil = pcall(function()
					return BawaanRemover.hapus(pemain, karakter, assetId, dataItem)
				end)

				if not sukses then
					Logger.error("Dispatcher", "Error di BawaanRemover:", hasil)
				elseif hasil then
					Logger.info("Dispatcher", "Item bawaan dihilangkan:", assetId)
					PanelBridge.kirim(pemain, "Lepas", kategori, assetId, dataItem, nil)

					-- 🧹 KEPALA = DUA KOTAK.
					--
					--    Body part kepala tidak punya catatan di state.item, jadi
					--    Take Off-nya SELALU sampai ke jalur ini — bukan ke
					--    BodyService:remove. Karena itu pembersihan kembar harus
					--    dijalankan DI SINI.
					--
					--    Yang dibersihkan: semua bundleItem yang slotFisik-nya kosong
					--    (tidak pernah benar-benar terpasang) — itulah sisa percobaan
					--    Dynamic Head sebelumnya yang membuat kotak bertambah 2→3→4.
					local slotKunci = tostring((type(dataItem) == "table" and dataItem.slotKunci) or "")
					local namaDiminta = tostring((type(dataItem) == "table" and dataItem.nama) or "")
					local iniKepala = (slotKunci == "desc:Head")
						or (string.find(slotKunci, "Head", 1, true) ~= nil)

					if iniKepala then
						local BSvc = svc("BodyService")
						if BSvc and type(BSvc.bersihkanBangkaiKepala) == "function" then
							local okBersih, daftarBuang = pcall(function()
								return BSvc:bersihkanBangkaiKepala(pemain, namaDiminta)
							end)
							if okBersih and type(daftarBuang) == "table" then
								for _, b in ipairs(daftarBuang) do
									pcall(function()
										PanelBridge.kirim(pemain, "Lepas", nil, b.kunci, b.dataItem, nil)
									end)
								end
							end
						end
					end

					-- 💾 Rekaman ikut diperbarui.
					--    Tanpa ini item yang sudah dilepas HIDUP LAGI saat respawn
					--    atau rejoin, karena rekaman lama masih memuatnya.
					if AvatarTerakhir and type(AvatarTerakhir.simpan) == "function" then
						pcall(function()
							AvatarTerakhir.simpan(pemain, karakter, "lepas:bawaan")
						end)
					end
				else
					-- 🧹 Meski penghapusan fisik gagal, PANEL dan REKAMAN tetap harus
					-- dibersihkan.
					--
					--
					-- Gejala lama: Take Off pakaian bawaan menjawab "tidak ditemukan
					-- di avatar", panel tidak dikabari, dan item kembali muncul
					-- setelah respawn karena rekaman masih memuatnya — padahal di
					-- karakter item itu sudah tidak ada.
					--
					-- Ketiadaan wujud fisik BUKAN alasan membiarkan panel basi.
					Logger.warn("Dispatcher", "Item bawaan", tostring(assetId),
						"tidak ditemukan di avatar — panel & rekaman tetap dibersihkan")

					pcall(function()
						PanelBridge.kirim(pemain, "Lepas", kategori, assetId, dataItem, nil)
					end)

					-- 🧾 Catat penanda permanen walau penghapusan fisik GAGAL.
					--
					--    Tanpa ini, item bawaan yang sudah di-Take Off MUNCUL LAGI
					--    setiap rejoin: rekaman menyimpan properti apa adanya, dan
					--    klien membacanya lagi dari deskripsi avatar Roblox.
					--
					--    Penanda inilah satu-satunya yang membuat Take Off bertahan
					--    melintasi server baru. Reset menghapusnya.
					local StoreB = svc("PlayerStateStore")
					if StoreB and type(StoreB.catatBawaanDibuang) == "function" then
						local propTarget = tostring(slotKunci or "")
						propTarget = propTarget:gsub("^desc:", ""):gsub("^cloth:", "")

						-- Kalau slot tidak diketahui, tebak dari deskripsi: properti
						-- mana yang masih memuat id ini.
						if propTarget == "" then
							local okD, descB = pcall(function()
								return karakter:FindFirstChildOfClass("Humanoid"):GetAppliedDescription()
							end)
							if okD and descB then
								for _, prop in ipairs({ "Shirt", "Pants", "GraphicTShirt", "Face",
									"HairAccessory", "HatAccessory", "Head" }) do
									local okP, nilai = pcall(function() return descB[prop] end)
									if okP and tonumber(nilai) == tonumber(assetId) then
										propTarget = prop
										break
									end
								end
							end
						end

						if propTarget ~= "" then
							pcall(function() StoreB.catatBawaanDibuang(pemain, propTarget) end)
							Logger.info("Dispatcher", "Penanda bawaan dicatat:", propTarget)

							-- Kabari klien supaya entri "Bawaan" itu tidak muncul lagi.
							if PanelBridge and type(PanelBridge.bawaanDibuang) == "function" then
								pcall(function()
									PanelBridge.bawaanDibuang(pemain, StoreB.bawaanDibuang(pemain))
								end)
							end
						end
					end

					if AvatarTerakhir and type(AvatarTerakhir.simpan) == "function" then
						pcall(function()
							AvatarTerakhir.simpan(pemain, karakter, "lepas:bawaan")
						end)
					end
				end
			end

			eventRefreshCermin:FireClient(pemain)

			-- 🔄 Ulangi sekali lagi setelah jeda: kalau Cermin menyalin karakter
			--    saat aset yang dilepas belum benar-benar hilang, klon lama
			--    tetap memuat aset itu.
			task.delay(JEDA_CERMIN_LEPAS, function()
				if pemain.Parent and pemain.Character == karakter then
					pcall(function() eventRefreshCermin:FireClient(pemain) end)
				end
			end)
			return
		end

		local namaService, service, kategoriEfektif, adaCatatan, kategoriRegistry =
			pilihServiceLepas(pemain, kategori, assetId)

		Logger.debug("Dispatcher", "Lepas cek:", assetId,
			"| kategori client:", tostring(kategori),
			"| kategori registry:", tostring(kategoriRegistry),
			"| ada catatan:", tostring(adaCatatan),
			"| service:", tostring(namaService))

		if adaCatatan and kategoriRegistry and kategori ~= kategoriRegistry then
			Logger.warn("Dispatcher", "Kategori TIDAK SINKRON untuk", assetId,
				"— client:", tostring(kategori),
				"registry:", tostring(kategoriRegistry),
				"| registry yang dipakai")
		end

		if service and type(service.remove) == "function" then
			local sukses, err = pcall(function()
				service:remove(pemain, karakter, assetId, dataItem)
			end)
			if not sukses then
				Logger.error("Dispatcher", "Error di " .. tostring(namaService) .. ":remove:", err)
				return
			end
		else
			-- Fallback: pakai DescriptionManager langsung (jangan sapu kategori)
			Logger.warn("Dispatcher", "Service tidak dikenali untuk Lepas — pakai jalur generik")
			local DescMgr = svc("DescriptionManager")
			local PanelBridge = svc("PanelBridge")

			if DescMgr then
				local sukses, err = pcall(function()
					return DescMgr.lepasKunciLengkap(pemain, karakter, tostring(assetId))
				end)
				if not sukses then
					Logger.error("Dispatcher", "Gagal lepas generik:", err)
					return
				end
			end

			if PanelBridge then
				PanelBridge.kirim(pemain, "Lepas", kategori, assetId, dataItem, nil)
			end

			-- Generic fallback has no service-level save, so persist here.
			if AvatarTerakhir and type(AvatarTerakhir.simpan) == "function" then
				pcall(function()
					AvatarTerakhir.simpan(pemain, karakter, "lepas:generik", dataItem, assetId)
				end)
			end
		end

		eventRefreshCermin:FireClient(pemain)
		return
	end

	Logger.warn("Dispatcher", "Aksi tidak dikenali:", tostring(aksi))
end)

-- =============================================================================
-- 🧽 BERSIHKAN SAAT KARAKTER RESPAWN
-- =============================================================================
local function sambungPemain(pemain)
	pemain.CharacterAdded:Connect(function()
		local Store = svc("PlayerStateStore")
		if Store then
			-- 💾 Selamatkan profil yang sedang aktif SEBELUM isinya dibersihkan.
			--    Tanpa ini, setiap item KamarPas (rambut, baju, aksesori tambahan)
			--    hilang saat respawn karena hanya hidup sebagai objek fisik +
			--    catatan di state, bukan di dalam deskripsi.
			if type(Store.simpanCadangan) == "function" then
				pcall(function() Store.simpanCadangan(pemain) end)
			end
			Store.clear(pemain)
		end
		Logger.info("Dispatcher", "State dibersihkan untuk:", pemain.Name)

		local PanelBridge = svc("PanelBridge")
		if PanelBridge then
			-- Panel TIDAK dibersihkan di sini. Keputusan itu sekarang diambil
			-- AvatarTerakhir setelah tahu apakah ada rekaman yang dipulihkan:
			--  • ada rekaman  → entri lama memang sudah mewakili profil yang sama,
				--    membiarkannya membuat penanda Full Body Try tetap hidup sehingga
				--    deteksi bawaan tidak menyedot tubuh Try ke panel;
				--  • tanpa rekaman → panel memang harus dikosongkan.
		end
	end)
end

for _, pemain in ipairs(Players:GetPlayers()) do
	sambungPemain(pemain)
end
Players.PlayerAdded:Connect(sambungPemain)

Players.PlayerRemoving:Connect(function(pemain)
	local Store = svc("PlayerStateStore")
	if Store then
		Store.remove(pemain)
	end
end)

-- =============================================================================
-- 🏷️ PENANDA VERSI
-- =============================================================================
local VERSI_DISPATCHER = "v2.0-sprint5c"

-- =============================================================================
-- 📌 RIWAYAT PERUBAHAN
--
--   sprint5c  Kategori Make Up.
--             PETA_KATEGORI["Kotak_MakeUp"] = FacesService. Awalnya sempat
--             diarahkan ke BodyService lewat HumanoidDescription, tetapi
--             HumanoidDescription build ini TIDAK punya properti
--             EyebrowAccessory / EyelashAccessory (diuji: "not a valid
--             member"). Bulu mata & alis harus jadi Accessory fisik, dan
--             FacesService sudah persis itu: AssetLoader → PhysicalInstaller.
--             Tidak ada service baru yang dibuat.
--
--   sprint5b  Reset — TUNTAS untuk SEMUA kategori.
--             Ditambahkan langkah "0" di cabang Reset: lepas semua catatan Try
--             lebih dulu lewat DescriptionManager.hapusSemuaCatatan(..., false).
--             Sebelumnya Reset hanya memanggil BaselineManager.restore() yang
--             mengembalikan HumanoidDescription saja; item Clothing / Faces /
--             Accessories / Hair terpasang sebagai OBJEK FISIK bertanda
--             "DariKamarPas", sehingga tetap menempel dan cocok() membuat
--             ApplyDescription dilewati. Body & Animasi tidak terpengaruh
--             karena keduanya memang bekerja lewat deskripsi / folder Animate.
--
--             tanpaRestore = false dipilih sengaja: memakai jalur Lepas yang
--             sudah terbukti (objek Try di-Destroy, objek asli hasil escrow
--             dipasang kembali, properti deskripsi kembali ke rekaman asal).
--             Fungsi & logika lain tidak diubah.
--
--   sprint5   Item aktif selalu menampilkan properti ASLI (ItemDetector
--             v2.0-sprint4d) — tidak diubah.
-- =============================================================================

-- ⚠️ PETA_KATEGORI di-key oleh STRING, jadi #PETA_KATEGORI selalu 0.
--    Hitung jumlah kunci + kumpulkan service unik untuk banner.
local jumlahKategori = 0
local daftarKategori = {}
local serviceUnik = {}
local daftarService = {}
for namaKategori, namaService in pairs(PETA_KATEGORI) do
	jumlahKategori = jumlahKategori + 1
	table.insert(daftarKategori, namaKategori)
	if not serviceUnik[namaService] then
		serviceUnik[namaService] = true
		table.insert(daftarService, namaService)
	end
end
table.sort(daftarKategori)
table.sort(daftarService)

Logger.info("Dispatcher", "═══════════════════════════════════════════════")
Logger.info("Dispatcher", "🖥️ SKRIP DISPATCHER " .. VERSI_DISPATCHER .. " aktif")
Logger.info("Dispatcher", "═══════════════════════════════════════════════")
Logger.info("Dispatcher", "Router V2 siap menerima AmbilBajuLive")
Logger.info("Dispatcher", "Kategori terdaftar:", jumlahKategori,
	"(" .. table.concat(daftarKategori, ", ") .. ")")
Logger.info("Dispatcher", "Service tujuan:", #daftarService,
	"(" .. table.concat(daftarService, ", ") .. ")")
Logger.info("Dispatcher", "═══════════════════════════════════════════════")
