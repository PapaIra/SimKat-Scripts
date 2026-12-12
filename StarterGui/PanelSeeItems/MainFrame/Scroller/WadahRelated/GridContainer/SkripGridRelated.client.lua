local gridContainer = script.Parent
local grid = gridContainer:FindFirstChildOfClass("UIGridLayout")
local parentWadah = gridContainer.Parent -- WadahRelated atau WadahRecommended

local KOLOM = 6
local PADDING = 10
local RASIO_TINGGI = 1.36 -- 10-11-26: disamakan dengan SkripGrid (kartu lebih pendek).
-- Wajib sama karena berbagi template ItemSampel: kotak gambar = 1/RASIO_TINGGI.

local function atur()
	if not grid or not parentWadah then return end

	-- 🆕 Gunakan lebar Wadah itu sendiri, bukan Scroller penuh
	local lebar = parentWadah.AbsoluteSize.X
	if lebar <= 0 then return end

	local totalPaddingX = PADDING * (KOLOM - 1)
	local sel = math.floor((lebar - totalPaddingX) / KOLOM)
	if sel <= 0 then return end

	grid.CellSize = UDim2.fromOffset(sel, math.floor(sel * RASIO_TINGGI))
	grid.CellPadding = UDim2.fromOffset(PADDING, PADDING)
end

atur()
parentWadah:GetPropertyChangedSignal("AbsoluteSize"):Connect(atur)