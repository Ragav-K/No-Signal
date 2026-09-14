# No Signal

Party games for a room with no internet.

Eighteen games. No accounts, no servers, no data leaving the phone, nothing to
sign up for. Play them by passing one phone around the circle, or — for six of
them — with a phone each over Bluetooth and Wi-Fi Direct.

Built for evenings where the Wi-Fi has given up.

## The games

By how many of you there are. The home screen greys out anything you are short
a player for and says how many more you need.

**Two or more**

| | |
|---|---|
| UNO | Match the colour or the number. Last card, say it. |
| Rummy | Thirteen cards, two runs, one of them clean. |
| Ludo | Four tokens each. Six to come out, exact count to get home. |
| Snakes and Ladders | Throw, climb, slide. Land on a hundred exactly. |
| Tambola | A ticket each. Early five, the lines, then the full house. |
| Categories | A letter, a list, and no time. |
| Charades | Tilt the phone down for right, up to pass. |
| Truth or Dare | Sitting in a circle, under a minute, nothing damaging. |
| Who Am I? | The name on your forehead that only you cannot see. |

**Three or more**

| | |
|---|---|
| Bomb Pass | Name one and pass it on. The fuse is hidden, and it ticks. |
| Never Have I Ever | Ten fingers and no shame. |
| Pictionary | Draw it. Badly. |
| Story Chain | One line each until it falls apart. |
| 20 Questions | Yes or no, twenty times. |
| Wavelength | Mess food to home food — where exactly? |

**Four or more**

| | |
|---|---|
| Imposter | Everyone gets a word. One of you got a different one. |
| Spyfall | Everyone knows the place. The spy is working it out. |

**Seven or more**

| | |
|---|---|
| Werewolf | The village sleeps. |

Ceilings, where there is one: UNO 8, Rummy 6, Ludo 4, Snakes 6, Tambola 12.

**With a phone each**

Imposter, UNO, Rummy, Ludo, Snakes and Ladders and Tambola. Everything else is
better passed around.

## The content

Tamil Nadu first, in plain English. Ten categories, three difficulty tiers:

**Things** — animal, place, object, job, food, person (roles: *hostel
roommate*, *back bencher*, *nosy relative*).

**Names** — cinema, sport, leader. Real people, all of them household names:
Rajinikanth and Ilaiyaraaja and Vetrimaaran; Dhoni and Ashwin and Viswanathan
Anand; Kalam and Kamaraj and Periyar.

**Films** — *Jailer* and *Leo* at the easy end, *Aaranya Kaandam* and *Mouna
Ragam* at the hard.

Difficulty means how hard something is to narrow down with yes/no questions,
not how obscure it is. In Imposter it means something different again: how
*close* the decoy word is. Hard deals near-synonyms the imposter can hide
behind — *Idli* against *Idiyappam*, Vijay against Ajith.

A warning for whoever edits the bank next: the easy tier of `sport` is half
current players, and current is a moving target.

## Getting it onto a phone

Everything is sideloaded. There is no Play Store listing and there does not
need to be.

**Build it**

```bash
flutter build apk --release --split-per-abi
```

Three APKs land in `build/app/outputs/flutter-apk/`. For any phone made in the
last several years, the one you want is:

```
app-arm64-v8a-release.apk
```

`app-armeabi-v7a-release.apk` is for older 32-bit phones. `flutter build apk
--release` on its own makes a single 51MB file that works on all of them,
which is worth it only if you cannot be bothered to ask which phone it is for.

**Put it on your own phone**

```bash
adb install -r build/app/outputs/flutter-apk/app-arm64-v8a-release.apk
```

**Put it on a friend's phone**

Send them the APK — Bluetooth, a cable, a shared folder, a pen drive. It is
18MB and needs no internet at either end, which is rather the point. On their
phone: open the file, allow *install unknown apps* for whatever app they
opened it from, install.

Both phones want the same build. If the wire format has changed between them,
the host refuses the join and says which version each side is on. If it has
not — say one phone simply has a newer game — they connect fine, and a client
asked to play something it does not have says so by name instead of showing a
blank screen.

## Playing across phones

One person hosts and reads out a four-letter room code. Everybody else types
it in. Discovery takes ten to twenty seconds and the phones want to be within
a few metres of each other.

The host is also a player — dealt in like everybody else, with a screen that
shows only what their own seat is allowed to see.

Android asks for Bluetooth and nearby-device permissions the first time. On
Android 11 and below it also asks for location, because that is how the old
Bluetooth scanning permissions worked. The app does not read your location and
says so in the manifest.

## Signing a release

Builds fall back to the debug key, which is fine for passing an APK around and
not fine for anything else. To sign properly, create your own keystore and put
`android/key.properties` beside the Gradle files:

```properties
storeFile=C:/path/to/your/upload-keystore.jks
storePassword=...
keyAlias=upload
keyPassword=...
```

Gradle picks it up automatically. `key.properties` and `*.jks` are in
`.gitignore` — keep them there.

## How it is built

Five rules, held to throughout:

1. **Game logic is pure Dart.** Every game is an engine with
   `applyMove(state, move) → newState`. No widgets, no storage, no idea
   whether a move arrived from a tap or a Bluetooth packet.
   `test/core/purity_test.dart` fails the build if anything in `lib/core/`
   imports Flutter.
2. **The radio sits behind an interface.** `Transport` has `connect`, `send`,
   `onMessage`. Google Nearby is one implementation; an in-process loopback is
   another, which is why the whole networked stack is tested on a laptop with
   no phones attached.
3. **Players only get what they are allowed to see.** The engine builds a
   filtered view per player. Nobody is ever sent the deck, or somebody else's
   hand, or a tambola ticket that is not theirs — the networked tests count
   the cards in the raw bytes to prove it.
4. **The host is a player.** Their moves go through the same `submit` call a
   remote packet lands in. There is no host-only path to drift.
5. **Games are plug-in modules.** Adding one is a folder plus one line in the
   registry. The eighteenth game touched none of the first seventeen.

Dice deserve a note of their own. A roll cannot be a number the client sends,
or the first thing anybody does is roll sixes forever; and it cannot come from
a fresh `Random()` inside the engine, or the engine is no longer a function.
So it is derived from the round's seed and a counter held in state, and
neither ever crosses the wire.

`lib/core/` — the three files those rules live in — has changed once since the
first day, to add `authorityOf`.

```
lib/
  core/      the engine contract. pure Dart, no Flutter.
  shell/     registry, controller, shared widgets
  content/   words, names, prompts, places
  games/     one folder each
  net/       transport, protocol, roster, sessions
  session/   the roster and the scoreboard
test/        817 tests
```

## Running the tests

```bash
flutter test
```
