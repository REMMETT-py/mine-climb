# Ruben's to-do list

Only things that need you. Everything else I do myself. Newest needs first. When you have done one, just say so in the project thread.

## Right now

### 1. Play build 0.3.1: your notes, fixed (30 minutes)
1. Download the zip from the thread. Open it and double-click `MineClimb-0.3.1.exe`. If a blue box says **Windows protected your PC**, click **More info**, then **Run anyway**.
2. Click **New climb** and watch the opening (about two minutes now, it plays by itself).
3. At the bottom, click on each heartbeat to wake up. Then climb.
4. If you have a controller, plug it in and try it: stick to run, **A** jump, **B** pickaxe, right stick to aim.
5. Tell me in your own words:
   - **The descent and the fall:** tense enough now? Too slow anywhere?
   - **The heartbeat:** easy to understand? Too easy, too hard?
   - **The dizziness** after waking: good, or annoying? It lasts 45 seconds.
   - **Textures:** any place where something still cuts off or does not line up. A screenshot helps a lot.
   - **The invisible wall:** was it at the very start, on the left? That one is fixed. If it was somewhere else, tell me where.
   - **Controller:** anything that feels wrong.

### 2. Read the story and tell me what to change (15 minutes)
Open `docs/LORE.md` (attached in the thread). The first section lists five choices I made that I most want your opinion on. Say "approved", or tell me what to change in your own words.

### 3. Choose how the music gets made (5 minutes, can wait a few days)
Open `docs/MUSIC.md`, section 2. Three options, with honest pros and cons. I recommend A. I will send you a short sound sample made the Option A way before you have to decide.

### 4. Nothing to do for the online part yet
You asked for online and accounts at the very end, so the Supabase step waits until then. Your projects are untouched.

### Optional: a permanent public download page (1 minute, whenever you like)
I am not allowed to publish Release pages from my workspace, but you can start one with four clicks:

1. Open https://github.com/REMMETT-py/mine-climb/actions/workflows/release.yml
2. Click **Run workflow** (grey button on the right).
3. In the box **Version number, like 0.1.0**, type the version I last announced (now `0.3.1`).
4. Click the green **Run workflow** button. About three minutes later the build is at https://github.com/REMMETT-py/mine-climb/releases/latest under **Assets**.

## Done

- Made the repository public (16 December 2026). Automatic builds are now free.

## Later (I will remind you when the time comes)

- **Create the Ruben account first.** As soon as sign-up works (Phase 2), create your account with the username **Ruben** before anyone else can play. The name is reserved for you in the database. Then I grant it admin rights.
- **Play each milestone build** and answer the few specific questions I send with it ("is the jump floaty or heavy?").
- **Pick the look** from two or three screenshots (Phase 1).
- **Watch the opening and the fall** and sign off (Phase 3).
- **Before public release:** check that the name "Mine Climb" is free to use (Steam, itch.io, trademark listings); have a qualified person review the privacy policy and terms (you are in the EU, so GDPR applies; I am not a lawyer); decide where to distribute; decide whether to pay for a Windows signing certificate so the blue warning box goes away; keep an eye on Supabase's free-plan limits as players arrive.
