# OUTPOST: The Founding of Velia

An original 3D colony-economy game for macOS, in the spirit of the classic
trade-and-build strategy games of 1983. **Clean-room project:** only the
game *system* (mechanics) is inspired by the classics — all names, text,
graphics, textures, sounds and code are original work generated for this
project (no third-party assets anywhere).

You are one of up to four settlers on the planet **Velia**. Claim land,
deploy **H.A.U.L.E.R.s** (Heavy Autonomous Utility & Labor Extraction
Robots), harvest 🌾 Grain, ⚡ Voltite and ⛏️ Ferrite (and 💎 Lumite in
tournament mode), out-bid your rivals at auction, and grow rich — without
letting the colony starve. If nobody has food and power left, *everyone*
loses.

## Status

**Release 1.2 — "cartoon planet pass".** All milestones done, plus:

- **Velia is a real planet now**: the 44 plots sit on a curved planet
  crust with atmosphere halo, rocks, glow-crystals, alien flora, craters
  and the parked colony ship on its landing pad southeast of Haven
- **Cartoon alien settlers**: eight fully rebuilt low-poly races with
  big eyes and chunky proportions (pot-bellied Bumpkin with straw hat,
  robed Sage with glow staff, cyclops Tincan robot, bubbling Ooze with
  floating collar, big-headed Stiltling, Pouchie with a baby in the
  pouch, crested Raptor, gilled Finn) — all ~2× bigger, with player-
  colored bands
- **Landing cinematic intro**: the colony ship descends through the
  sky, thumps down in a dust cloud, four aliens hop out and look around
  their new planet, with whoosh/thud/hatch/chatter SFX over the theme
- Critter haulers ("ezeltjes") got chunkier: big ears, lantern
  antenna, glowing cargo crate

- Animated intro sequence (starfield → planet Velia rises → colony ship
  lands → title), procedural chiptune soundtrack & SFX (zero audio
  assets), 3D race avatars with spinning previews in setup
- **Walkable 3D Haven**: the build phase is now one continuous 3D
  diorama — stroll your settler through town, enter the Corral/Survey/
  Deeds/Saloon by proximity, and carry your critter hauler ("ezeltje")
  to the plot of your choice
- Guidance everywhere: objective cards, quick guides, context prompts,
  How-to-Play in game (❓), arrow keys work for solo players
- HUD moved out of the middle of the map; toasts and log tucked away

Milestone history:

- **M0** project scaffold + first 3D diorama
- **M1** deterministic rules engine (`GameCore`) + unit tests
- **M2–M6** full playable loop: land claim, auctions, build phase
  (town, corral, survey, deeds, saloon, Grummle hunt), harvest, trading
  floor with Depot & private deals, ledger, endings, 3 modes, 8 races,
  save/load, hotseat for 1–4 humans + AI
- **M7** polish: procedural pixel-art textures, animations, synthesized
  chiptune SFX, How-to-Play
- **M8** balancing: 90+ headless AI games per tuning round, 0 colony
  collapses, stable endings; release `.app` bundle

## Requirements

- macOS 14+ (Apple Silicon)
- Xcode 27 / Swift 6.4 toolchain (only to build from source)

## Build & run

```sh
swift run OutpostVelia          # play
swift run OutpostVelia --smoke  # render check, exits
swift run OutpostVelia --simulate 30 [--seed N] [--log]   # headless AI games
./Scripts/make-app.sh           # produces build/OutpostVelia.app
swift test                      # rules-engine tests
```

You can also open `Package.swift` directly in Xcode and press ⌘R.

## How a round works

1. **Land Claim** — a frame sweeps the 44 plots of Velia; press Fire when
   it sits on a plot you want (4 plots per round).
2. **Land Auctions** — up to 5 plots (plus any you listed at the Deed
   Office) go under the hammer. Fire = bid +$25, Secondary = pass.
3. **Build Phase** (per settler, timed) — walk around the town of Haven:
   buy & equip haulers at the **Corral** (the Depot needs Ferrite to keep
   prices at $100 — let it run dry and they explode to $1000), install
   them on your plots, **Survey** for lumite, list land, catch the
   **Grummle** for a bounty, or retire to the **Saloon** to end your turn
   early and win drink money. Grain determines how much time you get.
4. **Harvest** — haulers produce. Same-resource neighbours give +1
   (economies of scale); every 3/6/9 plots of one crop give +1 (learning
   curve). Every non-volt hauler eats 1 Voltite or stalls. Half of unused
   grain/voltite spoils; Ferrite above 50 is lost. Random colony events
   (tremors, raids, meteors, solar flares…) keep everyone honest — and
   the leader is never lucky.
5. **Market** — per resource: choose Buy/Sell/Skip, then walk your figure
   into another figure to trade at their price. The **Depot** 🏪 always
   trades inside its price band and only resells what it bought. Two
   humans touching + firing together strike a **private deal** 🤝.
6. **Ledger** — scores (cash + $500/plot + hauler investment + goods at
   market value) and the colony score. After the final round the colony
   ship returns: seven endings from *Debtors' Cell* to *Luxurious
   Retreats*. Reach a colony score of 60,000 and the richest settler is
   crowned **Prime Founder**.

## Controls (hotseat, one keyboard)

| Player | Move | Fire / confirm | Secondary / pass | Ask price −/+ |
|--------|------|----------------|------------------|---------------|
| 1 | `W A S D` (or arrows when playing solo) | `Space` (or `Return` when solo) | `E` | `Q` / `E` |
| 2 | `← ↑ ↓ →` | `Return` | `.` | `,` / `.` |
| 3 | `T F G H` | `Y` | `U` | — |
| 4 | `I J K L` | `O` | `P` | — |

`M` toggles the (procedurally synthesized!) chiptune soundtrack, `Esc`
closes panels, `❓` opens the rules anywhere. Mouse/tap works everywhere
too (menus, buildings, plots, role picking, deals).

## Project layout

- `Sources/GameCore` — deterministic rules engine: map generation,
  phases, production, prices, events, AI brains, headless simulator,
  save/load. Zero UI dependencies; fully unit-tested.
- `Sources/OutpostVelia` — macOS front-end: SwiftUI screens, SceneKit
  3D diorama of Velia, procedural pixel-art textures, synthesized SFX.
- `Tests/GameCoreTests` — rules & full-game tests.
- `Scripts/make-app.sh` — release `.app` bundler.

## Balancing notes

Colony scores from headless AI-vs-AI runs (90 games/mode cycle):
median ≈ 30k, p90 ≈ 40k, max ≈ 53k, zero collapses. Human play is expected
to run well above that (price squeezes, monopolies, collusion); the ending
tiers keep the classic thresholds (20k → 120k, Prime Founder at 60k).

## License note

This is a clean-room re-imagining: no assets, code, names or text from any
existing game are used. Mechanics only.