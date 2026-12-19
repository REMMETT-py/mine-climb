# MINE CLIMB: music plan

**Status: route A, under way (D-086).** Ruben did not pick a route, and no placeholder music may ship, so the recommended route A is used: every piece composed in code and synthesized by `tools/audio/make_music.py` (no samples yet). Built: one seamless loop for each of levels 1 to 9, blended by height, with the son's motif in each. Still to come: levels 10 to 12, the second and third piece per level, the adaptive stems, the opening, the fall, the Rim finale and the credits. Any piece can still be replaced by a composer's file of the same name.

## 1. What the score has to do (from the brief, section 8)

- **Every biome has its own musical identity**: instruments, key, tempo, mood. At least 3 distinct pieces per biome plus adaptive layers, so hours in one place never feel looped. That is 54 or more pieces, plus the opening, the fall, the Rim finale and the credits.
- **Biomes blend musically** through the same height-driven system as the visuals: stems cross-fade, never cut.
- **Adaptive layers** in every piece: calm exploration, tension for risky stretches, a short stinger for clean achievements, a big swell at checkpoints, a hush after a big fall. Silence is used on purpose.
- **Night mixes** (sparser, quieter, more reverb), and a weather layer that ducks the music slightly.
- **The son's theme**: a four-note motif that appears in every biome in that biome's instruments and resolves fully only at the Rim.

## 2. The decision: how the music gets made

I cannot record or hire musicians. These are the real options.

### Option A (recommended): composed in code, performed by free sampled instruments

I write every piece as a score in data (notes, dynamics, timing), and a renderer in the repository turns it into audio: real recorded instrument samples where a real instrument matters (piano, upright piano, harp, marimba, strings, flute, choir pads), and synthesis where synthesis is the right sound anyway (drones, glass, bells, pads, hums, wind). Rendered offline into stems that the game layers and cross-fades.

- **Sample sources:** only libraries that are public domain (CC0) or allow free commercial use with credit, each recorded in `docs/CREDITS.md`. First candidates: VSCO 2 Community Edition (orchestral, CC0) and other CC0 sets, each licence checked before use.
- **What it will sound like, honestly:** a good independent ambient soundtrack. Strongest at exactly what this game mostly needs: drones, pads, sparse piano, bells, plucks, marimba, glass, slow textures. Convincing for gentle strings, harp and choir pads behind reverb.
- **Where it is weakest:** exposed, expressive solo lines (a solo cello "singing", a lead vocal) will sound a little stiff next to a human player. I will write around that: no exposed solos, phrasing kept simple, long reverbs, and the son's theme given to piano and bells, which sample well.
- **Why I recommend it:** the son's theme can be woven into all 18 identities exactly; every stem lines up for adaptive layering and biome cross-fades because I control every note; night mixes and stingers are re-renders, not new recordings; everything is original and licence-clean; it costs nothing; and you can ask for changes ("slower", "sadder", "less piano") and get a new version the same day.
- **Cost:** none. **Risk:** quality ceiling as described.

### Option B: existing free or licensed tracks

Search CC0 and royalty-free libraries for tracks that match each biome.

- **Good:** real performances, sometimes excellent.
- **Bad:** 54+ tracks from many authors will not sound like one score. The son's theme cannot be inside music someone else already wrote. Adaptive layers and stem cross-fades are mostly impossible, because we would only have finished mixes. Other games can use the same tracks. Licences need checking one by one.
- **Cost:** free to a few hundred euros. **Risk:** inconsistent, and the brief's adaptive and motif requirements would not be met.

### Option C: a composer, or a music tool you choose

- **A human composer** gives the best result and a real collaborator. Realistic cost for 54+ adaptive pieces with stems: several thousand euros at least, and weeks to months. You would need to find, brief and pay them; I can write the brief and the cue list.
- **An AI music generator you subscribe to** can sound impressive per track, but: stems are limited, the son's theme will not come out the same twice, pieces will not line up for layering, and the rights position on generated music is still unsettled in the EU. I would not build the whole score on it.
- **Cost:** from a monthly subscription to thousands. **Risk:** time, money, and for tools, consistency and rights.

### My recommendation

**Option A for the whole score**, so that nothing is ever a placeholder and the motif and adaptive design are right. If you later want to raise the ceiling, the best-value upgrade is to commission a human composer for only the four special cues (opening, fall, Rim finale, credits) using my versions as the brief. The game is built so those four files can be swapped without touching anything else.

**What I need from you:** reply A, B or C. Before you decide I will send a short sound sample of the son's theme made the Option A way, so you are judging with your ears, not my description.

## 3. The son's theme

Four notes: **sol, mi, la, sol**. The shape of a child's sing-song call, which is the point: it is Lou's.

- In D (the key of the first and last biome): **A, F♯, B, A**.
- It always ends on the fifth, so it always sounds like a question.
- **At the Rim, and only there, the last note rises to the tonic: A, F♯, B, D.** The question is answered. The player has heard the unresolved version for fifteen hours; they will feel the answer even if they never noticed the theme.
- **Opening:** fragile, single piano notes, far away. **Checkpoints:** the swell is built on it, in the biome's key and instruments. **The Whiteout:** fragments, three notes at a time, under the storm. **The Rim:** whole, resolved, every biome's instrument joining in the order you climbed through them.

## 4. Musical identity per biome

Keys are chosen so that neighbours share notes, which lets stems cross-fade through the blend zones without clashing. Tempos are starting points.

