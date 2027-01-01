import 'note_value.dart';

/// Drum mode velocity state — controls rendering in pill.
enum DrumVelocity {
  default_,  // 0: no gradient, volume null
  accent,    // 1: gradient top, volume 99
  half,      // 2: gradient bottom, volume 50
}

/// One FX slot: command byte + value byte. Both nullable (empty = not set).
class FxSlot {
  int? command; // 0x00–0xFF, null = empty
  int? value; // 0x00–0xFF, null = empty

  FxSlot({this.command, this.value});

  FxSlot copyWith({int? Function()? command, int? Function()? value}) => FxSlot(
    command: command != null ? command() : this.command,
    value: value != null ? value() : this.value,
  );

  Map<String, dynamic> toJson() => {'cmd': command, 'val': value};

  factory FxSlot.fromJson(Map<String, dynamic> j) =>
      FxSlot(command: j['cmd'] as int?, value: j['val'] as int?);

  /// 2-char hex display, or '--' if empty.
  static String hexDisplay(int? v) =>
      v == null ? '--' : v.toRadixString(16).toUpperCase().padLeft(2, '0');

  /// Display FX value as 0-99 for most commands, or hex (0-11, 0-11) for ARP.
  /// Pass [command] to determine the format. If null, defaults to decimal.
  static String fxValueDisplay(int? v, {int? command}) {
    if (v == null) return '--';
    // ARP (command 0) shows X and Y as hex nibbles (0-11 for chromatic notes)
    if (command == 0) {
      final clamped = v.clamp(0, 255);
      final x = (clamped >> 4) & 0x0F;
      final y = clamped & 0x0F;
      return '${x.toRadixString(16).toUpperCase()}${y.toRadixString(16).toUpperCase()}';
    }
    // All other commands: display as 0-99 decimal
    return v.clamp(0, 99).toString().padLeft(2, '0');
  }
}

/// Fixed command ID → 3-letter display name.
/// IDs are stable: inserting a new entry never shifts any existing command.
/// Mixer (32–194), insert FX (kFxInsertStart–kFxInsertEnd), and Pxx params
/// (kFxPParamStart–kFxPParamEnd) are resolved by their own helpers first.
/// To add a new FX command: pick an unused ID above 206 and add it here.
const Map<int, String> kFxCommandNames = {
  // ── Classic FX (0–9) ─────────────────────────────────────────────────
   0: 'ARP', //  arpeggio
   1: 'CHA', //  chance
   2: 'DEL', //  delay
   3: 'KIL', //  kill note
   4: 'PAN', //  stereo pan
   5: 'RAN', //  randomise
   6: 'RET', //  retrigger
   7: 'REV', //  reverse
   8: 'VIB', //  vibrato
   9: 'VOL', //  volume ramp
  // ── Instrument synth FX (10–15) ──────────────────────────────────────
  10: 'A01',  11: 'A02',  12: 'A03',  13: 'A04',  14: 'A05',  15: 'A06',
  // ── Instrument sample FX (16–21) ─────────────────────────────────────
  16: 'S01',  17: 'S02',  18: 'S03',  19: 'S04',  20: 'S05',  21: 'S06',
  // ── Sample slice select (22–31) ──────────────────────────────────────
  22: 'SL0',  23: 'SL1',  24: 'SL2',  25: 'SL3',  26: 'SL4',
  27: 'SL5',  28: 'SL6',  29: 'SL7',  30: 'SL8',  31: 'SL9',
  // ── Mixer (32–194) — handled by isMixerValueCommand / mixerValueName ─
  // (no entries here; adding them would be unreachable)
  // ── Arp config / slice command (203–204) ─────────────────────────────
  203: 'ARC', // arp config: X=octave layers, Y=notes per line
  204: 'SLC', // slice command: X=mode (0=slice,1=thru), Y=slice index
  // ── New classic FX — add below; IDs never shift existing entries ──────
  205: 'SLU', // slide up:   X=lines, Y=semitones
  206: 'SLD', // slide down: X=lines, Y=semitones
  207: 'TRE', // tremolo: XY speed+depth, sine wave volume LFO
  208: 'GAT', // gate: XY speed+depth, square wave volume LFO
  209: 'BPM', // tempo nudge: 00=reset, 01-50=+1..+50, 51-99=-49..-1
  210: 'SWN', // swing override: 00-99, resets to pattern swing at start/loop
  211: 'SN1', // send to channel 14: 00=reset, 01-99=percentage
  212: 'SN2', // send to channel 15: 00=reset, 01-99=percentage
  213: 'SN3', // send to channel 16: 00=reset, 01-99=percentage
  214: 'RNI', // random instrument: pick from current to Y
};

