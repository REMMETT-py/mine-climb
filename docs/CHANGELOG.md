# Changelog

What exists, newest first. Written for a reader who was not here.

## Phase 0: setup and plan (16 Dec 2026), build 0.0.1 "build check"

**You can run:** a single-screen "build check" for Windows (also Mac and Linux, untested on real machines). It shows the title, a cave drawn in code, a hook ring, and a lamp light that follows the mouse, in English or French. It proves the whole chain from code to a file on your PC, and that your PC handles the lighting. It is not the game.

**Set up**
- The `mine-climb` repository, with the brief split into a short rulebook (`CLAUDE.md`) and the unchanged full text (`docs/DESIGN-BIBLE.md`).
- A Godot 4.7.2 project (`game/`) with English and French text, the world scale (1 m = 80 px), and 8 automated tests.
- Build scripts that produce a single-file Windows `.exe` plus Mac and Linux builds, and GitHub workflows that run every check on every change and publish a download when a version is tagged.
- A way for me to take real screenshots of the game in the cloud and look at them.

**Planned (all in `docs/`)**
- The world: 4,050 m, 18 biomes, 15.75 hours expected before falls, 1,073 obstacles, budgets for how much a fall may cost everywhere (`GDD.md`, `BIOMES.md`).
- The curriculum: 83 skills and mechanics, each taught safely, then tested, twisted and examined, and brought back later (`CURRICULUM.md`).
- All 306 segments of the climb, each with one idea, including 56 one-off set pieces: the 30 from the brief and 26 new ones (`SEGMENTS.md`).
- The story: spine, cast, timeline, the opening and ending, every radio line, and all 126 collectibles (`LORE.md`), waiting for approval.
- The music plan with three production options and a recommendation (`MUSIC.md`), waiting for a decision.
- Data formats, milestones with acceptance tests, decisions and their reasons.

**Checked automatically on every change**
- No secrets in the repository. English and French always match.
- The plan obeys the brief: nothing is used before it is taught; every mechanic is taught, tested, twisted and examined and returns later; no more than 3 similar segments in a row; never 10 minutes without something new; 3 or more set pieces per biome; one checkpoint per biome; fall costs within budget; one continuous chain from the landing to the Rim.
- The validators themselves are tested (21 self-tests prove each rule fires when broken).

**Not tested yet**
- The Mac build on a real Mac. The Windows build on a real PC (Ruben's first job).
- A public GitHub Release. The workspace may not create one; Ruben can start it with a button when a build is worth publishing (D-018).
