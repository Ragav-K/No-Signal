# Status

Where No Signal actually stands. Updated 23 August 2026.

Two lists: what is finished and verified, and what is not. A thing only moves to
the first list when something proves it — a test, or a run on real hardware.

> **A note on how this file drifts.** The previous version of this file, written
> 22 August, said nineteen games. Between then and now, sixteen more were added
> directly to the project — outside any conversation this file's author was part
> of. That is the real risk of a shared folder with no git history: this document
> can be confidently wrong about the size of the app within a day of being written.
> Treat every number below as "true when last checked," and check the actual file
> count before trusting it for anything that matters.

---

## Done

### The architecture

Five rules, held since day one, now holding across 35 games instead of the
original handful.

| | Rule | How it is enforced |
|---|---|---|
| 1 | Game logic is pure Dart | `test/core/purity_test.dart` fails the build if anything in `lib/core/` imports Flutter |
| 2 | The radio sits behind an interface | `Transport` has two implementations; the whole networked stack is tested on the laptop through `LoopbackTransport` |
| 3 | Players only see what they may | Networked tests count cards and integers in the **raw wire bytes**, not in decoded objects |
| 4 | The host is a player | Host moves go through the same `submit` a remote packet lands in |
| 5 | Games are plug-in modules | A game is a folder plus one line in `main.dart` |

`lib/core/` has changed twice since the first day: once to add `authorityOf`,
once (23 August) to have `GameModule` carry a `color` for the home screen.

### Games — 35

All playable on one phone passed round the circle. Grouped by the Sticker
theme's four hues, which is now also how the home screen groups them:

**Cards** (orange) — UNO, Rummy, Blackjack, Crazy Eights, Go Fish, Higher or Lower
**Board and classic** (blue / gold) — Ludo, Snakes and Ladders, Tambola, Carrom, Checkers, Connect Four, Dots and Boxes, Tic-Tac-Toe, Battleship, Yahtzee
**Secrets** (pink) — Imposter, Spyfall, Werewolf, Who Am I?, Two Truths and a Lie
**Talking** (teal) — Bomb Pass, Charades, Story Chain, Truth or Dare, Never Have I Ever, 20 Questions, Categories, Wavelength, Pictionary, Most Likely To, Would You Rather, Scattergories, Bluff Trivia, Taboo

Ceilings where there is one: UNO 8, Rummy 6, Ludo 4, Carrom 4, Snakes 6, Tambola 12.

**Six work across phones** over Bluetooth and Wi-Fi Direct: Imposter, UNO, Rummy,
Ludo, Snakes and Ladders, Tambola. The other 29 have not been extended to
multiplayer — this gap grew, not shrank, as games were added.

### Things worth knowing about specific games

**Rummy** carries some of the hardest code in the app — `rummy_melds.dart` does
an exact bitmask search over every 3–5 card meld to find the best deadwood,
memoised, gated on two runs including one pure.

**Ludo and Snakes** derive dice from the round seed plus a counter held in state.
`RollDice` and `Throw` carry **no number**. The engine stays a pure function and a
client cannot forge a six.

**UNO** recycles the discard pile with a seeded shuffle derived the same way, so a
reshuffle mid-round is replayable and unforgeable.

**Tambola** checks claims against what was actually **called**, never against what
a player has ticked. A hopeful tap cannot win a line.

**Carrom is the deliberate exception.** It is a real 2D physics simulation —
friction, elastic collisions, pockets — living entirely inside its widget. A
striker flick has no honest discrete `GameMove`, so rather than lie about
determinism or push a physics engine through `GameEngine` for every other game to
carry, the trade-off is contained in one file. It is single-phone only and always
will be. This is documented at the top of `carrom_screen.dart`.

### Content

Ten categories, three difficulty tiers, Tamil Nadu first, in plain English.

- **Things** — animal, place, object, job, food, person (roles, not names)
- **Names** — cinema, sport, leader. 165 real people, all household names
- **Films** — Tamil-heavy, *Jailer* at the easy end, *Aaranya Kaandam* at the hard