/// Fixed command ID → full description string. Same key space as kFxCommandNames.
/// Mixer and insert FX descriptions come from their own helper functions.
const Map<int, String> kFxCommandDescriptions = {
   0: 'Arpeggio — XY: X=1st interval, Y=2nd interval (1-9 = semitones above root)',
   1: 'Chance — 00=never play, 99=always play, 50=50% chance',
   2: 'Delay — 00=line start, 99=line end (note-on offset within row)',
   3: 'Kill — cut note at % through row (00=immediate, 99=end of row)',
   4: 'Pan — set stereo position (00=left, 50=centre, 99=right)',
   5: 'Random slice — 00=off, 01-99=chance % to pick a random active slice',
   6: 'Retrigger — XY: X=volume curve, Y=retrigs per line',
   7: 'Reverse — play sample/slice backwards',
   8: 'Vibrato — XY: X=speed (0-9), Y=depth (0-9), pitch LFO',
   9: 'Volume — set level for this row only (00=silent, 99=full)',
  10: 'Synth FX A01 (reserved)',
  11: 'Synth FX A02 (reserved)',
  12: 'Synth FX A03 (reserved)',
  13: 'Synth FX A04 (reserved)',
  14: 'Synth FX A05 (reserved)',
  15: 'Synth FX A06 (reserved)',
  16: 'Sample FX S01 (reserved)',
  17: 'Sample FX S02 (reserved)',
  18: 'Sample FX S03 (reserved)',
  19: 'Sample FX S04 (reserved)',
  20: 'Sample FX S05 (reserved)',
  21: 'Sample FX S06 (reserved)',
  22: 'Select Slice 0 (sample start)',
  23: 'Select Slice 1',
  24: 'Select Slice 2',
  25: 'Select Slice 3',
  26: 'Select Slice 4',
  27: 'Select Slice 5',
  28: 'Select Slice 6',
  29: 'Select Slice 7',
  30: 'Select Slice 8',
  31: 'Select Slice 9',
  // Mixer (32–194) descriptions → mixerValueDescription(cmd)
  203: 'Arp config XY (X=octave layers, Y=notes/line, Y0=full cycle)',
  204: 'Slice command — XY: X=mode (0=slice, 1=thru), Y=slice (1-9)',
  205: 'Slide Up — XY: X=lines to slide over (1-9), Y=semitones up (1-9)',
  206: 'Slide Down — XY: X=lines to slide over (1-9), Y=semitones down (1-9)',
  207: 'Tremolo — XY: X=speed (0-9), Y=depth (0-9), sine wave volume LFO',
  208: 'Gate — XY: X=speed (0-9), Y=depth (0-9), square wave volume gate',
  209: 'Tempo — 00=reset to pattern BPM, 01-50=+1..+50, 51-99=-49..-1 (stacks on current tempo)',
  210: 'Swing — 00-99: overrides pattern swing amount (resets to pattern swing at start/loop)',
  211: 'Send 1 — send to channel 14: 00=reset, 01-99=send percentage (carries through hold rows)',
  212: 'Send 2 — send to channel 15: 00=reset, 01-99=send percentage (carries through hold rows)',
  213: 'Send 3 — send to channel 16: 00=reset, 01-99=send percentage (carries through hold rows)',
  214: 'Random Instrument — Y=upper limit (pick random from current instrument to Y)',
  // ── Add new FX descriptions below ────────────────────────────────────
};

