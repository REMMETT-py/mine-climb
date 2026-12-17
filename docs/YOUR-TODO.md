# Ruben's to-do list

Only things that need you. Everything else I do myself. Newest needs first. When you have done one, just say so in the project thread.

## Right now

### 1. Play build 0.3.2 and watch the video (20 minutes)
1. Watch the video of the opening in the thread first, if you like. It is exactly what the game plays.
2. Download the zip from the thread. Open it and double-click `MineClimb-0.3.2.exe`. If a blue box says **Windows protected your PC**, click **More info**, then **Run anyway**.
3. On the title, click **Controls** and look it over. Click any key or button box, then press the key or controller button you want instead.
4. With a controller: check that the menus work with the stick, **A** and **B**, and that no two buttons do the same thing.
5. Tell me in your own words:
   - **The work site and the cable:** does the red strand story make sense? Is it interesting now?
   - **The chute:** does sliding in from off screen look right?
   - **The falling pose:** better, or still goofy?
   - **The Controls screen:** easy to understand?
   - Anything that still looks broken. A screenshot helps a lot.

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
3. In the box **Version number, like 0.1.0**, type the version I last announced (now `0.3.2`).
4. Click the green **Run workflow** button. About three minutes later the build is at https://github.com/REMMETT-py/mine-climb/releases/latest under **Assets**.

## Done

- Made the repository public (16 December 2026). Automatic builds are now free.

## Later (I will remind you when the time comes)

- **Create the Ruben account first.** As soon as sign-up works (Phase 2), create your account with the username **Ruben** before anyone else can play. The name is reserved for you in the database. Then I grant it admin rights.
- **Play each milestone build** and answer the few specific questions I send with it ("is the jump floaty or heavy?").
- **Pick the look** from two or three screenshots (Phase 1).
- **Watch the opening and the fall** and sign off (Phase 3).
- **Before public release:** check that the name "Mine Climb" is free to use (Steam, itch.io, trademark listings); have a qualified person review the privacy policy and terms (you are in the EU, so GDPR applies; I am not a lawyer); decide where to distribute; decide whether to pay for a Windows signing certificate so the blue warning box goes away; keep an eye on Supabase's free-plan limits as players arrive.
