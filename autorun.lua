-- Loads the nuclide mod every time The Powder Toy starts.
-- If you already had an autorun.lua, add the line below to it instead.
local ok, err = pcall(dofile, "nuclide_mod.lua")
if not ok then print("Nuclide mod failed to load: " .. tostring(err)) end