/// FX command ID constants — match the keys in kFxCommandNames / kFxCommandDescriptions.
/// These are the stable integers stored in pattern data. Never renumber them.
const int kFxARP =   0;
const int kFxCHA =   1;
const int kFxDEL =   2;
const int kFxKIL =   3;
const int kFxPAN =   4;
const int kFxRAN =   5;
const int kFxRET =   6;
const int kFxREV =   7;
const int kFxVIB =   8;
const int kFxVOL =   9;
// Instrument FX: A-series (10–15), S-series (16–21)
// Slice select: SL0 (22) … SL9 (31)
const int kFxSL0 =  22;
const int kFxSL9 =  31;
// Mixer (32–194) handled by isMixerValueCommand / mixerValueName
const int kFxARC = 203; // arp config
const int kFxSLC = 204; // slice command
const int kFxSLU = 205; // slide up:   X=lines, Y=semitones
const int kFxSLD = 206; // slide down: X=lines, Y=semitones
const int kFxTRE = 207; // tremolo: XY speed+depth, sine wave volume LFO
const int kFxGAT = 208; // gate: XY speed+depth, square wave volume LFO
const int kFxBPM = 209; // tempo nudge: 00=reset, 01-50=+1..+50, 51-99=-49..-1
const int kFxSWN = 210; // swing override: 00-99, resets to pattern swing at start/loop
const int kFxSN1 = 211; // send to channel 14: 00=reset, 01-99=percentage
const int kFxSN2 = 212; // send to channel 15: 00=reset, 01-99=percentage
const int kFxSN3 = 213; // send to channel 16: 00=reset, 01-99=percentage
const int kFxRNI = 214; // random instrument: Y=upper instrument limit
// → To add a new FX: pick an ID > 214, add to kFxCommandNames + kFxCommandDescriptions
const int kFxInsertStart = 340;
const int kFxInsertEnd = 399; // 6 slots × 10 functions (0–9) = 60 commands

// Instrument parameter automation (Pxx).
// P00 = reset to snapshot. P01–P99 = per-type param slots.
// Sampler:  P01=start, P02=end, P03=pitch, P04=volume, P05=attack, P06=release, P07=loop
//           P12=loopStart, P13=loopEnd
// Synth:    P01=volume, P02=attack, P03=decay, P04=sustain, P05=release,
//           P06=cutoff, P07=resonance, P08=drive, P09=detune, P10=glide,
//           P11=lfoRate, P12=lfoDepth, P13=waveform
const int kFxPParamStart = 240; // P00
const int kFxPParamEnd = 339; // P99

bool isPParamCommand(int? cmd) =>
    cmd != null && cmd >= kFxPParamStart && cmd <= kFxPParamEnd;

bool isMixerValueCommand(int? cmd) => cmd != null && cmd >= 32 && cmd <= 194;

String _mixerChannelCode(int channel) {
  if (channel <= 9) return '$channel';
  final letter = String.fromCharCode('A'.codeUnitAt(0) + (channel - 10));
  return letter;
}

String mixerValueName(int cmd) {
  if (cmd == 194) return 'M00';
  if (cmd == 32) return 'M01';
  if (cmd == 33) return 'M02';
  final offset = cmd - 34;
  if (offset < 0) {
    return cmd.toRadixString(16).toUpperCase().padLeft(3, '0');
  }
  final channel = (offset ~/ 10) + 1;
  final slot = (offset % 10) + 1;
  if (channel < 1 || channel > 16) {
    return cmd.toRadixString(16).toUpperCase().padLeft(3, '0');
  }
  final slotCode = slot == 10 ? '0' : '$slot';
  return 'M${_mixerChannelCode(channel)}$slotCode';
}

String mixerValueDescription(int cmd) {
  if (cmd == 194) return 'Master reset — re-apply current mixer snapshot';
  if (cmd == 32) return 'Master mute (00=off, >00=on)';
  if (cmd == 33) return 'Master volume (00-99)';
  final offset = cmd - 34;
  final channel = (offset ~/ 10) + 1;
  final slot = (offset % 10) + 1;
  if (channel < 1 || channel > 16) return '';
  switch (slot) {
    case 1:
      return 'Channel $channel pan (00=left, 50=centre, 99=right)';
    case 2:
      return 'Channel $channel mute (00=off, >00=on)';
    case 3:
      return 'Channel $channel solo (00=off, >00=on)';
    case 4:
      return 'Channel $channel volume (00-99)';
    case 10:
      return 'Channel $channel reset — re-apply current mixer snapshot';
    default:
      return 'Channel $channel reserved ${mixerValueName(cmd)}';
  }
}

