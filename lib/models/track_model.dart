import 'cell.dart';
import 'note_value.dart';

const int kDefaultRowsPerPattern = 64;
const int kMaxTracks = 16;
const int kDefaultTracks = 16;
const int kFxSlots = 3;

/// Mixer sends go to these return channels (1-based), matching SN1/SN2/SN3.
const List<int> kReturnChannels = [14, 15, 16];

class TrackModel {
  String name;
  bool collapsed;
  double mixerVolume; // 0..1
  double mixerPan; // -1..1
  bool mixerMute;
  bool mixerSolo;
  int sendChannel; // 0=master, 1-16=send to that channel number (1-based)
  // Parallel send amounts (0..1) to kReturnChannels; the dry signal keeps
  // going to [sendChannel].
  List<double> sendLevels;
  List<TrackerCell> cells;

  TrackModel({
    required this.name,
    this.collapsed = false,
    this.mixerVolume = 0.8,
    this.mixerPan = 0.0,
    this.mixerMute = false,
    this.mixerSolo = false,
    this.sendChannel = 0,
    List<double>? sendLevels,
    int rowCount = kDefaultRowsPerPattern,
    List<TrackerCell>? cells,
  }) : sendLevels = normalizeSendLevels(sendLevels),
       cells = cells ?? List.generate(rowCount, (_) => TrackerCell.empty());

  static List<double> normalizeSendLevels(List<num>? levels) =>
      List.generate(kReturnChannels.length, (k) {
        final v = levels != null && k < levels.length
            ? levels[k].toDouble()
            : 0.0;
        return v.isFinite ? v.clamp(0.0, 1.0) : 0.0;
      });

  void resizeRows(int rowCount) {
    final target = rowCount.clamp(1, 9801);
    if (cells.length == target) return;
    if (cells.length < target) {
      cells.addAll(
        List.generate(target - cells.length, (_) => TrackerCell.empty()),
      );
      return;
    }
    cells = cells.sublist(0, target);
  }

  // ── Cell mutation helpers ────────────────────────────────────────────────

  void setNote(int row, NoteValue note) {
    cells[row].note = note;
  }

  void setInstrument(int row, int? value) {
    cells[row].instrument = value?.clamp(0, 99);
  }

  void setVolume(int row, int? value) {
    cells[row].volume = value;
  }

  void setPan(int row, int? value) {
    cells[row].pan = value;
  }

  void setFxCommand(int row, int fxIndex, int? value) {
    cells[row].fxSlots[fxIndex].command = value;
  }

  void setFxValue(int row, int fxIndex, int? value) {
    cells[row].fxSlots[fxIndex].value = value;
  }

  Map<String, dynamic> toJson() => {
    'name': name,
    'collapsed': collapsed,
    'mixVol': mixerVolume,
    'mixPan': mixerPan,
    'mixMute': mixerMute,
    'mixSolo': mixerSolo,
    'sendCh': sendChannel,
    if (sendLevels.any((v) => v > 0)) 'sends': sendLevels,
    'cells': cells.map((c) => c.toJson()).toList(),
  };

  factory TrackModel.fromJson(Map<String, dynamic> j) => TrackModel(
    name: j['name'] as String,
    collapsed: (j['collapsed'] as bool?) ?? false,
    mixerVolume: ((j['mixVol'] as num?)?.toDouble() ?? 0.8).clamp(0.0, 1.0),
    mixerPan: ((j['mixPan'] as num?)?.toDouble() ?? 0.0).clamp(-1.0, 1.0),
    mixerMute: (j['mixMute'] as bool?) ?? false,
    mixerSolo: (j['mixSolo'] as bool?) ?? false,
    sendChannel: ((j['sendCh'] as int?) ?? 0).clamp(0, kMaxTracks),
    sendLevels: normalizeSendLevels(
      (j['sends'] as List<dynamic>?)?.whereType<num>().toList(),
    ),
    cells: (j['cells'] as List<dynamic>)
        .map((e) => TrackerCell.fromJson(e as Map<String, dynamic>))
        .toList(),
  );

  /// Read the current numeric value for [column] at [row].
  /// Returns null when the field is empty.
  int? readColumnValue(int row, CellColumn column) {
    final cell = cells[row];
    switch (column) {
      case CellColumn.note:
        return cell.note.scrollIndex;
      case CellColumn.instrument:
        return cell.instrument;
      case CellColumn.volume:
        return cell.volume;
      case CellColumn.fx0cmd:
        return cell.fxSlots[0].command;
      case CellColumn.fx0val:
        return cell.fxSlots[0].value;
      case CellColumn.fx1cmd:
        return cell.fxSlots[1].command;
      case CellColumn.fx1val:
        return cell.fxSlots[1].value;
      case CellColumn.fx2cmd:
        return cell.fxSlots[2].command;
      case CellColumn.fx2val:
        return cell.fxSlots[2].value;
    }
  }

  /// Write a numeric value for [column] at [row].
  void writeColumnValue(int row, CellColumn column, int? v) {
    switch (column) {
      case CellColumn.note:
        setNote(row, NoteValue.fromScrollIndex(v ?? 0));
        break;
      case CellColumn.instrument:
        cells[row].instrument = v?.clamp(0, 99);
        break;
      case CellColumn.volume:
        cells[row].volume = v;
        break;
      case CellColumn.fx0cmd:
        cells[row].fxSlots[0].command = v;
        break;
      case CellColumn.fx0val:
        cells[row].fxSlots[0].value = v;
        break;
      case CellColumn.fx1cmd:
        cells[row].fxSlots[1].command = v;
        break;
      case CellColumn.fx1val:
        cells[row].fxSlots[1].value = v;
        break;
      case CellColumn.fx2cmd:
        cells[row].fxSlots[2].command = v;
        break;
      case CellColumn.fx2val:
        cells[row].fxSlots[2].value = v;
        break;
    }
  }

  /// Max value for clamping scroll input.
  /// For FX value columns, checks the command in that cell (if row is provided)
  /// to determine if it should clamp to 99 or 255 (for ARP only).
  int maxValue(CellColumn column, {int? row}) {
    if (column == CellColumn.note) return 121; // 0=empty … 121=OFF
    if (column == CellColumn.instrument || column == CellColumn.volume) {
      return 99;
    }
    // FX value columns: default to 99 (most commands), except ARP which uses 255.
    if (column == CellColumn.fx0val ||
        column == CellColumn.fx1val ||
        column == CellColumn.fx2val) {
      // Determine which FX slot (0, 1, or 2) and check the command
      final fxIndex = column == CellColumn.fx0val
          ? 0
          : column == CellColumn.fx1val
          ? 1
          : 2;
      if (row != null && row >= 0 && row < cells.length) {
        final command = cells[row].fxSlots[fxIndex].command;
        // ARP (command 0) uses full byte range for hex nibbles (0-255)
        if (command == 0) return 255; // kFxARP
      }
      // All other FX commands use 0-99 (percentage scale)
      return 99;
    }
    return kFxInsertEnd; // FX command columns
  }

  /// Min value for clamping scroll input.
  int minValue(CellColumn column) {
    if (column == CellColumn.instrument) return 0;
    return 0;
  }
}
