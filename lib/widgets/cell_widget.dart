import 'package:material_ui/material_ui.dart';
import '../models/cell.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';

String _dec2Display(int? v) {
  if (v == null) return '--';
  return v.clamp(0, 99).toString().padLeft(2, '0');
}

/// Returns the 2-3 character display string for a given column in a cell.
String cellDisplay(CellColumn column, TrackerCell cell) {
  switch (column) {
    case CellColumn.note:
      return cell.note.display;
    case CellColumn.instrument:
      return _dec2Display(cell.instrument);
    case CellColumn.volume:
      // Any row with a real note has an audible volume even if none was
      // explicitly set — show the implied default (80) instead of "--".
      // Display-only: does not write to the cell, so it applies equally to
      // notes entered just now and notes loaded from an existing song.
      if (cell.volume == null && cell.note.isNote) return '80';
      return _dec2Display(cell.volume);
    case CellColumn.fx0cmd:
      return fxCommandName(cell.fxSlots[0].command);
    case CellColumn.fx0val:
      return FxSlot.fxValueDisplay(
        cell.fxSlots[0].value,
        command: cell.fxSlots[0].command,
      );
    case CellColumn.fx1cmd:
      return fxCommandName(cell.fxSlots[1].command);
    case CellColumn.fx1val:
      return FxSlot.fxValueDisplay(
        cell.fxSlots[1].value,
        command: cell.fxSlots[1].command,
      );
    case CellColumn.fx2cmd:
      return fxCommandName(cell.fxSlots[2].command);
    case CellColumn.fx2val:
      return FxSlot.fxValueDisplay(
        cell.fxSlots[2].value,
        command: cell.fxSlots[2].command,
      );
  }
}

bool cellIsEmpty(CellColumn column, TrackerCell cell) {
  switch (column) {
    case CellColumn.note:
      return cell.note.isEmpty;
    case CellColumn.instrument:
      return cell.instrument == null;
    case CellColumn.volume:
      return cell.volume == null;
    case CellColumn.fx0cmd:
      return cell.fxSlots[0].command == null;
    case CellColumn.fx0val:
      return cell.fxSlots[0].value == null;
    case CellColumn.fx1cmd:
      return cell.fxSlots[1].command == null;
    case CellColumn.fx1val:
      return cell.fxSlots[1].value == null;
    case CellColumn.fx2cmd:
      return cell.fxSlots[2].command == null;
    case CellColumn.fx2val:
      return cell.fxSlots[2].value == null;
  }
}

/// True when [cell]'s [column] holds a value the user can edit from the
/// action bar (i.e. the slider / ± controls should be enabled).
///
/// Differs from [cellIsEmpty] only for the volume column: a row with a real
/// note has an implied (audible) volume of 80 even when no value was set
/// explicitly (see [cellDisplay]), so it is treated as editable too. This
/// lets a single tap on such a "shows 80" cell open the action bar and
/// change its volume directly, instead of it being read as empty.
bool cellIsEditable(CellColumn column, TrackerCell cell) {
  switch (column) {
    case CellColumn.note:
      return !cell.note.isEmpty;
    case CellColumn.instrument:
      return cell.instrument != null;
    case CellColumn.volume:
      return cell.volume != null || cell.note.isNote;
    case CellColumn.fx0cmd:
      return cell.fxSlots[0].command != null;
    case CellColumn.fx0val:
      return cell.fxSlots[0].value != null;
    case CellColumn.fx1cmd:
      return cell.fxSlots[1].command != null;
    case CellColumn.fx1val:
      return cell.fxSlots[1].value != null;
    case CellColumn.fx2cmd:
      return cell.fxSlots[2].command != null;
    case CellColumn.fx2val:
      return cell.fxSlots[2].value != null;
  }
}

/// One interactive cell widget — tap to select, double-tap to enter data.
class CellWidget extends StatefulWidget {
  final int trackIndex;
  final int row;
  final CellColumn column;
  final TrackerCell cell;
  final bool isSelected;

  const CellWidget({
    super.key,
    required this.trackIndex,
    required this.row,
    required this.column,
    required this.cell,
    required this.isSelected,
  });

  @override
  State<CellWidget> createState() => _CellWidgetState();
}

class _CellWidgetState extends State<CellWidget> {
  // Manual double-tap detection (avoids GestureDetector's 300ms onTap delay).
  DateTime? _lastTapTime;
  static const Duration _doubleTapWindow = Duration(milliseconds: 300);

