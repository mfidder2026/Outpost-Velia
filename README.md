# OUTPOST: The Founding of Velia

An original 3D colony-economy game for macOS, in the spirit of the classic
trade-and-build strategy games of the 1980s. Clean-room project: mechanics
inspiration only — all names, art, text and code are original work.

You are one of up to four settlers on the planet **Velia**. Claim land,
deploy H.A.U.L.E.R.s, harvest Grain, Voltite and Ferrite, out-bid your
rivals at auction, and grow rich — without letting the colony starve.

## Status

Work in progress. Current milestone: **M0** — project scaffold plus the
first 3D view of Velia (44 land plots, the town of Haven, orbit camera).

## Requirements

- macOS 14+ (Apple Silicon)
- Xcode 27 / Swift 6.4 toolchain

## Build & run

```sh
swift run OutpostVelia          # run the diorama
swift run OutpostVelia --smoke  # render briefly and exit (smoke test)
./Scripts/make-app.sh           # produces build/OutpostVelia.app
```

You can also open `Package.swift` directly in Xcode and press ⌘R.

## Project layout

- `Sources/OutpostVelia` — macOS app: window + SceneKit diorama of Velia
- `Sources/GameCore` — *(M1)* deterministic rules engine, separate from rendering
- `Scripts/` — helper scripts (app bundling)

## Roadmap

M0 map view → M1 rules core → M2 land claim & auctions → M3 build phase
& Haven → M4 harvest & events → M5 market phase → M6 full game loop →
M7 3D polish & audio → M8 balancing & release.

## License note

This is a clean-room re-imagining: no assets, code, names or text from any
existing game are used.