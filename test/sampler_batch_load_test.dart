import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stria/audio/audio_engine.dart';
import 'package:stria/models/instrument_model.dart';
import 'package:stria/screens/instrument_screen.dart';
import 'package:stria/state/app_state.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const audio = MethodChannel('com.example.tracker/audio');
  const storage = MethodChannel('plugins.flutter.io/path_provider');
  final calls = <MethodCall>[];
  late Directory directory;
  late AppState state;
  String? rejectedPath;
  Completer<bool>? pendingLoad;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('stria-sampler-batch-');
    calls.clear();
    rejectedPath = null;
    pendingLoad = null;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(storage, (_) async => directory.path);
    messenger.setMockMethodCallHandler(audio, (call) async {
      calls.add(call);
      if (call.method == 'setSamplerSample') {
        if (pendingLoad != null) return pendingLoad!.future;
        return (call.arguments as Map)['path'] != rejectedPath;
      }
      return null;
    });
    await AudioEngine.instance.initialize();
    state = AppState();
    state.setInstrumentType(0, InstrumentType.sampler);
    await state.setDefaultSampleFolder(directory.path);
  });

  tearDown(() async {
    state.dispose();
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(audio, null);
    messenger.setMockMethodCallHandler(storage, null);
    await directory.delete(recursive: true);
  });

  Future<String> sample(String name) async {
    final file = File('${directory.path}/$name');
    file.writeAsBytesSync(List<int>.filled(44, 0));
    return file.path;
  }

  List<Map> loads() => calls
      .where((call) => call.method == 'setSamplerSample')
      .map((call) => call.arguments as Map)
      .toList();

  Future<void> openBrowser(WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      AppStateScope(
        state: state,
        child: MaterialApp(
          theme: ThemeData(
            bottomSheetTheme: const BottomSheetThemeData(
              constraints: BoxConstraints(maxWidth: 360),
            ),
          ),
          home: const Scaffold(body: InstrumentScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.folder_open));
    await tester.pumpAndSettle();
  }

  Finder row(String name) =>
      find.ancestor(of: find.text(name), matching: find.byType(ListTile));

  Future<void> check(WidgetTester tester, String name) async {
    await tester.tap(
      find.descendant(of: row(name), matching: find.byType(Checkbox)),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('sampler Glide knob changes the saved parameter', (tester) async {
    tester.view.physicalSize = const Size(420, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      AppStateScope(
        state: state,
        child: const MaterialApp(home: Scaffold(body: InstrumentScreen())),
      ),
    );
    await tester.pumpAndSettle();
    final glide = find.text('GLIDE');
    await tester.ensureVisible(glide);
    await tester.pumpAndSettle();
    await tester.drag(glide, const Offset(0, -30));
    await tester.pumpAndSettle();
    expect(state.currentInstrument.sampler.glide, greaterThan(0));
    expect(tester.takeException(), isNull);
  });

  test(
    'single loading preserves parameters and updates only the target',
    () async {
      final path = await sample('kick.wav');
      state.currentInstrument.sampler.volume = 0.4;
      expect(await state.loadSamplerSampleFromPath(path), isNull);
      expect(loads().single, {'slot': 0, 'path': path});
      expect(state.currentInstrument.sampler.sampleName, 'kick.wav');
      expect(state.currentInstrument.sampler.volume, 0.4);
      expect(state.instruments[1].type, InstrumentType.empty);
    },
  );

  test('loader captures its slot before awaiting the engine', () async {
    final path = await sample('kick.wav');
    pendingLoad = Completer<bool>();
    final loading = state.loadSamplerSampleFromPath(path);
    await Future<void>.delayed(Duration.zero);
    state.selectInstrument(3);
    pendingLoad!.complete(true);
    expect(await loading, isNull);
    expect(state.instruments[0].sampler.samplePath, path);
    expect(state.instruments[3].sampler.samplePath, isNull);
    expect(state.currentInstrumentIndex, 3);
  });

  test('batch skips occupied slots, wraps and preserves selection', () async {
    final last = state.instruments.length - 1;
    state.selectInstrument(last);
    state.setInstrumentType(last, InstrumentType.sampler);
    state.setInstrumentType(1, InstrumentType.simpleSynth);
    final paths = [
      await sample('kick.wav'),
      await sample('snare.wav'),
      await sample('hat.wav'),
    ];
    final result = await state.loadSamplerSamplesFromPaths(paths);
    expect(result, (loaded: 3, error: null));
    expect(loads().map((args) => args['slot']), [last, 2, 3]);
    expect(loads().map((args) => args['path']), paths);
    expect(state.instruments[0].type, InstrumentType.sampler);
    expect(state.instruments[0].sampler.samplePath, isNull);
    expect(state.instruments[1].type, InstrumentType.simpleSynth);
    expect(state.currentInstrumentIndex, last);
  });

  test('insufficient capacity does not load anything', () async {
    for (var i = 1; i < state.instruments.length; i++) {
      state.setInstrumentType(i, InstrumentType.simpleSynth);
    }
    final paths = [await sample('kick.wav'), await sample('snare.wav')];
    final result = await state.loadSamplerSamplesFromPaths(paths);
    expect(result.loaded, 0);
    expect(result.error, contains('Nothing loaded'));
    expect(loads(), isEmpty);
    expect(state.currentInstrument.sampler.samplePath, isNull);
  });

  test('a failed file stops the batch without occupying its slot', () async {
    final paths = [
      await sample('kick.wav'),
      await sample('bad.wav'),
      await sample('hat.wav'),
    ];
    rejectedPath = paths[1];
    final result = await state.loadSamplerSamplesFromPaths(paths);
    expect(result.loaded, 1);
    expect(result.error, contains('bad.wav'));
    expect(result.error, contains('Loaded 1 of 3'));
    expect(loads().length, 2);
    expect(state.instruments[0].sampler.samplePath, paths[0]);
    expect(state.instruments[1].type, InstrumentType.empty);
    expect(state.instruments[2].type, InstrumentType.empty);
  });

  test('missing files and invalid slots return explicit errors', () async {
    expect(
      await state.loadSamplerSampleFromPath('${directory.path}/missing.wav'),
      'File not found',
    );
    expect(
      await state.loadSamplerSampleFromPath('unused', slot: -1),
      'Invalid instrument slot',
    );
    expect(
      (await state.loadSamplerSamplesFromPaths([])).error,
      'No samples selected',
    );
    expect(loads(), isEmpty);
  });

  testWidgets('bottom batch action uses list order, not checkbox order', (
    tester,
  ) async {
    final first = await sample('a.wav');
    final second = await sample('b.wav');
    await openBrowser(tester);
    expect(find.textContaining('LOAD SELECTED'), findsNothing);
    await check(tester, 'b.wav');
    await check(tester, 'a.wav');
    final batch = find.text('LOAD SELECTED (2)');
    expect(batch, findsOneWidget);
    expect(
      tester.getCenter(batch).dy,
      greaterThan(tester.getCenter(row('b.wav')).dy),
    );
    await tester.tap(batch);
    await tester.pumpAndSettle();
    expect(loads().map((args) => args['path']), [first, second]);
    expect(loads().map((args) => args['slot']), [0, 1]);
    expect(find.byTooltip('Close sample browser'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('row LOAD ignores checked samples', (tester) async {
    final first = await sample('a.wav');
    await sample('b.wav');
    await openBrowser(tester);
    await check(tester, 'b.wav');
    await tester.tap(
      find.descendant(of: row('a.wav'), matching: find.text('LOAD')),
    );
    await tester.pumpAndSettle();
    expect(loads().single, {'slot': 0, 'path': first});
    expect(state.instruments[1].type, InstrumentType.empty);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('changing folders clears selection', (tester) async {
    await sample('a.wav');
    Directory('${directory.path}/subfolder').createSync();
    await openBrowser(tester);
    await check(tester, 'a.wav');
    await tester.tap(find.text('subfolder'));
    await tester.pumpAndSettle();
    expect(find.textContaining('LOAD SELECTED'), findsNothing);
    await tester.tap(find.byTooltip('Close sample browser'));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('loading locks browser controls until the batch finishes', (
    tester,
  ) async {
    await sample('a.wav');
    await openBrowser(tester);
    await check(tester, 'a.wav');
    pendingLoad = Completer<bool>();
    await tester.tap(find.text('LOAD SELECTED (1)'));
    await tester.pump();
    expect(find.text('LOADING...'), findsOneWidget);
    expect(
      tester
          .widget<Checkbox>(
            find.descendant(of: row('a.wav'), matching: find.byType(Checkbox)),
          )
          .onChanged,
      isNull,
    );
    expect(
      tester
          .widget<IconButton>(
            find.byWidgetPredicate(
              (widget) =>
                  widget is IconButton &&
                  widget.tooltip == 'Close sample browser',
            ),
          )
          .onPressed,
      isNull,
    );
    expect(
      tester
          .widget<TextButton>(find.widgetWithText(TextButton, 'LOAD'))
          .onPressed,
      isNull,
    );
    pendingLoad!.complete(true);
    await tester.pumpAndSettle();
    expect(find.byTooltip('Close sample browser'), findsNothing);
    expect(loads().length, 1);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('capacity errors keep the browser open without loading', (
    tester,
  ) async {
    await sample('a.wav');
    await sample('b.wav');
    for (var i = 1; i < state.instruments.length; i++) {
      state.setInstrumentType(i, InstrumentType.simpleSynth);
    }
    await openBrowser(tester);
    await check(tester, 'a.wav');
    await check(tester, 'b.wav');
    await tester.tap(find.text('LOAD SELECTED (2)'));
    await tester.pumpAndSettle();
    expect(loads(), isEmpty);
    expect(find.textContaining('Nothing loaded'), findsOneWidget);
    expect(find.byTooltip('Close sample browser'), findsOneWidget);
    await tester.tap(find.byTooltip('Close sample browser'));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'partial failure closes the browser and reports the failed file',
    (tester) async {
      final first = await sample('a.wav');
      rejectedPath = await sample('b.wav');
      await openBrowser(tester);
      await check(tester, 'a.wav');
      await check(tester, 'b.wav');
      await tester.tap(find.text('LOAD SELECTED (2)'));
      await tester.pumpAndSettle();
      expect(state.instruments[0].sampler.samplePath, first);
      expect(state.instruments[1].type, InstrumentType.empty);
      expect(find.byTooltip('Close sample browser'), findsNothing);
      expect(
        find.textContaining('Loaded 1 of 2 samples. Stopped at b.wav'),
        findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox());
    },
  );

  test('load errors say which files cannot be loaded', () async {
    rejectedPath = await sample('song.mp3');
    expect(
      await state.loadSamplerSampleFromPath(rejectedPath!),
      'MP3 files are not supported. Please convert to WAV.',
    );
    rejectedPath = await sample('broken.wav');
    expect(
      await state.loadSamplerSampleFromPath(rejectedPath!),
      'Unsupported or damaged WAV file '
      '(needs 8/16/24/32-bit PCM or 32-bit float)',
    );
    expect(state.currentInstrument.sampler.samplePath, isNull);
  });

  test('sample tools read extensible and 32-bit integer WAVs', () async {
    Future<List<List<int>>> toolOutputs(String name, Uint8List wav) async {
      final path = '${directory.path}/$name';
      File(path).writeAsBytesSync(wav);
      final outputs = <List<int>>[];
      for (final tool in [
        state.cropCurrentSamplerToNewSample,
        state.chopToNewSlot,
        state.chopAllSlicesToNewSlots,
        state.reverseCurrentSampler,
      ]) {
        state.selectInstrument(0);
        expect(await state.loadSamplerSampleFromPath(path), isNull);
        state.currentInstrument.sampler
          ..start = 0.1
          ..end = 0.8
          ..setSliceStart(0, 500);
        expect(await tool(), isNull, reason: name);
        final output = state.currentInstrument.sampler.samplePath!;
        outputs.add(File(output).readAsBytesSync());
      }
      return outputs;
    }

    final reference = await toolOutputs('pcm16.wav', _wav(1, 16));
    expect(
      await toolOutputs('ext24.wav', _wav(1, 24, channels: 2, ext: true)),
      reference,
    );
    expect(
      await toolOutputs('extfloat.wav', _wav(3, 32, ext: true)),
      reference,
    );
    expect(await toolOutputs('int32.wav', _wav(1, 32)), reference);
  });

  testWidgets('waveform shows extensible and 32-bit integer WAVs', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      AppStateScope(
        state: state,
        child: const MaterialApp(home: Scaffold(body: InstrumentScreen())),
      ),
    );
    await tester.pumpAndSettle();
    final loading = find.text('Loading waveform...');
    expect(find.text('Empty'), findsOneWidget);
    final files = {
      'ext24.wav': _wav(1, 24, channels: 2, ext: true),
      'extfloat.wav': _wav(3, 32, ext: true),
      'int32.wav': _wav(1, 32),
    };
    for (final MapEntry(key: name, value: bytes) in files.entries) {
      final path = '${directory.path}/$name';
      File(path).writeAsBytesSync(bytes);
      await tester.runAsync(() async {
        await state.loadSamplerSampleFromPath(path);
        await tester.pump();
        expect(loading, findsOneWidget);
        for (var i = 0; i < 100 && loading.evaluate().isNotEmpty; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 20));
          await tester.pump();
        }
      });
      expect(loading, findsNothing, reason: name);
      expect(find.text('Empty'), findsNothing, reason: name);
    }
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}

/// A 48 kHz WAV of a test signal whose 16-bit values every encoding stores
/// exactly, so all encodings must decode to the same audio.
Uint8List _wav(int tag, int bits, {int channels = 1, bool ext = false}) {
  final values = List<int>.generate(
    4800,
    (i) => (12000 * math.sin(i * .05)).round(),
  );
  values[1] = -32768;
  values[2] = 32767;
  final fmtSize = ext ? 40 : 16;
  final width = bits ~/ 8;
  final dataSize = values.length * channels * width;
  final out = ByteData(28 + fmtSize + dataSize);
  void id(int at, String text) {
    for (var i = 0; i < 4; i++) {
      out.setUint8(at + i, text.codeUnitAt(i));
    }
  }

  id(0, 'RIFF');
  out.setUint32(4, out.lengthInBytes - 8, Endian.little);
  id(8, 'WAVE');
  id(12, 'fmt ');
  out.setUint32(16, fmtSize, Endian.little);
  out.setUint16(20, ext ? 0xFFFE : tag, Endian.little);
  out.setUint16(22, channels, Endian.little);
  out.setUint32(24, 48000, Endian.little);
  out.setUint32(28, 48000 * channels * width, Endian.little);
  out.setUint16(32, channels * width, Endian.little);
  out.setUint16(34, bits, Endian.little);
  if (ext) {
    out.setUint16(36, 22, Endian.little);
    out.setUint16(38, bits, Endian.little);
    out.setUint32(40, channels == 2 ? 3 : 4, Endian.little);
    // SubFormat GUID: the real format tag, then the standard GUID tail.
    out.setUint16(44, tag, Endian.little);
    const tail = [0, 0, 0, 0, 0x10, 0, 0x80, 0, 0, 0xAA, 0, 0x38, 0x9B, 0x71];
    for (var i = 0; i < tail.length; i++) {
      out.setUint8(46 + i, tail[i]);
    }
  }
  id(20 + fmtSize, 'data');
  out.setUint32(24 + fmtSize, dataSize, Endian.little);
  var at = 28 + fmtSize;
  for (final value in values) {
    for (var c = 0; c < channels; c++) {
      if (tag == 3) {
        out.setFloat32(at, value / 32768, Endian.little);
      } else {
        // Left-justified: wider integers keep the 16-bit value in their top
        // bytes and zero below.
        out.setInt16(at + width - 2, value, Endian.little);
      }
      at += width;
    }
  }
  return out.buffer.asUint8List();
}
