# Ruben's to-do list

Only things that need you. Everything else I do myself. Newest needs first. When you have done one, just say so in the project thread.

## Right now

### 1. Play build 0.1.3 and tell me if your changes are right (10 minutes)
Your feedback on the first build is in: less floaty jump, no wall climbing, chains gripped with the pickaxe. This is still the small test shaft, not the game's content.

1. Download the newest build from the link I post in the thread (a GitHub download, or the zip attached there). Open the zip and double-click `MineClimb-windows.exe`. The newest is 0.1.3. If a blue box says **Windows protected your PC**, click **More info**, then **Run anyway**.
2. Press **F11** for full screen. Follow the hints on screen up to the top. **R** takes you back to the last lit stone. **L** switches language. **Esc** quits.
3. Then answer these in your own words (one word each is fine):
   - **Jump:** is it right now, still floaty, or too heavy?
   - **Running:** does it start and stop too slowly (slippery), too sharply (stiff), or right? Fast enough?
   - **In the air:** too much steering, too little, or right?
   - **Short hop:** can you do a small jump on purpose by tapping?
   - **Edges:** did a jump ever fail when you felt you pressed in time?
   - **The hanging chain:** is gripping it with the pickaxe and climbing it what you had in mind? Easy enough to catch?
   - **Slide (S):** fun? Fast enough? Was the slide jump over the gap clear?
   - **Hook (the red ring near the top):** did it catch when you expected? Is the swing too slow, too fast, or right? Did letting go send you where the dots said? Did it feel fair?
   - **Pickaxe:** do the arms follow the mouse in a way that feels alive? Is the swing too slow, too fast, or right? Is breaking a glowing vein satisfying?
   - **Anything that annoyed you**, and the frames-per-second number at the top right.

Nothing is installed. To remove it, delete the file. (The earlier build-check file is no longer needed.)

### 2. Read the story and tell me what to change (15 minutes)
Open `docs/LORE.md` (attached in the thread). The first section lists five choices I made that I most want your opinion on. Say "approved", or tell me what to change in your own words.

### 3. Choose how the music gets made (5 minutes, can wait a few days)
Open `docs/MUSIC.md`, section 2. Three options, with honest pros and cons. I recommend A. I will send you a short sound sample made the Option A way before you have to decide.

### 4. Free one Supabase slot so I can make the game's own project (1 minute, needed for the online phase)
You chose a new project for the game. Your free plan allows two and both slots are taken. Easiest: reply **"pause willow"** in the thread and I will pause the empty project **willow-view-lake** myself, then create **mine-climb** in the Paris region. Your Rubenium project stays untouched either way.

### Optional: a permanent public download page (1 minute, whenever you like)
I am not allowed to publish Release pages from my workspace, but you can start one with four clicks:

1. Open https://github.com/REMMETT-py/mine-climb/actions/workflows/release.yml
2. Click **Run workflow** (grey button on the right).
3. In the box **Version number, like 0.1.0**, type the version I last announced (for example `0.1.3`).
4. Click the green **Run workflow** button. About three minutes later the build is at https://github.com/REMMETT-py/mine-climb/releases/latest under **Assets**.

## Done

- Made the repository public (16 December 2026). Automatic builds are now free.

## Later (I will remind you when the time comes)

- **Create the Ruben account first.** As soon as sign-up works (Phase 2), create your account with the username **Ruben** before anyone else can play. The name is reserved for you in the database. Then I grant it admin rights.
- **Play each milestone build** and answer the few specific questions I send with it ("is the jump floaty or heavy?").
- **Pick the look** from two or three screenshots (Phase 1).
- **Watch the opening and the fall** and sign off (Phase 3).
- **Before public release:** check that the name "Mine Climb" is free to use (Steam, itch.io, trademark listings); have a qualified person review the privacy policy and terms (you are in the EU, so GDPR applies; I am not a lawyer); decide where to distribute; decide whether to pay for a Windows signing certificate so the blue warning box goes away; keep an eye on Supabase's free-plan limits as players arrive.