Difficulty means how hard something is to narrow down with yes/no questions. In
Imposter it means something different: how *close* the decoy is. Hard deals
near-synonyms — *Idli* against *Idiyappam*, Vijay against Ajith.

`test/content/picker_matches_bank_test.dart` enforces that the picker, the word
bank and the decoy pairs all agree. Forgetting one of the three is otherwise silent.

### Networking

Google Nearby Connections, `P2P_STAR`. A four-letter room code read aloud.
Discovery takes ten to twenty seconds.

- Protocol version is checked on join and mismatches are refused **by name**
- A client asked to play a game it does not have says so by name, not a blank screen
- `MoveAuthority` is on the engine contract — `AuthoredBy` / `HostOnly` /
  `AnyPlayer` — so a new networked game cannot forget to check who sent a move
- The lobby is driven by `kNetworkedGames`, not a hand-written button per game

### The interface — Sticker, Apricot

Shipped 23 August, replacing a Material 3 dark theme. Chosen after two full
rounds of mockups — twelve directions, then sixteen palettes, then two carried
through every screen — because "premium" for a party game on an Android phone in
India turned out to mean depth and colour, not restraint. See the design
reasoning in `lib/theme.dart`'s doc comment; the mockups themselves are three
External artifacts, not stored in the repo.

- **Ground** `#FFD1A8`, **ink** `#4A2410` — every outline, shadow and text
- Three primitives, nowhere else: a 3px outline, a 4px hard shadow at
  **zero blur**, a 16px corner. `AppTheme.stickerBox()` is the one place that
  geometry is defined
- **Bungee** for the wordmark and big numbers only, bundled as an asset font —
  not fetched via `google_fonts` at runtime, because "no internet" is a project
  rule that includes not phoning home for a typeface. **Fredoka** for everything
  else
- `GameModule.color` — one of four named hues (`hueCards`, `hueBoard`,
  `hueSecrets`, `hueTalking`) assigned per game in its own module file. The home
  screen groups by hue and colour-codes automatically; a new game picks a hue
  and needs no other file touched
- Home screen reworked to a two-column tile grid, ready games before locked ones

**Not yet done to match:** every other screen in the app (lobby, reveal, the 35
game boards themselves, scoreboard) is still the old Material look. Only
`home_screen.dart` and the app-wide `ThemeData` have moved. This is the single
biggest visual inconsistency in the app right now — the home screen looks like a
different product from everything one tap deeper.

### Dice roll animation

Added 23 August. `lib/shell/widgets/rolling_die.dart` is one shared widget used
by the three games with a real die — Ludo, Snakes and Ladders, Yahtzee — replacing
three separate copies of the same pip-grid code that used to snap straight to the
result.

- Tumbles through random faces for ~500ms, settles on the true value for the
  final fifth of the animation, with a small scale-and-wobble rather than a flat
  swap
- The face shown mid-roll is invented purely for show. `value` is always the
  true engine-decided result; the widget never gets to pick a number, only to
  stall briefly before showing the one it was given
- Respects `MediaQuery.disableAnimations` — reduced motion skips straight to
  the answer
- Each call site supplies its own `rollSignature` — something guaranteed to
  change on every real roll, since comparing the *value* alone would miss
  "rolled a four twice in a row," which is completely ordinary. Ludo's
  `pendingRoll` already passes through `null` between every roll, so it doubles
  as its own signal; Snakes has no roll counter on its view, so the call site
  keys off `(mover, roll, from, to)` instead; Yahtzee gives each of its five
  dice a `held-i` signature that never changes while held, so a kept die never
  spins even if a reroll would have landed it on the same face by chance

`test/shell/rolling_die_test.dart` covers the contract that actually matters:
it always lands on the true value, same signature never re-triggers, same face
rolled twice still tumbles, and reduced motion is honoured.

**Not yet done:** Ludo and Yahtzee's dice were already visible controls, so this
was a drop-in. Snakes had **no die on screen at all** before this — the throw was
narrated in text only ("Arun threw a 4"). A die now sits above that text, but
it's still Material-styled, not Sticker — same gap as the rest of the game
screens.

