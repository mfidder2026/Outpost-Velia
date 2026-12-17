# Outpost Velia

A bright, funny 3D colony game for the Mac, for one to four people on one
keyboard. Claim land, put stubborn robot haulers to work, and then walk onto
the trading floor, where **the place you stand is the price you pay**.

It is in the spirit of the great trade-and-build games of the early eighties.
**Clean room:** only the kind of rules is inspired by them. Every name, text,
model, texture, tune and sound is made by the code in this repository; there
is not a single asset file.

## Play

```sh
swift run OutpostVelia        # play from source
./Scripts/make-app.sh         # build/OutpostVelia.app
```

Needs macOS 14 or newer on Apple silicon. Building needs Xcode 27 / Swift 6.4.

## The story

The Charter Company owns four thousand planets and has lost track of most of
them. On one of them, survey drone **PIP** has been alone for forty years and
has named all the rocks. Now four settlers and one secondhand ship arrive to
turn Velia into a colony. But something in the hills is humming.

PIP tells one chapter at the start of every round, and how it all ends depends
on how well the whole colony did.

## The settlers

| Settler | Species | Talent |
|---|---|---|
| Bramble | Hummock, a walking hill | $300 extra and 20% more time |
| Nocti | Lumoth, a moth in goggles | Walks 25% faster, never slowed by terrain |
| Pinch | Crustok, a crab with a lamp | First two Ferrite haulers dig 1 extra |
| Madame Oolu | Octari, an octopus chef | Half price for hauler equipment |
| Rivet | Tincan, an old television | Needs 1 less Grain every round |
| Fleurbelle | Petalin, a flower in a pot | First two Grain haulers grow 1 extra |
| Gill | Axolu, an axolotl in overalls | First two Voltite haulers make 1 extra |
| Professor Lank | Stiltling, a bird on stilts | Double pay for every Grummle |

## A round

1. **Land.** A bright square hops over the map. Press Fire on the plot you
   want. Rivers are best for Grain, mountains for Ferrite, plains for Voltite.
   In the longer games extra plots are auctioned as well.
2. **Build.** Walk into a shop to buy a hauler, lead it to one of your plots
   and put it to work. Finish at the Saloon: the earlier, the better it pays.
   Catch the Grummle if you see one. Eating too little Grain costs you time.
3. **Harvest.** Every hauler except the Voltite ones needs 1 Voltite to run.
   Neighbouring plots with the same crop yield extra. And then there is the
   weather.
4. **Market.** One good at a time. Buyers come in from the left, sellers from
   the right. Walk right to offer more, walk left to ask less. Meet, and goods
   change hands for as long as you stand together. The Depot has a window at
   each end: PIP buys cheap on the left, Sheldon sells dear on the right.
5. **Ledger.** Score is cash, $500 per plot, haulers and goods in stock. The
   last settler builds first next round.

Everybody also gets a small **contract** each round; keep a streak going and
the reward grows.

| Game | Rounds | What is different |
|---|---|---|
| First steps | 6 | Cheap haulers, more time, no land auctions |
| Full year | 12 | Land auctions, hauler prices follow the Ferrite supply |
| Crystal rush | 12 | Plus hidden Lumite to survey, dig and sell |

## Keys

| Player | Move | Fire | Second |
|---|---|---|---|
| 1 | `W A S D` (alone: arrows too) | `Space` (alone: `Return` too) | `E` |
| 2 | arrows | `Return` | `.` |
| 3 | `T F G H` | `Y` | `U` |
| 4 | `I J K L` | `O` | `P` |

`Second` surveys a plot or puts it up for auction, and sits out a market.
`Esc` pauses and stops the clock, `M` switches the music, `Ctrl-Cmd-F` is full
screen. Buttons can be clicked too. Two people trading with each other can both
hold Fire for a private deal. The game saves itself at the start of each round.

## How it is made

- `Sources/GameCore` – the rules, the computer players, the story. No graphics,
  fully deterministic, fully tested.
- `Sources/Forge` – the workshop. `Clay` sculpts models from smooth solids and
  turns them into meshes; `Synth`, `Score` and `Effects` are the instruments,
  the music and the sounds. Always compiled with optimisation.
- `Sources/OutpostVelia`
  - `Stage` – aliens, critters, props, light, and the three sets: the world, the
    trading floor and space
  - `Play` – `Game` directs everything, `Controls` is the keyboard, `Window`
    puts it on screen
  - `HUD` – the flat part, laid out for 1440 × 900 and scaled to the window
  - `Audio` – the jukebox
- `Tests/GameCoreTests` – rules and whole games

### Tools

```sh
swift test
swift run OutpostVelia --simulate 90 --seed 500   # games between computers
swift run OutpostVelia --smoke                    # real window, real keys, frame rate
swift run OutpostVelia --rehearse DIR 2 standard  # a robot plays a whole game and takes pictures
swift run OutpostVelia --shots DIR                # the models and sets, one by one
```

`--rehearse` takes the number of people (1–4) and `beginner`, `standard` or
`tournament`; add `--seed N` for another map and `--blind` to skip the pictures.

### Balance

In 150 games per mode between computer players no colony collapsed, and the
median colony score was 23,370 (First steps), 39,824 (Full year) and 43,784
(Crystal rush).