| # | Biome | Identity (from the brief) | Key and mode | Tempo | Lou theme played by |
|---|---|---|---|---|---|
| 1 | The Hearth | Low drones, slow sub-pulses, distant metallic resonance, a fragile piano fragment | D minor over a D drone | free, about 50 | Far-away piano |
| 2 | Cinder Terraces | Dry soft percussion like falling ash, glass pads, sparse plucks | D dorian | 60 | Muted pluck |
| 3 | Basalt Colonnades | Geometric marimba and pizzicato, steady and ordered | A minor | 96 | Marimba |
| 4 | Mossbed Hollows | Warm cello and soft woodwinds, breathing pads | F major | 66 | Clarinet over cello |
| 5 | Fungal Gardens | Playful glassy bells, kalimba, whole-tone colour | F lydian with whole-tone turns | 84 | Kalimba |
| 6 | Drip Caverns | Sparse piano drops whose tempo follows the drips, deep reverb | C major, added ninths | follows the drips, about 54 | Single piano drops |
| 7 | Flooded Galleries | Muffled choir, slow harp arpeggios, very long reverb | A minor | 48 | Harp harmonics |
| 8 | Crystal Geodes | Glass harmonica and crystalline harmonics, resonant | E lydian | 72 | Glass harmonica |
| 9 | The Old Workings | Weary strings, detuned upright piano, tape hiss for the 1974 layer | E minor | 60 | Detuned upright piano |
| 10 | Rust Engines | Metallic percussion, mechanical groove, industrial loops | B minor | 104, locked to the machines | Struck pipe and bell |
| 11 | The Quiet Dark | Near silence, sub tones, echoing pings, one voice-like pad | B, no mode: a single held tone | free | One voice-like pad, once |
| 12 | Wind Chimneys | Airy flutes, wind chimes, rising lines | E minor pentatonic into G major | 76 | Flute |
| 13 | Magnetite Veins | Electric hum, modulated synths, taut tension | G minor | 90 | Bowed synth |
| 14 | Pale Hollows | Dry, brittle, high strings, lots of space | B♭ lydian | 56 | High string harmonics |
| 15 | First Frost | Cold glassy piano, slow strings, breath-like textures | D major, sparse | 60 | Glassy piano |
| 16 | Glacier Veins | Vast choir-like pads, ice resonance, grandeur | A major over F♯ minor | 52 | Choir pad |
| 17 | Fracture Fields | Driving rhythm, cracking percussion, dissonant tension | F♯ minor | 120 | Low brass-like pad, broken up |
| 18 | The Whiteout | Wind-dominated, the theme fragmented under the storm, building to its resolution at the Rim | D minor, turning to D major at the Rim | free, then 60 | Everything |

The score begins and ends in D: the Hearth's D minor returns as D major at the Rim.

## 5. Pieces and layers

Each biome gets **three pieces** (working names A "arrival", B "depth", C "heights", used in the lower, middle and upper thirds, cross-fading by height) and each piece is delivered as stems:

| Stem | When it plays |
|---|---|
| `bed` | Always: the calm exploration layer |
| `tension` | Fades in on risky stretches (segments marked exam, big drops, set pieces that call for it) |
| `night` | Replaces part of the bed at night: sparser, quieter, longer reverb |
| `stinger` | Short one-shots for a clean landing, a hook, a shortcut. Several per biome, so they do not repeat |
| `swell` | The checkpoint chord, built on the son's theme in the biome's key |
| `hush` | After a big fall: the bed drops to almost nothing and returns slowly |

Special cues: **opening** (about 8 minutes, through-composed to the beat sheet), **the fall** (30 to 60 seconds: rising wind, heartbeat, then silence), **the Rim finale**, **credits**.

Rough total with Option A: about 54 pieces of 3 to 5 minutes, written to loop without an audible seam, plus cues: roughly three to four hours of music before layering.

## 6. How it works in the game

- Music is driven by the same world-height blend value as the visuals. In a blend zone both neighbours' stems play, weighted by height.
- All stems in a biome share tempo and bar length, so layers can enter and leave on a bar line.
- Audio buses: master, music, SFX, ambience, UI, each with its own slider, plus "night mix" and "calm mode" (calm mode disables the tension layer and stingers).
- Weather adds its own ambience layer and ducks the music by a few decibels. Underwater applies a low-pass filter to music and SFX.
- The Rust Engines' machines and the Drip Caverns' drips are timed to the music's clock (the machines keep the beat; the piano follows the drips), so gameplay timing and music agree. This never affects determinism: gameplay objects run on the simulation clock, and the music follows it.

## 7. Sound effects and ambience (summary; detail arrives with each biome)

Each biome has its own SFX and ambience set (listed per biome in `docs/BIOMES.md`). Shared families: material-specific footsteps and landings, pickaxe strikes by surface, chain tension and creak, hook stick, breath and cloth, mineral chimes, lamp creak, checkpoint swell, recall whoosh, landing impacts scaled to fall distance. Made procedurally where possible, otherwise from CC0 recordings credited in `docs/CREDITS.md`.

## 8. Production order

1. Phase 1: a short Lou theme sample for the decision above. Core movement SFX.
2. Phase 3: the opening score and the fall.
3. Phase 4: full scores for biomes 1 to 3, the blend system for music, the checkpoint swell.
4. Phases 5 to 9: the remaining biomes with their batches.
5. Phase 10: the Rim finale, credits, a full mix pass at consistent loudness.