String mixerValueShortLabel(int cmd) {
  if (cmd == 194) return 'RESET';
  if (cmd == 32) return 'MUTE';
  if (cmd == 33) return 'VOL';

  final offset = cmd - 34;
  final slot = (offset % 10) + 1;
  switch (slot) {
    case 1:
      return 'PAN';
    case 2:
      return 'MUTE';
    case 3:
      return 'SOLO';
    case 4:
      return 'VOL';
    case 10:
      return 'RESET';
    default:
      return 'RES';
  }
}

/// Returns 0 for P00, 1 for P01, …, 99 for P99.  -1 if not a Pxx command.
int pParamIndex(int? cmd) =>
    (cmd != null && isPParamCommand(cmd)) ? cmd - kFxPParamStart : -1;

String fxInsertFunctionName(int function) {
  switch (function) {
    case 0:
      return 'reset';
    case 1:
      return 'bypass';
    case 2:
      return 'mode / toggle';
    case 3:
      return 'main param';
    case 4:
      return 'secondary param';
    case 5:
      return 'third param';
    case 6:
      return 'dry mix';
    case 7:
      return 'wet mix';
    case 8:
      return 'extra param D';
    case 9:
      return 'extra param E';
    default:
      return 'unknown';
  }
}

// Keep the legacy ID in song files and native transport.
String insertEffectDisplayName(String effectName) =>
    effectName == 'LIMITER' ? 'CLIPPER' : effectName;

String fxInsertFunctionNameForEffect(String? effectName, int function) {
  final fx = (effectName ?? '').toUpperCase();
  switch (function) {
    case 0:
      return 'Reset to snapshot';
    case 1:
      return 'Bypass on/off';
    case 6:
      return 'Dry mix';
    case 7:
      return 'Wet mix';
  }
  switch (fx) {
    case 'REVERB':
      switch (function) {
        case 2:
          return 'Freeze';
        case 3:
          return 'Room size';
        case 4:
          return 'Damp';
        case 5:
          return 'Width';
      }
      break;
    case 'DELAY':
      switch (function) {
        case 2:
          return 'Sync';
        case 3:
          return 'Timing';
        case 4:
          return 'Feedback';
        case 5:
          return 'High-pass cutoff';
      }
      break;
    case 'FILTER':
      switch (function) {
        case 2:
          return 'Mode (LP/HP/BP)';
        case 3:
          return 'Cutoff';
        case 4:
          return 'Resonance';
      }
      break;
    case 'DISTORTION':
      switch (function) {
        case 2:
          return 'Type (clip/fold)';
        case 3:
          return 'Drive';
        case 4:
          return 'Tone';
      }
      break;
    case 'BITCRUSHER':
      switch (function) {
        case 3:
          return 'Bit depth';
        case 4:
          return 'Sample rate';
      }
      break;
    case 'LIMITER':
      switch (function) {
        case 3:
          return 'Input gain';
      }
      break;
    case 'MAXIMIZER':
      switch (function) {
        case 3:
          return 'Gain';
        case 4:
          return 'Ceiling';
        case 5:
          return 'Release';
      }
      break;
    case 'CHORUS':
    case 'FLANGER':
      switch (function) {
        case 2:
          return 'Stereo mode';
        case 3:
          return 'Rate';
        case 4:
          return 'Depth';
        case 5:
          return 'Delay';
        case 8:
          if (fx == 'FLANGER') return 'Feedback';
      }
      break;
    case 'PHASER':
      switch (function) {
        case 2:
          return 'Stereo mode';
        case 3:
          return 'Rate';
        case 4:
          return 'Depth';
        case 5:
          return 'Center freq';
        case 8:
          return 'Feedback';
      }
      break;
    case 'EQ-5':
      switch (function) {
        case 3: return 'Bass gain';
        case 4: return 'Presence gain';
        case 5: return 'Air gain';
        case 8: return 'Warmth gain';
        case 9: return 'Clarity gain';
      }
      break;
    case 'EQ':
      switch (function) {
        case 3:
          return 'Low gain';
        case 4:
          return 'Mid gain';
        case 5:
          return 'High gain';
      }
      break;
    case 'COMPRESSOR':
      switch (function) {
        case 2:
          return 'Knee';
        case 3:
          return 'Threshold';
        case 4:
          return 'Ratio';
        case 5:
          return 'Makeup gain';
        case 8:
          return 'Attack';
        case 9:
          return 'Release';
      }
      break;
    case 'SIDECHAIN':
      switch (function) {
        case 2:
          return 'Source track';
        case 3:
          return 'Threshold';
        case 4:
          return 'Duck amount';
        case 8:
          return 'Attack';
        case 9:
          return 'Release';
      }
      break;
  }
  return fxInsertFunctionName(function);
}

