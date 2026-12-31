import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stria/audio/audio_engine.dart';
import 'package:stria/models/cell.dart';
import 'package:stria/models/instrument_model.dart';
import 'package:stria/models/note_value.dart';
import 'package:stria/state/app_state.dart';

/// One native queue upload as seen by the mocked audio channel.
class Upload {
  Upload(this.method, List rows)
    : count = rows.length,
      signature = rows.map((r) => (r as Map)['rowData'].toString()).join('|'),
      lineSamples = rows.isEmpty
          ? 0
          : (rows.first as Map)['lineSamples'] as int;

  final String method;
  final int count;
  final String signature;
  final int lineSamples;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const audio = MethodChannel('com.example.tracker/audio');
  const paths = MethodChannel('plugins.flutter.io/path_provider');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  late Directory dir;
  late AppState state;
  final uploads = <Upload>[];
  var advances = 0;

  List<Upload> nextPasses() =>
      uploads.where((u) => u.method == 'scheduleNextLoopRows').toList();

  Future<void> pause([int ms = 350]) =>
      Future<void>.delayed(Duration(milliseconds: ms));

  // Feeds [rows] native row advances to the 16 ms poller and lets it run.
  Future<void> advance(int rows) async {
    advances += rows;
    await pause(120);
  }

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('stria-loop-edit-');
    uploads.clear();
    advances = 0;
    messenger.setMockMethodCallHandler(audio, (call) async {
      if (call.method == 'consumePendingRowAdvances') {
        final result = advances;
        advances = 0;
        return result;
      }
      if (call.method == 'enqueueAllPlaybackRows') {
        uploads.add(Upload(call.method, (call.arguments as Map)['rows']));
      } else if (call.method == 'scheduleNextLoopRows') {
        uploads.add(Upload(call.method, (call.arguments as Map)['rows']));
      }
      return null;
    });
    messenger.setMockMethodCallHandler(paths, (_) async => dir.path);
    await AudioEngine.instance.initialize();
    state = AppState();
    await state.startupDone;
    state.instruments[0].type = InstrumentType.simpleSynth;
    for (final row in [0, 4, 8, 12]) {
      state.currentPattern.tracks[0].cells[row]
        ..note = NoteValue.fromScrollIndex(48 + row)
        ..instrument = 1;
    }
    state.setActiveTabIndex(1);
    state.setLoopPlaybackEnabled(true);
  });

  tearDown(() async {
    state.stop();
    state.dispose();
    await pause(50);
    messenger.setMockMethodCallHandler(audio, null);
    messenger.setMockMethodCallHandler(paths, null);
    await dir.delete(recursive: true);
  });

  test('a pattern edit is uploaded as the next pass without waiting', () async {
    await state.play();
    await pause();
    final original = uploads.single;
    expect(original.count, 16);
    expect(nextPasses(), isEmpty);

    state.setNote(2, NoteValue.fromScrollIndex(60));
    await pause();

    expect(nextPasses(), hasLength(1));
    expect(nextPasses().single.count, 16);
    expect(nextPasses().single.signature, isNot(original.signature));
  });

  test('an untouched, non-random loop never re-uploads', () async {
    await state.play();
    await advance(8);
    await advance(8);
    await advance(15);
    await pause();

    expect(nextPasses(), isEmpty);
  });

  test('a tempo change mid-loop restores a full-length next pass', () async {
    await state.play();
    await advance(8);
    state.setBpm(state.bpm + 20);
    await pause();

    final reload = uploads.lastWhere(
      (u) => u.method == 'enqueueAllPlaybackRows',
    );
    expect(reload.count, 8);
    expect(nextPasses(), hasLength(1));
    expect(nextPasses().single.count, 16);
    expect(nextPasses().single.lineSamples, reload.lineSamples);
    expect(
      uploads.indexOf(nextPasses().single),
      greaterThan(uploads.indexOf(reload)),
    );
  });

  test(
    'an instrument edit reaches the rest of this pass and the next',
    () async {
      await state.play();
      await advance(8);
      final original = uploads.single;

      state.instruments[0].synth.cutoff = 0.2;
      state.instrumentParamsChanged();
      await pause();

      final reload = uploads.lastWhere(
        (u) => u.method == 'enqueueAllPlaybackRows',
      );
      expect(reload.count, 8);
      expect(nextPasses(), hasLength(1));
      expect(nextPasses().single.count, 16);
      expect(nextPasses().single.signature, isNot(original.signature));
    },
  );

  test('an edit in the last row waits for the wrap', () async {
    await state.play();
    await advance(15);

    state.setNote(2, NoteValue.fromScrollIndex(60));
    await pause();
    expect(nextPasses(), isEmpty);

    await advance(1);
    await pause();
    expect(nextPasses(), hasLength(1));
    expect(nextPasses().single.count, 16);
  });

  test('random commands are re-rolled for every pass', () async {
    state.currentPattern.tracks[0].cells[0].fxSlots[0] = FxSlot(
      command: kFxCHA,
      value: 50,
    );
    await state.play();
    await pause();
    expect(nextPasses(), hasLength(1));

    await advance(16);
    await pause();
    expect(nextPasses(), hasLength(2));
  });

  test('stopping cancels an upload that is still debouncing', () async {
    await state.play();
    await pause();

    state.setNote(2, NoteValue.fromScrollIndex(60));
    state.stop();
    await pause();

    expect(nextPasses(), isEmpty);
  });

  test(
    'edits during song playback show a restart hint once per Play',
    () async {
      final hints = <String>[];
      state.playbackError.addListener(() {
        final text = state.playbackError.value;
        if (text != null) hints.add(text);
      });
      state.setActiveTabIndex(0);
      await state.play();
      expect(state.playbackFollowsSong, isTrue);

      state.setNote(2, NoteValue.fromScrollIndex(60));
      state.setNote(3, NoteValue.fromScrollIndex(61));
      expect(hints, hasLength(1));
      expect(hints.single, contains('PATTERN tab'));

      state.stop();
      await state.play();
      state.setNote(5, NoteValue.fromScrollIndex(62));
      expect(hints, hasLength(2));
    },
  );

  test('pattern-mode edits and edits while stopped show no hint', () async {
    var hints = 0;
    state.playbackError.addListener(() {
      if (state.playbackError.value != null) hints++;
    });
    state.setActiveTabIndex(0);
    state.setNote(1, NoteValue.fromScrollIndex(60));

    state.setActiveTabIndex(1);
    await state.play();
    state.setNote(2, NoteValue.fromScrollIndex(61));

    expect(hints, 0);
  });
}
