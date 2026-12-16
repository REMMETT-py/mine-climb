# Ruben's to-do list

Only things that need you. Everything else I do myself. Newest needs first. When you have done one, just say so in the project thread.

## Right now

### 1. Play the movement test and tell me how it feels (10 to 15 minutes)
This is the first thing you can actually play: a small test shaft, not the game's content.

1. Download the newest build from the link I post in the thread (a GitHub download, or the zip attached there). Open the zip and double-click `MineClimb-windows.exe`. The newest is 0.1.2. If a blue box says **Windows protected your PC**, click **More info**, then **Run anyway**.
2. Press **F11** for full screen. Follow the hints on screen up to the top. **R** takes you back to the start. **L** switches language. **Esc** quits.
3. Then answer these in your own words (one word each is fine):
   - **Jump:** floaty, heavy, or right? Too high, too low?
   - **Running:** does it start and stop too slowly (slippery), too sharply (stiff), or right? Fast enough?
   - **In the air:** too much steering, too little, or right?
   - **Short hop:** can you do a small jump on purpose by tapping?
   - **Edges:** did a jump ever fail when you felt you pressed in time?
   - **Pulling up a wall (W):** quick enough? Did it ever grab when you did not want it, or refuse when you did?
   - **Slide (S):** fun? Fast enough? Was the slide jump over the gap clear?
   - **Hook (the red ring near the top):** did it catch when you expected? Is the swing too slow, too fast, or right? Did letting go send you where the dots said? Did it feel fair?
   - **Pickaxe:** do the arms follow the mouse in a way that feels alive? Is the swing too slow, too fast, or right? Is breaking a glowing vein satisfying?
   - **Anything that annoyed you**, and the frames-per-second number at the top right.

Nothing is installed. To remove it, delete the file. (The earlier build-check file is no longer needed.)

### 2. Read the story and tell me what to change (15 minutes)
Open `docs/LORE.md` (attached in the thread). The first section lists five choices I made that I most want your opinion on. Say "approved", or tell me what to change in your own words.

### 3. Choose how the music gets made (5 minutes, can wait a few days)
Open `docs/MUSIC.md`, section 2. Three options, with honest pros and cons. I recommend A. I will send you a short sound sample made the Option A way before you have to decide.

### 4. Tell me which Supabase project the game should use (1 minute, needed for the online phase)
Your Supabase account is already connected to this workspace, so I can do all the database work myself. Your free plan allows two projects and you have two: one is in use by another of your projects (I will not touch it), and one called **willow-view-lake** is empty. Tell me one of:
- "Use willow-view-lake" (I recommend this: it is empty, and it is in the Paris region), or
- "Make a new one" (you would first need to pause or delete a project, or upgrade the plan).

### Optional: a permanent public download page (1 minute, whenever you like)
I am not allowed to publish Release pages from my workspace, but you can start one with four clicks:

1. Open https://github.com/REMMETT-py/mine-climb/actions/workflows/release.yml
2. Click **Run workflow** (grey button on the right).
3. In the box **Version number, like 0.1.0**, type the version I last announced (for example `0.1.2`).
4. Click the green **Run workflow** button. About three minutes later the build is at https://github.com/REMMETT-py/mine-climb/releases/latest under **Assets**.

## Done

- Made the repository public (16 December 2026). Automatic builds are now free.

## Later (I will remind you when the time comes)

- **Create the Ruben account first.** As soon as sign-up works (Phase 2), create your account with the username **Ruben** before anyone else can play. The name is reserved for you in the database. Then I grant it admin rights.
- **Play each milestone build** and answer the few specific questions I send with it ("is the jump floaty or heavy?").
- **Pick the look** from two or three screenshots (Phase 1).
- **Watch the opening and the fall** and sign off (Phase 3).
- **Before public release:** check that the name "Mine Climb" is free to use (Steam, itch.io, trademark listings); have a qualified person review the privacy policy and terms (you are in the EU, so GDPR applies; I am not a lawyer); decide where to distribute; decide whether to pay for a Windows signing certificate so the blue warning box goes away; keep an eye on Supabase's free-plan limits as players arrive.