String fxInsertFunctionHintForEffect(String? effectName, int function) {
  final name = fxInsertFunctionNameForEffect(effectName, function);
  final fx = (effectName ?? '').toUpperCase();
  if (fx == 'FLANGER' && function == 8) {
    return '$name - 00=-95%, 49/50=near zero, 99=+95% (ends clamped)';
  }
  if (fx == 'PHASER') {
    switch (function) {
      case 2:
        return '$name - 00=mono, 01-99=stereo';
      case 3:
        return '$name - 00=0.05 Hz, 99=5 Hz';
      case 5:
        return '$name - 00=200 Hz, 99=4 kHz';
      case 8:
        return '$name - 00=-100%, 49/50=near zero, 99=+100%';
    }
  }
  if (fx == 'EQ-5' && {3, 4, 5, 8, 9}.contains(function)) {
    return '$name - 00=-10 dB, 49/50=near zero, 99=+10 dB';
  }
  if (fx == 'MAXIMIZER') {
    switch (function) {
      case 3:
        return '$name - 00=0 dB, 99=+24 dB';
      case 4:
        return '$name - 00=-12 dB, 99=0 dB';
      case 5:
        return '$name - 00=10 ms, 99=1000 ms';
    }
  }
  if (fx == 'EQ' && {3, 4, 5}.contains(function)) {
    return '$name - 00=-12 dB, 49/50=near zero, 99=+12 dB';
  }
  if (function == 2) {
    switch (fx) {
      case 'FILTER':
        return '$name - 00=LP, 01=HP, 02=BP';
      case 'DISTORTION':
        return '$name - 00=clip, 01-99=fold';
      case 'COMPRESSOR':
        return '$name - 00=hard, 01-99=soft';
    }
  }
  switch (function) {
    case 0:
      return '$name - trigger command (value ignored; use 00)';
    case 1:
      return '$name - 00=off, 01-99=on';
    case 2:
      return '$name - mode/select (00-99)';
    case 3:
    case 4:
    case 5:
    case 6:
    case 7:
    case 8:
    case 9:
      return '$name - 00-99 amount';
    default:
      return '$name - 00-99';
  }
}

String fxInsertFunctionShortLabelForEffect(String? effectName, int function) {
  final fx = (effectName ?? '').toUpperCase();
  switch (function) {
    case 0:
      return 'RESET';
    case 1:
      return 'BYP';
    case 6:
      return 'DRY';
    case 7:
      return 'WET';
  }

  switch (fx) {
    case 'REVERB':
      switch (function) {
        case 2:
          return 'FREEZE';
        case 3:
          return 'ROOM';
        case 4:
          return 'DAMP';
        case 5:
          return 'WIDTH';
      }
      break;
    case 'DELAY':
      switch (function) {
        case 2:
          return 'SYNC';
        case 3:
          return 'TIME';
        case 4:
          return 'FDBK';
        case 5:
          return 'HP';
      }
      break;
    case 'FILTER':
      switch (function) {
        case 2:
          return 'MODE';
        case 3:
          return 'CUTOFF';
        case 4:
          return 'RESO';
      }
      break;
    case 'DISTORTION':
      switch (function) {
        case 2:
          return 'TYPE';
        case 3:
          return 'DRIVE';
        case 4:
          return 'TONE';
      }
      break;
    case 'BITCRUSHER':
      switch (function) {
        case 3:
          return 'BITS';
        case 4:
          return 'RATE';
      }
      break;
    case 'LIMITER':
      if (function == 3) return 'PUSH';
      break;
    case 'MAXIMIZER':
      switch (function) {
        case 3:
          return 'GAIN';
        case 4:
          return 'CEIL';
        case 5:
          return 'REL';
      }
      break;
    case 'CHORUS':
    case 'FLANGER':
      switch (function) {
        case 2:
          return 'STEREO';
        case 3:
          return 'RATE';
        case 4:
          return 'DEPTH';
        case 5:
          return 'DELAY';
        case 8:
          if (fx == 'FLANGER') return 'FDBK';
      }
      break;
    case 'PHASER':
      switch (function) {
        case 2:
          return 'STEREO';
        case 3:
          return 'RATE';
        case 4:
          return 'DEPTH';
        case 5:
          return 'FREQ';
        case 8:
          return 'FDBK';
      }
      break;
    case 'EQ-5':
      switch (function) {
        case 3: return 'BASS';
        case 4: return 'PRES';
        case 5: return 'AIR';
        case 8: return 'WARMTH';
        case 9: return 'CLARITY';
      }
      break;
    case 'EQ':
      switch (function) {
        case 3:
          return 'LOW';
        case 4:
          return 'MID';
        case 5:
          return 'HIGH';
      }
      break;
    case 'COMPRESSOR':
      switch (function) {
        case 2:
          return 'KNEE';
        case 3:
          return 'THRESH';
        case 4:
          return 'RATIO';
        case 5:
          return 'MAKEUP';
        case 8:
          return 'ATTACK';
        case 9:
          return 'RELEASE';
      }
      break;
    case 'SIDECHAIN':
      switch (function) {
        case 2:
          return 'SRC';
        case 3:
          return 'THRESH';
        case 4:
          return 'DUCK';
        case 8:
          return 'ATTACK';
        case 9:
          return 'RELEASE';
      }
      break;
  }

  return fxInsertFunctionName(function).toUpperCase();
}

