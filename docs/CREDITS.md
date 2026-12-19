# Credits and licences

Every third-party component in the repository or the game, with its licence. Nothing is added to the project without an entry here.

## Engine and tools

| Component | Version | Licence | Where | Notes |
|---|---|---|---|---|
| Godot Engine | 4.7.2 stable | MIT | not in the repo; downloaded by `tools/ci/install_godot.sh` from the official GitHub releases, verified by SHA-512 | The game is built with it and the exported game contains its runtime. Godot's licence text and its third-party notices must be shown in the game's credits screen before release. |
| GUT (Godot Unit Test) | 9.7.1 | MIT, (c) Butch Wesley | `game/addons/gut/` (licence at `game/addons/gut/LICENSE.md`) | Test framework only. Excluded from exported builds. |

## Fonts

| Font | Licence | Where | Notes |
|---|---|---|---|
| Godot default font (Open Sans) | SIL Open Font License 1.1 | built into the engine | Used by the build-check screen only. |
| Barlow (Medium, SemiBold) and Barlow Condensed (Medium, SemiBold) | SIL Open Font License 1.1, (c) 2017 The Barlow Project Authors | `game/assets/fonts/` (licence at `game/assets/fonts/OFL-Barlow.txt`), from the google/fonts repository on GitHub | The game's typeface: Barlow for text, Barlow Condensed for headings and buttons. |

## Art, audio, music

No third-party art or audio. All art is drawn in code, every sound effect and ambience loop is synthesized by `tools/audio/make_sounds.py` (original work, D-043), and the music is composed and synthesized by `tools/audio/make_music.py` (original work, no samples, D-086). The music files are encoded with ffmpeg's libvorbis on the build machine; ffmpeg is a tool, nothing of it ships, and Godot's own Vorbis decoder (BSD) plays them. When sampled instruments or recordings are added (see `MUSIC.md`), each library is listed here with its licence before it is used.

## The game itself

Design and creative direction: Ruben. Built with Claude (Anthropic). All rights reserved.
