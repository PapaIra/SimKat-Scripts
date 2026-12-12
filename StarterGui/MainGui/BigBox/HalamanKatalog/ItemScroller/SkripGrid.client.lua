local scroller = script.Parent
local grid = scroller:FindFirstChildOfClass("UIGridLayout")
local padding = scroller:FindFirstChildOfClass("UIPadding")

local KOLOM = 5
local SKALA_KARTU = 0.97     -- kartu 97% dari lebar yang tersedia. Sisa 3%
                             -- jadi kelonggaran: pembulatan piksel tidak akan
                             -- pernah mendorong kolom ke-5 keluar layar.
local RASIO_TINGGI = 1.36    -- tinggi SEL = 1,36 x lebarnya, sehingga kotak
                             -- gambar di dalam kartu menjadi PERSEGI (1:1).
                             -- Sisa 0,36 dipakai nama + harga di bawah gambar.
                             --
                             -- 10-11-26: diturunkan dari 1,45 supaya kartu lebih
                             -- pendek dan etalase lebih padat. Kotak gambar TIDAK
                             -- ikut mengecil, karena tingginya = 1/RASIO_TINGGI x
                             -- tinggi kartu (lihat ItemSampel.KotakGambar), jadi
                             -- nilai ini dan ItemSampel harus disetel BERSAMAAN.
                             -- Nilai yang sama juga wajib dipakai SkripGridRelated
                             -- & SkripGridRecommended: ketiganya berbagi template
                             -- ItemSampel yang sama.
local RASIO_JARAK_X = 0.09   -- jarak samping = 9% lebar kartu
local RASIO_JARAK_Y = 0.09   -- jarak antar baris = 9% lebar kartu

-- 🆕 Tugas 9-11-26: kerapatan vertikal antar kartu dikurangi beberapa piksel
-- dari hasil hitungan rasio di atas, supaya kartu lebih rapat ke bawah.
-- Kalau suatu saat kartu jadi saling tumpang tindih, kecilkan angka ini.
local KURANGI_VERTIKAL = 6

local function atur()
	if not grid then return end

	local lebar = scroller.AbsoluteSize.X - scroller.ScrollBarThickness
	if lebar <= 0 then return end

	if padding then
		local skala = scroller.AbsoluteSize.X
		lebar -= padding.PaddingLeft.Scale * skala + padding.PaddingLeft.Offset
		lebar -= padding.PaddingRight.Scale * skala + padding.PaddingRight.Offset
	end
	if lebar <= 0 then return end

	-- lebar = KOLOM * sel + (KOLOM - 1) * jarakX, dengan jarakX = RASIO_JARAK_X * sel
	local sel = math.floor((lebar * SKALA_KARTU) / (KOLOM + RASIO_JARAK_X * (KOLOM - 1)))
	if sel <= 0 then return end

	local jarakX = math.floor(sel * RASIO_JARAK_X)
	local jarakY = math.max(0, math.floor(sel * RASIO_JARAK_Y) - KURANGI_VERTIKAL)
	grid.CellPadding = UDim2.fromOffset(jarakX, jarakY)
	grid.CellSize = UDim2.fromOffset(sel, math.floor(sel * RASIO_TINGGI))
end

-- Sisa 3% dibagi rata kiri-kanan supaya grid tetap simetris.
pcall(function()
	grid.HorizontalAlignment = Enum.HorizontalAlignment.Center
end)

atur()
scroller:GetPropertyChangedSignal("AbsoluteSize"):Connect(atur)

-- Saat F5, ukuran scroller kadang belum final ketika skrip ini pertama jalan,
-- sehingga sempat hanya 4 kolom yang muat. Ulangi sebentar di awal supaya
-- jumlah kolom langsung benar tanpa perlu mengubah ukuran window.
task.spawn(function()
	for _ = 1, 12 do
		task.wait(0.1)
		atur()
	end
end)
