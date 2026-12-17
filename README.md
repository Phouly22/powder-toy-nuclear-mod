# Powder Toy nuclear mod

A Lua mod for [The Powder Toy](https://powdertoy.co.uk) that adds real nuclear physics:
every observed nuclide, radioactive decay, neutron moderation, fission and
breeding, plus tools to separate, store and detect what you make.

## Features

- **Every nuclide as one element.** All 3,339 observed nuclides from NUBASE2020,
  with real half-lives and decay modes: alpha, beta-, beta+/electron capture,
  spontaneous fission, proton and neutron emission. Each melts and boils at its
  element's real temperatures. Hover a particle to see what it is.
- **Neutrons.** Fission makes fast neutrons (`FNEU`); water, heavy water,
  graphite and other moderators slow them into thermal neutrons (the game's
  `NEUT`) by real collision counts. Beryllium reflects, hafnium and boron
  absorb, zirconium lets them through. Delayed neutrons use six-group data.
- **Fission and breeding.** Fission splits a nucleus into two real fragments
  that decay down their own chains. Xe-135 and Sm-149 poison the reaction.
  U-238 breeds plutonium; plutonium breeds americium; bismuth becomes
  polonium-210.
- **Campaign.** Start with natural uranium and stable raw materials; everything
  else has to be made. `NUCL.setSandbox(true)` unlocks everything.
- **Bank.** The `VACU` tool deletes what it touches and keeps it; `BANK` paints
  it back out. In campaign, the bank is your inventory.
- **Isotope filter.** `IFLT` passes nuclides of one mass number and holds the rest.
- **Geiger detector.** `GEIG` counts and absorbs chosen radiation and sparks
  wires on each count, so it can drive the game's electronics.
- **Chart of nuclides.** A button opens the chart; nuclides you have banked are
  discovered and coloured by decay mode.
- **Reactor layouts.** Four example saves in `layouts/`.

## Install

Needs The Powder Toy 100 or newer.

1. Find the Powder Toy data folder: the one holding `powder.pref` and the
   `Saves` folder.
2. Copy `autorun.lua`, `nuclide_mod.lua` and `nubase_data.lua` into it, and the
   files in `layouts/` into its `Saves` folder. If you already have an
   `autorun.lua`, add `dofile("nuclide_mod.lua")` to it instead.
3. Start the game. The console (`~`) shows "Nuclide mod loaded".

Open the reactor layouts with **Ctrl+click on Open** so their settings
(gravity off) are applied.

## Console settings

| Setting | Default | What it does |
| --- | --- | --- |
| `NUCL.secondsPerFrame` | `1e12` | Speed of radioactive decay |
| `NUCL.delayedBoost` | `1` | Multiplier on delayed neutrons |
| `NUCL.decayHeat` | `1` | Heat from decay (0 = off) |
| `NUCL.alphaNBoost` | `1000` | Boost on Be-9(alpha,n), which is too rare to see at real rates |
| `NUCL.photoNBoost` | `100` | Boost on photoneutrons in beryllium and heavy water |
| `NUCL.filterChurn` | `0.2` | How hard isotope filters stir what they hold back |
| `NUCL.showCounters` | `true` | The radiation counter box |

`NUCL.setSandbox(true)`, `NUCL.pickNuclide("Co-60")` and `NUCL.resetCounters()`
are also available.

## Accuracy notes

Half-lives, decay modes and decay energies are real (NUBASE2020). Cross-sections
are hand-entered for the uranium, plutonium and americium isotopes, Bi-209 and
the main neutron poisons; other actinides use estimates. Gamma lines exist for
the hand-entered nuclides and common sources (Co-60, Cs-137, Na-22, I-131 and
the main fission products); other decays give off no gammas. Short half-lives
are stretched so short-lived nuclides stay around long enough to use, keeping
their order. A few rare reactions are boosted (see the table).

## Credits

Decay data: NUBASE2020, F.G. Kondev et al., Chin. Phys. C 45, 030001 (2021).
Melting and boiling points: the mendeleev package. The Powder Toy is by
The Powder Toy team, under the GPL-3.0.
