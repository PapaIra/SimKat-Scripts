--Data disimpan sementara di memori (bisa di-upgrade ke DataStore nanti)--

-- =============================================================================
-- ⭐ WISHLIST STATE — PENYIMPANAN FAVORIT SEMENTARA (v1.0)
--    ModuleScript di ReplicatedStorage
-- =============================================================================

local WishlistState = {}
WishlistState.VERSI = "v1.0"

-- Tabel penyimpanan: { [itemId] = true }
local wishlist = {}

-- Event untuk memberi tahu UI jika ada perubahan
WishlistState.Changed = Instance.new("BindableEvent")

-- Fungsi untuk mengecek apakah item ada di wishlist
function WishlistState.isWishlisted(itemId)
	return wishlist[tostring(itemId)] == true
end

-- Fungsi untuk menambah/menghapus item dari wishlist
function WishlistState.toggle(itemId)
	local id = tostring(itemId)
	wishlist[id] = not wishlist[id]
	if not wishlist[id] then wishlist[id] = nil end

	print("[Wishlist] Item", id, "sekarang:", wishlist[id] and "Favorit ★" or "Biasa ☆")

	-- Beri tahu UI bahwa status berubah
	WishlistState.Changed:Fire(id, wishlist[id] == true)
	return wishlist[id] == true
end

-- Fungsi untuk mengambil semua daftar favorit (berguna nanti untuk halaman khusus Wishlist)
function WishlistState.getAll()
	return wishlist
end

return WishlistState