bool fxInsertFunctionIsUsedForEffect(String? effectName, int function) {
  // Common insert controls available for all effects.
  if (function == 0 || function == 1 || function == 6 || function == 7) {
    return true;
  }

  final fx = (effectName ?? '').toUpperCase();
  switch (fx) {
    case 'REVERB':
    case 'CHORUS':
      return function >= 2 && function <= 5;
    case 'DELAY':
      // F[S]2 (sync flag) has no audible effect in the engine, so hide it.
      return function >= 3 && function <= 5;
    case 'FILTER':
    case 'DISTORTION':
      return function >= 2 && function <= 4;
    case 'BITCRUSHER':
      return function >= 3 && function <= 4;
    case 'EQ':
    case 'MAXIMIZER':
      return function >= 3 && function <= 5;
    case 'COMPRESSOR':
      return (function >= 2 && function <= 5) || function == 8 || function == 9;
    case 'LIMITER':
      return function == 3;
    case 'FLANGER':
    case 'PHASER':
      return (function >= 2 && function <= 5) || function == 8;
    case 'EQ-5':
      return (function >= 3 && function <= 5) || function == 8 || function == 9;
    case 'SIDECHAIN':
      return (function >= 2 && function <= 4) || function == 8 || function == 9;
    default:
      // Unknown effect: keep full function set visible for safety.
      return function >= 0 && function <= 9;
  }
}

bool isInsertFxCommand(int? cmd) =>
    cmd != null && cmd >= kFxInsertStart && cmd <= kFxInsertEnd;

int fxInsertCommand(int slotNumber, int function) {
  final safeSlot = slotNumber.clamp(1, 6);
  final safeFunction = function.clamp(0, 9);
  return kFxInsertStart + ((safeSlot - 1) * 10) + safeFunction;
}

int fxInsertSlotFromCommand(int cmd) => ((cmd - kFxInsertStart) ~/ 10) + 1;

int fxInsertFunctionFromCommand(int cmd) => (cmd - kFxInsertStart) % 10;

/// Returns the 3-letter FX command name, or '---' if null/unknown.
String fxCommandName(int? cmd) {
  if (cmd == null) return '---';
  if (isMixerValueCommand(cmd)) {
    return mixerValueName(cmd);
  }
  if (isInsertFxCommand(cmd)) {
    return 'F${fxInsertSlotFromCommand(cmd)}${fxInsertFunctionFromCommand(cmd)}';
  }
  if (isPParamCommand(cmd)) {
    return 'P${pParamIndex(cmd).toString().padLeft(2, '0')}';
  }
  return kFxCommandNames[cmd] ??
      cmd.toRadixString(16).toUpperCase().padLeft(3, '0');
}

