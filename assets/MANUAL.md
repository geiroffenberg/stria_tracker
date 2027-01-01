# Stria — User Manual

---

## Table of Contents

1. [Overview](#1-overview)
2. [Core Concepts](#2-core-concepts)
3. [Song Screen](#3-song-screen)
4. [Pattern Screen](#4-pattern-screen)
5. [Instrument Screen](#5-instrument-screen)
6. [Mixer Screen](#6-mixer-screen)
7. [Instruments](#7-instruments)
   - 7.1 [Sampler](#71-sampler)
   - 7.2 [Simple Synth](#72-simple-synth)
   - 7.3 [Karplus-Strong](#73-karplus-strong)
8. [FX Commands](#8-fx-commands)
   - 8.1 [General FX](#81-general-fx)
   - 8.2 [Slice Shorthand Notes (Sampler)](#82-slice-shorthand-notes-sampler)
   - 8.3 [Legacy Slice Select (SLx)](#83-legacy-slice-select-slx)
   - 8.4 [Mixer FX](#84-mixer-fx)
   - 8.5 [Insert FX Commands](#85-insert-fx-commands)
9. [Insert Effects](#9-insert-effects)
   - 9.1 [Reverb](#91-reverb)
   - 9.2 [Delay](#92-delay)
   - 9.3 [Filter](#93-filter)
   - 9.4 [Distortion](#94-distortion)
10. [Transport Bar](#10-transport-bar)
11. [Project Management](#11-project-management)

---

## 1. Overview

Stria is a mobile pattern-based tracker. Music is built from **patterns** — grids of notes and FX commands across up to 16 tracks. Patterns are arranged into a **song**. Each track is driven by an **instrument** (sampler, synth, or Karplus-Strong). A **mixer** provides per-channel volume, pan, mute, solo, and per-slot insert effects.

The app has four main screens accessible via the top navigation bar:

| Tab | Screen |
|---|---|
| SONG | Arrange patterns into a song |
| PATTERN | Edit notes and FX in a pattern |
| INST | Edit the current instrument |
| MIXER | Control levels, routing, and insert effects |

---

## 2. Core Concepts

This section covers the behaviours in Stria that differ from most other trackers. If you are coming from Renoise, FamiTracker, or similar tools, read this first.

---

### 2.1 BPM Is Per-Pattern, Not Global

In most trackers, BPM is a single global value for the whole song. In Stria, **each pattern carries its own BPM**. When the song moves from one pattern to the next, the engine immediately switches to that pattern's tempo.

This means:
- A breakdown section can run at 70 BPM while the main loop runs at 140 BPM — no automation required.
- Tempo changes are normally structural (arranged in the Song screen), but the `BPM` FX command can also nudge the tempo temporarily within a pattern — see [Section 8 — FX Commands](#8-fx-commands). Any FX-driven tempo change resets back to the pattern's own BPM at the start of playback or when the pattern loops.

---

### 2.2 LPB Controls Row Duration, Not Just Visual Resolution

**LPB (Lines Per Beat)** determines how long each row lasts in real time:

$$\text{Row duration} = \frac{60}{\text{BPM} \times \text{LPB}} \text{ seconds}$$

| BPM | LPB | Row duration |
|---|---|---|
| 120 | 4 | 125 ms (16th note at 120 BPM) |
| 120 | 8 | 62.5 ms (32nd note) |
| 120 | 2 | 250 ms (8th note) |
| 120 | 1 | 500 ms (quarter note) |

LPB is **not** just a display setting — changing it literally changes the time each row takes to play. A pattern with 32 rows at LPB=4 lasts the same real-world time as one with 16 rows at LPB=2.

---

### 2.3 LPB Is Also Per-Pattern

Like BPM, **LPB is stored per pattern**. Every pattern can have a different rhythmic subdivision. Common uses:

- A swing/groove pattern at LPB=6 alongside a straight pattern at LPB=4.
- A dense fill pattern at LPB=8 followed by a sparse passage at LPB=2.
- Polyrhythmic structures where each pattern represents a different time feel.

> **Tip:** Because both BPM and LPB are per-pattern, Stria can produce complex metric modulations simply by switching patterns — no tempo automation tracks needed.

---

### 2.4 Instrument Column (IN)

The IN column controls both *which instrument slot* is active and *whether a note triggers at all*.

| IN value | Effect |
|---|---|
| `--` (empty) | No trigger. The last-used instrument slot is silently carried. Any note in the NOTE column is ignored — the row acts as a hold. |
| `00` | No trigger. If a note is written on this row, the pitch of the currently playing voice is updated immediately — the amplitude envelope is **not** retriggered. If the instrument has **Glide** set, the pitch transition is smoothed. |
| `01`–`99` | Switch to that instrument slot and trigger the note (if one is present in NOTE). |

**Key rule:** a note only fires when IN is `01`–`99`. Every new note-on must carry an explicit instrument number. This makes every trigger unambiguous.

`00` is a compact portamento shorthand: write a destination note with IN = `00` to glide to a new pitch without restarting the envelope.

---

### 2.5 Note Hold vs. Note Off

| NOTE column | IN column | Meaning |
|---|---|---|
| `---` | any | Empty note — the current note keeps playing (hold) |
| `OFF` | any | Send a note-off, silence the track |
| Note (e.g. `C-4`) | `--` (empty) | No trigger — acts as a hold. The note value is ignored. |
| Note | `00` | Pitch-change only — no retrigger; glide applies if set on the instrument |
| Note | `01`–`99` | Full note-on — triggers with the specified instrument slot |

---

### 2.6 FX Carry Behaviour

Some FX commands persist across rows; others fire once and are done:

| Command | Carries? | Notes |
|---|---|---|
| `VIB` | Yes | Vibrato continues until note-off or a new VIB with depth 0 |
| `PAN` | No | Sets pan for that row only (mixer channel retains its own state) |
| `SLC` | No | Fires once at row start |
| `INST` | Yes | Carries to subsequent rows until changed |

> More carry rules will be documented here as the app evolves.

---

### 2.7 Sampler Slice Proxy Notes

On **sampler** tracks, the first 9 chromatic notes of octave 0 (C-0 through G#0) are reserved as single-keystroke slice triggers. They are not available as pitched notes on sampler instruments. Any note from A#0 (MIDI 21) upward plays the full sample at normal pitch.

See [Section 7 — FX Commands / Slice Shorthand](#82-slice-shorthand-notes-sampler) for the full table.

---

## 3. Song Screen

The Song screen is where you build the arrangement of your track.

### Layout

- **Left column** — numbered pattern slots. Tap a slot to select it as the active pattern for editing. Long-press to open the action bar (move up/down, duplicate, delete).
- **Right column** — read-only mini-timeline showing all 16 tracks for every pattern slot. A horizontal line marks the current playback position.

### Pattern Slots

Each slot represents one pattern. The song plays slots from top to bottom in sequence.

### Actions (long-press on a slot)

| Action | Description |
|---|---|
| Move Up / Down | Reorder the slot in the arrangement |
| Duplicate | Insert a copy of the pattern directly below |
| Delete | Remove the slot from the arrangement |

### Timeline Track Numbers — Mute & Solo

The numbers (1–16) shown above each lane in the right-hand timeline (as well as the track header button in Pattern and Collapsed views) provide a responsive **live control** for track mute and solo.

#### Gesture Controls

- **Single Tap — Toggle Mute:**
  - Tapping a track toggles **Mute** immediately with zero delay (shows `M` in orange, track silenced).
  - Tapping a muted track un-mutes it back to normal (shows `1–16`).
  - Tapping a **soloed track** is ignored (no-op) so a stray single tap during live performance will never accidentally silence the whole mix.
- **Double Tap — Toggle Solo:**
  - Double-tapping a track quickly (within 300 ms) toggles **Solo** (shows `S` in red, isolating the track).
  - To ensure instant responsiveness on single taps, the first tap mutes the track immediately; when the second tap arrives within 300 ms, the mute is reverted and the track switches to solo.
  - Double-tapping a soloed track un-solos it back to normal.
- **Long Press — Performance Reset:**
  - **Long-press any track number** in the Song timeline to reset **all 16 tracks** to the Normal (un-soloed, unmuted) state. This quickly clears complex live mute/solo setups in one action. The reset is immediate and silent.

#### Precedence & Global State

- **Audibility Precedence:** Mute takes precedence over solo — a muted track remains silent even if soloed, and the display shows `M` (not `S`).
- **Global Synchronization:** Solo and mute state is **global**: changes propagate instantly across the Song timeline, Pattern screen header (including collapsed views), and Mixer screen.

### Track Cell Editing from the Song View

You can copy, cut, paste, and delete the contents of any single track inside any pattern without leaving the Song screen.

1. **Long-press** a track cell in the timeline. The cell gets a green border, and an action bar appears at the bottom of the screen.
2. Use the action bar buttons:

| Button | Action |
|---|---|
| CUT | Copy all rows in that track to the clipboard, then clear them |
| COPY | Copy all rows in that track to the clipboard (track unchanged) |
| PASTE | Paste clipboard contents into the selected track from row 0 |
| DEL | Clear all rows in that track to empty |
| ✕ | Dismiss the selection |

3. To paste into a different track, long-press the target track cell — the selection moves to the new cell. Tap PASTE.

**Drag and drop:** instead of long-pressing twice, you can long-press a cell and, without lifting your finger, drag it onto another track cell. Releasing moves the cell's contents to that new position.

The clipboard is **shared** with the pattern-view row clipboard, so you can copy in the Song screen and paste in the Pattern screen (or vice versa).

Long-pressing another cell while one is already selected simply **replaces the selection** — there is no forced paste.

### Moving Whole Tracks (Long-Press + Drag)

Long-press a **track number** in the timeline header, then drag left/right and release over another track to move the entire track there (all patterns).

Moving a track this way moves its **mixer channel with it** — volume, pan, mute/solo, send routing, and its insert FX rack all follow, since the mixer channel is linked to the track, not to a fixed position.

### Undo / Redo

The Song screen header contains two arrow buttons — **undo** (left) and **redo** (right) — next to the edit and menu icons.

- Up to **50 undo steps** are stored per session.
- Every song-level mutation is tracked: append pattern, insert pattern, move up/down, duplicate, merge, double, and delete.
- The tooltip on each button shows what action would be undone or redone (e.g. "Undo: delete pattern").
- Undo and redo apply only to the **arrangement** (pattern order, count, structure). Per-pattern note edits have their own separate undo stack accessible from the Pattern screen.

> **Note:** The undo history is session-only — it is cleared when the project is reloaded.

### Menu

The top-right menu provides:

| Item | Description |
|---|---|
| New Song | Clear everything and start fresh |
| Save Song | Write the project to the project folder |
| Load Song | Open a scrollable list of saved projects in a bottom sheet; tap a name to load |
| Choose Project Folder | Set the root folder where projects are saved |
| Export… | Open the Export window: full-song mix or stems, as 16-bit, 24-bit or 32-bit float WAV |
| Audio Glitch Counter | Live count of audio dropouts (xruns) during playback, with Reset. 0 means no glitches; if it keeps rising, try Stability Mode. Needs Android 8.1+ |
| Change Palette | Open the scrollable colour-theme picker |

---

## 4. Pattern Screen

The Pattern screen is the main composition view. It shows all tracks for the currently selected pattern as a scrolling grid.

### The Grid

Each **row** is one line of music. Each **column** is one track. The playhead (highlighted row) steps through rows at the speed defined by BPM and LPB.

### Cell Columns

Each track cell contains up to four fields:

```
NOTE   INST   VOL   FX   VAL
C-4    01     75    PAN  50
```

| Field | Description |
|---|---|
| NOTE | The note to play (`C-4`, `D#3`, `OFF`, `---`) |
| INST | `--` = hold/carry (no trigger); `00` = pitch-change only (no retrigger, glide applies); `01`–`16` = trigger with that instrument slot |
| VOL | Per-cell volume override (00–99) |
| FX | Effect command (3-letter code) |
| VAL | Effect value (00–99) |

Multiple FX slots per cell are supported.

### Note Entry

- Notes are entered in chromatic order. The note picker scrolls through the 10 available octaves (0–9).
- `OFF` sends a note-off (stops the current note on that track).
- `---` leaves the field empty (the previous note continues to hold).

### Pattern Settings

BPM (tempo) and LPB (Lines Per Beat) are set per pattern. Changing them mid-song is supported — each pattern can have its own tempo.

| Setting | Range | Description |
|---|---|---|
| BPM | 20–300 | Beats per minute |
| LPB | 1–16 | Lines (rows) per beat — controls rhythmic resolution |

### Pattern Menu

The top-right ⌄ menu (next to the pattern name) provides:

| Item | Description |
|---|---|
| Undo / Redo | Undo or redo the last pattern edit |
| Clear pattern | Erase every cell in the pattern (mixer settings and timing are kept) |
| Reset to defaults | Clear cells and reset BPM, beats, and LPB to defaults |
| Swing | Set a swing percentage (0 = straight, 99 = maximum shuffle) |
| Copy to Sampler | Render the pattern (or selected rows) to a WAV and load it into the first free instrument slot as a sampler (see below) |

### Copy Pattern to Sampler

"Copy to Sampler" is a **non-destructive freeze** — it records whatever the engine would play right now and saves it as a new sample.

**How it works:**
1. Select **Copy to Sampler** from the pattern menu.
2. The engine plays the pattern once (non-looping). A progress spinner is shown.
3. The stereo output is captured, encoded as a WAV, and saved to the project samples folder.
4. The file is loaded into the **first empty instrument slot** as a sampler. You are navigated to that slot automatically.
5. A snack bar confirms which slot number was used.

**Respects solo and selection:**
- Solo a track first → only that track's audio is captured.
- Select rows in the pattern first → only that row range is rendered and the WAV will contain exactly those rows.
- Do nothing special → the full mix of all active tracks is captured.

**Use cases:**
- Bounce a complex multi-track pattern down to a single note — place `C-4` with the new instrument number in a track to replay the whole thing at zero CPU cost.
- Resample a track with effects applied for new sound design material.
- Create a melodic loop from a generative or arpeggiated pattern.

The original pattern is never modified.

### Row Selection and Playback Range

When one or more rows are selected (by tapping row numbers in the Pattern screen), pressing **Play** honours the selection:

- **Single row or range selected** — playback starts at the first selected row.
- **Loop enabled** — only the selected rows loop; playback does not wrap to rows outside the selection.
- **No selection** — playback behaves normally (full pattern from the current cursor position).

This makes it easy to audition a fill, check a transition, or loop a specific beat without moving the cursor.

### Views

- **Normal view** — all tracks visible in full detail, with NOTE and IN (instrument) columns visible side-by-side. Horizontal scrolling lets you pan across tracks.

- **Collapsed view** — all tracks compressed into a compact grid showing only NOTE and IN columns, allowing a full overview of the pattern at once. Useful for arranging melodies across multiple tracks.

- **Drum mode** — ultra-compact layout where each track shows only a single instrument pill (IN column). The NOTE column is hidden. This mode is optimized for drum kit programming where each track typically corresponds to one drum sound. **Bonus feature:** when you tap an empty instrument cell in drum mode, it automatically fills with the track number (1-based), so track 1 defaults to instrument 01, track 2 to instrument 02, etc. This speeds up setup for kit-style arrangements where drum sounds are naturally distributed across slots.

---

## 5. Instrument Screen

The Instrument screen lets you edit the instrument assigned to the currently focused track.

### Header

- Shows the current instrument slot number (01–16).
- A type selector lets you switch between **SAMPLER**, **SIMPLE SYNTH**, **KARPLUS**, or **EMPTY**.

Switching type preserves the slot number but resets the instrument parameters.

### Navigation

Tap the instrument number to move between slots. Each pattern track remembers its last-used instrument number.

> Detailed parameters for each instrument type are in **Section 6**.

---

## 6. Mixer Screen

The Mixer screen provides a channel strip for each of the 16 tracks plus a master bus.

### Channel Strip

Each channel strip contains:

| Control | Range | Description |
|---|---|---|
| Volume fader | 0–99 | Channel output level |
| Pan knob | 0–99 (50 = centre) | Stereo position |
| Mute button | on/off | Silence the channel |
| Solo button | on/off | Isolate the channel |

### Insert Effect Slots

Each channel strip has up to **6 insert effect slots** in series. Each slot can hold one of the available effect types (see Section 8).

- Slots process in order: slot 1 → slot 2 → … → slot 6 → master bus.
- An empty slot passes audio through unchanged.
- Slots can be bypassed individually.

### Sends and Output (SEND button)

The button at the bottom of each strip (showing **MST** or **CH xx**) opens the send window. It has two parts:

- **SENDS (copy, dry signal stays)** — three sliders, **CH 14**, **CH 15** and **CH 16**, from 0–100%. Each slider sends a copy of the track (after its fader) to that return channel, while the track itself keeps playing to its output as before. Put a reverb or delay on channel 14–16 at 100% wet and use the sliders to choose how much of each track goes into it — like the sends in Renoise, Ableton or Reaper. Sliders work live; the window stays open until you tap **CLOSE**.
- **OUTPUT (where the track goes)** — **MASTER** or any other channel. This moves the *whole* track to that channel (a full reroute, nothing goes to master directly). Tapping a row picks it and closes the window.

Notes:

- The button reads e.g. **MST +S** when the track has any send above 0%.
- Channels 14–16 don't show the SENDS sliders (returns don't send onwards). A channel that receives sends always plays to Master, and its SEND button is disabled.
- If the OUTPUT is already CH 14, 15 or 16, that same slider shows **OUT** and is disabled — the whole track is already going there.
- An `SN1`/`SN2`/`SN3` pattern command overrides the slider for its channel while it is active, then the slider amount comes back.
- Send amounts are saved with the project and apply to the whole song. Older projects load with all sends at 0% and sound exactly as before.

### Master Bus

The master strip sits at the far right. It has volume and mute controls and shares the same insert slot system.

---

## 7. Instruments

### 7.1 Sampler

The Sampler plays an audio file loaded from storage.

#### Loading Samples

The browser keeps per-row **LOAD** for loading one sample into the current
sampler and play buttons for previewing. Check samples to show
**LOAD SELECTED (N)** at the bottom. Selected samples load in browser-list
order: first into the current sampler, then into empty slots, searching
forward and wrapping around. Other occupied instruments are never overwritten.
Selection clears when changing folders. Insufficient space loads nothing;
a file error stops the batch and reports the loaded count and failed file.
Successful loads remain. Closing and browser controls are disabled while
loading; use Close or Back when idle.

WAV files load directly: 8/16/24/32-bit PCM or 32-bit float, any sample rate,
including files with the extensible WAV header. MP3, OGG, FLAC, M4A, AAC and
AIFF files are converted to WAV when loaded and keep their first 30 seconds; a
message says when a longer file was cut. Stereo is mixed to mono. Saving the
song stores converted samples as WAV files.

#### Parameters

| Parameter | Range | Description |
|---|---|---|
| Sample | — | File loaded into this slot |
| Pitch | ±12 st | Global pitch offset for all playback |
| Volume | 0–1 | Base playback level |
| Start | 0–99% | Playback start point |
| End | 0–99% | Playback end point |
| Attack | 0–1 | Fade-in length |
| Release | 0–1 | Fade-out length |
| Glide | 0–100% | Smooth pitch changes on NOTE rows with an empty IN (or 00); 0 is instant |
| Loop Mode | Off / Forward / Ping-pong | Looping behaviour |

Glide does not retrigger the sample or affect notes with an instrument number.
Changing sample pitch also changes playback speed.

#### Filter (HP → LP)

The FILTER section sits below PARAMS in the instrument editor. It inserts a **high-pass filter followed by a low-pass filter in series** on the sampler audio path.

| Control | Description |
|---|---|
| ON / OFF toggle | Master bypass for the filter. When **OFF**, the filter uses zero CPU and the signal passes through unchanged. |
| HP CUT | High-pass cutoff (0 = fully open / no filtering, 100 = fully closed). |
| HP RES | High-pass resonance — adds a peak at the HP cutoff frequency (0 = flat, 100 = maximum). |
| LP CUT | Low-pass cutoff (0 = fully closed, 100 = fully open / no filtering). |
| LP RES | Low-pass resonance — adds a peak at the LP cutoff frequency (0 = flat, 100 = maximum). |

Both stages use a Chamberlin state-variable filter (SVF). The SVF state is reset on each note-on to prevent audible thumps between notes.

Each stage is also individually bypassed at the DSP level when its cutoff is at the fully-open extreme, so leaving HP CUT at 0 or LP CUT at 100 has no CPU cost even when the master toggle is ON.

The filter parameters can be automated per-row using `Pxx` commands — see **Sampler Pxx — Parameter Automation** below.

---

#### Chop Operations

Two buttons are available to extract audio regions into new instrument slots:

| Button | Description |
|---|---|
| CHOP TO NEW SLOT | Extracts the region between **Start** and **End** as a new mono 16-bit WAV file and places it in the next empty instrument slot as a sampler. The new slot is selected automatically. |
| CHOP ALL SLICES TO NEW INSTRUMENTS | Extracts each active slice (SL1–SL9, i.e. any slice with a non-zero marker) into its own WAV file, filling consecutive empty slots in order. The output files are named `<source>_sl1.wav`, `_sl2.wav`, etc. The last created slot is selected when done. |

Both operations convert to mono 16-bit PCM and preserve the source instrument's pitch, volume, attack, and release settings.

#### Slices

Up to **9 slice markers** can be placed within the sample (opened via the SLICES section in the instrument editor). Each marker is a position (0–99) that divides the sample into regions. Markers are set with the **RESET ALL** button to clear, or adjusted individually per-slice.

- Slice 1 begins at its marker and ends at slice 2's marker (or the end if slice 2 is unset).
- Inactive slices (value 0) are skipped; adjacent active slices form contiguous regions.
- Slices are addressed in the pattern using slice shorthand notes or the `SLC` FX command (see Section 8).

#### Slice Shorthand Notes (C-0 to G#0)

The first 9 chromatic notes of octave 0 are reserved as slice triggers on sampler tracks:

| Note | Slice |
|---|---|
| C-0 | Slice 1 |
| C#0 | Slice 2 |
| D-0 | Slice 3 |
| D#0 | Slice 4 |
| E-0 | Slice 5 |
| F-0 | Slice 6 |
| F#0 | Slice 7 |
| G-0 | Slice 8 |
| G#0 | Slice 9 |

Writing one of these notes on a sampler track is exactly equivalent to writing `C-4` with `FX: SLC VAL: 0N`. The sample always plays at normal (C4) pitch. To play the whole sample from start to end, use `C-4` or any note above `A#0`.

---

#### Sampler Pxx — Parameter Automation

The `Pxx` command (where `P` stands for *param* and `xx` is a two-digit value 00–99) carries a parameter override into the sampler voice for that row. This works on both note rows and hold rows, letting you sweep sampler parameters over time without retriggering.

| Index | FX command | Parameter | Notes |
|---|---|---|---|
| 00 | `P00` | Reset | Restore all params to the instrument's current slider values |
| 01 | `P01` | Start | Sample playback start position |
| 02 | `P02` | End | Sample playback end position |
| 03 | `P03` | Pitch | Detune — 00 = −12 st, 50 = centre, 99 = +12 st |
| 04 | `P04` | Volume | Instrument level (00 = silent, 99 = full) |
| 05 | `P05` | Attack | Fade-in length (00 = instant, 99 = slowest) |
| 06 | `P06` | Release | Fade-out length (00 = instant, 99 = slowest) |
| 07 | `P07` | Loop | 00 = off, 01 = forward loop, 02 = ping-pong |
| 08 | `P08` | HP Cut | High-pass cutoff (00 = open, 99 = closed). Filter must be ON. |
| 09 | `P09` | HP Res | High-pass resonance (00–99). Filter must be ON. |
| 10 | `P10` | LP Cut | Low-pass cutoff (00 = closed, 99 = open). Filter must be ON. |
| 11 | `P11` | LP Res | Low-pass resonance (00–99). Filter must be ON. |

Carried values persist until the next `Pxx` command for the same parameter, or until `P00` resets them all. Values are updated even when the filter toggle is OFF — flipping it on mid-song immediately picks up the last automated values.

---

### 7.2 Simple Synth

A three-oscillator synthesiser with FM modulation, a multi-mode filter, ADSR envelope, LFO, and drive.

#### Oscillators

The synth has three oscillators. **OSC 1** is always active. **OSC 2** and **OSC 3** each have an on/off toggle in their section header; when off, their controls are dimmed and they produce no sound.

Each oscillator has a selectable waveform:

| Code | Shape |
|---|---|
| SIN | Sine |
| TRI | Triangle |
| SAW | Sawtooth |
| SQR | Square |
| PUL | Pulse (25% duty) |
| NSE | Noise |

| Knob / Button | Description |
|---|---|
| OCT | Octave shift for this oscillator: –2, –1, 0, +1, or +2 octaves relative to the played note. Displayed as a row of five chip buttons. OSC 1 defaults to 0; OSC 2 and OSC 3 also default to 0. Shifting OSC 2 up one octave (+1) gives an exact 2:1 FM ratio with OSC 1, which is useful for classic FM bass and bell timbres. |
| DETUNE | Fine pitch offset from the root note, ±12 semitones |
| GAIN | Output level of this oscillator (0–100%) |
| FM→1 / FM→2 | FM depth — how strongly this oscillator frequency-modulates the previous one (see below) |

#### FM Modulation

FM routing is chained: **OSC 3 → modulates OSC 2 → modulates OSC 1**.

- The **FM knob on OSC 2** controls how much OSC 2 bends OSC 1's frequency each sample.
- The **FM knob on OSC 3** controls how much OSC 3 bends OSC 2's frequency.
- At **FM = 0** the oscillator acts as a plain additive voice (no modulation). This is the default.
- At **FM = 100%** the carrier frequency can swing up to ±3× its base value, producing rich inharmonic sidebands.
- **GAIN and FM are independent:** set GAIN = 0 to use an oscillator as a pure (inaudible) modulator, or combine both for additive-plus-FM timbres.

#### Amplitude Envelope (ADSR)

| Parameter | Description |
|---|---|
| Attack | Time to reach full level |
| Decay | Time to fall to sustain level |
| Sustain | Level held while note is on |
| Release | Time to fade out after note-off |

#### Filter

| Parameter | Description |
|---|---|
| Mode | LP (low-pass), HP (high-pass), BP (band-pass) |
| Cutoff | Filter frequency (0–1) |
| Resonance | Resonant peak at cutoff (0–1) |
| Env Amount | How much the filter ADSR modulates cutoff |
| Filter ADSR | Separate A/D/S/R controls for filter cutoff movement |

#### LFO

| Parameter | Description |
|---|---|
| Rate | 0.1–20 Hz |
| Depth | Modulation amount (0–1) |
| Target | Pitch, Filter cutoff, or Amplitude |

#### Other

| Parameter | Description |
|---|---|
| Detune | ±12 semitones from root note |
| Drive | Soft saturation/distortion (0–1) |
| Glide | Portamento time between notes |

---

### 7.3 Karplus-Strong

A physical modelling synthesiser that emulates a plucked string by exciting a delay loop with filtered noise.

#### Parameters

| Parameter | Description |
|---|---|
| Decay | How quickly the string loses energy |
| Damping | High-frequency damping (brighter ↔ darker string) |
| Tone | Initial spectral content of the pluck excitation |
| Stretch | Inharmonicity — slight detuning of partials |
| Pick Position | Where along the string the excitation is applied |
| Attack Colour | Character of the initial transient |
| Body | Resonance of a virtual body cavity |
| Drive | Input gain / saturation before the delay loop |

---

## 8. FX Commands

FX commands are entered in the FX column of a pattern cell. Each command takes a two-digit value (00–99). Multiple FX slots per cell allow stacking commands on the same row.

### 8.1 General FX

| Command | Value (XY) | Description |
|---|---|---|
| `ARP` | XY | Arpeggio. X = first interval (semitones), Y = second interval. Carries through hold rows. |
| `BPM` | 00–99 | Tempo nudge (pattern-global). 00 = reset to pattern's BPM, 01–50 = +1..+50, 51–99 = -49..-1. Stacks onto the current tempo; resets to the pattern's snapshot BPM at pattern start / loop start. |
| `CHA` | 00–99 | Chance. 00 = never play, 99 = always play, 50 = 50% |
| `DEL` | 00–99 | Delay note-on by % of the row duration (00 = start, 99 = end) |
| `GAT` | XY | Gate. X = speed (0–9), Y = depth (0–9). Square-wave volume LFO. Carries through hold rows. |
| `KIL` | 00–99 | Kill note at % through row (00 = immediately, 99 = end of row) |
| `PAN` | 00–99 | Set stereo pan (00 = full left, 50 = centre, 99 = full right). Carries through hold rows. |
| `RAN` | 01–99 | Random active slice — chance % to override the slice with a random one |
| `RET` | XY | Retrigger. X = volume curve mode, Y = number of retrigs per line |
| `REV` | — | Reverse — play sample/slice backwards |
| `SLC` | XY | Slice player. X = play mode (0 = slice only, 1 = play through), Y = slice number (1–9) |
| `SLD` | XY | Slide Down. X = lines to slide over (1–9), Y = semitones down (1–9). Works on hold rows. |
| `SLU` | XY | Slide Up. X = lines to slide over (1–9), Y = semitones up (1–9). Works on hold rows. |
| `SWN` | 00–99 | Swing override (pattern-global). Directly sets the pattern's swing amount for the rest of this playthrough; resets to the pattern's snapshot swing at pattern start / loop start. |
| `SN1` | 00–99 | Send to channel 14. 00 = reset send, 01–99 = send percentage. Carries through hold rows until note-off. |
| `SN2` | 00–99 | Send to channel 15. 00 = reset send, 01–99 = send percentage. Carries through hold rows until note-off. |
| `SN3` | 00–99 | Send to channel 16. 00 = reset send, 01–99 = send percentage. Carries through hold rows until note-off. |
| `TRE` | XY | Tremolo. X = speed (0–9), Y = depth (0–9). Sine-wave volume LFO. Carries through hold rows. |
| `VIB` | XY | Vibrato. X = speed (0–9), Y = depth (0–9). Pitch LFO. Carries through hold rows. |
| `VOL` | 00–99 | Override volume. Carries through hold rows until note-off. |
| `ARC` | XY | Octave arp config. X = octave layers, Y = notes per line |

#### ARP — Arpeggio Detail

The arp cycles through root → root+X → root+Y semitones. Values 0–9 are chromatic semitones:

`0`=unison, `1`=m2, `2`=M2, `3`=m3, `4`=M3, `5`=P4, `6`=tritone, `7`=P5, `8`=m6, `9`=M6

ARP can be placed on a hold row to start arpeggiation mid-note.

#### BPM / SWN — Pattern-Global Tempo & Swing Overrides

Unlike most FX commands (which affect only the track/note they're placed on), `BPM` and `SWN` are **pattern-global**: they affect the whole pattern's timing, no matter which track carries the command. If more than one track has the command on the same row, only the lowest-numbered track's value is used.

Both commands automatically reset to the pattern's own saved value (the value shown on the transport bar / pattern settings) at the **start of playback** and every time the pattern **loops back to its start** — so a BPM/SWN ramp you build up during one pass never bleeds into the next.

**BPM** (`00`–`99`) is a signed nudge relative to whatever tempo is currently in effect, not the pattern's base tempo:

| Value | Meaning |
|---|---|
| `00` | Reset tempo to the pattern's own BPM right now |
| `01`–`50` | Add `+1` to `+50` BPM |
| `51`–`99` | Subtract `1` to `49` BPM (`99`=-1, `98`=-2, `97`=-3 … `51`=-49) |

Because it stacks, several `BPM` commands across a pattern can build a gradual tempo ramp (e.g. speeding up into a drop), and `BPM 00` is a quick way to snap back to the base tempo mid-pattern without waiting for a loop.

**SWN** (`00`–`99`) simply overrides the pattern's swing percentage directly — no +/- encoding, the value you enter *is* the new swing amount until the next `SWN` command, pattern restart, or loop.

#### SN1 / SN2 / SN3 — Send Channels

**SN1**, **SN2**, and **SN3** route a track's signal to auxiliary send channels (14, 15, and 16 respectively) for creating send-based effects chains like reverb or delay:

- `SN1` sends to **channel 14**
- `SN2` sends to **channel 15**
- `SN3` sends to **channel 16**

**Value encoding:**

| Value | Meaning |
|---|---|
| `00` | Reset send (stop sending to the auxiliary channel) |
| `01`–`99` | Send percentage (1–99%) of the signal to the auxiliary channel while maintaining the track's normal routing |

**Carry behaviour:**

Unlike most FX commands, `SN1/SN2/SN3` are **sticky**: they persist through subsequent hold rows and only reset when:
- Explicitly reset with `SN1 00`, `SN2 00`, or `SN3 00`
- A note-off (`===`) is encountered
- The pattern loops back to its start

This allows you to apply a send to multiple notes without re-entering the command on every row:

```
Row 1:  C-4 kick       | SN3 60  ← send to channel 16 at 60%
Row 2:  ... hold...    | (send continues automatically)
Row 3:  ... hold...    | (send continues automatically)
Row 4:  === note-off   | (send resets)
Row 5:  C-4 kick       | (no send, back to normal routing)
```

**Common use case:** Place a reverb or delay insert effect on channel 14, 15, or 16, then use `SN1`/`SN2`/`SN3` to send specific instruments or pattern sections to it.

**Mixer send sliders:** the per-track send sliders in the Mixer (SEND button → SENDS) set a constant send amount to channels 14–16. While an `SN` command is active on a track, its percentage replaces that track's slider for the same channel only; after a reset (`00`, note-off or pattern start) the slider amount applies again.

#### RET — Retrigger Volume Curves

| X digit | Curve |
|---|---|
| 0 | Flat (same volume each retrig) |
| 1 | Gentle fade — each retrig ×0.88 |
| 2 | Medium fade — each retrig ×0.72 |
| 3 | Strong fade — each retrig ×0.58 |
| 4 | Steep fade — each retrig ×0.42 |
| 5 | Flat (same as 0) |
| 6 | Gentle swell — each retrig ×1.08 |
| 7 | Medium swell — each retrig ×1.18 |
| 8 | Strong swell — each retrig ×1.32 |
| 9 | Steep swell — each retrig ×1.5 |

The first hit of each line plays at the row's volume, and each further retrig
in that line is multiplied by the factor again. For example, `RET 44` plays
four hits at roughly 100%, 42%, 18% and 7%. The curve restarts on every line.
Swells cannot go above full volume, so start them from a lower row volume.

#### SLU / SLD — Pitch Slide Detail

Slide Up and Slide Down linearly move the pitch over X rows by Y semitones. The slide is sample-accurate within each row.

- `SLU 23` — slide up 3 semitones over 2 rows
- `SLD 14` — slide down 4 semitones over 1 row

Placing SLU/SLD on a **hold row** slides from the currently held pitch, allowing pitch changes without retriggering the note.

#### VIB / TRE / GAT — LFO Carry Behaviour

All three LFO commands carry their speed and depth values forward through subsequent hold rows and stop when a note-off is reached. This means:

- Place the command on a **note row** to start the effect from the very beginning of the note.
- Place it on a **hold row** to add it mid-note without retriggering.
- Leave the hold rows bare — the last-set speed and depth stay active automatically.
- A `===` (note-off) resets the carry.

`VIB` and `TRE`/`GAT` are independent and can be combined on the same note: VIB modulates pitch while TRE/GAT modulates amplitude.

#### TRE — Tremolo Detail

Tremolo applies a **sine-wave** volume LFO. The volume oscillates smoothly between full and attenuated based on the depth setting.

- X = 0 → very slow (0.1 Hz); X = 9 → fast (≈20 Hz)
- Y = 0 → no effect; Y = 9 → maximum depth (volume dips to silence at the trough)

#### GAT — Gate Detail

Gate applies a **square-wave** volume LFO, creating a rhythmic stutter or gating effect. The volume switches abruptly between full and attenuated.

- Same speed (X) and depth (Y) encoding as TRE.
- At high depths, the signal cuts fully in and out — classic trance-gate / sidechain-compression imitation.
- At lower depths, the cuts are partial, producing a pumping texture.

---

### 8.2 Slice Shorthand Notes (Sampler)

On sampler tracks, notes C-0 through G#0 are proxy slice triggers and do not need an FX command. See [Section 6.1](#61-sampler) for the full table.

---

### 8.3 Legacy Slice Select (SLx)

The older `SL0`–`SL9` commands select a slice region by command code rather than value:

| Command | Value | Description |
|---|---|---|
| `SL0` | 00 = play through / 01 = stop at next slice | Select slice 0 (sample start) |
| `SL1`–`SL9` | 00 = play through / 01 = stop | Select slice 1–9 |

> These commands remain supported for compatibility. For new patterns, prefer the `SLC` command or the shorthand notes.

---

### 8.4 Mixer FX

Mixer FX commands automate the mixer from the pattern grid without touching the mixer screen.

| Command | Value | Description |
|---|---|---|
| `M01` | 00=unmute, >00=mute | Master mute |
| `M02` | 00–99 | Master volume |
| `Mx0` | — | Reset channel x to current mixer snapshot |
| `Mx1` | 00–99 | Channel x pan |
| `Mx2` | 00=off, >00=on | Channel x mute |
| `Mx3` | 00=off, >00=on | Channel x solo |
| `Mx4` | 00–99 | Channel x volume |

Where `x` is the channel number: `1`–`9` for tracks 1–9, `A`–`G` for tracks 10–16.

`M00` resets the entire mixer to the current UI snapshot.

---

### 8.5 Insert FX Commands

Insert FX commands automate parameters of an insert effect slot from the pattern.

Commands are written `F[S][N]`: `S` is the insert slot (1–6) on the track
where the command is placed, and `N` is the function (0–9). For example,
`F13 40` sets the main control of slot 1 to 40. Values 00–99 cover the
control's full range unless noted. The command picker only lists the
functions the slot's current effect supports.

Functions shared by every effect:

| Command | Control |
|---|---|
| `F[S]0` | Reset the slot to its saved mixer settings (value ignored; use 00) |
| `F[S]1` | Bypass: 00=off, 01–99=on |
| `F[S]6` | Dry level |
| `F[S]7` | Wet level |

Effect-specific functions:

| Effect | `F[S]2` | `F[S]3` | `F[S]4` | `F[S]5` | `F[S]8` | `F[S]9` |
|---|---|---|---|---|---|---|
| Reverb | Freeze (00=off, 01–99=on) | Room size | Damp | Width | — | — |
| Delay | — | Time (1–2000 ms) | Feedback | Hi-pass cutoff | — | — |
| Filter | Mode (00=LP, 01=HP, 02=BP) | Cutoff | Resonance | — | — | — |
| Distortion | Type (00=clip, 01–99=fold) | Drive | Tone | — | — | — |
| Bitcrusher | — | Bit depth | Sample rate | — | — | — |
| Clipper | — | Input gain | — | — | — | — |
| Chorus | Stereo (00=mono, 01–99=stereo) | Rate | Depth | Delay | — | — |
| Flanger | Stereo (00=mono, 01–99=stereo) | Rate | Depth | Delay | Feedback (00=-95%, 49/50≈0, 99=+95%) | — |
| Phaser | Stereo (00=mono, 01–99=stereo) | Rate (0.05–5 Hz) | Depth | Centre freq (200 Hz–4 kHz) | Feedback (00=-100%, 49/50≈0, 99=+100%) | — |
| EQ | — | Low gain | Mid gain | High gain | — | — |
| EQ-5 | — | Bass | Presence | Air | Warmth | Clarity |
| Compressor | Knee (00=hard, 01–99=soft) | Threshold | Ratio | Makeup gain | Attack | Release |
| Maximizer | — | Gain (00=0 dB, 99=+24 dB) | Ceiling (00=-12 dB, 99=0 dB) | Release (10–1000 ms) | — | — |
| Sidechain | Source track | Threshold | Duck amount | — | Attack | Release |

EQ gains map 00=-12 dB, 49/50≈0 dB, 99=+12 dB. EQ-5 gains map 00=-10 dB,
49/50≈0 dB, 99=+10 dB.

---

## 9. Insert Effects

Insert effects process the audio of a single channel in real time. Each slot has input gain, output gain, dry/wet, and bypass controls in addition to its own parameters.

### 9.1 Reverb

A Freeverb-based stereo reverb.

| Parameter | Range | Description |
|---|---|---|
| Room Size | 0–1 | Simulated room size / reverb length |
| Damp | 0–1 | High-frequency absorption (0 = bright, 1 = dark) |
| Width | 0–1 | Stereo width of the reverb tail |
| Dry | 0–1 | Level of the unprocessed signal |
| Wet | 0–1 | Level of the reverb return |
| Freeze | on/off | Hold the reverb tail indefinitely |

---

### 9.2 Delay

A stereo feedback delay with tempo-sync capability and a hi-pass filter on the feedback path.

| Parameter | Range | Description |
|---|---|---|
| Time | 1–2000 ms | Delay time (free mode) |
| Feedback | 0–0.95 | Feedback amount (higher = longer repeats) |
| HP Cutoff | 0–1 | Hi-pass filter on feedback (0 = off) |
| Dry | 0–1 | Dry signal level |
| Wet | 0–1 | Delayed signal level |
| Sync | FREE / SYNC | SYNC sets the time in pattern rows (1–64) instead of ms, using the current pattern's BPM and LPB (max 2000 ms) |

In SYNC mode the delay stays locked to the grid: when the tempo changes
(BPM or LPB edits, or song playback moving to a pattern with a different
tempo), the delay time follows automatically. Only the time is updated, so
feedback and other settings changed by pattern commands are kept. To set the time from a pattern, use `F[S]3`.

---

### 9.3 Filter

A state-variable filter (SVF) with three modes.

| Parameter | Range | Description |
|---|---|---|
| Mode | LP / HP / BP | Filter type |
| Cutoff | 0–1 | Filter frequency (~20 Hz – 20 kHz) |
| Resonance | 0–1 | Resonant peak at cutoff |

---

### 9.4 Distortion

A waveshaping distortion with a post-tone filter.

| Parameter | Range | Description |
|---|---|---|
| Drive | 0–1 | Input gain (higher = more clipping) |
| Tone | 0–1 | One-pole low-pass on the output (0 = dark, 1 = bright) |
| Type | Soft-clip / Fold | Waveshaper character |

---

## 10. Transport Bar

The transport bar sits at the bottom of every screen.

| Control | Description |
|---|---|
| Play / Stop | Start or stop playback |
| Loop | When active in pattern mode, the pattern loops continuously. Any changes made to notes, instruments, or settings during playback are picked up automatically at the start of the next loop iteration — no stop/restart required. This live looping applies only when Play is pressed on the **PATTERN** tab; pressing Play on SONG, INST or MIXER plays the arrangement instead, where edits are heard after Stop and Play. If rows are selected, only the selected range loops (see **Row Selection and Playback Range** in Section 4). |
| BPM | Tempo of the current pattern (20–300). Drag up or right to increase, down or left to decrease |
| BEATS | Number of beats in the current pattern (up to 99). It cannot be reduced below rows that contain data |
| LPB | Lines per beat (1–99). Can only be changed while the current pattern is empty |

---

## 11. Project Management

Projects are stored as folders on device storage.

### Structure

```
<project-folder>/
  <project-name>/
    project.json      — song, patterns, instruments
    *.wav             — any exported or recorded audio files
```

### Saving

Use **Song → Save Song** (or the menu icon). The project is written to `project.json` in the chosen project folder.

### Loading

Use **Song → Load Song** (menu or save/load panel) to open a scrollable bottom sheet listing all saved projects. Tap a project name to load it. The list shows every subfolder that contains a `project.json` (or legacy `song.json`) file. If the current song has unsaved changes, it is saved first; if that save fails, the other song is not opened and your changes stay on screen.

### Data Safety

- **Safe saves.** Each save also keeps a private backup copy of the newest save inside Stria's app storage. With a plain project folder the project file is replaced in a single step, so a failed save never leaves a half-written file.
- **Damaged project file.** If a project's `project.json` cannot be read, Stria loads the backup copy instead and tells you. The song stays marked unsaved until you save it again, which repairs the file.
- **Recovery after a crash.** Stria keeps a recovery snapshot of unsaved changes in its app storage (not in your project folder) every minute and whenever you leave the app. If the app was closed or killed before you saved, the next launch offers to **Restore** or **Discard** that work. Restoring does not overwrite your saved project until you save.
- **Leaving the app** never shows a dialog and never closes the app. If **Autosave** is on, the song is also saved at that moment when it has unsaved changes.

### Project Folder

Use **Choose Project Folder** to grant the app access to a folder via the Android Storage Access Framework. This permission persists across sessions.

### Export

Stop playback and choose **Song menu → Export…**. The Export window lets you pick:

- **Type**: **Mix** (the whole song as one stereo file) or **Stems** (one file per track routed to Master).
- **WAV format**: **16-bit** (smallest, CD quality, with dither), **24-bit** (default, best for mastering or sharing with other producers) or **32-bit float** (largest, never clips, for DAW work).
- **File name** (Mix only): starts as the song name. The file is saved in the project folder, and a file with the same name is replaced.

The window also shows the song length and warns when Mute/Solo is active or Master is muted. While **Song Plan** is ON, export is disabled: it currently renders the pattern list, not the Song Plan, so turn Song Plan OFF first.

#### Mix

**Mix** renders the full song offline to a stereo WAV file, including master processing and the current mute/solo settings. At 16-bit, a tiny amount of dither noise keeps quiet fades and reverb tails smooth instead of grainy; digital silence stays completely silent. 24-bit and 32-bit float need no dither.

Like stem export, WAV export streams audio to a temporary file and copies the completed file to your project folder, avoiding whole-song audio transfers through Flutter. The existing effect tail and final fade are preserved. Storage and export-length errors are reported instead of saving an incomplete render.

#### Stems

Stem rules:

- Every used master-routed track gets a stereo WAV in the chosen format. Tracks with no musical data and no incoming routing or parallel sends are skipped, based on the exported arrangement up to the first empty pattern, not audio loudness. Routed source tracks appear only within their destination bus. Chained/self routing is not supported.
- Track/bus effects, volume, pan, automation, sidechains and parallel send returns stay active. All stems render together.
- Mute and Solo are ignored; your mixer settings are preserved.
- **Master effects, volume, mute and safety limiter are excluded.** Recombined stems represent the unmastered mix, not necessarily the processed master.
- Files share a start time and duration, with a six-second tail faded over its last 250 ms. Longer tails are cut off.
- 32-bit float WAV retains headroom above 0 dBFS; 16-bit and 24-bit clip at 0 dBFS. Reduce levels if needed before playing in another application.

A new `stems_<timestamp>` folder inside your project contains files such as `Track_01_Bass.wav`. Existing exports are not overwritten. Wait for rendering and saving to finish.

---

*End of manual — version 0.1 draft*