  void _handleTap(AppState state) {
    final now = DateTime.now();
    final last = _lastTapTime;
    _lastTapTime = now;

    if (last != null && now.difference(last) < _doubleTapWindow) {
      // Double-tap: enter the column's default value (recalls the last
      // note / instrument / fx, etc). Only writes into an empty cell so a
      // double-tap never clobbers existing data. The selection/action bar
      // opens right here so the double-tap's two taps both land on the cell
      // itself (a single-tap menu opening would swallow the second tap).
      _lastTapTime = null;
      if (cellIsEmpty(widget.column, widget.cell)) {
        state.insertDefaultValue(widget.row, widget.column);
      }
      // selectCellKeep, not selectCell: the first tap of this double-tap may
      // have already selected the cell, so a toggling call here would
      // immediately deselect it again.
      state.selectCellKeep(widget.row, widget.column);
      if (widget.column == CellColumn.note) {
        state.previewCellNoteOneShot(widget.row);
      }
      return;
    }

    // Single tap: selecting a cell is only meaningful if it can be acted on,
    // so a cell that already holds data opens its context/action bar right
    // away (stable — re-tapping it keeps the menu open). An empty cell is
    // selected passively: no menu and no data written, which keeps stray
    // scroll taps safe and leaves the double-tap free to enter data.
    if (cellIsEditable(widget.column, widget.cell)) {
      state.selectCellKeep(widget.row, widget.column);
    } else {
      state.selectCell(widget.row, widget.column);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = cellDisplay(widget.column, widget.cell);
    final empty = cellIsEmpty(widget.column, widget.cell);
    // VOL shows an implied default (80) for any row with a real note even
    // when the cell itself is still empty (see cellDisplay) — style it the
    // same as an explicitly-set value so it isn't shown in two different
    // colors for what looks like the same kind of value.
    final showingImpliedVolume =
        widget.column == CellColumn.volume &&
        widget.cell.volume == null &&
        widget.cell.note.isNote;
    final style = (empty && !showingImpliedVolume)
        ? kStyleEmpty
        : columnStyle(widget.column);
    final state = AppStateScope.of(context);
    final isBoxSelected = state.isCellInBoxSelection(
      widget.trackIndex,
      widget.row,
      widget.column,
    );
    final isColumnSelected =
        widget.trackIndex == state.currentTrackIndex &&
        state.selectedColumn == widget.column;
    final interactionsEnabled = !state.isBoxSelecting;

    // No vertical-drag handling here: a cell must never claim the vertical
    // axis, or it blocks the pattern grid's vertical scroll (the same way
    // horizontal scroll is never blocked). Value nudging happens via the
    // action bar's slider/+- controls after selecting the cell instead.
    final cell = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: interactionsEnabled ? () => _handleTap(state) : null,
      child: Container(
        decoration: (widget.isSelected || isBoxSelected)
            ? BoxDecoration(
                color: isBoxSelected
                    ? kBgSelected.withAlpha(widget.isSelected ? 255 : 170)
                    : kBgSelected,
                border: Border.all(color: kColSelection, width: 1.5),
              )
            : null,
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: Text(text, style: style, maxLines: 1),
      ),
    );

    if (isColumnSelected) {
      return CustomPaint(
        foregroundPainter: DottedSelectionBorderPainter(kColSelection),
        child: cell,
      );
    }
    return cell;
  }
}

/// Draws a fine dotted border around a selected row or column.
class DottedSelectionBorderPainter extends CustomPainter {
  final Color color;
  const DottedSelectionBorderPainter(this.color);

  static const double _dot = 2.0;
  static const double _gap = 3.0;

  void _drawDashed(Canvas canvas, Paint paint, Offset start, Offset end) {
    final total = (end - start).distance;
    if (total == 0) return;
    final dir = (end - start) / total;
    double d = 0;
    while (d < total) {
      canvas.drawLine(
        start + dir * d,
        start + dir * (d + _dot).clamp(0.0, total),
        paint,
      );
      d += _dot + _gap;
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.0
      ..strokeCap = StrokeCap.round;
    _drawDashed(canvas, paint, Offset.zero, Offset(size.width, 0)); // top
    _drawDashed(
      canvas,
      paint,
      Offset(0, size.height),
      Offset(size.width, size.height),
    ); // bottom
    _drawDashed(canvas, paint, Offset.zero, Offset(0, size.height)); // left
    _drawDashed(
      canvas,
      paint,
      Offset(size.width, 0),
      Offset(size.width, size.height),
    ); // right
  }

  @override
  bool shouldRepaint(covariant DottedSelectionBorderPainter old) =>
      old.color != color;
}
