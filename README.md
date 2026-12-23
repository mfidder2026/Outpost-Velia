# Outpost Velia

<img src="docs/screenshots/title.jpg" alt="The title screen: the town of Haven, with the colony ship behind it">

A retro science fiction colony game for the Mac, in 3D, for one to four people
on one keyboard. Claim land, put robot haulers to work, and then walk onto the
trading floor, where **the place you stand is the price you pay**.

It is in the spirit of the great trade-and-build games of the early eighties.
**Clean room:** only the kind of rules is inspired by them. Every name, text,
model, texture, tune and sound is made by the code in this repository; the game
does not use a single asset file.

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

| | |
|---|---|
| <img src="docs/screenshots/story.jpg" alt="PIP greets the four settlers on the square"> | <img src="docs/screenshots/film.jpg" alt="The settlers hum along around the fountain at dusk"> |
| PIP opens every round | A film between two rounds |

## The settlers

<img src="docs/screenshots/settler.jpg" alt="Choosing a settler: Madame Oolu, a robed cephalopod">

| Settler | Species | Talent |
|---|---|---|
| Bramble | Hummock, a mossy stone giant | $300 extra and 20% more time |
| Nocti | Lumoth, a night pilot in a flight coat | Walks 25% faster, never slowed by terrain |
| Krag | Crustok, a pit boss with a miner's lamp | First two Ferrite haulers dig 1 extra |
| Madame Oolu | Octari, a robed cephalopod | Half price for hauler equipment |
| Rivet | Tincan, a robot that won its own freedom | Needs 1 less Grain every round |
| Vesper | Petalin, a botanist and a walking orchid | First two Grain haulers grow 1 extra |
| Gill | Axolu, an engineer in a pressure suit | First two Voltite haulers make 1 extra |
| Professor Lank | Stiltling, a three-eyed scholar | Double pay for catching the Umber |

## A round

| | |
|---|---|
| <img src="docs/screenshots/build.jpg" alt="Buying a Grain hauler in the shops of Haven"> | <img src="docs/screenshots/production.jpg" alt="The map in production, with the yield above every plot"> |
| Build: buy a hauler and lead it to your land | Production: every plot shows what it made |

| | |
|---|---|
| <img src="docs/screenshots/land-auction.jpg" alt="Settlers walk up the floor to bid on a plot"> | <img src="docs/screenshots/market.jpg" alt="Buyers and sellers walk towards each other on the trading floor"> |
| Land auction: walk further to bid more | Market: meet somebody and the goods change hands |

1. **Land.** A frame hops over the map. Press Fire on the plot you
   want. Rivers are best for Grain, mountains for Ferrite, plains for Voltite.
   Then a free plot is often auctioned to the highest bidder: always in the
   longer games, most rounds in the short one. A higher bid in the last four
   seconds buys everybody four more, so nobody wins by waiting for the bell.
2. **Build.** Walk into a shop to buy a hauler, lead it to one of your plots
   and put it to work. Let go of it on any other land and it runs off, money and
   all. Finish at the Saloon: the earlier, the better it pays.
   Time left? **Survey** any plot, yours or not, to see whether there is Lumite
   in the ground. It takes 4 seconds, and everybody hears the result.
   Catch the Umber, a shy hill beast, if you see it. Eating too little Grain costs you time.
3. **Production.** Good by good, the units pile up on every plot and you see who
   made what, what was used, spoiled or stolen, and what is left. Every hauler
   except the Voltite ones needs 1 Voltite to run. Neighbouring plots with the
   same crop yield extra. And then there is the rest of the planet, see below.
4. **Market.** One good at a time. Buyers come in from the left, sellers from
   the right. Walk right to offer more, walk left to ask less. Meet, and goods
   change hands for as long as you stand together. The Depot has a window at
   each end: PIP buys cheap on the left, Sheldon sells dear on the right, until
   the shelf is empty. A tag over every settler says how much they sell or need.
   Whoever has nothing left to sell is in nobody's way: buyers walk past.
