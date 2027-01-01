# Stria — User Manual: Mixer Screen

The Mixer screen provides a channel strip for each of the 16 tracks plus a master bus.

---

## Channel Strip

Each channel strip contains:

| Control | Range | Description |
|---|---|---|
| Volume fader | 0–99 | Channel output level |
| Pan knob | 0–99 (50 = centre) | Stereo position |
| Mute button | on/off | Silence the channel |
| Solo button | on/off | Isolate the channel |

Mute and Solo state is **global** — changes made here instantly reflect in the Song screen timeline and Pattern screen header.

## Insert Effect Slots

Each channel strip has up to **6 insert effect slots** in series. Each slot can hold one of the available effect types.

- Slots process in order: slot 1 → slot 2 → … → slot 6 → master bus.
- An empty slot passes audio through unchanged.
- Slots can be bypassed individually.

## Sends and Output (SEND button)

The button at the bottom of each strip (showing **MST** or **CH xx**) opens the send window. It has two parts:

- **SENDS (copy, dry signal stays)** — three sliders, **CH 14**, **CH 15** and **CH 16**, from 0–100%. Each slider sends a copy of the track (after its fader) to that return channel, while the track itself keeps playing to its output as before. Put a reverb or delay on channel 14–16 at 100% wet and use the sliders to choose how much of each track goes into it — like the sends in Renoise, Ableton or Reaper. Sliders work live; the window stays open until you tap **CLOSE**.
- **OUTPUT (where the track goes)** — **MASTER** or any other channel. This moves the *whole* track to that channel (a full reroute, nothing goes to master directly). Tapping a row picks it and closes the window.

Notes:

- The button reads e.g. **MST +S** when the track has any send above 0%.
- Channels 14–16 don't show the SENDS sliders (returns don't send onwards). A channel that receives sends always plays to Master, and its SEND button is disabled.
- If the OUTPUT is already CH 14, 15 or 16, that same slider shows **OUT** and is disabled — the whole track is already going there.
- An `SN1`/`SN2`/`SN3` pattern command overrides the slider for its channel while it is active, then the slider amount comes back.
- Send amounts are saved with the project and apply to the whole song. Older projects load with all sends at 0% and sound exactly as before.

## Master Bus

The master strip sits at the far right. It has volume and mute controls and shares the same insert slot system.
