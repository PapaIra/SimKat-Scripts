local tombol   = script.Parent                        -- TombolKatalog
local mainGui  = tombol.Parent                        -- MainGui
local bigBox   = mainGui:WaitForChild("BigBox")
local kamarPas = mainGui:WaitForChild("KamarPas")

tombol.MouseButton1Click:Connect(function()
	tombol.Visible   = false
	bigBox.Visible   = true
	kamarPas.Visible = true
end)