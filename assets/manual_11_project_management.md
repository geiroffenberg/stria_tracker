# Stria — User Manual: Project Management

Projects are stored as folders on device storage.

---

## Structure

```
<project-folder>/
  <project-name>/
    project.json      — song, patterns, instruments
    *.wav             — any exported or recorded audio files
```

## Saving

Use **Song → Save Song** (or the menu icon). The project is written to `project.json` in the chosen project folder.

## Loading

Use **Song → Load Song** (menu or save/load panel) to open a scrollable bottom sheet listing all saved projects. Tap a project name to load it. The list shows every subfolder that contains a `project.json` (or legacy `song.json`) file. If the current song has unsaved changes, it is saved first; if that save fails, the other song is not opened and your changes stay on screen.

## Data Safety

- **Safe saves.** Each save also keeps a private backup copy of the newest save inside Stria's app storage. With a plain project folder the project file is replaced in a single step, so a failed save never leaves a half-written file.
- **Damaged project file.** If a project's `project.json` cannot be read, Stria loads the backup copy instead and tells you. The song stays marked unsaved until you save it again, which repairs the file.
- **Recovery after a crash.** Stria keeps a recovery snapshot of unsaved changes in its app storage (not in your project folder) every minute and whenever you leave the app. If the app was closed or killed before you saved, the next launch offers to **Restore** or **Discard** that work. Restoring does not overwrite your saved project until you save.
- **Leaving the app** never shows a dialog and never closes the app. If **Autosave** is on, the song is also saved at that moment when it has unsaved changes.

## Project Folder

Use **Choose Project Folder** to grant the app access to a folder via the Android Storage Access Framework. This permission persists across sessions.

## Export

Stop playback and choose **Song menu → Export…**. The Export window lets you pick:

- **Type**: **Mix** (the whole song as one stereo file) or **Stems** (one file per track routed to Master).
- **WAV format**: **16-bit** (smallest, CD quality, with dither), **24-bit** (default, best for mastering or sharing with other producers) or **32-bit float** (largest, never clips, for DAW work).
- **File name** (Mix only): starts as the song name. The file is saved in the project folder, and a file with the same name is replaced.

The window also shows the song length and warns when Mute/Solo is active or Master is muted. While **Song Plan** is ON, export is disabled: it currently renders the pattern list, not the Song Plan, so turn Song Plan OFF first.

### Mix

**Mix** renders the full song offline to a stereo WAV file, including master processing and the current mute/solo settings. At 16-bit, a tiny amount of dither noise keeps quiet fades and reverb tails smooth instead of grainy; digital silence stays completely silent. 24-bit and 32-bit float need no dither.

Like stem export, WAV export streams audio to a temporary file and copies the completed file to your project folder, avoiding whole-song audio transfers through Flutter. The existing effect tail and final fade are preserved. Storage and export-length errors are reported instead of saving an incomplete render.

### Stems

Stem rules:

- Each used track routed directly to **Master** gets a separate stereo WAV in the chosen format. Tracks with no musical data and no incoming routing or parallel sends are skipped. Usage is checked across the exported arrangement (ending at the first empty pattern), not by measuring audio loudness.
- Tracks routed into another track are included in that destination bus, not exported separately. Chained/self routing is not supported.
- Track/bus inserts, volume, pan, automation, sidechains and parallel send returns remain active. All stems render together in one pass.
- **Mute and Solo are ignored**, without changing your mixer settings.
- **Master effects, master volume, master mute and the master safety limiter are excluded.** Recombining the stems therefore recreates the unmastered mix, not necessarily your processed master export.
- Files start together and have the same duration, including a common six-second tail with a fade over the last 250 ms. Longer effect tails are cut off.
- 32-bit float WAV preserves levels above 0 dBFS without clipping; 16-bit and 24-bit clip at 0 dBFS. Lower levels before playback if your destination cannot handle that headroom.

Each export creates a new `stems_<timestamp>` folder inside the project folder, with files such as `Track_01_Bass.wav`. Existing exports are not overwritten. Keep the export dialog open until rendering and saving finish.
