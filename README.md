# Powder Toy nuclear mod

A hobby mod for [The Powder Toy](https://powdertoy.co.uk) that adds a simplified
simulation of radioactive decay, neutrons and fission. I made it for fun as a
personal project, with help from Claude (Anthropic's AI assistant).

It's a game, not a physics tool. Many things are simplified, approximated or
sped up so they're playable (see "Simplifications" below), and it shouldn't be
used for anything where accuracy matters.

## What it adds

- **Nuclides.** One element (`NUCL`) that can be any of the nuclides listed in
  the NUBASE2020 data table, using its half-lives and decay modes. Hover a
  particle to see which nuclide it is. Each one melts and boils at its
  element's listed temperatures.
- **Neutrons.** Fission gives off fast neutrons (`FNEU`). Materials like water,
  heavy water and graphite slow them into the game's own neutrons, and others
  reflect or absorb them.
- **Fission and breeding.** Fission splits a nucleus into two fragments that
  then decay on their own. Uranium-238 can turn into plutonium, and so on.
- **Campaign mode.** You start with natural uranium and a few raw materials and
  make the rest. `NUCL.setSandbox(true)` in the console unlocks everything.
- **Bank.** The `VACU` tool picks material up and stores it; `BANK` places it
  back down.
- **Isotope filter.** `IFLT` lets nuclides of one mass number through and holds
  the rest back.
- **Detector.** `GEIG` counts chosen kinds of radiation and sends a spark to
  wires touching it on each count, so it can be used with the game's
  electronics.
- **Chart of nuclides.** A button opens a chart showing which nuclides you've
  collected so far.
- **Example layouts.** Four reactor-style saves in `layouts/`.

## Install

Needs The Powder Toy version 100 or newer.

1. Find the Powder Toy data folder: the one with `powder.pref` and the `Saves`
   folder in it.
2. Copy `autorun.lua`, `nuclide_mod.lua` and `nubase_data.lua` into it, and the
   files in `layouts/` into its `Saves` folder. If you already have an
   `autorun.lua`, add the line `dofile("nuclide_mod.lua")` to it instead of
   replacing it.
3. Start the game. The console (`~` key) should say "Nuclide mod loaded".

Open the example layouts with **Ctrl+click on Open** so their settings
(gravity off) are applied.

## Console settings

| Setting | Default | What it does |
| --- | --- | --- |
| `NUCL.secondsPerFrame` | `1e12` | How fast decay runs |
| `NUCL.delayedBoost` | `1` | Multiplier on delayed neutrons |
| `NUCL.decayHeat` | `1` | Heat from decay (0 turns it off) |
| `NUCL.alphaNBoost` | `1000` | Boost on alpha-beryllium neutron reactions, so they're visible |
| `NUCL.photoNBoost` | `100` | Boost on gamma-ray neutron reactions, so they're visible |
| `NUCL.filterChurn` | `0.2` | How much isotope filters stir the material they hold back |
| `NUCL.showCounters` | `true` | Shows the radiation counter box |

`NUCL.setSandbox(true)`, `NUCL.pickNuclide("Co-60")` and `NUCL.resetCounters()`
are also available.

## Simplifications

This is a rough, game-scale model. Some of the bigger shortcuts:

- Time is heavily sped up, and short half-lives are stretched so short-lived
  nuclides stay on screen long enough to see.
- Neutron interaction values are entered by hand for only a handful of
  nuclides; everything else uses made-up estimates.
- Only some nuclides give off gamma rays when they decay; most give off none.
- A few rare reactions are boosted many times over so they show up at all.
- One pixel stands in for a lump of material, and a lot of detail (chemistry,
  energy spectra, geometry) is left out entirely.

If you spot something that's wrong or could be better, I'd be glad to hear it.

## Credits

- Half-lives and decay modes are from the NUBASE2020 evaluation: F.G. Kondev,
  M. Wang, W.J. Huang, S. Naimi and G. Audi, Chin. Phys. C 45, 030001 (2021).
- Melting and boiling points are from the mendeleev Python package.
- The Powder Toy is made by The Powder Toy team, under the GPL-3.0.
- Written with help from Claude, by Anthropic.
