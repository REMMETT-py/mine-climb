# Ruben's to-do list

Only things that need you. Everything else I do myself. Newest needs first. When you have done one, just say so in the project thread.

## Right now

### A. Open sign-up on the server (2 minutes, once)
Players sign up with a name and a password only, no email. Supabase must be told not to wait for an email confirmation.
1. Go to https://supabase.com/dashboard and sign in.
2. Click the project **willow-view-lake**.
3. In the left menu click **Authentication**, then **Sign In / Providers**.
4. Under **User Signups**, make sure **Allow new users to sign up** is on.
5. Click **Email** in the list of providers. Turn **Confirm email** off. Click **Save**.
6. Tell me "done". Until then, "Create account" in the game says sign-ups are not open yet.

### B. Create your Ruben account first (1 minute, as soon as the next build is out)
The name Ruben is the admin: only that account keeps flight and the level buttons in the released game. Anyone could take the name first, so be first.
1. Start the game. On the title screen click **Sign in** in the top right corner.
2. Type **Ruben** as the username and a password of 8 characters or more. Click **Create account**.
3. The corner then says "Signed in: Ruben". Pause in the climb: the admin strip is there.
4. If the game says the name is taken, tell me at once.

### 0. Play build 0.6.1: the new start and the water (10 minutes)
1. Download the zip from the thread (or from the GitHub Release page). Open it and double-click `MineClimb-0.6.1.exe`.
2. Click **New game** and watch the arrival: you slide out of the dark with the water, fall into the pool and wake in the shallows.
3. When you can move, walk back into the pool. Swim with **A / D** (Q / D on AZERTY), dive with **S**, kick up with **Space**, and press **Space** at the surface to jump out.
4. Tell me: does the start look natural now? Does swimming feel good, too slow, too floaty? Is the jump out of the water fair?

### 1. Play build 0.6.0, level 4 (30 minutes)
1. Download the zip from the thread. Open it and double-click `MineClimb-0.6.0.exe`. If a blue box says **Windows protected your PC**, click **More info**, then **Run anyway**.
2. Click **Continue**. To get to level 4 fast, hold **Right Shift** and fly up to about 595 m.
3. Tell me in your own words:
   - **Moss kicks:** jump into a green wall, press **Space** again to kick off. Too floaty, too strong, too hard to time?
   - **Wet rock:** do you see clearly which parts of a wall are wet (blue, shiny) and give no kick?
   - **Leaning into moss:** hold the mouse button while falling beside moss. Can you feel the fall slow?
   - **Long chains and ropes:** click anywhere on the chain to grab it. Does letting go at the front of the swing feel fair?
   - **The look:** is the green right? Anything that looks broken? A screenshot helps.

### 2. Read the story and tell me what to change (15 minutes)
Open `docs/LORE.md` (attached in the thread). The first section lists five choices I made that I most want your opinion on. Say "approved", or tell me what to change in your own words.

### 3. Choose how the music gets made (5 minutes, can wait a few days)
Open `docs/MUSIC.md`, section 2. Three options, with honest pros and cons. I recommend A. I will send you a short sound sample made the Option A way before you have to decide.

### Optional: a permanent public download page (1 minute, whenever you like)
I am not allowed to publish Release pages from my workspace, but you can start one with four clicks:

1. Open https://github.com/REMMETT-py/mine-climb/actions/workflows/release.yml
2. Click **Run workflow** (grey button on the right).
3. In the box **Version number, like 0.1.0**, type the version I last announced (now `0.4.1`).
4. Click the green **Run workflow** button. About three minutes later the build is at https://github.com/REMMETT-py/mine-climb/releases/latest under **Assets**.

## Done

- Made the repository public (16 December 2026). Automatic builds are now free.

## Later (I will remind you when the time comes)

- **Create the Ruben account first.** As soon as sign-up works (Phase 2), create your account with the username **Ruben** before anyone else can play. The name is reserved for you in the database. Then I grant it admin rights.
- **Play each milestone build** and answer the few specific questions I send with it ("is the jump floaty or heavy?").
- **Pick the look** from two or three screenshots (Phase 1).
- **Watch the opening and the fall** and sign off (Phase 3).
- **Before public release:** check that the name "Mine Climb" is free to use (Steam, itch.io, trademark listings); have a qualified person review the privacy policy and terms (you are in the EU, so GDPR applies; I am not a lawyer); decide where to distribute; decide whether to pay for a Windows signing certificate so the blue warning box goes away; keep an eye on Supabase's free-plan limits as players arrive.
