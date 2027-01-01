import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:material_ui/material_ui.dart';

enum ExportType { mix, stems }

/// What the user picked in the Export window.
class ExportRequest {
  final ExportType type;
  final int bitDepth;
  final String fileName;

  const ExportRequest({
    required this.type,
    required this.bitDepth,
    required this.fileName,
  });
}

/// Single Export window for the Song menu: mix or stems, WAV bit depth and
/// (for the mix) the file name. Returns null when cancelled.
class ExportDialog extends StatefulWidget {
  final String songName;
  final Duration songLength;
  final bool songPlanEnabled;
  final bool masterMuted;
  final bool muteOrSoloActive;

  const ExportDialog({
    super.key,
    required this.songName,
    required this.songLength,
    required this.songPlanEnabled,
    required this.masterMuted,
    required this.muteOrSoloActive,
  });

  @override
  State<ExportDialog> createState() => _ExportDialogState();
}

class _ExportDialogState extends State<ExportDialog> {
  static const _formats = <int, String>{
    16: '16-bit',
    24: '24-bit',
    32: '32-bit float',
  };

  ExportType _type = ExportType.mix;
  int _bitDepth = 24;
  late final TextEditingController _name = TextEditingController(
    text: widget.songName,
  );

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  String get _lengthText {
    final s = widget.songLength.inSeconds;
    return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
  }

  String get _formatHint => switch (_bitDepth) {
    16 => '16-bit with dither. Smallest files, CD quality.',
    24 => '24-bit. Best for mastering or sharing with other producers.',
    _ => '32-bit float. Largest files, never clips. For DAW work.',
  };

  Widget _choices<T>(Map<T, String> items, T selected, ValueChanged<T> onPick) {
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      children: [
        for (final e in items.entries)
          ChoiceChip(
            label: Text(e.value),
            selected: e.key == selected,
            onSelected: (_) => setState(() => onPick(e.key)),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final blocked = widget.songPlanEnabled;
    final mix = _type == ExportType.mix;
    final notes = <String>[
      'Length ≈ $_lengthText (+ up to 6 s tail).',
      if (mix && widget.masterMuted)
        'Master is muted: the export will be silent.',
      if (mix && !widget.masterMuted && widget.muteOrSoloActive)
        'Mute/Solo is active and will be heard in the export.',
      if (!mix)
        'One file per track routed to Master, in a new stems folder. '
            'Mute/Solo, master effects and master volume are ignored.',
    ];
    return AlertDialog(
      title: const Text('Export'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (blocked) ...[
              const Text(
                'Song Plan is ON. Export currently renders the pattern '
                'list, not the Song Plan. Turn Song Plan OFF to export.',
                key: Key('exportSongPlanNotice'),
              ),
              const SizedBox(height: 12),
            ],
            const Text('Type'),
            _choices<ExportType>(
              const {ExportType.mix: 'Mix', ExportType.stems: 'Stems'},
              _type,
              (v) => _type = v,
            ),
            const SizedBox(height: 12),
            const Text('WAV format'),
            _choices<int>(_formats, _bitDepth, (v) => _bitDepth = v),
            const SizedBox(height: 4),
            Text(_formatHint, style: const TextStyle(fontSize: 12)),
            if (mix) ...[
              const SizedBox(height: 12),
              TextField(
                key: const Key('exportFileName'),
                controller: _name,
                decoration: const InputDecoration(
                  labelText: 'File name',
                  suffixText: '.wav',
                  helperText:
                      'Saved in the project folder. A file with the same '
                      'name is replaced.',
                  helperMaxLines: 2,
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[\w\s-]')),
                ],
              ),
            ],
            const SizedBox(height: 12),
            for (final n in notes)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(n, style: const TextStyle(fontSize: 12)),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: blocked
              ? null
              : () => Navigator.of(context).pop(
                  ExportRequest(
                    type: _type,
                    bitDepth: _bitDepth,
                    fileName: _name.text,
                  ),
                ),
          child: const Text('Export'),
        ),
      ],
    );
  }
}