/// Returns the description for an FX command.
String fxCommandDescription(int? cmd) {
  if (cmd == null) return '';
  if (isMixerValueCommand(cmd)) {
    return mixerValueDescription(cmd);
  }
  if (isInsertFxCommand(cmd)) {
    final slot = fxInsertSlotFromCommand(cmd);
    final function = fxInsertFunctionFromCommand(cmd);
    return 'Own-channel insert slot $slot — F$slot$function = ${fxInsertFunctionName(function)}';
  }
  if (isPParamCommand(cmd)) {
    final idx = pParamIndex(cmd);
    if (idx == 0) {
      return 'P00 — reset instrument params to original slider values';
    }
    return 'P${idx.toString().padLeft(2, '0')} — instrument param (meaning set by instrument type in IN cell)';
  }
  return kFxCommandDescriptions[cmd] ?? '';
}

/// One row in a track: note + instrument + volume + pan + 3 FX slots.
class TrackerCell {
  NoteValue note;
  int? instrument; // 0x00–0xFF, null = empty
  int? volume; // 0x00–0xFF, null = empty (FF = max)
  int? pan; // 0x00–0xFF, null = empty (80 = centre)
  DrumVelocity drumVelocity; // drum mode velocity state (default_/accent/half)
  List<FxSlot> fxSlots; // always length 3

  TrackerCell({
    NoteValue? note,
    this.instrument,
    this.volume,
    this.pan,
    this.drumVelocity = DrumVelocity.default_,
    List<FxSlot>? fxSlots,
  }) : note = note ?? NoteValue.empty,
       fxSlots = _ensureThreeSlots(fxSlots ?? List.generate(3, (_) => FxSlot()));

  static List<FxSlot> _ensureThreeSlots(List<FxSlot> slots) {
    // Ensure exactly 3 slots
    while (slots.length < 3) {
      slots.add(FxSlot());
    }
    if (slots.length > 3) {
      slots = slots.sublist(0, 3);
    }
    return slots;
  }

  static TrackerCell empty() => TrackerCell();

  bool get isEmpty =>
      note.isEmpty &&
      instrument == null &&
      volume == null &&
      fxSlots.every((slot) => slot.command == null && slot.value == null);

  TrackerCell copy() => TrackerCell(
    note: note,
    instrument: instrument,
    volume: volume,
    pan: pan,
    drumVelocity: drumVelocity,
    fxSlots: fxSlots
        .map((f) => FxSlot(command: f.command, value: f.value))
        .toList(),
  );

  Map<String, dynamic> toJson() => {
    'note': note.scrollIndex,
    'inst': instrument,
    'vol': volume,
    'pan': pan,
    'vel': drumVelocity.index,
    'fx': fxSlots.map((f) => f.toJson()).toList(),
  };

  factory TrackerCell.fromJson(Map<String, dynamic> j) {
    List<FxSlot> slots =
        (j['fx'] as List<dynamic>?)
            ?.map((e) => FxSlot.fromJson(e as Map<String, dynamic>))
            .toList() ??
        List.generate(3, (_) => FxSlot());
    final velIndex = (j['vel'] as int?) ?? 0;
    final vel = velIndex >= 0 && velIndex < DrumVelocity.values.length
        ? DrumVelocity.values[velIndex]
        : DrumVelocity.default_;
    // Ensure fxSlots always has exactly 3 slots via the constructor's helper
    return TrackerCell(
      note: NoteValue.fromScrollIndex((j['note'] as int?) ?? 0),
      instrument: j['inst'] as int?,
      volume: j['vol'] as int?,
      pan: j['pan'] as int?,
      drumVelocity: vel,
      fxSlots: slots,
    );
  }
}

/// Column indices used throughout the UI.
enum CellColumn {
  note, // 0
  instrument, // 1
  volume, // 2
  fx0cmd, // 3
  fx0val, // 4
  fx1cmd, // 5
  fx1val, // 6
  fx2cmd, // 7
  fx2val, // 8
}

extension CellColumnLabel on CellColumn {
  String get header {
    switch (this) {
      case CellColumn.note:
        return 'NOTE';
      case CellColumn.instrument:
        return 'IN';
      case CellColumn.volume:
        return 'VL';
      case CellColumn.fx0cmd:
        return 'FX1';
      case CellColumn.fx0val:
        return '';
      case CellColumn.fx1cmd:
        return 'FX2';
      case CellColumn.fx1val:
        return '';
      case CellColumn.fx2cmd:
        return 'FX3';
      case CellColumn.fx2val:
        return '';
    }
  }

  bool get isNote => this == CellColumn.note;
  bool get isInstrument => this == CellColumn.instrument;
}