### Shipping

- Adaptive launcher icon as vector XML, with `<monochrome>`
- App label "No Signal"
- Release signing reads `android/key.properties` if present, falls back to the debug key
- Release APK rebuilt 23 August against the Sticker theme and confirmed to compile

### Tests

**1262 passing** as of 23 August (up from 817 two days earlier, tracking the new
games plus the dice animation's own tests). `flutter analyze` clean except four
`avoid_print` notes in `tool_dbg.dart` — see Real gaps below.

The tests that earned their keep:

- Ludo board geometry caught `kRingSteps` being 52 when it must be 51 — with 52,
  every colour sails one square past its own turning
- The Tambola leak test counts **every integer** in the payload against an allowed
  set, after a substring search wrongly matched `7` inside `37` and `70`
- The duplicate check caught *Vikram* being both a film and an actor; the actor is
  now *Chiyaan Vikram*
- Six Rummy meld expectations I wrote were wrong and the code was right every time

---

## Not done

### Blocking — needs hardware

**Bluetooth has never run on real hardware.** Not once. Every networked test is
loopback in one process. Six games depend on this and none has moved a byte over a
real radio.

Needs a second Android phone in the room. Cannot be done from here.

**The launcher icon has never been rendered on a screen**, and neither has the new
Sticker theme. The APK built 23 August has not yet been installed and looked at.

### Real gaps

**Carrom still has no tests.** Zero, unchanged from two days ago, and it remains
the game with the most novel code in the project — a physics loop nothing
exercises automatically.

**Only the home screen wears the new theme.** Every game board, the lobby, the
reveal screen and the scoreboard are still Material 3 defaults. Tapping from the
new home screen into any game right now will feel like switching apps.

**`tool_dbg.dart` sits at the project root**, not under `test/` or `tool/` where
it would be unremarkable. It is a harmless scratch script someone used to debug
Checkers' jump logic by hand, left behind. It ships with nothing since it has no
`main()` the app calls, but a stray file with `print()` statements at the root of
a 35-game project is worth deleting or moving to `tool/` the next time someone is
in there.

**The README is stale in a new way.** It said eighteen games when there were
nineteen; now there are thirty-five, none of the sixteen newest are mentioned, and
the "how it looks" section (if it has one) predates Sticker entirely.

**This is not a git repository.** One copy, in a OneDrive folder, no history —
and the 35-vs-19 surprise above is exactly the failure mode that costs. `git init`
plus a `.gitignore` covering `build/`, `.dart_tool/`, `android/.gradle/`,
`android/local.properties`, `key.properties` and `*.jks` is about a minute of
work and is still the single most valuable thing on this list.

**No release keystore exists.** Builds fall back to the debug key. Fine for
handing an APK to a friend, not fine for anything else. Generating one involves
passwords that must be the owner's, so it has not been done.

### Smaller

- **Bomb Pass has no audio.** It has haptics — a constant 600ms tick, deliberately
  not accelerating, because an accelerating tick would leak the hidden fuse. Sound
  needs a package plus a bundled asset, which is an APK-size decision.
- **Networked Pictionary** would need strokes as their own wire message type.
  Currently single-phone only.
- **The pre-Android-12 location permission branch is untested.** Old Bluetooth
  scanning required location permission; the code handles it and nothing has
  exercised it.

### Open questions about content

Nobody has played enough rounds to answer these:

- Are the hard food pairs unfair? *Idli* against *Idiyappam* may be impossible.
- Are the hard Tamil films too obscure for the group actually playing?
- Are the Spyfall roles too Chennai-specific?
- The easy tier of `sport` is half current players. It will go stale.

---

## If you only do four things

1. `git init`. The 35-vs-19 surprise is the exact cost of not having done this already.
2. Install the 23 August APK and actually look at the Sticker home screen on a phone.
3. Extend Sticker to at least one full game (Imposter's reveal is the highest-impact single screen) so the app stops looking like two products stitched together.
4. Borrow a second phone and test Bluetooth. Six games are unproven, and 29 more have no networked path at all.
