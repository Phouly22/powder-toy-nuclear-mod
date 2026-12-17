-- ============================================================================
-- Nuclide mod for The Powder Toy, step 4: every nuclide as one element
--
-- Nuclides
--   NUCL  any nuclide (solid); NUCM molten, NUCG gas. Each particle carries Z
--         in tmp and A in tmp2. Half-lives and decay modes for all 3,339
--         observed nuclides come from NUBASE2020 (nubase_data.lua); phases
--         from each element's real melting and boiling points. Alpha, beta-,
--         beta+/EC (with 511 keV pairs), spontaneous fission, proton and
--         neutron emission; decay energy from the mass excesses heats the
--         pixel. Hover a particle to see what it is. In sandbox mode,
--         selecting NUCL opens a picker (or NUCL.pickNuclide("Co-60")).
--   Neutron capture: A+1, with a gamma cascade of the real separation
--   energy. Fission: two real fragments (heavy near A=140, light the rest),
--   which then decay down their own chains. Hand-entered data (U, Pu, Am,
--   Bi, Po alpha lines and gammas; cross-sections for U-235/238, Pu-239/240/
--   241, Am-241, Bi-209, Xe-135, Sm-149, Gd-157, Cd-113) overrides the
--   generic values; other actinides get estimated cross-sections.
--   The old one-per-nuclide elements (U235, PU39, TH34 ...) turn themselves
--   into NUCL, so older saves still load.
-- Other elements
-- Separation and storage
--   VACU  tool (Tools menu): deletes what it touches and keeps it in the bank
--         (nuclides by nuclide, other materials by element); saved to
--         nuclide_bank.txt
--   BANK  draws from the bank; selecting it opens the bank panel to pick what
--         it places; each particle uses one from the stock. In campaign the
--         bank is the only way to place made nuclides.
--   Chart of nuclides: the "Nuclide chart" button above the counter box. A
--         nuclide counts as discovered once you bank it with VACU; the chart
--         colours discovered ones by decay mode. Kept in nuclide_discovered.txt.
--   GEIG  Geiger detector (Electronics menu): counts and absorbs the radiation
--         kinds set in its panel; sparks touching wires on each count
--   IFLT  isotope filter: a solid block that moves nuclides of one mass
--         number straight through it and holds the rest (or the opposite);
--         selecting it opens its panel.
--   NURN  natural uranium brush: places U-235 (0.7204 %) or U-238
--   UMIX  adjustable uranium brush (panel opens when you select it)
--   FNEU  fast neutron: born in fission; slowed to thermal (the game's NEUT)
--         by collisions in moderators; scattered by reflectors
--   BERY  beryllium: reflector and moderator; Be-9(alpha,n) and (gamma,n)
--   HAFN  hafnium: control-rod metal, strong neutron absorber
--   ZIRC  zirconium: cladding metal, nearly transparent to neutrons
--   BORN  natural boron brush: B-10 (19.9 %) or B11
--   B10   B-10 + n -> Li-7 (game LITH) + alpha (+ 478 keV gamma 94 %)
--   B11   boron-11, almost transparent to neutrons
--   BISM  bismuth-209 (raw): captures neutrons -> Bi-210 -> Po-210 -> Pb-206
--   GRPH  graphite (raw): carbon moderator; also made when beryllium catches an alpha
--   ALPH  alpha particle: loses energy in matter, becomes HE4 when it stops
--         or after picking up two electrons (ELEC)
--   HE4   helium gas
-- Reactions: Be-9 + alpha -> C-12 + n (+4.44 MeV gamma); Be-9 + gamma (>1.67 MeV)
-- -> 2 He + n; deuterium + gamma (>2.22 MeV) -> hydrogen + n.
-- Campaign: only natural uranium and stable raw materials are in the menu;
-- everything else is made in the game. NUCL.setSandbox(true) shows all.
-- Uses the game's own NEUT (thermal neutrons), ELEC (beta electrons) and PHOT (gammas).
-- Gamma energy is stored in the photon's colour (see "Colour <-> energy").
--
-- Load: put this file and nubase_data.lua in the TPT folder, then in the Lua
-- console (~):  dofile("nuclide_mod.lua")
-- Safe to run again after edits; existing elements are reused.
-- ============================================================================

local MOD = "NUCL"
NUCL = NUCL or {}   -- global so settings can be changed from the console

-- ---------------------------------------------------------------- settings --
local function default(key, value) if NUCL[key] == nil then NUCL[key] = value end end
-- Seconds of nuclide time per game frame. All half-lives use the same scale,
-- so ratios stay real. Kept slow on purpose for now.
default("secondsPerFrame", 1e12)
-- Short-lived nuclides: any half-life shorter than shortLivedFrames game
-- frames (at secondsPerFrame) is stretched toward that length so it stays
-- around long enough to use. The stretch keeps the order: shorter real
-- half-lives still decay sooner. Game half-life = H * (real/H)^power.
default("shortLivedFrames", 3000)
default("shortLivedPower", 0.1)
-- Multipliers for rare reactions (1 = real rates, which are far too rare to
-- see at game scale; the defaults are boosted): Be-9(alpha,n) and the
-- photoneutron reactions in beryllium and heavy water.
default("alphaNBoost", 1000)
default("photoNBoost", 100)
-- Campaign (false) or sandbox (true) menu. See NUCL.setSandbox.
default("sandbox", false)
-- Heat from radioactive decay, as a multiple of the real decay energy (on the
-- same kelvin-per-MeV scale as fissionHeat). 0 turns decay heat off.
default("decayHeat", 1)
-- Beta-delayed neutrons from fission-product chains. Off by default because
-- the six-group model (delayedBoost) already makes them; turn this on and set
-- delayedBoost = 0 to let the real chains make them instead.
default("chainDelayedNeutrons", false)
-- Nuclide placed by the NUCL tool (sandbox): Z and A.
default("pickZ", 92)
default("pickA", 235)
-- Multiplier on spontaneous fission only. 1 = real branching ratio.
default("sfBoost", 1)
-- Natural abundance of U-235 by atom fraction.
default("u235Fraction", 0.007204)
-- Size of one pixel in centimetres. Every neutron interaction uses real
-- macroscopic cross-sections (per cm) times the distance moved, so this one
-- number sets how big things are. At 0.8 a fast neutron crosses about 20 px
-- of U-235 metal before it is absorbed.
default("cmPerPixel", 0.8)
-- Speed of fast neutrons in pixels per frame. Interactions are charged to
-- the cell a neutron lands in, so neutrons must not skip cells: at about one
-- pixel per frame every cell on the path gets its say.
default("fastSpeed", 1)
if NUCL.fastSpeed > 1 then NUCL.fastSpeed = 1 end
-- How many nuclei one fuel pixel stands for. With N > 1 a fission or capture
-- releases its neutrons, gammas and heat every time but changes the pixel
-- only 1 time in N, so fuel lasts N times longer. 1 = one pixel, one nucleus.
default("nucleiPerPixel", 1)
-- Delayed neutrons: a small share of fission neutrons comes out later, from
-- fission products (real six-group data). 1 = real share (0.65 % for U-235).
default("delayedBoost", 1)
-- Game frames per real second of precursor decay (real delays are 0.2-80 s).
default("delayedFramesPerSecond", 20)
-- Heat (kelvin) added to the particle where a fission happens.
default("fissionHeat", 600)
-- Prompt gammas per fission (real average is about 8) and their mean energy.
default("fissionGammas", 8)
default("fissionGammaMeanKeV", 900)
-- Alpha energy loss per frame (keV) by what it is passing through.
default("alphaLossEmpty", 100)
default("alphaLossGas", 200)
default("alphaLossDense", 2000)   -- powders, liquids, solids
default("alphaMaxSpeed", 3)       -- pixels/frame at 5 MeV
-- Energy range mapped onto the photon colour spectrum.
default("gammaMinKeV", 10)
default("gammaMaxKeV", 10000)

local YEAR = 365.25 * 86400
local DAY, MINUTE = 86400, 60
local LN2 = math.log(2)

-- ------------------------------------------------------------------ helpers --
local function getOrAllocate(identifier)
  local existing = elem[MOD .. "_PT_" .. identifier]
  if existing then return existing end
  local id = elem.allocate(MOD, identifier)
  if id == -1 then error("Could not allocate " .. identifier) end
  return id
end

local function cloneElement(baseId, identifier, props)
  local id = getOrAllocate(identifier)
  elem.element(id, elem.element(baseId))
  for k, v in pairs(props) do elem.property(id, k, v) end
  return id
end

-- Chance that an event with decay constant lambda (1/s) happens this frame.
local function chance(lambda)
  local x = lambda * NUCL.secondsPerFrame
  if x < 1e-6 then return x end          -- avoids rounding to zero
  return 1 - math.exp(-x)
end

-- Game half-life in frames, with short-lived nuclides stretched (see settings).
local function halfLifeFrames(seconds)
  local f = seconds / NUCL.secondsPerFrame
  local H = NUCL.shortLivedFrames
  if f >= H then return f end
  return H * (f / H) ^ NUCL.shortLivedPower
end
NUCL.halfLifeFrames = halfLifeFrames
-- Chance per frame that a nuclide with this half-life decays, times a branch share.
local function decayChance(seconds, share)
  local x = LN2 / halfLifeFrames(seconds)
  local p = x < 1e-6 and x or 1 - math.exp(-x)
  return p * share
end

local function hasFlag(value, flag)      -- bit test without a bit library
  return math.floor(value / flag) % 2 == 1
end

local function inBounds(x, y)
  return x >= 0 and y >= 0 and x < sim.XRES and y < sim.YRES
end

local function pickWeighted(list)        -- list of { value, weight }
  local total = 0
  for _, e in ipairs(list) do total = total + e[2] end
  local r = math.random() * total
  for _, e in ipairs(list) do
    r = r - e[2]
    if r <= 0 then return e[1] end
  end
  return list[#list][1]
end

local function sampleCount(mean)         -- e.g. 2.43 -> 2 or 3, averaging 2.43
  local n = math.floor(mean)
  if math.random() < mean - n then n = n + 1 end
  return n
end

-- ------------------------------------------------- Colour <-> energy (PHOT) --
-- PHOT's ctype is a 30-bit spectrum: high bits draw red, low bits draw blue.
-- A gamma is a band of 3 adjacent bits. Low energy sits at the red end,
-- high energy at the blue end, on a log scale from gammaMinKeV to gammaMaxKeV.
-- 28 band positions over 3 decades: each step is about 29 % in energy.
local BAND = 3
local POSITIONS = 30 - BAND

function NUCL.energyToCtype(keV)
  local lo, hi = math.log(NUCL.gammaMinKeV), math.log(NUCL.gammaMaxKeV)
  local f = (math.log(keV) - lo) / (hi - lo)
  f = math.max(0, math.min(1, f))
  local pos = math.floor(f * POSITIONS + 0.5)       -- 0 = lowest energy
  local lowBit = POSITIONS - pos
  return 7 * 2 ^ lowBit
end

function NUCL.ctypeToEnergy(ctype)
  local sum, count = 0, 0
  for b = 0, 29 do
    if hasFlag(ctype, 2 ^ b) then sum = sum + b; count = count + 1 end
  end
  if count == 0 then return 0 end
  local center = sum / count
  local pos = POSITIONS - (center - (BAND - 1) / 2)
  local lo, hi = math.log(NUCL.gammaMinKeV), math.log(NUCL.gammaMaxKeV)
  return math.exp(lo + (pos / POSITIONS) * (hi - lo))
end

-- ------------------------------------------------------ non-decaying elements --
local HE4 = cloneElement(elem.DEFAULT_PT_HYGN, "HE4", {
  Name = "HE4", Colour = 0xE8F4FF, MenuSection = elem.SC_GAS, MenuVisible = 1,
  Description = "Helium-4 gas. Formed when alpha particles stop or gain two electrons.",
})

local ALPH = getOrAllocate("ALPH")
elem.element(ALPH, elem.element(elem.DEFAULT_PT_NEUT))
for k, v in pairs({
  Name = "ALPH", Colour = 0xFFD040, MenuSection = elem.SC_NUCLEAR, MenuVisible = 1,
  Description = "Alpha particle (He-4 nucleus). Stopped quickly by matter; becomes helium.",
  Properties = elem.TYPE_ENERGY, Gravity = 0, AirDrag = 0, AirLoss = 1, Loss = 1,
  Advection = 0, Diffusion = 0, Weight = -1,
}) do elem.property(ALPH, k, v) end

local function placeholder(identifier, base, colour, desc)
  return cloneElement(base, identifier, {
    Name = identifier, Colour = colour, Description = desc,
    MenuSection = elem.SC_NUCLEAR, MenuVisible = 1,
  })
end

local ids = {}
ids.TH34 = placeholder("TH34", elem.DEFAULT_PT_URAN, 0x8A8A6A, "Thorium-234 (placeholder, no decay yet).")
ids.TH31 = placeholder("TH31", elem.DEFAULT_PT_URAN, 0x7F8A70, "Thorium-231 (placeholder, no decay yet).")
ids.TH32 = placeholder("TH32", elem.DEFAULT_PT_URAN, 0x8C8C78, "Thorium-232 (placeholder, no decay yet).")
ids.NP37 = placeholder("NP37", elem.DEFAULT_PT_URAN, 0x5C7466, "Neptunium-237 (placeholder; real half-life 2.1 million years).")
ids.PU42 = placeholder("PU42", elem.DEFAULT_PT_PLUT, 0x5E4E78, "Plutonium-242 (placeholder; real half-life 373,000 years).")
ids.AM42 = placeholder("AM42", elem.DEFAULT_PT_URAN, 0x9A6A5A, "Americium-242 (placeholder).")
ids.PB06 = placeholder("PB06", elem.DEFAULT_PT_URAN, 0x6E7178, "Lead-206. Stable: the end of the Po-210 decay and of the U-238 chain.")
ids.FISP = placeholder("FISP", elem.DEFAULT_PT_URAN, 0x7A5C5C, "Fission products (placeholder for the two lighter nuclei).")

local NEUT = elem.DEFAULT_PT_NEUT
local FNEU = getOrAllocate("FNEU")
elem.element(FNEU, elem.element(NEUT))
for k, v in pairs({
  Name = "FNEU", Colour = 0xFF7A3D, MenuSection = elem.SC_NUCLEAR, MenuVisible = 1,
  Description = "Fast neutron. Made by fission; moderators slow it into a thermal neutron (NEUT).",
  -- same game lifetime as NEUT (480-959 frames), so none bounce around a sealed box forever
  Properties = elem.TYPE_ENERGY + elem.PROP_LIFE_DEC + elem.PROP_LIFE_KILL_DEC, Gravity = 0, AirDrag = 0, AirLoss = 1, Loss = 1,
  Advection = 0, Diffusion = 0, Weight = -1,
}) do elem.property(FNEU, k, v) end

local HAFN = cloneElement(elem.DEFAULT_PT_METL, "HAFN", {
  Name = "HAFN", Colour = 0x9EA3A8, MenuSection = elem.SC_SOLIDS, MenuVisible = 1,
  Description = "Hafnium. Control-rod metal: absorbs thermal neutrons strongly and epithermal ones too. Melts at 2506 K.",
  HighTemperature = 2506,
})

local ZIRC = cloneElement(elem.DEFAULT_PT_METL, "ZIRC", {
  Name = "ZIRC", Colour = 0xD8DCD2, MenuSection = elem.SC_SOLIDS, MenuVisible = 1,
  Description = "Zirconium. Fuel-cladding metal that neutrons pass through almost freely. Melts at 2128 K.",
  HighTemperature = 2128,
})

local function boronSolid(identifier, colour, desc)
  return cloneElement(elem.DEFAULT_PT_METL, identifier, {
    Name = identifier, Colour = colour, Description = desc,
    MenuSection = elem.SC_SOLIDS, MenuVisible = 1,
    Properties = elem.TYPE_SOLID, HighTemperature = 2349,   -- metalloid: does not conduct
  })
end
local B10 = boronSolid("B10", 0x5A4A3A, "Boron-10. Swallows thermal neutrons and splits into lithium-7 and an alpha particle.")
local B11 = boronSolid("B11", 0x6E5E4C, "Boron-11. Almost transparent to neutrons.")
local BORN = boronSolid("BORN", 0x65553F, "Natural boron: places 19.9 % B-10 and 80.1 % B-11.")

local GRPH = cloneElement(elem.DEFAULT_PT_METL, "GRPH", {
  Name = "GRPH", Colour = 0x3A3C40, MenuSection = elem.SC_SOLIDS, MenuVisible = 1,
  Description = "Graphite (carbon). Neutron moderator: slows neutrons in about 115 collisions and barely absorbs them.",
  HighTemperature = 3900,
})
ids.BISM = cloneElement(elem.DEFAULT_PT_METL, "BISM", {
  Name = "BISM", Colour = 0xC9B6C4, MenuSection = elem.SC_SOLIDS, MenuVisible = 1,
  Description = "Bismuth-209 (raw). Catches neutrons now and then and becomes Bi-210, which decays to polonium-210. Melts at 545 K.",
  HighTemperature = 545,
})

local BERY = cloneElement(elem.DEFAULT_PT_METL, "BERY", {
  Name = "BERY", Colour = 0xC4CCD4, MenuSection = elem.SC_SOLIDS, MenuVisible = 1,
  Description = "Beryllium. Light metal that scatters neutrons back (reflector) and slowly moderates them.",
  HighTemperature = 1560,
})

-- ------------------------------------------------------------ decay data --
-- Sources: IAEA decay data evaluations / ENSDF. Half-lives in seconds.
-- alphas: { energy keV, intensity % }. gammas: { energy keV, emission % per decay }.
-- mode: "alpha" or "beta". sfFraction: spontaneous fission share of decays.
local DATA = {
  U238 = {
    colour = 0x5A6B3C, halfLife = 4.468e9 * YEAR, mode = "alpha", daughter = "TH34",
    desc = "Uranium-238. Alpha decay to Th-234; rare spontaneous fission; captures neutrons to U-239.",
    alphas = { {4198, 79.0}, {4151, 20.9}, {4038, 0.078} },
    gammas = { {49.55, 0.0697}, {113.5, 0.0174} },
    sfFraction = 5.45e-7, sfNeutrons = 2.0,
  },
  U235 = {
    colour = 0x6E8A3A, halfLife = 7.04e8 * YEAR, mode = "alpha", daughter = "TH31",
    desc = "Uranium-235. Alpha decay to Th-231; fissions when it absorbs a neutron.",
    alphas = {
      {4596.4, 4.74}, {4556.0, 3.79}, {4502.4, 1.28}, {4437.9, 0.236},
      {4414.9, 3.01}, {4397.8, 57.19}, {4381.1, 0.106}, {4366.1, 18.80},
      {4361.9, 0.206}, {4327.9, 0.405}, {4322, 3.33}, {4266, 0.22},
      {4227.6, 0.122}, {4214.7, 5.95}, {4152, 0.294},
    },
    gammas = {
      {109.19, 1.66}, {143.767, 10.94}, {163.356, 5.08}, {182.62, 0.39},
      {185.720, 57.1}, {194.940, 0.63}, {202.12, 1.08}, {205.316, 5.02},
      {221.386, 0.118}, {240.88, 0.074}, {246.83, 0.055},
    },
    sfFraction = 7.0e-11, sfNeutrons = 1.9,
  },
  U236 = {
    colour = 0x66783E, halfLife = 2.342e7 * YEAR, mode = "alpha", daughter = "TH32",
    desc = "Uranium-236. Made when U-235 captures a neutron without fissioning. Alpha decay to Th-232.",
    alphas = { {4494, 74}, {4445, 26} },
    gammas = { {49.369, 0.078}, {112.750, 0.019} },
  },
  U239 = {
    colour = 0x7A8A30, halfLife = 23.45 * MINUTE, mode = "beta", daughter = "NP39",
    desc = "Uranium-239. Made when U-238 captures a neutron. Beta decay to Np-239.",
    gammas = { {43.533, 4.07}, {74.664, 49.2}, {662.24, 0.182}, {819.22, 0.148}, {844.10, 0.162} },
  },
  NP39 = {
    colour = 0x5F7A6A, halfLife = 2.356 * DAY, mode = "beta", daughter = "PU39",
    desc = "Neptunium-239. Beta decay to Pu-239.",
    gammas = {
      {61.460, 1.30}, {106.123, 26.3}, {209.753, 3.42}, {226.38, 0.259},
      {228.183, 11.14}, {277.599, 14.44}, {315.880, 1.60}, {334.310, 2.06},
    },
  },
  PU39 = {
    colour = 0x6A5A8A, halfLife = 2.411e4 * YEAR, mode = "alpha", daughter = "U235",
    desc = "Plutonium-239. Alpha decay to U-235; fissions or captures neutrons (to Pu-240).",
    alphas = { {5156.59, 70.77}, {5144.3, 17.11}, {5105.5, 11.94} },
    gammas = { {51.624, 0.02722}, {56.828, 0.001152}, {129.296, 0.00631}, {375.054, 0.001554}, {413.713, 0.001466} },
  },
  PU40 = {
    colour = 0x635486, halfLife = 6.561e3 * YEAR, mode = "alpha", daughter = "U236",
    desc = "Plutonium-240. Alpha decay to U-236; rare spontaneous fission; captures neutrons (to Pu-241).",
    alphas = { {5168.17, 72.8}, {5123.68, 27.1} },
    gammas = { {45.242, 0.0450}, {104.234, 0.00714}, {160.307, 0.0004045} },
    sfFraction = 5.75e-8, sfNeutrons = 2.15,
  },
  PU41 = {
    colour = 0x7A5A96, halfLife = 14.29 * YEAR, mode = "beta", daughter = "AM41",
    desc = "Plutonium-241. Beta decay to Am-241 (14.3 years); fissions or captures neutrons.",
    gammas = { {103.680, 0.000102}, {148.567, 0.000185} },
  },
  AM41 = {
    colour = 0xB0784A, halfLife = 432.6 * YEAR, mode = "alpha", daughter = "NP37",
    desc = "Americium-241. Alpha decay to Np-237 with a 59.5 keV gamma; mix with beryllium for a neutron source.",
    alphas = { {5544.5, 0.37}, {5511.5, 0.225}, {5485.56, 84.8}, {5442.80, 13.1}, {5388, 1.66} },
    gammas = { {26.3446, 2.40}, {33.1963, 0.121}, {59.5409, 35.78}, {98.95, 0.0203}, {102.97, 0.0195} },
  },
  BI10 = {
    colour = 0xB89CB0, halfLife = 5.012 * DAY, mode = "beta", daughter = "PO10",
    desc = "Bismuth-210. Beta decay to Po-210 (5.0 days).",
    gammas = {},
  },
  PO10 = {
    colour = 0xA88AA0, halfLife = 138.376 * DAY, mode = "alpha", daughter = "PB06",
    desc = "Polonium-210. Alpha decay to stable Pb-206 (138 days), almost no gammas.",
    alphas = { {5304.33, 100} },
    gammas = { {803.06, 0.00103} },
  },
}

-- Neutron reactions, cross-sections in barns (approximate). thermal = slow
-- (NEUT), fast = fission-spectrum average (FNEU). nu = neutrons per fission.
-- capturedTo: what the nucleus becomes; captureKeV: energy of its gamma cascade.
local U_ATOMS = 0.048   -- uranium metal, atoms per barn-centimetre
local REACTIONS = {
  U235 = { capturedTo = "U236", captureKeV = 6545,
           thermal = { fission = 585.1, capture = 98.7, nu = 2.43 },
           fast    = { fission = 1.24,  capture = 0.09, nu = 2.6 } },
  U238 = { capturedTo = "U239", captureKeV = 4806,
           thermal = { fission = 0,    capture = 2.68 },
           fast    = { fission = 0.31, capture = 0.07, nu = 2.8 } },
  PU39 = { capturedTo = "PU40", captureKeV = 6534,
           thermal = { fission = 747.4, capture = 270.7, nu = 2.874 },
           fast    = { fission = 1.80,  capture = 0.05,  nu = 3.1 } },
  PU40 = { capturedTo = "PU41", captureKeV = 5241,
           thermal = { fission = 0.06, capture = 289.5, nu = 2.9 },
           fast    = { fission = 1.3,  capture = 0.1,   nu = 3.1 } },
  PU41 = { capturedTo = "PU42", captureKeV = 6310,
           thermal = { fission = 1012, capture = 361, nu = 2.95 },
           fast    = { fission = 1.6,  capture = 0.1, nu = 3.1 } },
  AM41 = { capturedTo = "AM42", captureKeV = 5538,
           thermal = { fission = 3.2, capture = 684, nu = 3.2 },
           fast    = { fission = 0.3, capture = 0.5, nu = 3.3 } },
  BISM = { capturedTo = "BI10", captureKeV = 4605, atoms = 0.0282,
           thermal = { fission = 0, capture = 0.0338 },
           fast    = { fission = 0, capture = 0.002 } },
}

-- ------------------------------------------------------------------ small helpers --
local function changeType(i, t) sim.partChangeType(i, t) end
local function setUpdate(id, fn) elem.property(id, "Update", fn) end

-- --------------------------------------------------------- generic nuclides --
-- One family of elements holds every nuclide observed in NUBASE2020: each
-- particle's tmp is Z (protons) and tmp2 is A (mass number). Which of the three
-- elements a particle is follows its temperature and that chemical element's
-- real melting and boiling points:
--   NUCL  solid (a powder, like the game's uranium)
--   NUCM  molten
--   NUCG  gas
-- Half-lives and decay modes come from NUBASE2020; decay energies from its mass
-- excesses. Hand-entered data (alpha lines, gammas, cross-sections) overrides
-- the generic values for the nuclides in DATA and REACTIONS.
if not NUBASE then
  local ok, err = pcall(dofile, "nubase_data.lua")
  if not ok then error("The nuclide mod needs nubase_data.lua beside it: " .. tostring(err)) end
end
local NUC, ELEMENTS = NUBASE.nuclides, NUBASE.elements
NUCL.nuclideCount = 0
for _ in pairs(NUC) do NUCL.nuclideCount = NUCL.nuclideCount + 1 end
local ME_N, ME_HE4, ME_H1 = 8071.3181, 2424.91587, 7288.971064
local function zaKey(z, a) return z * 1000 + a end
local function symbol(z) return ELEMENTS[z] and ELEMENTS[z][1] or ("Z" .. z) end
function NUCL.nuclideName(z, a) return symbol(z) .. "-" .. a end
local function massExcess(z, a) local n = NUC[zaKey(z, a)]; return n and n[3] end

local NT = sim.NT or -1
local function nuclideElement(base, identifier, props)
  local id = cloneElement(base, identifier, props)
  -- phases are handled by the mod (per chemical element), never by the game
  for _, k in ipairs({ "HighTemperatureTransition", "LowTemperatureTransition",
                       "HighPressureTransition", "LowPressureTransition" }) do
    elem.property(id, k, NT)
  end
  return id
end
local NUCS = nuclideElement(elem.DEFAULT_PT_URAN, "NUCL", {
  Name = "NUCL", Colour = 0x8A9A6A, MenuSection = elem.SC_NUCLEAR, MenuVisible = 1, Flammable = 0,
  Description = "Any nuclide. Select it (sandbox mode) to choose which one; hover a particle to see what it is.",
})
local NUCM = nuclideElement(elem.DEFAULT_PT_OIL, "NUCM", {
  Name = "NUCM", Colour = 0xD07A36, MenuSection = elem.SC_NUCLEAR, MenuVisible = 0, Flammable = 0,
  Weight = 85, Properties = elem.TYPE_LIQUID,
  Description = "A molten nuclide. Freezes back to NUCL below its element's melting point.",
})
local NUCG = nuclideElement(elem.DEFAULT_PT_HYGN, "NUCG", {
  Name = "NUCG", Colour = 0xB8C8E0, MenuSection = elem.SC_NUCLEAR, MenuVisible = 0, Flammable = 0,
  Properties = elem.TYPE_GAS,
  Description = "A nuclide as gas (noble gases, or anything above its boiling point).",
})
elem.property(NUCS, "Temperature", 295.15)   -- the uranium it is cloned from starts 30 degrees warmer
local NUCLIDE = { [NUCS] = true, [NUCM] = true, [NUCG] = true }
NUCL.nuclideTypes = NUCLIDE

local function phaseElement(z, temp)
  local e = ELEMENTS[z]
  local melt, boil = e and e[2], e and e[3]
  if boil and temp >= boil then return NUCG end
  if melt and temp >= melt then return NUCM end
  return NUCS
end

-- Makes particle i the nuclide (z, a), in the phase its temperature calls for.
local function setNuclide(i, z, a)
  local t = phaseElement(z, sim.partProperty(i, "temp"))
  if sim.partProperty(i, "type") ~= t then sim.partChangeType(i, t) end
  sim.partProperty(i, "tmp", z)
  sim.partProperty(i, "tmp2", a)
end
NUCL.setNuclide = setNuclide

local function gauss()
  return math.sqrt(-2 * math.log(1 - math.random())) * math.cos(2 * math.pi * math.random())
end
-- Closest Z (to the one asked) of a nuclide with mass number a that exists.
local function nearestKnownZ(z, a)
  for d = 0, 8 do
    if NUC[zaKey(z - d, a)] then return z - d end
    if NUC[zaKey(z + d, a)] then return z + d end
  end
  return z
end
-- Two fission fragments from a nucleus (z, a) that emits n neutrons. The heavy
-- fragment's mass stays near 140 for every actinide (the doubly magic tin-132
-- core); the light one takes what is left. Charges follow the nucleus's own
-- proton share, with the usual half-charge shift toward the light fragment.
function NUCL.fissionFragments(z, a, n)
  local rest = a - n
  local aH = math.floor(139.5 + 5.5 * gauss() + 0.5)
  local aL = rest - aH
  if aL < 0.3 * rest or aL > aH then        -- light nuclei: split roughly in half
    aH = math.floor(rest / 2 + 2 * gauss() + 0.5)
    aL = rest - aH
  end
  local zH = math.floor(aH * z / a)          -- = round(UCD - 0.5)
  local zL = z - zH
  return nearestKnownZ(zH, aH), aH, nearestKnownZ(zL, aL), aL
end

-- ---------------------------------------------------------------- emission --
-- Running totals of what the mod has emitted (shown by the on-screen counter).
NUCL.totals = NUCL.totals or {}
for _, k in ipairs({ "FNEU", "NEUT", "DLAY", "PHOT", "ALPH", "FISS" }) do NUCL.totals[k] = NUCL.totals[k] or 0 end
local frameCounts = { FNEU = 0, NEUT = 0, DLAY = 0, PHOT = 0, ALPH = 0, FISS = 0 }
local function counted(kind, id)
  if id and id >= 0 then
    NUCL.totals[kind] = NUCL.totals[kind] + 1
    frameCounts[kind] = frameCounts[kind] + 1
  end
  return id
end

local function alphaSpeed(keV)
  return NUCL.alphaMaxSpeed * math.sqrt(math.max(keV, 0) / 5000)
end

local function emitAlpha(x, y, keV)
  local a = counted("ALPH", sim.partCreate(-1, x, y, ALPH))
  if a < 0 then return end
  local angle = math.random() * 2 * math.pi
  local v = alphaSpeed(keV)
  sim.partProperty(a, "tmp", math.floor(keV + 0.5))   -- energy in keV
  sim.partProperty(a, "tmp2", 0)                      -- electrons picked up
  sim.partProperty(a, "vx", v * math.cos(angle))
  sim.partProperty(a, "vy", v * math.sin(angle))
end

-- A photon cannot be created inside some materials (the game's light rules),
-- so a gamma that cannot start in its own cell starts in a neighbouring one.
local NEAR = { {0,0}, {0,-1}, {1,0}, {0,1}, {-1,0}, {1,-1}, {1,1}, {-1,1}, {-1,-1} }
local function emitGamma(x, y, keV)
  for _, o in ipairs(NEAR) do
    local gx, gy = x + o[1], y + o[2]
    if gx >= 0 and gy >= 0 and gx < sim.XRES and gy < sim.YRES then
      local p = sim.partCreate(-1, gx, gy, elem.DEFAULT_PT_PHOT)  -- PHOT sets its own direction
      if p >= 0 then
        counted("PHOT", p)
        sim.partProperty(p, "ctype", NUCL.energyToCtype(keV))
        sim.partProperty(p, "tmp4", math.floor(keV + 0.5))   -- exact energy for reactions
        return
      end
    end
  end
end

-- Every neutron the mod makes is born fast.
local function emitNeutron(x, y)
  local n = counted("FNEU", sim.partCreate(-1, x, y, FNEU))
  if n and n >= 0 then
    local a = math.random() * 2 * math.pi
    sim.partProperty(n, "vx", NUCL.fastSpeed * math.cos(a))
    sim.partProperty(n, "vy", NUCL.fastSpeed * math.sin(a))
    sim.partProperty(n, "tmp", 0)    -- slowing-down progress, 0 to 10000
    sim.partProperty(n, "life", math.random(480, 959))
  end
end

local function emitElectron(x, y)
  sim.partCreate(-1, x, y, elem.DEFAULT_PT_ELEC)
end

-- A capture's binding energy leaves as a short cascade of 2 to 4 gammas.
local function emitCascade(x, y, totalKeV)
  local n = math.random(2, 4)
  local cuts = {}
  for k = 1, n - 1 do cuts[k] = math.random() end
  table.sort(cuts)
  local prev = 0
  for k = 1, n do
    local c = cuts[k] or 1
    emitGamma(x, y, math.max(10, (c - prev) * totalKeV))
    prev = c
  end
end

-- Delayed neutron precursors (Keepin six-group data, approximate):
-- beta = delayed share of fission neutrons; groups = { half-life s, share }.
local DELAYED = {
  U235 = { beta = 0.0065, groups = { {55.72, 0.033}, {22.72, 0.219}, {6.22, 0.196},
                                     {2.30, 0.395}, {0.610, 0.115}, {0.230, 0.042} } },
  U238 = { beta = 0.0148, groups = { {52.38, 0.013}, {21.58, 0.137}, {5.00, 0.162},
                                     {1.93, 0.388}, {0.490, 0.225}, {0.172, 0.075} } },
}
-- plutonium and americium: their own delayed share, with U-235's group shape
for name, beta in pairs({ PU39 = 0.0021, PU40 = 0.0028, PU41 = 0.0054, AM41 = 0.0013 }) do
  DELAYED[name] = { beta = beta, groups = DELAYED.U235.groups }
end
-- Pending precursors, keyed by the simulation frame they release a neutron.
local simFrame, precursorQueue = 0, {}
NUCL.pending = 0
local function schedulePrecursor(x, y, groups)
  local halfLife = pickWeighted(groups)
  local seconds = -halfLife / LN2 * math.log(1 - math.random())
  local due = simFrame + math.max(1, math.ceil(seconds * NUCL.delayedFramesPerSecond))
  local list = precursorQueue[due]
  if not list then list = {}; precursorQueue[due] = list end
  list[#list + 1] = { x, y }
  NUCL.pending = NUCL.pending + 1
end
function NUCL.clearDelayed() precursorQueue = {}; NUCL.pending = 0 end

-- The fissioning pixel becomes the heavy fragment; the light one goes into a
-- free neighbouring cell. With no free cell, one of the two (at random) stays.
local function placeFragments(i, x, y, z, a, n)
  local zH, aH, zL, aL = NUCL.fissionFragments(z, a, n)
  local start = math.random(2, #NEAR)
  for k = 0, #NEAR - 2 do
    local o = NEAR[2 + (start - 2 + k) % (#NEAR - 1)]
    local fx, fy = x + o[1], y + o[2]
    if inBounds(fx, fy) and not sim.pmap(fx, fy) and not sim.photons(fx, fy) then
      local p = sim.partCreate(-1, fx, fy, NUCS)
      if p >= 0 then
        sim.partProperty(p, "temp", sim.partProperty(i, "temp"))
        setNuclide(p, zL, aL)
        setNuclide(i, zH, aH)
        return
      end
    end
  end
  if math.random() < 0.5 then setNuclide(i, zH, aH) else setNuclide(i, zL, aL) end
end

-- z, a: the nucleus that splits (for neutron-induced fission, after it took
-- the neutron in).
local function fission(i, x, y, nu, delayed, z, a)
  counted("FISS", 0)
  local delayedMean = delayed and math.min(nu, nu * delayed.beta * NUCL.delayedBoost) or 0
  local prompt, late = sampleCount(nu - delayedMean), sampleCount(delayedMean)
  for _ = 1, prompt do emitNeutron(x, y) end
  for _ = 1, late do schedulePrecursor(x, y, delayed.groups) end
  for _ = 1, sampleCount(NUCL.fissionGammas) do
    emitGamma(x, y, math.max(100, -NUCL.fissionGammaMeanKeV * math.log(1 - math.random())))
  end
  sim.partProperty(i, "temp", sim.partProperty(i, "temp") + NUCL.fissionHeat)
  if NUCL.nucleiPerPixel <= 1 or math.random() * NUCL.nucleiPerPixel < 1 then
    placeFragments(i, x, y, z, a, prompt + late)
  end
end

local function speedOf(p)
  local vx, vy = sim.partProperty(p, "vx"), sim.partProperty(p, "vy")
  return math.sqrt(vx * vx + vy * vy)
end

-- Chance of an interaction while moving `pixels` through a material with
-- macroscopic cross-section `sigma` (per cm).
local function hitChance(sigma, pixels)
  return 1 - math.exp(-sigma * NUCL.cmPerPixel * math.max(pixels, 0.5))
end

-- ------------------------------------------------------- nuclide records --
-- The old one-element-per-nuclide ids (U235, PU39, TH34 ...) stay so saves and
-- layouts keep loading, but each turns itself into the generic nuclide at once.
local NAME_ZA = {
  U238 = {92,238}, U235 = {92,235}, U236 = {92,236}, U239 = {92,239}, NP39 = {93,239},
  PU39 = {94,239}, PU40 = {94,240}, PU41 = {94,241}, PU42 = {94,242}, AM41 = {95,241},
  AM42 = {95,242}, NP37 = {93,237}, BI10 = {83,210}, PO10 = {84,210}, PB06 = {82,206},
  TH34 = {90,234}, TH31 = {90,231}, TH32 = {90,232}, BISM = {83,209},
  XE35 = {54,135}, SM49 = {62,149}, GD57 = {64,157}, CD13 = {48,113}, CF52 = {98,252},
}
for name, d in pairs(DATA) do
  ids[name] = cloneElement(elem.DEFAULT_PT_URAN, name, { Name = name, Colour = d.colour, Description = d.desc })
end
for name, za in pairs(NAME_ZA) do
  if ids[name] and name ~= "BISM" then
    elem.property(ids[name], "MenuVisible", 0)
    setUpdate(ids[name], function(i) setNuclide(i, za[1], za[2]) end)
  end
end
elem.property(ids.FISP, "MenuVisible", 0)   -- old placeholder; fission now makes real nuclides

-- Strong absorbers among fission products and control materials (thermal
-- capture cross-sections, barns). Xenon-135 is the reactor poison.
REACTIONS.XE35 = { thermal = { fission = 0, capture = 2.65e6 }, fast = { fission = 0, capture = 0.1 } }
REACTIONS.SM49 = { thermal = { fission = 0, capture = 4.014e4 }, fast = { fission = 0, capture = 0.5 } }
REACTIONS.GD57 = { thermal = { fission = 0, capture = 2.54e5 }, fast = { fission = 0, capture = 0.5 } }
REACTIONS.CD13 = { thermal = { fission = 0, capture = 2.06e4 }, fast = { fission = 0, capture = 0.1 } }

-- Gamma lines of common sources (ENSDF; keV, emission % per decay). Nuclides
-- without hand-entered gammas give off none when they decay.
local EXTRA_GAMMAS = {
  ["27:60"]  = { {1173.228, 99.85}, {1332.492, 99.9826} },     -- Co-60
  ["55:137"] = { {661.657, 85.10} },                           -- Cs-137 (via Ba-137m)
  ["11:22"]  = { {1274.537, 99.94} },                          -- Na-22
  ["53:131"] = { {364.490, 81.5}, {636.989, 7.16}, {284.305, 6.12}, {80.185, 2.62} },  -- I-131
  ["54:135"] = { {249.794, 90.0}, {608.185, 2.90} },           -- Xe-135
  ["25:54"]  = { {834.848, 99.976} },                          -- Mn-54
  ["19:40"]  = { {1460.820, 10.66} },                          -- K-40
  ["88:226"] = { {186.211, 3.64} },                            -- Ra-226
  ["77:192"] = { {316.506, 82.86}, {468.069, 47.84}, {308.455, 29.70}, {295.956, 28.67}, {604.411, 8.20} },  -- Ir-192
  ["63:152"] = { {121.782, 28.53}, {344.279, 26.59}, {1408.013, 20.87}, {964.057, 14.51}, {1112.076, 13.67}, {778.904, 12.93} },  -- Eu-152
  ["56:133"] = { {356.013, 62.05}, {80.997, 32.9}, {302.851, 18.34} },  -- Ba-133
  ["90:234"] = { {63.29, 3.7}, {92.38, 2.13}, {92.80, 2.10} },  -- Th-234
  ["91:234"] = { {1001.03, 0.842}, {766.36, 0.294} },          -- Pa-234m
  ["42:99"]  = { {739.500, 12.13}, {181.068, 6.05}, {140.511, 4.1} },   -- Mo-99
  ["40:95"]  = { {756.725, 54.38}, {724.192, 44.27} },         -- Zr-95
  ["41:95"]  = { {765.803, 99.81} },                           -- Nb-95
  ["57:140"] = { {1596.21, 95.4}, {487.021, 45.5}, {815.772, 23.28}, {328.762, 20.3} },  -- La-140
  ["56:140"] = { {537.261, 24.39}, {29.966, 14.1}, {162.660, 6.22} },   -- Ba-140
  ["58:144"] = { {133.515, 11.09}, {80.12, 1.36} },            -- Ce-144
  ["44:103"] = { {497.085, 91.0}, {610.333, 5.76} },           -- Ru-103
  ["52:132"] = { {228.16, 88.0}, {49.72, 15.0} },              -- Te-132
  ["53:132"] = { {667.714, 98.7}, {772.60, 75.6}, {954.55, 17.6}, {522.65, 16.0} },  -- I-132
  ["53:133"] = { {529.872, 87.0} },                            -- I-133
  ["54:133"] = { {80.997, 37.0} },                             -- Xe-133
  ["53:135"] = { {1260.409, 28.7}, {1131.511, 22.59}, {1678.027, 9.56} },  -- I-135
  ["82:214"] = { {351.932, 35.60}, {295.224, 18.42}, {241.997, 7.27} },    -- Pb-214
  ["83:214"] = { {609.312, 45.49}, {1764.494, 15.31}, {1120.287, 14.91}, {1238.110, 5.83} },  -- Bi-214
  ["81:208"] = { {2614.511, 99.754}, {583.187, 85.0}, {510.77, 22.6}, {860.557, 12.5} },  -- Tl-208
  ["89:228"] = { {911.204, 25.8}, {968.971, 15.8}, {338.320, 11.27} },     -- Ac-228
  ["82:212"] = { {238.632, 43.6}, {300.087, 3.18} },           -- Pb-212
}

local CURATED = {}
local function curated(name)
  local za = NAME_ZA[name]
  local k = zaKey(za[1], za[2])
  CURATED[k] = CURATED[k] or {}
  return CURATED[k], za
end
for name, d in pairs(DATA) do
  local c = curated(name)
  c.alphas, c.gammas, c.sfNu, c.colour = d.alphas, d.gammas, d.sfNeutrons, d.colour
end
curated("CF52").sfNu = 3.757
for za, lines in pairs(EXTRA_GAMMAS) do
  local z, a = za:match("(%d+):(%d+)")
  local k = zaKey(tonumber(z), tonumber(a))
  CURATED[k] = CURATED[k] or {}
  CURATED[k].gammas = CURATED[k].gammas or lines
end
local REACT_TYPE = {}   -- reactions of raw elements that are not generic nuclides
for name, r in pairs(REACTIONS) do
  local c, za = curated(name)
  if type(r.capturedTo) == "string" then r.capturedTo = NAME_ZA[r.capturedTo] end
  r.capturedTo = r.capturedTo or { za[1], za[2] + 1 }
  r.delayed = DELAYED[name]
  r.zaOf = za
  c.react = r
end
REACT_TYPE[ids.BISM] = REACTIONS.BISM

-- Estimated cross-sections for nuclides without hand-entered data (barns):
-- actinides with an odd neutron count fission with thermal neutrons, even ones
-- only with fast neutrons; everything else just captures a little.
local function genericReaction(z, a)
  if not NUC[zaKey(z, a + 1)] then return nil end     -- nothing for it to become
  local r = { capturedTo = { z, a + 1 }, estimated = true }
  if z >= 90 then
    if (a - z) % 2 == 1 then
      r.thermal = { fission = 500, capture = 100, nu = 2.6 }
      r.fast    = { fission = 1.6, capture = 0.1, nu = 2.9 }
    else
      r.thermal = { fission = 0, capture = 20 }
      r.fast    = { fission = 0.3, capture = 0.1, nu = 2.8 }
    end
  else
    r.thermal = { fission = 0, capture = 1.0 }
    r.fast    = { fission = 0, capture = 0.01 }
  end
  return r
end

local function prepareReaction(r, z, a)
  if not r or r.prepared then return r end
  for _, g in pairs({ r.thermal, r.fast }) do
    g.nu = g.nu or 0
    g.micro = g.fission + g.capture
    g.fissionShare = g.micro > 0 and g.fission / g.micro or 0
  end
  if not r.captureKeV then           -- neutron separation energy of the product
    local m0, m1 = massExcess(z, a), massExcess(r.capturedTo[1], r.capturedTo[2])
    r.captureKeV = (m0 and m1) and math.max(100, m0 + ME_N - m1) or 5000
  end
  r.prepared = true
  return r
end
prepareReaction(REACTIONS.BISM, 83, 209)

-- Decay outcomes from NUBASE modes. Shares are percent of all decays; the
-- beta-delayed modes (B-n, B+p ...) are part of their parent mode's share.
local function outcome(list, share, dz, da, t)
  if share and share > 0 then
    t = t or {}
    t.share, t.dz, t.da = share, dz, da
    t.n, t.p, t.alpha = t.n or 0, t.p or 0, t.alpha or 0
    list[#list + 1] = t
  end
end
local function buildOutcomes(z, a, modes)
  local s = {}
  for _, m in ipairs(modes) do s[m[1]] = (s[m[1]] or 0) + m[2] end
  local list = {}
  -- beta minus
  local bm, sub = s["B-"] or 0, 0
  for _, b in ipairs({ { "B-n", 1, -1, { n = 1 } }, { "B-2n", 1, -2, { n = 2 } }, { "B-3n", 1, -3, { n = 3 } },
                       { "B-p", 0, -1, { p = 1 } }, { "B-A", -1, -4, { alpha = 1 } } }) do
    local v = math.min(s[b[1]] or 0, bm - sub)
    if v > 0 then b[4].beta, b[4].delayedN = -1, b[4].n; outcome(list, v, b[2], b[3], b[4]); sub = sub + v end
  end
  outcome(list, bm - sub, 1, 0, { beta = -1 })
  -- beta plus / electron capture
  local bp = s["B+"] or s["EC"] or 0
  local positron
  if s["B+"] and s["e+"] then positron = s["e+"] / s["B+"]
  elseif s["B+"] and s["EC"] then positron = 1 - s["EC"] / s["B+"]
  elseif not s["B+"] then positron = 0 end      -- listed as EC only
  sub = 0
  for _, b in ipairs({ { "B+p", -2, -1, { p = 1 } }, { "B+2p", -3, -2, { p = 2 } }, { "B+A", -3, -4, { alpha = 1 } },
                       { "ECp", -2, -1, { p = 1 } }, { "ECA", -3, -4, { alpha = 1 } } }) do
    local v = math.min(s[b[1]] or 0, bp - sub)
    if v > 0 then b[4].beta = 1; outcome(list, v, b[2], b[3], b[4]); sub = sub + v end
  end
  outcome(list, bp - sub, -1, 0, { beta = 1, positron = positron })
  outcome(list, s["A"], -2, -4, { alpha = 1 })
  outcome(list, s["SF"], 0, 0, { fission = true })
  outcome(list, s["p"], -1, -1, { p = 1 })
  outcome(list, s["2p"], -2, -2, { p = 2 })
  outcome(list, s["3p"], -3, -3, { p = 3 })
  outcome(list, s["n"], 0, -1, { n = 1 })
  outcome(list, s["2n"], 0, -2, { n = 2 })
  outcome(list, s["2B-"], 2, 0, { beta = -2 })
  outcome(list, s["2B+"], -2, 0, { beta = 2 })
  -- energy released (keV) from the mass excesses, where the daughter is known
  local mp = massExcess(z, a)
  for _, o in ipairs(list) do
    local md = massExcess(z + o.dz, a + o.da)
    if mp and md and not o.fission then
      o.q = mp - md - o.alpha * ME_HE4 - o.n * ME_N - o.p * ME_H1
    end
    if o.beta == 1 and o.positron == nil then   -- share not listed: estimate it
      local q = o.q or 0
      o.positron = q <= 1022 and 0 or (z < 30 and 0.9 or z < 60 and 0.5 or 0.1)
    end
    if o.alpha > 0 then
      o.alphaKeV = o.q and o.q > 0 and o.q * (a - 4) / a or 4000
    end
  end
  return list
end

local REC = {}
local function record(z, a)
  local k = zaKey(z, a)
  local r = REC[k]
  if r then return r end
  local n = NUC[k]
  r = { z = z, a = a, key = k, known = n ~= nil, curated = CURATED[k] or {} }
  r.halfLife = n and n[4] or -1
  if r.halfLife == 0 then r.halfLife = 1e-22 end     -- particle-unstable: gone at once
  r.outcomes = (n and r.halfLife > 0) and buildOutcomes(z, a, n[6]) or {}
  r.abundance = n and n[5]
  r.react = prepareReaction(r.curated.react or genericReaction(z, a), z, a)
  if r.react then r.react.delayed = r.react.delayed or (z >= 90 and DELAYED.U235 or nil) end
  r.sfNu = r.curated.sfNu or math.max(1.5, 2.0 + 0.25 * (z - 92))
  REC[k] = r
  return r
end
NUCL.record = record

-- Decay chance per frame, recomputed only when the clock settings change.
local function decayP(r)
  local spf, H, pw = NUCL.secondsPerFrame, NUCL.shortLivedFrames, NUCL.shortLivedPower
  if r.spf ~= spf or r.H ~= H or r.pw ~= pw then
    r.p = decayChance(r.halfLife, 1)
    r.spf, r.H, r.pw = spf, H, pw
  end
  return r.p
end

local KEV_TO_KELVIN = function() return NUCL.fissionHeat / 200000 * NUCL.decayHeat end

local function emitProton(x, y)
  for _, o in ipairs(NEAR) do
    local hx, hy = x + o[1], y + o[2]
    if inBounds(hx, hy) and not sim.pmap(hx, hy) then
      sim.partCreate(-1, hx, hy, elem.DEFAULT_PT_HYGN)
      return
    end
  end
end

local function decay(i, x, y, r)
  -- pick a branch (spontaneous fission weighted by sfBoost)
  local total = 0
  for _, o in ipairs(r.outcomes) do total = total + o.share * (o.fission and NUCL.sfBoost or 1) end
  local pick, o = math.random() * total, nil
  for _, c in ipairs(r.outcomes) do
    pick = pick - c.share * (c.fission and NUCL.sfBoost or 1)
    if pick <= 0 then o = c; break end
  end
  o = o or r.outcomes[#r.outcomes]
  if o.fission then
    fission(i, x, y, r.sfNu, r.react and r.react.delayed, r.z, r.a)
    return
  end
  local nz, na = r.z + o.dz, r.a + o.da
  local heat = o.q or 0
  if nz >= 1 and na >= nz then
    if nz == 2 and na == 4 then changeType(i, HE4)
    elseif nz == 1 and na == 1 then changeType(i, elem.DEFAULT_PT_HYGN)
    else setNuclide(i, nz, na) end
  else
    sim.partKill(i)
  end
  local c = r.curated
  if o.alpha > 0 then
    emitAlpha(x, y, (c.alphas and o.dz == -2) and pickWeighted(c.alphas) or o.alphaKeV)
  end
  if o.beta and o.beta < 0 then
    for _ = 1, -o.beta do emitElectron(x, y) end
    heat = heat * 2 / 3                       -- about a third leaves with the antineutrino
  end
  if o.beta and o.beta > 0 and o.positron and math.random() < o.positron then
    emitGamma(x, y, 511); emitGamma(x, y, 511)   -- the positron annihilates
    heat = heat - 1022
  end
  for _ = 1, o.p do emitProton(x, y) end
  for _ = 1, o.n do
    if o.delayedN then
      -- beta-delayed neutrons: by default the six-group model above makes
      -- these, so the chains only emit them if asked
      if NUCL.chainDelayedNeutrons then counted("DLAY", 0); emitNeutron(x, y) end
    else
      emitNeutron(x, y)
    end
  end
  if c.gammas then
    for _, g in ipairs(c.gammas) do
      if math.random() * 100 < g[2] then emitGamma(x, y, g[1]); heat = heat - g[1] end
    end
  end
  if heat > 0 and nz >= 1 and na >= nz then
    sim.partProperty(i, "temp", math.min(9999, sim.partProperty(i, "temp") + heat * KEV_TO_KELVIN()))
  end
  return o
end

local function nuclideUpdate(i, x, y, s, nt)
  local z, a = sim.partProperty(i, "tmp"), sim.partProperty(i, "tmp2")
  if z <= 0 or a <= 0 then                     -- freshly drawn from the menu
    setNuclide(i, NUCL.pickZ, NUCL.pickA)
    return
  end
  local t = phaseElement(z, sim.partProperty(i, "temp"))
  if sim.partProperty(i, "type") ~= t then sim.partChangeType(i, t) end
  local life = sim.partProperty(i, "life")
  if life > 0 then sim.partProperty(i, "life", life - 1) end   -- filter cooldown
  local r = REC[zaKey(z, a)] or record(z, a)
  if r.halfLife <= 0 or #r.outcomes == 0 then return end
  if math.random() < decayP(r) then
    decay(i, x, y, r)
    if not sim.partExists(i) then return true end
  end
end
for id in pairs(NUCLIDE) do elem.property(id, "Update", nuclideUpdate, 1) end   -- replaces the base element's own

-- Colours: hand-picked for the curated nuclides, otherwise one per element.
local COLOUR = {}
local function rgb(c) return { math.floor(c / 65536) % 256, math.floor(c / 256) % 256, c % 256 } end
local function hsv(h, s, v)
  local i = math.floor(h / 60) % 6
  local f = h / 60 - math.floor(h / 60)
  local p, q, t = v * (1 - s), v * (1 - f * s), v * (1 - (1 - f) * s)
  local row = ({ {v,t,p}, {q,v,p}, {p,v,t}, {p,q,v}, {t,p,v}, {v,p,q} })[i + 1]
  return { math.floor(row[1] * 255), math.floor(row[2] * 255), math.floor(row[3] * 255) }
end
local function colourOf(z, a)
  local k = zaKey(z, a)
  local c = COLOUR[k]
  if c then return c end
  local cur = CURATED[k]
  if cur and cur.colour then c = rgb(cur.colour)
  else c = hsv((z * 47) % 360, z >= 89 and 0.30 or 0.40, z >= 89 and 0.55 or 0.72) end
  COLOUR[k] = c
  return c
end
local function nuclideGraphics(mix)
  return function(i, r, g, b)
    local c = colourOf(sim.partProperty(i, "tmp"), sim.partProperty(i, "tmp2"))
    return 0, nil, 255,
      math.floor(c[1] * (1 - mix[4]) + mix[1] * mix[4]),
      math.floor(c[2] * (1 - mix[4]) + mix[2] * mix[4]),
      math.floor(c[3] * (1 - mix[4]) + mix[3] * mix[4])
  end
end
elem.property(NUCS, "Graphics", nuclideGraphics({ 0, 0, 0, 0 }))
elem.property(NUCM, "Graphics", nuclideGraphics({ 255, 120, 40, 0.45 }))    -- glowing melt
elem.property(NUCG, "Graphics", nuclideGraphics({ 220, 230, 255, 0.55 }))   -- pale gas

-- Readable half-life.
function NUCL.formatTime(s)
  if not s or s < 0 then return "stable" end
  local units = { { 31556926e9, "Gy" }, { 31556926e6, "My" }, { 31556926e3, "ky" }, { 31556926, "y" },
                  { 86400, "d" }, { 3600, "h" }, { 60, "min" }, { 1, "s" }, { 1e-3, "ms" }, { 1e-6, "us" },
                  { 1e-9, "ns" }, { 1e-12, "ps" } }
  for _, u in ipairs(units) do
    if s >= u[1] then return string.format("%.3g %s", s / u[1], u[2]) end
  end
  return "< 1 ps"
end
local MODE_NAME = { ["B-"] = "beta-", ["B+"] = "beta+/EC", EC = "EC", A = "alpha", SF = "fission",
                    p = "p", ["2p"] = "2p", n = "n", ["2n"] = "2n", ["B-n"] = "beta-n", ["2B-"] = "2beta-" }
function NUCL.describe(z, a)
  local n = NUC[zaKey(z, a)]
  local name = NUCL.nuclideName(z, a)
  if not n then return name .. "  (not in NUBASE)" end
  if n[4] == -1 then return name .. "  stable" .. (n[5] and string.format(", %.4g %% natural", n[5]) or "") end
  local modes = {}
  for _, m in ipairs(n[6]) do
    if MODE_NAME[m[1]] and m[2] >= 0.01 and #modes < 3 then
      modes[#modes + 1] = MODE_NAME[m[1]] .. (m[2] < 99.995 and string.format(" %.3g%%", m[2]) or "")
    end
  end
  return string.format("%s  t1/2 %s  %s", name, NUCL.formatTime(n[4] == 0 and 0 or n[4]), table.concat(modes, ", "))
end

-- -------------------------------------------------------- Geiger detector --
-- GEIG: a solid detector block. Each block counts the radiation kinds set in
-- its own mask (tmp): 1 gammas, 2 fast neutrons, 4 thermal neutrons, 8 alphas,
-- 16 betas (electrons). What it counts it absorbs; anything else passes
-- through. Each count sparks the conductors touching it (one pulse per count,
-- as fast as the wire can recover), so it can drive the game's electronics.
-- Selecting GEIG opens its panel; new blocks take the panel's setting. Hover a
-- detector for its count rate. ctype holds the block's total count.
local G_GAMMA, G_FAST, G_THERMAL, G_ALPHA, G_BETA = 1, 2, 4, 8, 16
NUCL.GEIGER_KINDS = { { G_GAMMA, "Gammas" }, { G_FAST, "Fast n" }, { G_THERMAL, "Thermal n" },
                      { G_ALPHA, "Alphas" }, { G_BETA, "Betas" } }
default("geigerMask", 31)
local GEIG = cloneElement(elem.DEFAULT_PT_DMND, "GEIG", {
  Name = "GEIG", Colour = 0x70B070, MenuSection = elem.SC_ELEC, MenuVisible = 1,
  Description = "Geiger detector: counts and absorbs the radiation you choose (select it to set), sparking wires it touches on each count.",
  Properties = elem.TYPE_SOLID, HeatConduct = 60,
})
NUCL.geigerType = GEIG
local geigerWindow = {}          -- per detector body: { window start frame, count in it, count in the last full window }
-- Touching GEIG pixels form one detector body: they share the count rate and
-- every wire touching any of them fires. Bodies are worked out every 20 frames.
local geigerBody = {}            -- particle index -> body { id, pixels, wires }
local WINDOW_FRAMES = 60

local SPARK_NEAR = {}
for dx = -2, 2 do for dy = -2, 2 do
  if not (dx == 0 and dy == 0) and math.abs(dx) + math.abs(dy) <= 3 then SPARK_NEAR[#SPARK_NEAR + 1] = { dx, dy } end
end end
local function sparkAround(x, y, exact)
  for _, o in ipairs(exact and { {0, 0} } or SPARK_NEAR) do
    local cx, cy = x + o[1], y + o[2]
    if inBounds(cx, cy) then
      local c = sim.pmap(cx, cy)
      if c then
        local t = sim.partProperty(c, "type")
        if t ~= elem.DEFAULT_PT_SPRK and hasFlag(elem.property(t, "Properties"), elem.PROP_CONDUCTS)
           and sim.partProperty(c, "life") == 0 then
          sim.partProperty(c, "ctype", t)
          sim.partChangeType(c, elem.DEFAULT_PT_SPRK)
          sim.partProperty(c, "life", 4)
        end
      end
    end
  end
end

local function bodyId(d) local b = geigerBody[d]; return b and b.id or d end
local function geigerRate(d)
  local w = geigerWindow[bodyId(d)]
  if not w then return 0 end
  if simFrame - w[1] >= 2 * WINDOW_FRAMES then return 0 end
  if simFrame - w[1] >= WINDOW_FRAMES then return w[2] end
  return w[3]
end
NUCL.geigerRate = geigerRate

-- Called by each radiation particle's update: if it is inside a detector that
-- counts its kind, the detector counts it, absorbs it and sparks.
local function geigerHit(i, x, y, kind)
  local d = sim.pmap(x, y)
  if not d or sim.partProperty(d, "type") ~= GEIG then return false end
  if sim.partProperty(d, "tmp2") == 0 then return false end            -- not set up yet
  if not hasFlag(sim.partProperty(d, "tmp"), kind) then return false end
  sim.partKill(i)
  sim.partProperty(d, "ctype", sim.partProperty(d, "ctype") + 1)
  local id = bodyId(d)
  local w = geigerWindow[id]
  if not w then w = { simFrame, 0, 0 }; geigerWindow[id] = w end
  if simFrame - w[1] >= WINDOW_FRAMES then
    w[3] = (simFrame - w[1] < 2 * WINDOW_FRAMES) and w[2] or 0
    w[1], w[2] = simFrame - (simFrame - w[1]) % WINDOW_FRAMES, 0
  end
  w[2] = w[2] + 1
  local body = geigerBody[d]
  if body then
    for _, p in ipairs(body.wires) do sparkAround(p[1], p[2], true) end
  else
    sparkAround(x, y)
  end
  return true
end

local NEIGHBOURS4 = { {1,0}, {-1,0}, {0,1}, {0,-1} }
local function rebuildBodies()
  geigerBody = {}
  for i in sim.parts() do
    if sim.partProperty(i, "type") == GEIG and not geigerBody[i] then
      local body = { id = i, pixels = {}, wires = {} }
      local stack, seenWire = { i }, {}
      geigerBody[i] = body
      while #stack > 0 and #body.pixels < 20000 do
        local p = table.remove(stack)
        body.pixels[#body.pixels + 1] = p
        local px, py = math.floor(sim.partProperty(p, "x") + 0.5), math.floor(sim.partProperty(p, "y") + 0.5)
        for dx = -1, 1 do for dy = -1, 1 do
          local qx, qy = px + dx, py + dy
          if (dx ~= 0 or dy ~= 0) and inBounds(qx, qy) then
            local q = sim.pmap(qx, qy)
            if q then
              local t = sim.partProperty(q, "type")
              if t == GEIG then
                if not geigerBody[q] and (dx == 0 or dy == 0) then geigerBody[q] = body; stack[#stack + 1] = q end
              elseif (t == elem.DEFAULT_PT_SPRK or hasFlag(elem.property(t, "Properties"), elem.PROP_CONDUCTS))
                     and not seenWire[qy * 1000 + qx] then
                seenWire[qy * 1000 + qx] = true
                body.wires[#body.wires + 1] = { qx, qy }
              end
            end
          end
        end end
      end
      body.id = body.pixels[1]
      for _, p in ipairs(body.pixels) do if p < body.id then body.id = p end end
    end
  end
end
NUCL.rebuildGeigerBodies = rebuildBodies
local AFTERSIM_G = event.aftersim or event.AFTERSIM
if NUCL.geigerBodyHandler then event.unregister(AFTERSIM_G, NUCL.geigerBodyHandler) end
NUCL.geigerBodyHandler = function()
  if simFrame % 20 == 0 then rebuildBodies() end
end
event.register(AFTERSIM_G, NUCL.geigerBodyHandler)

elem.property(GEIG, "Update", function(i)
  if sim.partProperty(i, "tmp2") == 0 then
    sim.partProperty(i, "tmp", NUCL.geigerMask)
    sim.partProperty(i, "tmp2", 1)
    sim.partProperty(i, "ctype", 0)
    geigerWindow[i] = nil
  end
end, 1)

-- Betas: the game's electrons get the detector check after their own update.
elem.property(elem.DEFAULT_PT_ELEC, "Update", function(i, x, y)
  if geigerHit(i, x, y, G_BETA) then return true end
end)

function NUCL.setGeiger(mask, all)
  NUCL.geigerMask = mask
  if all then
    for i in sim.parts() do
      if sim.partProperty(i, "type") == GEIG then sim.partProperty(i, "tmp", mask); sim.partProperty(i, "tmp2", 1) end
    end
  end
end
function NUCL.geigerDescribe(d)
  local mask, kinds = sim.partProperty(d, "tmp"), {}
  for _, k in ipairs(NUCL.GEIGER_KINDS) do if hasFlag(mask, k[1]) then kinds[#kinds + 1] = k[2] end end
  local total, body = 0, geigerBody[d]
  if body then
    for _, p in ipairs(body.pixels) do
      if sim.partExists(p) and sim.partProperty(p, "type") == GEIG then total = total + sim.partProperty(p, "ctype") end
    end
  else
    total = sim.partProperty(d, "ctype")
  end
  return string.format("Geiger: %d counts in last 60 frames, %d total  (%s)", geigerRate(d),
    total, #kinds > 0 and table.concat(kinds, ", ") or "counts nothing")
end

function NUCL.geigerPanel()
  local W, H = 320, 150
  local wx, wy = math.floor((sim.XRES - W) / 2), math.floor((sim.YRES - H) / 2)
  local win = ui.window(wx, wy, W, H)
  win:addComponent(ui.label(10, 8, W - 20, 14, "Geiger detector (GEIG): what new detectors count"))
  local buttons = {}
  local function refresh()
    for k, kind in ipairs(NUCL.GEIGER_KINDS) do
      buttons[k]:text((hasFlag(NUCL.geigerMask, kind[1]) and "[x] " or "[ ] ") .. kind[2])
    end
  end
  for k, kind in ipairs(NUCL.GEIGER_KINDS) do
    local col, row = (k - 1) % 3, math.floor((k - 1) / 3)
    local b = ui.button(10 + col * 100, 28 + row * 24, 96, 20, "")
    b:action(function()
      local m = NUCL.geigerMask
      NUCL.setGeiger(hasFlag(m, kind[1]) and m - kind[1] or m + kind[1])
      refresh()
    end)
    win:addComponent(b)
    buttons[k] = b
  end
  local all = ui.button(10, 82, 300, 20, "Apply to every detector already placed")
  all:action(function() NUCL.setGeiger(NUCL.geigerMask, true) end)
  local done = ui.button(W - 70, H - 28, 60, 20, "Done")
  done:action(function() ui.closeWindow(win) end)
  win:addComponent(all)
  win:addComponent(done)
  win:onTryExit(function() ui.closeWindow(win) end)
  refresh()
  ui.showWindow(win)
  return win
end

-- -------------------------------------------- moderators and reflectors --
-- Approximate macroscopic cross-sections (per cm) for game materials.
--   fast:    scattering for fast neutrons (tuned so the slowing-down length
--            matches the real Fermi age where known)
--   coll:    average collisions to slow a fission neutron to thermal
--            (real: hydrogen/water ~19, heavy water ~35, beryllium ~86,
--             carbon ~115, iron ~500, heavy metals 1500+)
--   thermal: scattering for thermal neutrons
--   absorb:  thermal absorption; gamma: keV of the capture gamma cascade
--   fastAbsorb: absorption of fast neutrons (optional; only strong absorbers)
-- Light materials slow neutrons (moderators); heavy ones mostly change
-- their direction (reflectors). Values for mixtures are rough estimates.
local function mat(fast, coll, thermal, absorb, gamma, fastAbsorb)
  return { fast = fast, coll = coll, thermal = thermal, absorb = absorb, gamma = gamma, fastAbsorb = fastAbsorb }
end
local WATER = mat(0.48, 19, 3.45, 0.022, 2224)
local MATERIALS = {
  -- water family (hydrogen): strongest moderators, some absorption
  WATR = WATER, DSTW = WATER, FRZW = WATER,
  SLTW = mat(0.48, 19, 3.45, 0.05, 2224),        -- chlorine absorbs more
  ICEI = mat(0.44, 19, 3.17, 0.020, 2224),
  SNOW = mat(0.15, 19, 1.0, 0.007, 2224),
  DEUT = mat(0.30, 35, 0.45, 0.00003, 6257),     -- heavy water: D + n -> T
  -- hydrocarbons and organics (hydrogen-rich)
  WAX  = mat(0.60, 17, 4.5, 0.027, 2224),        -- paraffin
  MWAX = mat(0.54, 17, 4.0, 0.024, 2224),
  OIL  = mat(0.50, 18, 3.8, 0.023, 2224),
  DESL = mat(0.50, 18, 3.8, 0.023, 2224),
  PLEX = mat(0.45, 20, 3.4, 0.022, 2224),
  INSL = mat(0.50, 18, 3.8, 0.023, 2224),        -- treated as plastic
  WOOD = mat(0.25, 25, 1.6, 0.010, 2224),
  PLNT = mat(0.30, 22, 2.0, 0.013, 2224),
  SAWD = mat(0.10, 25, 0.65, 0.004, 2224),
  -- carbon
  COAL = mat(0.30, 100, 0.45, 0.001, 4945),
  BCOL = mat(0.15, 100, 0.22, 0.0005, 4945),
  DMND = mat(0.65, 115, 0.80, 0.0006, 4945),
  -- mixed light minerals: weak moderators
  CNCT = mat(0.30, 40, 0.55, 0.010, 2224),
  BRCK = mat(0.12, 110, 0.25, 0.006, 4000),
  STNE = mat(0.12, 120, 0.25, 0.005, 4000),
  ROCK = mat(0.12, 120, 0.25, 0.005, 4000),
  SAND = mat(0.08, 120, 0.17, 0.003, 4000),
  GLAS = mat(0.12, 120, 0.25, 0.005, 4000),
  QRTZ = mat(0.12, 120, 0.25, 0.004, 4000),
  -- reflectors: scatter a lot, slow very little
  BERY = mat(0.53, 86, 0.865, 0.001, 6812),
  GRPH = mat(0.32, 115, 0.385, 0.00028, 4945),     -- graphite moderator
  BISM = mat(0.20, 2000, 0.26, 0.00095, 4605),
  IRON = mat(0.30, 500, 0.95, 0.22, 7631),
  METL = mat(0.30, 500, 0.95, 0.22, 7631),
  BMTL = mat(0.30, 500, 0.95, 0.22, 7631),
  BRMT = mat(0.20, 500, 0.65, 0.15, 7631),
  TUNG = mat(0.30, 1700, 0.32, 1.15, 6190),
  GOLD = mat(0.35, 1800, 0.47, 5.8, 6513),
  MERC = mat(0.30, 1500, 1.0, 15.0, 6000),        -- mercury: strong absorber
  -- absorbers (control rods)
  HAFN = mat(0.36, 1700, 0.36, 4.7, 7626, 0.09),  -- hafnium: ~104 b thermal, large resonances
  B10  = mat(0.29, 105, 0.29, 499, nil, 0.05),     -- 3840 b: black to thermal neutrons
  B11  = mat(0.65, 115, 0.65, 0.0007, 3370),
  -- nearly transparent structure
  ZIRC = mat(0.25, 830, 0.27, 0.0079, 8635),       -- zirconium: 0.185 b
}
-- Generic nuclides (solid and molten) scatter like heavy metal: fast neutrons
-- bounce off, barely slowed. Their absorption is per nuclide (tryAbsorb).
-- As a gas they are some thousand times thinner.
MATERIALS.NUCL = mat(0.22, 2200, 0.43, 0, nil)
MATERIALS.NUCM = MATERIALS.NUCL
MATERIALS.NUCG = mat(0.0002, 2200, 0.0004, 0, nil)
MATERIALS.FISP = MATERIALS.NUCL
local MAT = {}
for name, m in pairs(MATERIALS) do
  local own = { BERY = BERY, HAFN = HAFN, ZIRC = ZIRC, B10 = B10, B11 = B11, GRPH = GRPH,
                NUCL = NUCS, NUCM = NUCM, NUCG = NUCG }
  local id = ids[name] or own[name] or elem["DEFAULT_PT_" .. name]
  if id then MAT[id] = m end
end
NUCL.materials = MATERIALS

local function scatter(p, speed)
  local a = math.random() * 2 * math.pi
  sim.partProperty(p, "vx", speed * math.cos(a))
  sim.partProperty(p, "vy", speed * math.sin(a))
end

local function materialAt(x, y)
  local r = sim.pmap(x, y)
  if not r then return nil end
  return MAT[sim.partProperty(r, "type")], r
end

-- What happens to the material when it absorbs a neutron.
local function absorbedBy(m, r, x, y)
  if m == MATERIALS.B10 then
    -- B-10 + n -> Li-7 + alpha; 94 % leave Li-7 excited (alpha 1472 keV + 478 keV gamma),
    -- 6 % go to the ground state (alpha 1777 keV)
    changeType(r, elem.DEFAULT_PT_LITH)
    if math.random() < 0.94 then
      emitAlpha(x, y, 1472); emitGamma(x, y, 478)
    else
      emitAlpha(x, y, 1777)
    end
  elseif m.gamma then
    emitCascade(x, y, m.gamma)
  end
end

-- Neutron absorption by a nucleus under the neutron. Checked from the
-- neutron's side, once per neutron per frame, so crowded cells (the game keeps
-- only one energy particle per cell in its map) cannot hide neutrons.
local GAS_ATOMS = 2.7e-5   -- atoms per barn-centimetre of a gas at room conditions

local function tryAbsorb(n, x, y, fast, speed)
  local r = sim.pmap(x, y)
  if not r then return false end
  local t = sim.partProperty(r, "type")
  local react, z, a, atoms
  if NUCLIDE[t] then
    z, a = sim.partProperty(r, "tmp"), sim.partProperty(r, "tmp2")
    if z <= 0 then return false end
    react = (REC[zaKey(z, a)] or record(z, a)).react
    if t == NUCG then atoms = GAS_ATOMS end
  else
    react = REACT_TYPE[t]
    if react then z, a = react.zaOf[1], react.zaOf[2] end
  end
  local g = react and (fast and react.fast or react.thermal)
  if not g or g.micro <= 0 then return false end
  local sigma = (atoms or react.atoms or U_ATOMS) * g.micro
  if math.random() >= hitChance(sigma, speed) then return false end
  sim.partKill(n)
  if math.random() < g.fissionShare then
    fission(r, x, y, g.nu, react.delayed, z, a + 1)
  else
    if NUCL.nucleiPerPixel <= 1 or math.random() * NUCL.nucleiPerPixel < 1 then
      setNuclide(r, react.capturedTo[1], react.capturedTo[2])
    end
    emitCascade(x, y, react.captureKeV)
  end
  return true
end

-- Fast neutron: scatters in materials; each collision adds slowing-down
-- progress (10000 / collisions-to-thermal of that material). At 10000 it
-- becomes the game's thermal neutron.
elem.property(FNEU, "Update", function(i, x, y, s, nt)
  if geigerHit(i, x, y, G_FAST) then return true end
  if tryAbsorb(i, x, y, true, NUCL.fastSpeed) then return true end
  local m, r = materialAt(x, y)
  if not m then return end
  if sim.partProperty(i, "life") < 480 then sim.partProperty(i, "life", 480) end
  if m.fastAbsorb and math.random() < hitChance(m.fastAbsorb, NUCL.fastSpeed) then
    sim.partKill(i)
    absorbedBy(m, r, x, y)
    return true
  end
  if math.random() < hitChance(m.fast, NUCL.fastSpeed) then
    local progress = sim.partProperty(i, "tmp") + math.max(1, math.floor(10000 / m.coll))
    if progress >= 10000 then
      local vx, vy = sim.partProperty(i, "vx"), sim.partProperty(i, "vy")
      sim.partChangeType(i, NEUT)
      sim.partProperty(i, "tmp", 0)
      sim.partProperty(i, "life", math.random(480, 959))  -- as the game gives new NEUT
      scatter(i, 1)                                        -- thermal speed: 1 px/frame
      counted("NEUT", i)
      return
    end
    sim.partProperty(i, "tmp", progress)
    scatter(i, NUCL.fastSpeed)
  end
end)

-- Thermal neutron (the game's NEUT, after its own built-in reactions):
-- absorbed or scattered by the materials above.
elem.property(NEUT, "Update", function(i, x, y, s, nt)
  if geigerHit(i, x, y, G_THERMAL) then return true end
  local speed = speedOf(i)
  if tryAbsorb(i, x, y, false, speed) then return true end
  local m, r = materialAt(x, y)
  if not m then return end
  -- inside a material, a neutron lives until something absorbs it; the
  -- game's own NEUT lifetime only applies in empty space
  if sim.partProperty(i, "life") < 480 then sim.partProperty(i, "life", 480) end
  if speed > 1.05 then scatter(i, 1); speed = 1 end
  if m.absorb > 0 and math.random() < hitChance(m.absorb, speed) then
    sim.partKill(i)
    absorbedBy(m, r, x, y)
    return true
  end
  if math.random() < hitChance(m.thermal, speed) then scatter(i, speed) end
end)

-- ------------------------------------------------------- alpha behaviour --
local function becomeHelium(i, x, y)
  for _, o in ipairs({ {0,0}, {0,-1}, {1,0}, {0,1}, {-1,0}, {1,-1}, {1,1}, {-1,1}, {-1,-1} }) do
    local hx, hy = x + o[1], y + o[2]
    if inBounds(hx, hy) and sim.pmap(hx, hy) == nil then
      sim.partKill(i)
      sim.partCreate(-1, hx, hy, HE4)
      return true
    end
  end
  return false   -- boxed in: stay an alpha and try again next frame
end

elem.property(ALPH, "Update", function(i, x, y, s, nt)
  if geigerHit(i, x, y, G_ALPHA) then return true end
  local energy = sim.partProperty(i, "tmp")
  local electrons = sim.partProperty(i, "tmp2")

  -- Pick up electrons it touches.
  for dx = -1, 1 do
    for dy = -1, 1 do
      local ex, ey = x + dx, y + dy
      if electrons < 2 and inBounds(ex, ey) then
        local p = sim.photons(ex, ey)
        if p and sim.partProperty(p, "type") == elem.DEFAULT_PT_ELEC then
          sim.partKill(p)
          electrons = electrons + 1
        end
      end
    end
  end

  -- Be-9 + alpha -> C-12 + neutron. Thick-target yield is about 7e-5
  -- neutrons per 5 MeV alpha, rising steeply with energy; the chance this
  -- frame is the yield used up by this frame's energy loss.
  local r = sim.pmap(x, y)
  if r and sim.partProperty(r, "type") == BERY and energy > 1000 then
    local function yield(e) return 7e-5 * (math.max(e, 0) / 5000) ^ 3.5 end
    local p = (yield(energy) - yield(energy - NUCL.alphaLossDense)) * NUCL.alphaNBoost
    if math.random() < p then
      sim.partKill(i)
      emitNeutron(x, y)
      if math.random() < 0.6 then emitGamma(x, y, 4438) end   -- C-12 first excited state
      if NUCL.nucleiPerPixel <= 1 or math.random() * NUCL.nucleiPerPixel < 1 then changeType(r, GRPH) end
      return true
    end
  end

  -- Lose energy depending on what it is passing through.
  local loss = NUCL.alphaLossEmpty
  if r then
    local t = sim.partProperty(r, "type")
    if hasFlag(elem.property(t, "Properties"), elem.TYPE_GAS) then
      loss = NUCL.alphaLossGas
    else
      loss = NUCL.alphaLossDense
    end
  end
  energy = math.max(energy - loss, 0)

  if energy == 0 or electrons >= 2 then
    if becomeHelium(i, x, y) then return true end   -- tells the game this particle is gone
    -- boxed in: drift one step at random to look for a gap
    sim.partProperty(i, "tmp", 0)
    sim.partProperty(i, "tmp2", electrons)
    sim.partProperty(i, "vx", math.random(-1, 1))
    sim.partProperty(i, "vy", math.random(-1, 1))
    return
  end

  sim.partProperty(i, "tmp", energy)
  sim.partProperty(i, "tmp2", electrons)

  -- Slow down as energy drops, keeping direction.
  local vx, vy = sim.partProperty(i, "vx"), sim.partProperty(i, "vy")
  local speed = math.sqrt(vx * vx + vy * vy)
  local target = alphaSpeed(energy)
  if speed > 0 then
    sim.partProperty(i, "vx", vx / speed * target)
    sim.partProperty(i, "vy", vy / speed * target)
  end
end)

-- ---------------------------------------------------- natural uranium brush --
local NURN = cloneElement(elem.DEFAULT_PT_URAN, "NURN", {
  Name = "NURN", Colour = 0x5F6E3D, MenuSection = elem.SC_NUCLEAR, MenuVisible = 1,
  Description = "Natural uranium: places 99.28 % U-238 and 0.72 % U-235.",
})
setUpdate(NURN, function(i, x, y, s, nt)
  setNuclide(i, 92, math.random() < NUCL.u235Fraction and 235 or 238)
end)

setUpdate(BORN, function(i, x, y, s, nt)
  changeType(i, math.random() < 0.199 and B10 or B11)
end)

-- ---------------------------------------------------- adjustable uranium brush --
-- UMIX places U-235 with probability NUCL.enrichment, U-238 otherwise.
-- Selecting UMIX opens a panel with a slider and presets; or call
-- NUCL.uraniumPanel() from the console, or set NUCL.setEnrichment(0.035).
local UMIX = cloneElement(elem.DEFAULT_PT_URAN, "UMIX", {
  Name = "UMIX", Colour = 0x7FA040, MenuSection = elem.SC_NUCLEAR, MenuVisible = 1,
})
local ENRICHMENT_PRESETS = {
  { "Depleted",  0.0025 }, { "Natural", 0.007204 }, { "Reactor 3.5%", 0.035 },
  { "HALEU 19.75%", 0.1975 }, { "Weapons 90%", 0.90 }, { "Pure U-235", 1.0 },
}
function NUCL.setEnrichment(f)
  f = math.max(0, math.min(1, tonumber(f) or 0))
  NUCL.enrichment = f
  elem.property(UMIX, "Description", string.format(
    "Uranium brush: %.2f %% U-235, %.2f %% U-238. Reselect UMIX to change.", f * 100, (1 - f) * 100))
end
NUCL.setEnrichment(NUCL.enrichment or 0.007204)

setUpdate(UMIX, function(i, x, y, s, nt)
  setNuclide(i, 92, math.random() < NUCL.enrichment and 235 or 238)
end)

function NUCL.uraniumPanel()
  local W, H = 300, 176
  local wx, wy = math.floor((sim.XRES - W) / 2), math.floor((sim.YRES - H) / 2)
  local win = ui.window(wx, wy, W, H)
  local value = ui.label(10, 26, W - 20, 14, "")
  local slider = ui.slider(10, 46, W - 20, 16, 1000)        -- 0.1 % steps
  local function refresh()
    value:text(string.format("U-235  %.2f %%      U-238  %.2f %%", NUCL.enrichment * 100, (1 - NUCL.enrichment) * 100))
    slider:value(math.floor(NUCL.enrichment * 1000 + 0.5))
  end
  win:addComponent(ui.label(10, 8, W - 20, 14, "Uranium brush (UMIX): U-235 enrichment"))
  win:addComponent(value)
  win:addComponent(slider)
  slider:onValueChanged(function(sender, v)
    NUCL.setEnrichment(v / 1000)
    value:text(string.format("U-235  %.2f %%      U-238  %.2f %%", NUCL.enrichment * 100, (1 - NUCL.enrichment) * 100))
  end)
  for k, preset in ipairs(ENRICHMENT_PRESETS) do
    local col, row = (k - 1) % 3, math.floor((k - 1) / 3)
    local b = ui.button(10 + col * 94, 74 + row * 24, 90, 20, preset[1])
    b:action(function() NUCL.setEnrichment(preset[2]); refresh() end)
    win:addComponent(b)
  end
  local done = ui.button(W - 70, H - 28, 60, 20, "Done")
  done:action(function() ui.closeWindow(win) end)
  win:addComponent(done)
  win:onTryExit(function() ui.closeWindow(win) end)
  refresh()
  ui.showWindow(win)
  return win
end

-- ------------------------------------------------------- nuclide picker --
-- Selecting NUCL (sandbox) opens this panel. Type a nuclide such as "Pu-239",
-- "cs137" or "239Pu", or press a preset. NUCL.pickNuclide("Co-60") also works.
local BY_SYMBOL = {}
for z, e in pairs(ELEMENTS) do BY_SYMBOL[e[1]:lower()] = z end
function NUCL.parseNuclide(text)
  text = tostring(text or ""):gsub("%s", "")
  local sym, a = text:match("^(%a+)%-?(%d+)$")
  if not sym then a, sym = text:match("^(%d+)%-?(%a+)$") end
  local z = sym and BY_SYMBOL[sym:lower()]
  a = tonumber(a)
  if z and a and NUC[zaKey(z, a)] then return z, a end
  return nil
end
function NUCL.pickNuclide(text)
  local z, a = NUCL.parseNuclide(text)
  if z then NUCL.pickZ, NUCL.pickA = z, a end
  return z, a
end
local PRESETS = { "U-235", "U-238", "Pu-239", "Th-232", "Am-241", "Cf-252",
                  "Co-60", "Cs-137", "Sr-90", "I-131", "Xe-135", "Ra-226" }
function NUCL.nuclidePanel()
  local W, H = 320, 184
  local wx, wy = math.floor((sim.XRES - W) / 2), math.floor((sim.YRES - H) / 2)
  local win = ui.window(wx, wy, W, H)
  win:addComponent(ui.label(10, 8, W - 20, 14, "Nuclide brush (NUCL): type a nuclide, e.g. Pu-239"))
  local info = ui.label(10, 50, W - 20, 14, "")
  local box = ui.textbox(10, 26, 120, 18, NUCL.nuclideName(NUCL.pickZ, NUCL.pickA), "Pu-239")
  local function refresh() info:text(NUCL.describe(NUCL.pickZ, NUCL.pickA)) end
  box:onTextChanged(function(sender)
    if NUCL.pickNuclide(sender:text()) then refresh() else info:text("(no such nuclide in NUBASE2020)") end
  end)
  win:addComponent(box)
  win:addComponent(info)
  for k, name in ipairs(PRESETS) do
    local col, row = (k - 1) % 4, math.floor((k - 1) / 4)
    local b = ui.button(10 + col * 76, 74 + row * 24, 72, 20, name)
    b:action(function() NUCL.pickNuclide(name); box:text(name); refresh() end)
    win:addComponent(b)
  end
  local done = ui.button(W - 70, H - 28, 60, 20, "Done")
  done:action(function() ui.closeWindow(win) end)
  win:addComponent(done)
  win:onTryExit(function() ui.closeWindow(win) end)
  refresh()
  ui.showWindow(win)
  return win
end

-- ------------------------------------------------------ hover readout --
-- Shows what nuclide is under the mouse.
local mouseX, mouseY = -1, -1
local MOUSEMOVE = event.mousemove or event.MOUSEMOVE
if NUCL.mouseHandler then event.unregister(MOUSEMOVE, NUCL.mouseHandler) end
NUCL.mouseHandler = function(x, y) mouseX, mouseY = x, y end
event.register(MOUSEMOVE, NUCL.mouseHandler)
if NUCL.hoverHandler then event.unregister(event.tick, NUCL.hoverHandler) end
NUCL.hoverHandler = function()
  if mouseX < 0 then return end
  local ok, x, y = pcall(sim.adjustCoords, mouseX, mouseY)
  if not ok or not x or not inBounds(x, y) then return end
  local r = sim.pmap(x, y)
  if not r then return end
  local t = sim.partProperty(r, "type")
  local text
  if t == NUCL.geigerType then
    text = NUCL.geigerDescribe(r)
  elseif t == NUCL.filterType then
    local a = sim.partProperty(r, "tmp")
    text = sim.partProperty(r, "tmp2") == 1 and ("Isotope filter: holds A=" .. a .. ", passes the rest")
                                             or ("Isotope filter: passes A=" .. a)
  elseif NUCLIDE[t] then
    local z, a = sim.partProperty(r, "tmp"), sim.partProperty(r, "tmp2")
    if z <= 0 then return end
    text = NUCL.describe(z, a)
  else
    return
  end
  local w = gfx.textSize and gfx.textSize(text) or #text * 6
  local tx = math.min(mouseX + 12, sim.XRES - w - 6)
  local ty = math.min(mouseY + 14, sim.YRES - 18)
  gfx.fillRect(tx - 3, ty - 3, w + 6, 14, 0, 0, 0, 190)
  gfx.drawText(tx, ty, text, 255, 255, 210)
end
event.register(event.tick, NUCL.hoverHandler)

-- ---------------------------------------------------------- delayed neutrons --
local AFTERSIM = event.aftersim or event.AFTERSIM
if NUCL.delayedHandler then event.unregister(AFTERSIM, NUCL.delayedHandler) end
NUCL.delayedHandler = function()
  simFrame = simFrame + 1
  local due = precursorQueue[simFrame]
  if not due then return end
  precursorQueue[simFrame] = nil
  for _, p in ipairs(due) do
    NUCL.pending = NUCL.pending - 1
    -- the precursor lives in the fission products; if they are gone, so is it
    if sim.pmap(p[1], p[2]) then
      counted("DLAY", 0)
      emitNeutron(p[1], p[2])
    end
  end
end
event.register(AFTERSIM, NUCL.delayedHandler)

-- Selecting UMIX opens its enrichment panel.
-- (Earlier versions also had a lattice grid and a reactor builder; if this
-- file is loaded again over one of those, their handlers are removed here.)
for _, h in ipairs(NUCL.gridHandlers or {}) do event.unregister(h[1], h[2]) end
NUCL.gridHandlers, NUCL.reactorStep, NUCL.reactorStatus = nil, nil, nil
local lastTool
if NUCL.toolWatcher then event.unregister(event.tick, NUCL.toolWatcher) end
if NUCL.umixWatcher then event.unregister(event.tick, NUCL.umixWatcher); NUCL.umixWatcher = nil end
NUCL.toolWatcher = function()
  local ok, tool = pcall(ui.activeTool, 0)
  if not ok then return end
  if tool ~= lastTool and tool == "NUCL_PT_UMIX" then NUCL.uraniumPanel() end
  if tool ~= lastTool and tool == "NUCL_PT_NUCL" then NUCL.nuclidePanel() end
  if tool ~= lastTool and tool == "NUCL_PT_BANK" and NUCL.bankPanel then NUCL.bankPanel() end
  if tool ~= lastTool and tool == "NUCL_PT_IFLT" and NUCL.filterPanel then NUCL.filterPanel() end
  if tool ~= lastTool and tool == "NUCL_PT_GEIG" then NUCL.geigerPanel() end
  if tool == "NUCL_PT_BANK" and NUCL.bankName then
    local text = NUCL.bankPick and string.format("BANK: %s  x%d", NUCL.bankName(NUCL.bankPick), NUCL.bank[NUCL.bankPick] or 0)
                 or "BANK: nothing picked (reselect BANK)"
    gfx.fillRect(sim.XRES / 2 - 90, 4, 180, 14, 0, 0, 0, 170)
    gfx.drawText(sim.XRES / 2 - 84, 7, text, 255, 220, 120)
  end
  lastTool = tool
end
event.register(event.tick, NUCL.toolWatcher)

-- ------------------------------------------------------------ photoneutrons --
-- A gamma above the threshold can knock a neutron out of beryllium-9
-- (1.67 MeV; Be-8 then splits into two helium nuclei) or deuterium
-- (2.22 MeV; heavy water loses its deuteron and that pixel becomes water).
-- Cross-sections about 1 millibarn: rare, as in reality (photoNBoost).
local PHOTON_N = {
  [BERY] = { threshold = 1665.7, sigma = 0.1236 * 0.001, into = function(r)
    changeType(r, HE4) end },                     -- the pixel becomes the helium
  [elem.DEFAULT_PT_DEUT] = { threshold = 2224.6, sigma = 0.0664 * 0.0015, into = function(r)
    changeType(r, elem.DEFAULT_PT_WATR) end },
}
elem.property(elem.DEFAULT_PT_PHOT, "Update", function(i, x, y, s, nt)
  if geigerHit(i, x, y, G_GAMMA) then return true end
  local e = sim.partProperty(i, "tmp4")
  if e < 1665 then return end
  local r = sim.pmap(x, y)
  local rule = r and PHOTON_N[sim.partProperty(r, "type")]
  if not rule or e < rule.threshold then return end
  if math.random() < hitChance(rule.sigma, speedOf(i)) * NUCL.photoNBoost then
    sim.partKill(i)
    emitNeutron(x, y)
    if NUCL.nucleiPerPixel <= 1 or math.random() * NUCL.nucleiPerPixel < 1 then rule.into(r, x, y) end
    return true
  end
end)

-- ------------------------------------------------------------ material bank --
-- VACU (Tools menu) deletes what it touches and keeps it in the bank: nuclides
-- by nuclide, everything else by element. Neutrons, gammas, electrons and
-- alphas are deleted but not kept. BANK (Radioactive menu) draws from the bank:
-- selecting it opens the bank panel to pick what it places, and each particle
-- it draws uses one from the stock. In campaign mode the bank is the only way
-- to place made nuclides. The bank is kept in nuclide_bank.txt.
NUCL.bank = NUCL.bank or {}
NUCL.bankFile = NUCL.bankFile or "nuclide_bank.txt"
local bankDirty = false

local function bankKeyOf(i)
  local t = sim.partProperty(i, "type")
  if NUCLIDE[t] then
    local z, a = sim.partProperty(i, "tmp"), sim.partProperty(i, "tmp2")
    if z > 0 then return "N:" .. z .. ":" .. a end
    return nil
  end
  return "E:" .. elem.property(t, "Identifier")
end
local function bankName(key)
  local z, a = key:match("^N:(%d+):(%d+)$")
  if z then return NUCL.nuclideName(tonumber(z), tonumber(a)) end
  local id = elem[key:sub(3)]
  return id and elem.property(id, "Name") or key:sub(3)
end
NUCL.bankName = bankName

function NUCL.bankAdd(key, n)
  local v = (NUCL.bank[key] or 0) + n
  NUCL.bank[key] = v > 0 and v or nil
  bankDirty = true
end

function NUCL.saveBank()
  local f = io.open(NUCL.bankFile, "w")
  if not f then return false end
  local keys = {}
  for k in pairs(NUCL.bank) do keys[#keys + 1] = k end
  table.sort(keys)
  for _, k in ipairs(keys) do f:write(k, " ", NUCL.bank[k], "\n") end
  f:close()
  bankDirty = false
  return true
end
function NUCL.loadBank()
  local f = io.open(NUCL.bankFile, "r")
  if not f then return false end
  NUCL.bank = {}
  for line in f:lines() do
    local k, n = line:match("^(%S+)%s+(%d+)")
    if k then NUCL.bank[k] = tonumber(n) end
  end
  f:close()
  return true
end
if not NUCL.bankLoaded then pcall(NUCL.loadBank); NUCL.bankLoaded = true end

local BNKP = getOrAllocate("BANK")
elem.element(BNKP, elem.element(elem.DEFAULT_PT_DUST))
for k, v in pairs({
  Name = "BANK", Colour = 0xE0C050, MenuSection = elem.SC_NUCLEAR, MenuVisible = 1, Flammable = 0,
  Description = "Draws from your bank (fill it with the VACU tool). Select it to choose what it places.",
}) do elem.property(BNKP, k, v) end

-- What BANK places is fixed when it is drawn: tmp holds the pick's number in
-- NUCL.bankKeys (the pick at the moment of drawing, set from the bank panel).
NUCL.bankKeys = NUCL.bankKeys or {}
local bankKeyIndex = {}
for k, key in ipairs(NUCL.bankKeys) do bankKeyIndex[key] = k end
local function pickIndex()
  local key = NUCL.bankPick
  if not key then return 0 end
  if not bankKeyIndex[key] then
    NUCL.bankKeys[#NUCL.bankKeys + 1] = key
    bankKeyIndex[key] = #NUCL.bankKeys
  end
  return bankKeyIndex[key]
end
elem.property(BNKP, "Create", function(i) sim.partProperty(i, "tmp", pickIndex()) end)
local function placeFromBank(i)
  local key = NUCL.bankKeys[sim.partProperty(i, "tmp")]
  local n = key and NUCL.bank[key]
  if not n or n <= 0 then sim.partKill(i); return true end
  NUCL.bankAdd(key, -1)
  local z, a = key:match("^N:(%d+):(%d+)$")
  if z then
    sim.partProperty(i, "temp", 295.15)
    setNuclide(i, tonumber(z), tonumber(a))
  else
    local id = elem[key:sub(3)]
    if not id or not elem.exists(id) then sim.partKill(i); return true end
    sim.partChangeType(i, id)
    sim.partProperty(i, "temp", elem.property(id, "Temperature"))
    sim.partProperty(i, "life", 0); sim.partProperty(i, "ctype", 0)
    sim.partProperty(i, "tmp", 0); sim.partProperty(i, "tmp2", 0)
  end
end
elem.property(BNKP, "Update", function(i) return placeFromBank(i) end, 1)

-- The vacuum tool.
local VACU = tools.index and tools.index["NUCL_TOOL_VACU"]
if not VACU then VACU = tools.allocate("NUCL", "VACU") end
tools.property(VACU, "Name", "VACU")
tools.property(VACU, "Description", "Vacuum: deletes what it touches and keeps it in your bank. Place it back with BANK.")
tools.property(VACU, "Colour", 0xE0C050)
tools.property(VACU, "MenuSection", elem.SC_TOOL)
tools.property(VACU, "MenuVisible", true)
local function vacuum(i, x, y)
  if not i then return false end
  local t = sim.partProperty(i, "type")
  if t == BNKP then sim.partKill(i); return true end
  if not hasFlag(elem.property(t, "Properties"), elem.TYPE_ENERGY) then
    local key = bankKeyOf(i)
    if key then NUCL.bankAdd(key, 1) end
  end
  sim.partKill(i)
  return true
end
NUCL.vacuum = vacuum
tools.property(VACU, "Perform", vacuum)

function NUCL.bankPanel()
  local W, H = 380, 262
  local wx, wy = math.floor((sim.XRES - W) / 2), math.floor((sim.YRES - H) / 2)
  local win = ui.window(wx, wy, W, H)
  local title = ui.label(10, 8, W - 20, 14, "")
  local picked = ui.label(10, H - 50, W - 20, 14, "")
  win:addComponent(title)
  win:addComponent(picked)
  local PER_PAGE, page, buttons, shown = 21, 0, {}, {}
  local function entries()
    local list = {}
    for k, n in pairs(NUCL.bank) do list[#list + 1] = { k, n } end
    table.sort(list, function(p, q) return bankName(p[1]) < bankName(q[1]) end)
    return list
  end
  local refresh
  for k = 1, PER_PAGE do                     -- fixed buttons, relabelled on each refresh
    local col, row = (k - 1) % 3, math.floor((k - 1) / 3)
    local b = ui.button(10 + col * 120, 28 + row * 24, 116, 20, "")
    b:action(function() if shown[k] then NUCL.bankPick = shown[k]; refresh() end end)
    win:addComponent(b)
    buttons[k] = b
  end
  refresh = function()
    local list = entries()
    local pages = math.max(1, math.ceil(#list / PER_PAGE))
    page = math.max(0, math.min(page, pages - 1))
    title:text(#list == 0 and "Bank is empty: use the VACU tool (Tools menu) to fill it"
               or string.format("Bank: %d kinds. Pick what BANK places.  Page %d/%d", #list, page + 1, pages))
    for k = 1, PER_PAGE do
      local e = list[page * PER_PAGE + k]
      shown[k] = e and e[1]
      buttons[k]:visible(e ~= nil)
      if e then buttons[k]:text((e[1] == NUCL.bankPick and "> " or "") .. bankName(e[1]) .. "  " .. e[2]) end
    end
    local n = NUCL.bankPick and NUCL.bank[NUCL.bankPick]
    picked:text(NUCL.bankPick and string.format("BANK places: %s (%d left)", bankName(NUCL.bankPick), n or 0)
                or "BANK places: nothing picked yet")
  end
  local prev = ui.button(10, H - 28, 60, 20, "< Prev")
  prev:action(function() page = page - 1; refresh() end)
  local nxt = ui.button(76, H - 28, 60, 20, "Next >")
  nxt:action(function() page = page + 1; refresh() end)
  local done = ui.button(W - 70, H - 28, 60, 20, "Done")
  done:action(function() ui.closeWindow(win) end)
  for _, c in ipairs({ prev, nxt, done }) do win:addComponent(c) end
  win:onTryExit(function() ui.closeWindow(win) end)
  refresh()
  ui.showWindow(win)
  return win
end

-- -------------------------------------------------------- isotope filter --
-- IFLT: a solid block that sorts nuclides by mass number, like an isotope
-- separation stage. A nuclide touching it with the chosen mass number is moved
-- straight through the block (up to 20 cells thick) to the first free cell on
-- the far side; everything else is held back. Set to "pass all others", it does
-- the opposite. Selecting IFLT opens its panel; new blocks take its setting.
-- Each block keeps its own setting (tmp = mass number, tmp2 = 1 if inverted).
default("filterA", 235)
default("filterInvert", false)
default("filterCooldown", 60)   -- frames before a filtered nuclide can be filtered again
default("filterChurn", 0.2)     -- chance per frame a held-back nuclide swaps with one behind it
default("filterStirDepth", 10)  -- how far behind it that one can be
local IFLT = cloneElement(elem.DEFAULT_PT_DMND, "IFLT", {
  Name = "IFLT", Colour = 0x5AA0C8, MenuSection = elem.SC_NUCLEAR, MenuVisible = 1,
  Description = "Isotope filter: lets nuclides of one mass number through, holds the rest. Select it to set the mass.",
  Properties = elem.TYPE_SOLID, HeatConduct = 120,
})
local DIRS = { {1,0}, {-1,0}, {0,1}, {0,-1} }
local SWAP_PROPS = { "tmp", "tmp2", "temp", "life" }
elem.property(IFLT, "Update", function(i, x, y)
  local target = sim.partProperty(i, "tmp")
  if target <= 0 then
    sim.partProperty(i, "tmp", NUCL.filterA)
    sim.partProperty(i, "tmp2", NUCL.filterInvert and 1 or 0)
    return
  end
  local invert = sim.partProperty(i, "tmp2") == 1
  for _, d in ipairs(DIRS) do
    local sx, sy = x - d[1], y - d[2]        -- particle on this side ...
    local p = inBounds(sx, sy) and sim.pmap(sx, sy)
    -- life > 0: it has just come through a filter and is not sent back
    if p and NUCLIDE[sim.partProperty(p, "type")] and sim.partProperty(p, "life") <= 0
       and ((sim.partProperty(p, "tmp2") == target) ~= invert) then
      local nx, ny = x, y                    -- ... goes through to the other side
      for _ = 1, 20 do
        nx, ny = nx + d[1], ny + d[2]
        if not inBounds(nx, ny) then break end
        local q = sim.pmap(nx, ny)
        if not q then
          local t = sim.partProperty(p, "type")
          local n = sim.partCreate(-1, nx, ny, t)
          if n >= 0 then
            for _, prop in ipairs({ "tmp", "tmp2", "temp", "ctype" }) do
              sim.partProperty(n, prop, sim.partProperty(p, prop))
            end
            sim.partProperty(n, "life", NUCL.filterCooldown)
            sim.partProperty(n, "vx", d[1]); sim.partProperty(n, "vy", d[2])   -- leaves the filter
            sim.partKill(p)
          end
          break
        end
        if sim.partProperty(q, "type") ~= IFLT then break end
      end
    elseif p and NUCLIDE[sim.partProperty(p, "type")] and math.random() < NUCL.filterChurn then
      -- held back: now and then it trades places with a nuclide up to
      -- filterStirDepth cells behind it, as if the feed were stirred, so a
      -- layer of rejected material cannot clog the filter
      local depth = math.random(1, NUCL.filterStirDepth)
      local bx, by = sx - d[1] * depth, sy - d[2] * depth
      local b = inBounds(bx, by) and sim.pmap(bx, by)
      if b and NUCLIDE[sim.partProperty(b, "type")] then
        local pt, bt = sim.partProperty(p, "type"), sim.partProperty(b, "type")
        local saved = {}
        for _, prop in ipairs(SWAP_PROPS) do saved[prop] = sim.partProperty(p, prop) end
        for _, prop in ipairs(SWAP_PROPS) do sim.partProperty(p, prop, sim.partProperty(b, prop)) end
        for _, prop in ipairs(SWAP_PROPS) do sim.partProperty(b, prop, saved[prop]) end
        if pt ~= bt then sim.partChangeType(p, bt); sim.partChangeType(b, pt) end
      end
    end
  end
end, 1)

function NUCL.setFilter(a, invert, all)
  NUCL.filterA = math.max(1, math.floor(tonumber(a) or NUCL.filterA))
  if invert ~= nil then NUCL.filterInvert = invert and true or false end
  if all then
    for i in sim.parts() do
      if sim.partProperty(i, "type") == IFLT then
        sim.partProperty(i, "tmp", NUCL.filterA)
        sim.partProperty(i, "tmp2", NUCL.filterInvert and 1 or 0)
      end
    end
  end
end

function NUCL.filterPanel()
  local W, H = 320, 176
  local wx, wy = math.floor((sim.XRES - W) / 2), math.floor((sim.YRES - H) / 2)
  local win = ui.window(wx, wy, W, H)
  win:addComponent(ui.label(10, 8, W - 20, 14, "Isotope filter (IFLT): mass number to sort on"))
  local box = ui.textbox(10, 26, 60, 18, tostring(NUCL.filterA), "235")
  local state = ui.label(80, 28, W - 90, 14, "")
  local function refresh()
    state:text(NUCL.filterInvert and ("holds A=" .. NUCL.filterA .. ", passes all others")
                                  or ("passes A=" .. NUCL.filterA .. ", holds all others"))
  end
  box:onTextChanged(function(sender)
    local a = tonumber(sender:text())
    if a and a >= 1 and a <= 300 then NUCL.setFilter(a); refresh() end
  end)
  win:addComponent(box)
  win:addComponent(state)
  for k, a in ipairs({ 233, 235, 238, 239, 240, 135 }) do
    local b = ui.button(10 + (k - 1) * 50, 52, 46, 20, tostring(a))
    b:action(function() NUCL.setFilter(a); box:text(tostring(a)); refresh() end)
    win:addComponent(b)
  end
  local pass = ui.button(10, 80, 145, 20, "Pass this mass")
  pass:action(function() NUCL.setFilter(NUCL.filterA, false); refresh() end)
  local hold = ui.button(160, 80, 150, 20, "Pass all other masses")
  hold:action(function() NUCL.setFilter(NUCL.filterA, true); refresh() end)
  local all = ui.button(10, 108, 300, 20, "Apply to every filter already placed")
  all:action(function() NUCL.setFilter(NUCL.filterA, nil, true) end)
  local done = ui.button(W - 70, H - 28, 60, 20, "Done")
  done:action(function() ui.closeWindow(win) end)
  for _, c in ipairs({ pass, hold, all, done }) do win:addComponent(c) end
  win:onTryExit(function() ui.closeWindow(win) end)
  refresh()
  ui.showWindow(win)
  return win
end
NUCL.filterType, NUCL.bankType, NUCL.vacuTool = IFLT, BNKP, VACU

-- Saves the bank now and then when it has changed.
local bankSaveTimer = 0
if NUCL.bankSaver then event.unregister(event.tick, NUCL.bankSaver) end
NUCL.bankSaver = function()
  bankSaveTimer = bankSaveTimer + 1
  if bankSaveTimer >= 60 then
    bankSaveTimer = 0
    if bankDirty then pcall(NUCL.saveBank) end
    if NUCL.saveDiscovered and NUCL.discoveredDirty and NUCL.discoveredDirty() then pcall(NUCL.saveDiscovered) end
  end
end
event.register(event.tick, NUCL.bankSaver)

-- ------------------------------------------------------- chart of nuclides --
-- Every nuclide you have banked with VACU counts as discovered (it stays
-- discovered when the stock runs out). The chart button above the counter box
-- opens the chart: protons (Z) up, neutrons (N) across. Discovered squares are
-- coloured by main decay mode; the rest are grey. Drag to pan, mouse wheel to
-- zoom, click a square for its details. Discoveries are kept in
-- nuclide_discovered.txt.
NUCL.discovered = NUCL.discovered or {}
NUCL.discoveredFile = NUCL.discoveredFile or "nuclide_discovered.txt"
local discoveredDirty = false
function NUCL.discoveredDirty() return discoveredDirty end
function NUCL.discover(key)
  if key:sub(1, 2) == "N:" and not NUCL.discovered[key] then
    NUCL.discovered[key] = true
    discoveredDirty = true
  end
end
function NUCL.saveDiscovered()
  local f = io.open(NUCL.discoveredFile, "w")
  if not f then return false end
  for k in pairs(NUCL.discovered) do f:write(k, "\n") end
  f:close()
  discoveredDirty = false
  return true
end
function NUCL.loadDiscovered()
  local f = io.open(NUCL.discoveredFile, "r")
  if not f then return false end
  for line in f:lines() do
    local k = line:match("^(N:%d+:%d+)")
    if k then NUCL.discovered[k] = true end
  end
  f:close()
  return true
end
if not NUCL.discoveredLoaded then pcall(NUCL.loadDiscovered); NUCL.discoveredLoaded = true end
for k in pairs(NUCL.bank) do NUCL.discover(k) end     -- anything already banked
local bankAddRaw = NUCL.bankAdd
function NUCL.bankAdd(key, n)
  if n > 0 then NUCL.discover(key) end
  return bankAddRaw(key, n)
end
function NUCL.discoveredCount()
  local c = 0
  for k in pairs(NUCL.discovered) do if NUC[tonumber(k:match("^N:(%d+)")) * 1000 + tonumber(k:match(":(%d+)$"))] then c = c + 1 end end
  return c
end

-- Chart colours (the usual chart-of-nuclides scheme, on a dark background).
local MODE_COLOUR = {
  stable = { 235, 235, 235 }, ["B-"] = { 70, 120, 235 }, ["B+"] = { 230, 80, 80 },
  A = { 240, 210, 60 }, SF = { 60, 190, 90 }, p = { 245, 145, 45 }, n = { 165, 95, 225 },
  other = { 140, 140, 150 },
}
local LEGEND = { { "stable", "stable" }, { "B-", "beta-" }, { "B+", "beta+/EC" }, { "A", "alpha" },
                 { "SF", "fission" }, { "p", "proton" }, { "n", "neutron" } }
local MODE_GROUP = { ["B-"] = "B-", ["2B-"] = "B-", ["B+"] = "B+", EC = "B+", ["e+"] = "B+", ["2B+"] = "B+",
                     A = "A", SF = "SF", p = "p", ["2p"] = "p", ["3p"] = "p", n = "n", ["2n"] = "n" }
local CHART = {}            -- { z, n, a, key, colour }
local maxN = 0
for k, d in pairs(NUC) do
  local z, a = d[1], d[2]
  local mode
  if d[4] == -1 then mode = "stable"
  else
    local best = -1
    for _, m in ipairs(d[6]) do
      local g = MODE_GROUP[m[1]]
      if g and m[2] > best then best, mode = m[2], g end
    end
  end
  CHART[#CHART + 1] = { z = z, n = a - z, a = a, key = "N:" .. z .. ":" .. a, colour = MODE_COLOUR[mode or "other"] }
  if a - z > maxN then maxN = a - z end
end

function NUCL.chartPanel()
  local W, H = 610, 404
  local wx, wy = math.floor((sim.XRES - W) / 2), 10
  local win = ui.window(wx, wy, W, H)
  local AX, AY, AW, AH = wx + 8, wy + 36, W - 16, H - 36 - 70   -- chart area
  local cells = { 2, 3, 5, 8, 12, 20, 30 }
  local zoom = 1
  local cell = cells[zoom]
  local viewN, viewZ = -2, -2                -- N and Z at the area's bottom-left
  local selected, showAll = nil, false
  local dragging, dragX, dragY, moved = false, 0, 0, 0

  local function fit()
    zoom = 1; cell = cells[zoom]; viewN, viewZ = -2, -2
  end
  local function cellAt(mx, my)
    return math.floor((mx - AX) / cell + viewN), math.floor((AY + AH - my) / cell + viewZ)
  end
  local function zoomAt(mx, my, step)
    local nz = math.max(1, math.min(#cells, zoom + step))
    if nz == zoom then return end
    local fn, fz = (mx - AX) / cell + viewN, (AY + AH - my) / cell + viewZ
    zoom = nz; cell = cells[zoom]
    viewN, viewZ = fn - (mx - AX) / cell, fz - (AY + AH - my) / cell
  end
  local function centreOn(z, a)
    zoom = 6; cell = cells[zoom]
    viewN = (a - z) - AW / cell / 2
    viewZ = z - AH / cell / 2
  end

  local find = ui.textbox(W - 196, 8, 90, 18, "", "find: Pu-239")
  find:onTextChanged(function(sender)
    local z, a = NUCL.parseNuclide(sender:text())
    if z then selected = { z = z, a = a }; centreOn(z, a) end
  end)
  win:addComponent(find)
  local fitB = ui.button(W - 100, 8, 40, 18, "Fit")
  fitB:action(fit)
  win:addComponent(fitB)
  local close = ui.button(W - 56, 8, 48, 18, "Close")
  close:action(function() ui.closeWindow(win) end)
  win:addComponent(close)
  local allB = ui.button(W - 196, H - 26, 120, 18, "Show all colours")
  allB:action(function() showAll = not showAll; allB:text(showAll and "Discovered only" or "Show all colours") end)
  allB:visible(NUCL.sandbox and true or false)       -- a sandbox peek; campaign keeps the mystery
  win:addComponent(allB)

  win:onDraw(function()
    gfx.drawText(wx + 8, wy + 8, string.format("Chart of nuclides: %d of %d discovered",
      NUCL.discoveredCount(), NUCL.nuclideCount), 255, 255, 255)
    -- legend
    local lx = wx + 8
    for _, l in ipairs(LEGEND) do
      local c = MODE_COLOUR[l[1]]
      gfx.fillRect(lx, wy + 22, 7, 7, c[1], c[2], c[3])
      gfx.drawText(lx + 10, wy + 22, l[2], 200, 200, 200)
      lx = lx + 16 + (gfx.textSize and gfx.textSize(l[2]) or #l[2] * 6)
    end
    gfx.fillRect(lx, wy + 22, 7, 7, 70, 70, 78)
    gfx.drawText(lx + 10, wy + 22, "not yet", 200, 200, 200)
    -- squares
    gfx.fillRect(AX, AY, AW, AH, 14, 14, 20)
    local gap = cell >= 5 and 1 or 0
    for _, c in ipairs(CHART) do
      local px = AX + (c.n - viewN) * cell
      local py = AY + AH - (c.z - viewZ + 1) * cell
      if px >= AX and py >= AY and px + cell <= AX + AW and py + cell <= AY + AH then
        local col = (showAll or NUCL.discovered[c.key]) and c.colour or nil
        if col then
          gfx.fillRect(px, py, cell - gap, cell - gap, col[1], col[2], col[3])
        else
          gfx.fillRect(px, py, cell - gap, cell - gap, 70, 70, 78)
        end
        if cell >= 20 then
          local dark = col and (col[1] + col[2] + col[3] > 450)
          local tr, tg, tb = 255, 255, 255
          if dark then tr, tg, tb = 0, 0, 0 end
          gfx.drawText(px + 2, py + 2, symbol(c.z), tr, tg, tb)
          gfx.drawText(px + 2, py + (cell >= 30 and 14 or 10), tostring(c.a), tr, tg, tb)
        end
      end
    end
    -- axis labels
    gfx.drawText(AX + 2, AY + 2, "Z (protons) up, N (neutrons) across", 120, 120, 130)
    -- selection
    if selected then
      local px = AX + (selected.a - selected.z - viewN) * cell
      local py = AY + AH - (selected.z - viewZ + 1) * cell
      if px >= AX - cell and py >= AY - cell and px <= AX + AW and py <= AY + AH then
        gfx.drawRect(px - 1, py - 1, cell + 2, cell + 2, 255, 255, 255)
      end
      local key = "N:" .. selected.z .. ":" .. selected.a
      gfx.drawText(wx + 8, AY + AH + 8, NUCL.describe(selected.z, selected.a), 255, 255, 210)
      gfx.drawText(wx + 8, AY + AH + 22, string.format("Z = %d, N = %d.  %s.  Banked: %d",
        selected.z, selected.a - selected.z,
        NUCL.discovered[key] and "Discovered" or "Not yet discovered (bank some with VACU)",
        NUCL.bank[key] or 0), 200, 200, 200)
    else
      gfx.drawText(wx + 8, AY + AH + 8, "Click a square for details. Drag to move, mouse wheel to zoom.", 200, 200, 200)
    end
  end)
  local function inArea(x, y) return x >= AX and y >= AY and x < AX + AW and y < AY + AH end
  win:onMouseDown(function(x, y, button)
    if inArea(x, y) then dragging, dragX, dragY, moved = true, x, y, 0 end
  end)
  win:onMouseMove(function(x, y, dx, dy)
    if dragging then
      viewN = viewN - (x - dragX) / cell
      viewZ = viewZ + (y - dragY) / cell
      moved = moved + math.abs(x - dragX) + math.abs(y - dragY)
      dragX, dragY = x, y
    end
  end)
  win:onMouseUp(function(x, y, button)
    if dragging and moved < 4 and inArea(x, y) then
      local n, z = cellAt(x, y)
      if NUC[z * 1000 + n + z] then selected = { z = z, a = n + z } else selected = nil end
    end
    dragging = false
  end)
  win:onMouseWheel(function(x, y, d)
    if inArea(x, y) then zoomAt(x, y, d > 0 and 1 or -1) end
  end)
  win:onTryExit(function() ui.closeWindow(win) end)
  ui.showWindow(win)
  NUCL.chartView = function(z, a) if z then selected = { z = z, a = a }; centreOn(z, a) end end   -- for testing
  return win
end

-- The button that opens the chart (just above the counter box).
local CHART_BUTTON = { x = 6, y = 0, w = 100, h = 15 }
local function chartButtonY() return sim.YRES - 6 - 12 * 7 - 4 - 3 - CHART_BUTTON.h - 4 end
if NUCL.chartButtonDraw then event.unregister(event.tick, NUCL.chartButtonDraw) end
NUCL.chartButtonDraw = function()
  local b = CHART_BUTTON
  b.y = chartButtonY()
  gfx.fillRect(b.x - 3, b.y, b.w, b.h, 0, 0, 0, 190)
  gfx.drawRect(b.x - 3, b.y, b.w, b.h, 160, 200, 230)
  gfx.drawText(b.x + 3, b.y + 4, "Nuclide chart", 190, 225, 255)
end
event.register(event.tick, NUCL.chartButtonDraw)
local MOUSEDOWN = event.mousedown or event.MOUSEDOWN
if NUCL.chartButtonClick then event.unregister(MOUSEDOWN, NUCL.chartButtonClick) end
NUCL.chartButtonClick = function(x, y, button)
  local b = CHART_BUTTON
  if x >= b.x - 3 and x < b.x - 3 + b.w and y >= b.y and y < b.y + b.h then
    NUCL.chartPanel()
    return false                       -- the click does not reach the game
  end
end
event.register(MOUSEDOWN, NUCL.chartButtonClick)

-- ------------------------------------------------------------ campaign menu --
-- Raw materials are always placeable; everything the game can make is only
-- in the menu in sandbox mode. NUCL.setSandbox(true) / NUCL.setSandbox(false).
local RAW = { [NURN] = true, [BERY] = true, [HAFN] = true, [ZIRC] = true, [BORN] = true, [GRPH] = true, [ids.BISM] = true,
              [IFLT] = true, [BNKP] = true, [GEIG] = true }
local MOD_ELEMENTS = { NURN, UMIX, BERY, HAFN, ZIRC, BORN, B10, B11, GRPH, ALPH, FNEU, HE4, NUCS, ids.BISM, IFLT, BNKP, GEIG }
function NUCL.setSandbox(on)
  NUCL.sandbox = on and true or false
  for _, id in ipairs(MOD_ELEMENTS) do
    elem.property(id, "MenuVisible", (NUCL.sandbox or RAW[id]) and 1 or 0)
  end
end
NUCL.setSandbox(NUCL.sandbox)

-- ----------------------------------------------------------- movement rules --
-- A particle can only be created in, or move into, an occupied cell if the
-- game's movement table says it may pass through (2). New elements start with
-- no such rules.
--  * ALPH passes through everything; its stopping is modelled by energy loss.
--  * Game neutrons, photons and electrons pass through the mod's materials
--    (neutron absorption is decided by the nuclides' own update above).
--  * FNEU starts with the game's rules for NEUT (so titanium still reflects).
--  * Both neutron kinds pass into moderators and reflectors, where the
--    scattering above decides what happens.
local modElements = { HE4, NURN, UMIX, BERY, HAFN, ZIRC, B10, B11, BORN, GRPH, NUCS, NUCM, NUCG }
for _, id in pairs(ids) do modElements[#modElements + 1] = id end
for t = 1, sim.PT_NUM - 1 do
  if elem.exists(t) then
    sim.canMove(ALPH, t, 2)
    sim.canMove(FNEU, t, sim.canMove(NEUT, t))
  end
end
for _, mover in ipairs({ NEUT, FNEU, elem.DEFAULT_PT_PHOT, elem.DEFAULT_PT_ELEC }) do
  for _, t in ipairs(modElements) do sim.canMove(mover, t, 2) end
end
for id in pairs(MAT) do
  sim.canMove(NEUT, id, 2)
  sim.canMove(FNEU, id, 2)
end
sim.canMove(elem.DEFAULT_PT_PHOT, elem.DEFAULT_PT_DEUT, 2)   -- gammas go through heavy water
for _, mover in ipairs({ NEUT, FNEU, ALPH, elem.DEFAULT_PT_PHOT, elem.DEFAULT_PT_ELEC }) do
  sim.canMove(mover, GEIG, 2)     -- radiation enters detectors; each detector decides what it counts
end

-- -------------------------------------------------------- on-screen counter --
-- Shows, for fast and thermal neutrons, gamma photons and alphas: how many are
-- on screen now, how many were made in the last 60 frames, and the total.
-- Fast neutrons are made by fission; thermal ones by slowing fast ones down.
-- "On screen" counts every NEUT/PHOT in the game, including ones you placed.
-- For delayed neutrons, "now" is the number of precursors still waiting.
-- Console: NUCL.showCounters = false to hide; NUCL.resetCounters() to zero totals.
if NUCL.showCounters == nil then NUCL.showCounters = true end
local WINDOW = 60
local history, slot = {}, 0
for k = 1, WINDOW do history[k] = { FNEU = 0, NEUT = 0, DLAY = 0, PHOT = 0, ALPH = 0, FISS = 0 } end

function NUCL.resetCounters()
  for k in pairs(NUCL.totals) do NUCL.totals[k] = 0 end
  for k = 1, WINDOW do for kind in pairs(history[k]) do history[k][kind] = 0 end end
end

local function grouped(n)
  local s = tostring(math.floor(n))
  local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
  return (out:gsub("^,", ""))
end

local ROWS = {
  { kind = "FNEU", label = "Fast n",   colour = { 255, 122, 61 }, onScreen = function() return sim.elementCount(FNEU) end },
  { kind = "NEUT", label = "Thermal n", colour = { 32, 224, 255 }, onScreen = function() return sim.elementCount(NEUT) end },
  { kind = "DLAY", label = "Delayed n", colour = { 255, 170, 220 }, onScreen = function() return NUCL.pending end },
  { kind = "PHOT", label = "Gammas",   colour = { 255, 255, 255 }, onScreen = function() return sim.elementCount(elem.DEFAULT_PT_PHOT) end },
  { kind = "ALPH", label = "Alphas",   colour = { 255, 208, 64 },  onScreen = function() return sim.elementCount(ALPH) end },
  { kind = "FISS", label = "Fissions", colour = { 255, 120, 90 } },
}
local COLS = { 6, 62, 112, 172 }   -- label, on screen, last 60 frames, total

if NUCL.counterHandler then event.unregister(event.tick, NUCL.counterHandler) end
NUCL.counterHandler = function()
  -- roll this frame's emissions into the 60-frame window
  slot = slot % WINDOW + 1
  for kind, n in pairs(frameCounts) do history[slot][kind] = n; frameCounts[kind] = 0 end
  if not NUCL.showCounters then return end

  local x0, y0 = 6, sim.YRES - 6 - 12 * (#ROWS + 1) - 4
  gfx.fillRect(x0 - 3, y0 - 3, 232, 12 * (#ROWS + 1) + 6, 0, 0, 0, 170)
  local head = { "", "now", "last 60f", "total" }
  for c = 2, 4 do gfx.drawText(x0 + COLS[c], y0, head[c], 150, 160, 150) end
  for r, row in ipairs(ROWS) do
    local y = y0 + 12 * r
    local recent = 0
    for k = 1, WINDOW do recent = recent + history[k][row.kind] end
    local cr, cg, cb = row.colour[1], row.colour[2], row.colour[3]
    gfx.drawText(x0 + COLS[1], y, row.label, cr, cg, cb)
    gfx.drawText(x0 + COLS[2], y, row.onScreen and grouped(row.onScreen()) or "-")
    gfx.drawText(x0 + COLS[3], y, grouped(recent))
    gfx.drawText(x0 + COLS[4], y, grouped(NUCL.totals[row.kind]))
  end
end
event.register(event.tick, NUCL.counterHandler)

print("Nuclide mod loaded: NUCL (" .. NUCL.nuclideCount .. " nuclides) NURN UMIX FNEU ALPH HE4 BERY GRPH BISM HAFN ZIRC BORN B10 B11")