5. **Ledger.** Score is cash, $500 per plot, haulers and goods in stock. The
   last settler builds first next round.

Everybody also gets a small **contract** each round; keep a streak going and
the reward grows. After the last round everybody boards the ship home, and the
best results go on the list of **high scores**, eight for every kind of game, with
your own name. Short films between the rounds tell the story; `Space` skips them.

| Game | Rounds | What is different |
|---|---|---|
| Short charter | 6 | Cheap haulers, more time, a land auction in most rounds |
| Full year | 12 | Land auctions, hauler prices follow the Ferrite supply |
| Lumite rush | 12 | As Full year, with more Lumite, better prices and raiders who want it |

### When things happen

<img src="docs/screenshots/raiders.jpg" alt="The Magpie Fleet hovers over Haven and empties the shops">

In about half of the rounds, but never in the first or the last one, something
happens to everybody, and you see it happen on the map:

| Event | What it does |
|---|---|
| Velia Turns Over | An earthquake: mines yield half |
| Glasswings | A swarm of locusts eats some of the leader's Grain |
| Double Sunrise | Every Voltite collector makes 1 extra |
| Amber Rain | Farms grow 1 extra, collectors make half |
| Incoming | A meteor leaves a crater, the richest Ferrite and Lumite ground there is. Free land goes to auction first; a hauler under it is lost |
| Hauler on the Loose | A hauler of a settler in the middle walks off |
| Fire at the Depot | The Depot has nothing to sell |
| The Magpie Fleet | Raiders empty every shop and prices shoot up. In Lumite rush they take everybody's Lumite too |
| The Slow Convoy | Three old freighters fill the shops, prices drop |
| Strays | The last settler with an empty plot gets a free hauler |

| | |
|---|---|
| <img src="docs/screenshots/fire.jpg" alt="The shops of Haven are on fire"> | <img src="docs/screenshots/meteor.jpg" alt="A fresh meteor crater between the plots"> |
| Fire at the Depot | Incoming: a crater full of ore |

## Keys

| Player | Move | Fire | Second |
|---|---|---|---|
| 1 | `W A S D` (alone: arrows too) | `Space` (alone: `Return` too) | `E` |
| 2 | arrows | `Return` | `.` |
| 3 | `T F G H` | `Y` | `U` |
| 4 | `I J K L` | `O` | `P` |

`Second` surveys a plot or puts it up for auction, and sits out a market.
During production `Fire` speeds things up. `Esc` pauses and stops the clock, `M`
switches the music, `Ctrl-Cmd-F` is full screen. Buttons can be clicked too. Two
people trading with each other can both hold Fire for a private deal. The game
saves itself at the start of each round.

## How it is made

- `Sources/GameCore` – the rules, the computer players, the story. No graphics,
  fully deterministic, fully tested.
- `Sources/Forge` – the workshop. `Clay` sculpts models from smooth solids and
  turns them into meshes; `Synth`, `Score` and `Effects` are the instruments,
  the music and the sounds. Always compiled with optimisation.
- `Sources/OutpostVelia`
  - `Stage` – aliens, critters, props, light, sky, smoke and fire, and the three
    sets: the world, the trading floor and space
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
swift run OutpostVelia --show raiderShip          # watch one disaster in the window
swift run OutpostVelia --disasters DIR standard   # every disaster, as it unfolds
swift run OutpostVelia --films DIR                # the films between the rounds
swift run OutpostVelia --shots DIR                # the models and sets, one by one
```

`--rehearse` takes the number of people (1–4) and `beginner`, `standard` or
`tournament`; add `--seed N` for another map and `--blind` to skip the pictures.

### Balance

In 150 games per mode between computer players (`--simulate 450 --seed 900`) no
colony collapsed, and the median colony score was 23,649 (Short charter), 55,596
(Full year) and 65,183 (Lumite rush).
