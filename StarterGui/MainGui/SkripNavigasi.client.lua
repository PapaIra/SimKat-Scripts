local mainGui = script:FindFirstAncestorOfClass("ScreenGui")

local function cari(nama)
	local obj = mainGui:FindFirstChild(nama, true)
	if not obj then
		warn("Tidak ditemukan di MainGui: " .. nama)
	end
	return obj
end

local bigBox = cari("BigBox")
local halaman = cari("HalamanKatalog")
local bento = cari("BentoContainer")
local kamarPas = cari("KamarPas")
local tombolKatalog = cari("TombolKatalog")
local tombolX = cari("CloseBtn")

local function tutupToko()
	-- reset ke menu Bento supaya saat toko dibuka lagi, tampilan mulai dari sana
	if halaman then halaman.Visible = false end
	if bento then bento.Visible = true end

	-- tutup toko, kembali ke main UI
	if bigBox then bigBox.Visible = false end
	if kamarPas then kamarPas.Visible = false end
	if tombolKatalog then tombolKatalog.Visible = true end
end

if tombolX then
	tombolX.Activated:Connect(tutupToko)
end
