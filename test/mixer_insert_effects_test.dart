import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stria/audio/audio_engine.dart';
import 'package:stria/audio/delay_sync.dart';
import 'package:stria/models/cell.dart';
import 'package:stria/models/pattern_model.dart';
import 'package:stria/models/track_model.dart';
import 'package:stria/screens/mixer_screen.dart';
import 'package:stria/state/app_state.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('com.example.tracker/audio');
  final calls = <MethodCall>[];

  setUp(() async {
    calls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          if (call.method == 'getMeterValues') {
            return List<double>.filled(34, 0.0);
          }
          return null;
        });
    await AudioEngine.instance.initialize();
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test(
    'Flanger exposes every implemented parameter and no unused functions',
    () {
      expect(
        [
          for (var f = 0; f < 10; f++)
            if (fxInsertFunctionIsUsedForEffect('FLANGER', f)) f,
        ],
        [0, 1, 2, 3, 4, 5, 6, 7, 8],
      );
      expect(fxInsertFunctionNameForEffect('FLANGER', 8), 'Feedback');
      expect(fxInsertFunctionShortLabelForEffect('FLANGER', 8), 'FDBK');
      expect(fxInsertFunctionHintForEffect('FLANGER', 8), contains('-95%'));
      expect(fxInsertFunctionNameForEffect('FLANGER', 2), 'Stereo mode');
    },
  );

  test('picker hides dead Delay sync and shows every working control', () {
    List<int> used(String fx) => [
      for (var f = 0; f < 10; f++)
        if (fxInsertFunctionIsUsedForEffect(fx, f)) f,
    ];
    expect(used('DELAY'), [0, 1, 3, 4, 5, 6, 7]);
    expect(used('FILTER'), [0, 1, 2, 3, 4, 6, 7]);
    expect(used('DISTORTION'), [0, 1, 2, 3, 4, 6, 7]);
    expect(used('EQ'), [0, 1, 3, 4, 5, 6, 7]);
    expect(used('COMPRESSOR'), [0, 1, 2, 3, 4, 5, 6, 7, 8, 9]);
    expect(fxInsertFunctionShortLabelForEffect('COMPRESSOR', 8), 'ATTACK');
    expect(fxInsertFunctionShortLabelForEffect('COMPRESSOR', 9), 'RELEASE');
    expect(fxInsertFunctionHintForEffect('FILTER', 2), contains('02=BP'));
    expect(fxInsertFunctionHintForEffect('EQ', 5), contains('+12 dB'));
  });

  test('EQ-5 exposes all five gain controls', () {
    const names = {
      3: 'Bass',
      4: 'Presence',
      5: 'Air',
      8: 'Warmth',
      9: 'Clarity',
    };
    for (final entry in names.entries) {
      expect(fxInsertFunctionIsUsedForEffect('EQ-5', entry.key), isTrue);
      expect(
        fxInsertFunctionNameForEffect('EQ-5', entry.key),
        '${entry.value} gain',
      );
      expect(
        fxInsertFunctionHintForEffect('EQ-5', entry.key),
        contains('-10 dB'),
      );
    }
    expect(fxInsertFunctionIsUsedForEffect('EQ-5', 2), isFalse);
  });

  test('Clipper preserves its legacy identifier and pattern command', () {
    expect(insertEffectDisplayName('LIMITER'), 'CLIPPER');
    expect(fxInsertFunctionIsUsedForEffect('LIMITER', 3), isTrue);
    expect(fxInsertFunctionNameForEffect('LIMITER', 3), 'Input gain');
    expect(insertEffectDisplayName('EQ'), 'EQ');
  });

  test('Maximizer exposes gain, ceiling and release commands', () {
    expect([
      for (var f = 0; f < 10; f++)
        if (fxInsertFunctionIsUsedForEffect('MAXIMIZER', f)) f,
    ], [0, 1, 3, 4, 5, 6, 7]);
    expect(fxInsertFunctionNameForEffect('MAXIMIZER', 3), 'Gain');
    expect(fxInsertFunctionShortLabelForEffect('MAXIMIZER', 4), 'CEIL');
    expect(fxInsertFunctionHintForEffect('MAXIMIZER', 3), contains('+24 dB'));
    expect(fxInsertFunctionHintForEffect('MAXIMIZER', 4), contains('-12 dB'));
    expect(fxInsertFunctionHintForEffect('MAXIMIZER', 5), contains('1000 ms'));
  });

  test('Phaser exposes stereo, rate, depth, frequency and feedback commands', () {
    expect([
      for (var f = 0; f < 10; f++)
        if (fxInsertFunctionIsUsedForEffect('PHASER', f)) f,
    ], [0, 1, 2, 3, 4, 5, 6, 7, 8]);
    expect(fxInsertFunctionNameForEffect('PHASER', 5), 'Center freq');
    expect(fxInsertFunctionShortLabelForEffect('PHASER', 5), 'FREQ');
    expect(fxInsertFunctionShortLabelForEffect('PHASER', 8), 'FDBK');
    expect(fxInsertFunctionHintForEffect('PHASER', 3), contains('5 Hz'));
    expect(fxInsertFunctionHintForEffect('PHASER', 5), contains('4 kHz'));
  });

  test('EQ-5 sends all gains through the track and master bridge', () async {
    await AudioEngine.instance.setTrackEq5Params(2, 4, 1, 2, 3, 4, 5);
    await AudioEngine.instance.setMasterEq5Params(4, -1, -2, -3, -4, -5);
    for (final onMaster in [false, true]) {
      final call = calls.lastWhere(
        (c) =>
            c.method == (onMaster ? 'setMasterEqParams' : 'setTrackEqParams'),
      );
      final args = call.arguments as Map;
      final sign = onMaster ? -1 : 1;
      expect(args['slotIdx'], 4);
      if (!onMaster) expect(args['trackIdx'], 2);
      expect(args['lowGain'], sign * 1 / 12);
      expect(args['warmthGain'], sign * 2 / 12);
      expect(args['midGain'], sign * 3 / 12);
      expect(args['clarityGain'], sign * 4 / 12);
      expect(args['highGain'], sign * 5 / 12);
    }
  });

  test('song reload restores five-band DSP and legacy Clipper on both buses', () async {
    final directory = await Directory.systemTemp.createTemp('stria-insert-');
    const paths = MethodChannel('plugins.flutter.io/path_provider');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(paths, (_) async => directory.path);
    final state = AppState();
    try {
      final slots = [
        {
          'type': 'EQ-5', 'bass': 1.0, 'warmth': 2.0, 'presence': 3.0,
          'clarity': 4.0, 'air': 5.0, 'dry': 0.0, 'wet': 1.0,
        },
        {'type': 'LIMITER', 'gain': 0.25, 'dry': 0.0, 'wet': 1.0},
        {
          'type': 'MAXIMIZER', 'gain': 0.5, 'ceiling': 0.9, 'release': 0.3,
          'dry': 0.0, 'wet': 1.0,
        },
        {
          'type': 'PHASER', 'rate': 0.2, 'depth': 0.3, 'freq': 0.8,
          'feedback': -0.5, 'stereo': 1, 'dry': 0.4, 'wet': 0.6,
        },
      ];
      state.setInsertSnapshot({'master': slots, 'tracks': [slots]});
      expect(await state.saveSong(), isTrue);
      calls.clear();
      expect(await state.loadSongByName(state.song.name), isTrue);
      for (final onMaster in [false, true]) {
        final effectCall = calls.firstWhere((call) =>
            call.method == (onMaster ? 'setMasterInsertEffect' : 'setTrackInsertEffect')
            && (call.arguments as Map)['effectType'] == 11);
        expect((effectCall.arguments as Map)['slotIdx'], 0);
        final params = calls.lastWhere((call) =>
            call.method == (onMaster ? 'setMasterEqParams' : 'setTrackEqParams'))
            .arguments as Map;
        expect(params['warmthGain'], 2 / 12);
        expect(params['clarityGain'], 4 / 12);
        final clip = calls.lastWhere((call) =>
            call.method == (onMaster ? 'setMasterLimiterParams' : 'setTrackLimiterParams'))
            .arguments as Map;
        expect(clip['gain'], 0.25);
        final maxEffect = calls.firstWhere((call) =>
            call.method == (onMaster ? 'setMasterInsertEffect' : 'setTrackInsertEffect')
            && (call.arguments as Map)['effectType'] == 12);
        expect((maxEffect.arguments as Map)['slotIdx'], 2);
        final max = calls.lastWhere((call) =>
            call.method == (onMaster ? 'setMasterMaximizerParams' : 'setTrackMaximizerParams'))
            .arguments as Map;
        expect(max['gain'], 0.5);
        expect(max['ceiling'], 0.9);
        expect(max['release'], 0.3);
        final phaserEffect = calls.firstWhere((call) =>
            call.method == (onMaster ? 'setMasterInsertEffect' : 'setTrackInsertEffect')
            && (call.arguments as Map)['effectType'] == 13);
        expect((phaserEffect.arguments as Map)['slotIdx'], 3);
        final phaserMix = calls.lastWhere((call) =>
            call.method == (onMaster ? 'setMasterInsertMix' : 'setTrackInsertMix')
            && (call.arguments as Map)['slotIdx'] == 3).arguments as Map;
        expect(phaserMix['dryLevel'], 0.4);
        expect(phaserMix['wetLevel'], 0.6);
        final phaser = calls.lastWhere((call) =>
            call.method == (onMaster ? 'setMasterPhaserParams' : 'setTrackPhaserParams'))
            .arguments as Map;
        expect(phaser['rate'], 0.2);
        expect(phaser['depth'], 0.3);
        expect(phaser['freq'], 0.8);
        expect(phaser['feedback'], -0.5);
        expect(phaser['stereo'], 1);
      }
      expect(state.trackInsertEffectName(0, 0), 'EQ-5');
      expect(state.trackInsertEffectName(0, 1), 'LIMITER');
    } finally {
      state.dispose();
      // Flush the settings write started by save/load before removing its directory.
      await Future<void>.delayed(const Duration(milliseconds: 50));
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(paths, null);
      await directory.delete(recursive: true);
    }
  });

  List<Map> delayTimeCalls() => [
    for (final c in calls)
      if (c.method == 'setInsertDelayTime') c.arguments as Map,
  ];

  test('SYNC delays follow tempo changes; FREE delays are untouched', () async {
    final state = AppState();
    state.setBpm(120);
    final lpb = state.linesPerBeat;
    state.setInsertSnapshot({
      'master': [
        {'type': 'DELAY', 'sync': true, 'delayRows': 4, 'timeMs': 999.0},
      ],
      'tracks': [
        [
          null,
          {'type': 'DELAY', 'sync': true, 'delayRows': 2, 'timeMs': 999.0},
          {'type': 'DELAY', 'sync': false, 'delayRows': 2, 'timeMs': 300.0},
        ],
      ],
    });
    calls.clear();

    state.setBpm(150);
    await Future<void>.delayed(Duration.zero);
    expect(delayTimeCalls(), [
      {'trackIdx': -1, 'slotIdx': 0, 'timeMs': delayMsForRows(4, 150, lpb)},
      {'trackIdx': 0, 'slotIdx': 1, 'timeMs': delayMsForRows(2, 150, lpb)},
    ]);
    expect(calls.where((c) => c.method.endsWith('DelayParams')), isEmpty);
    final tracks = state.insertSnapshot['tracks'] as List;
    expect((tracks[0] as List)[2]['timeMs'], 300.0);

    calls.clear();
    state.setBpm(150);
    await Future<void>.delayed(Duration.zero);
    expect(delayTimeCalls(), isEmpty);

    state.song.patterns.add(
      PatternModel(name: 'Slow', beats: 4, linesPerBeat: lpb)..bpm = 90,
    );
    state.selectPattern(1);
    await Future<void>.delayed(Duration.zero);
    expect(delayTimeCalls().first['timeMs'], delayMsForRows(4, 90, lpb));
    state.dispose();
  });

  test('song load resolves SYNC delay time from rows at the song tempo', () async {
    final directory = await Directory.systemTemp.createTemp('stria-delay-');
    const paths = MethodChannel('plugins.flutter.io/path_provider');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(paths, (_) async => directory.path);
    final state = AppState();
    try {
      state.setBpm(100);
      final slot = {
        'type': 'DELAY', 'sync': true, 'delayRows': 3, 'timeMs': 999.0,
        'feedback': 0.5, 'hpCutoff': 0.0, 'dry': 1.0, 'wet': 0.4,
      };
      state.setInsertSnapshot({'master': [slot], 'tracks': [[slot]]});
      expect(await state.saveSong(), isTrue);
      calls.clear();
      expect(await state.loadSongByName(state.song.name), isTrue);
      final expected = delayMsForRows(3, 100, state.linesPerBeat);
      for (final method in ['setMasterDelayParams', 'setTrackDelayParams']) {
        final args = calls.lastWhere((c) => c.method == method).arguments as Map;
        expect(args['timeMs'], expected);
        expect(args['feedback'], 0.5);
      }
    } finally {
      state.dispose();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(paths, null);
      await directory.delete(recursive: true);
    }
  });

  for (final onMaster in [false, true]) {
    testWidgets('EQ-5 and Maximizer ${onMaster ? "master" : "track"} editing and snapshot', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1400, 1100);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final state = AppState();
      addTearDown(state.dispose);
      final eq = <String, dynamic>{
        'type': 'EQ-5',
        'bass': 1.0,
        'warmth': 2.0,
        'presence': 3.0,
        'clarity': 4.0,
        'air': 5.0,
        'dry': 0.0,
        'wet': 1.0,
      };
      final clipper = <String, dynamic>{'type': 'LIMITER', 'gain': 0.25};
      final maximizer = <String, dynamic>{'type': 'MAXIMIZER', 'gain': 0.25};
      state.setInsertSnapshot({
        'master': onMaster ? [eq, clipper, maximizer] : [],
        'tracks': onMaster
            ? []
            : [
                [eq, clipper, maximizer],
              ],
      });
      if (!onMaster) {
        state.setTrackInsertEffectName(0, 0, 'EQ-5');
        state.setTrackInsertEffectName(0, 1, 'LIMITER');
        state.setTrackInsertEffectName(0, 2, 'MAXIMIZER');
      }
      await tester.pumpWidget(
        MaterialApp(
          home: AppStateScope(
            state: state,
            child: const Scaffold(body: MixerScreen()),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('CLIPPER'), findsOneWidget);
      expect(find.text('LIMITER'), findsNothing);
      await tester.tap(find.text('EQ-5'));
      await tester.pumpAndSettle();
      expect(find.text('BASS (120Hz)'), findsOneWidget);
      expect(find.text('AIR (8kHz)'), findsOneWidget);
      final sliders = find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byType(Slider),
      );
      expect(sliders, findsNWidgets(7));
      expect(tester.widget<Slider>(sliders.at(1)).value, 0.6);
      expect(tester.widget<Slider>(sliders.at(3)).value, 0.7);
      tester.widget<Slider>(sliders.at(1)).onChanged!(0.9);
      await tester.pump();
      tester.widget<Slider>(sliders.at(3)).onChanged!(0.2);
      await tester.pump();
      final args =
          calls
                  .lastWhere(
                    (c) =>
                        c.method ==
                        (onMaster ? 'setMasterEqParams' : 'setTrackEqParams'),
                  )
                  .arguments
              as Map;
      expect(args['warmthGain'], closeTo(8 / 12, 1e-10));
      expect(args['clarityGain'], closeTo(-6 / 12, 1e-10));
      Navigator.of(tester.element(find.byType(BottomSheet))).pop();
      await tester.pumpAndSettle();
      final snapshot = state.insertSnapshot;
      final saved = onMaster
          ? (snapshot['master'] as List)[0] as Map
          : ((snapshot['tracks'] as List)[0] as List)[0] as Map;
      expect(saved['warmth'], closeTo(8, 1e-10));
      expect(saved['clarity'], closeTo(-6, 1e-10));
      final savedClipper = onMaster
          ? (snapshot['master'] as List)[1] as Map
          : ((snapshot['tracks'] as List)[0] as List)[1] as Map;
      expect(savedClipper['type'], 'LIMITER');
      expect(savedClipper['gain'], 0.25);

      await tester.tap(find.text('MAXIMIZER'));
      await tester.pumpAndSettle();
      expect(find.text('+6.0 dB'), findsOneWidget);
      expect(find.text('-0.3 dBFS'), findsOneWidget);
      expect(find.text('100 ms'), findsOneWidget);
      final maxSliders = find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byType(Slider),
      );
      expect(maxSliders, findsNWidgets(5));
      tester.widget<Slider>(maxSliders.at(1)).onChanged!(0.5);
      await tester.pump();
      expect(find.text('-6.0 dBFS'), findsOneWidget);
      final maxArgs = calls.lastWhere((c) => c.method ==
          (onMaster ? 'setMasterMaximizerParams' : 'setTrackMaximizerParams'))
          .arguments as Map;
      expect(maxArgs['gain'], 0.25);
      expect(maxArgs['ceiling'], 0.5);
      Navigator.of(tester.element(find.byType(BottomSheet))).pop();
      await tester.pumpAndSettle();
      final savedMax = onMaster
          ? (state.insertSnapshot['master'] as List)[2] as Map
          : ((state.insertSnapshot['tracks'] as List)[0] as List)[2] as Map;
      expect(savedMax['type'], 'MAXIMIZER');
      expect(savedMax['ceiling'], 0.5);
      expect(savedMax['release'], 0.5);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('send window sets parallel send amounts live and closes', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final state = AppState();
    addTearDown(state.dispose);
    state.currentPattern.tracks[1].sendChannel = 15;
    await tester.pumpWidget(
      MaterialApp(
        home: AppStateScope(
          state: state,
          child: const Scaffold(body: MixerScreen()),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('MST').first);
    await tester.pumpAndSettle();
    final sliders = find.descendant(
      of: find.byType(Dialog),
      matching: find.byType(Slider),
    );
    expect(sliders, findsNWidgets(3));
    tester.widget<Slider>(sliders.at(2)).onChanged!(0.5);
    await tester.pump();
    expect(find.text('50%'), findsOneWidget);
    final levels =
        (calls.lastWhere((c) => c.method == 'setSendLevels').arguments as List)
            .cast<double>();
    expect(levels.length, 48);
    expect(levels[2], 0.5);
    expect(levels.where((v) => v != 0), hasLength(1));
    await tester.tap(find.text('CLOSE'));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);
    expect(state.currentPattern.tracks[0].sendChannel, 0);
    expect(find.text('MST +S'), findsOneWidget);

    // A track routed in full to CH15 cannot also send part of it there.
    await tester.tap(find.text('CH 15'));
    await tester.pumpAndSettle();
    expect(tester.widget<Slider>(sliders.at(1)).onChanged, isNull);
    expect(find.text('OUT'), findsOneWidget);
    await tester.tap(find.text('CLOSE'));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox.shrink());
  });

  test('send amounts are saved, copied and old songs load without sends', () {
    final state = AppState();
    addTearDown(state.dispose);
    state.song.patterns.add(PatternModel(name: 'Second'));
    state.setTrackSendLevel(0, 0, 0.25);
    state.setTrackSendLevel(0, 2, 7);
    state.setTrackSendLevel(15, 2, 1); // CH16 cannot send to itself.
    for (final pattern in state.song.patterns) {
      expect(pattern.tracks[0].sendLevels, [0.25, 0.0, 1.0]);
      expect(pattern.tracks[15].sendLevels, [0.0, 0.0, 0.0]);
    }
    expect(state.isSendBus(13), isTrue);
    expect(state.isSendBus(14), isFalse);

    final json = state.currentPattern.tracks[0].toJson();
    expect(TrackModel.fromJson(json).sendLevels, [0.25, 0.0, 1.0]);
    expect(
      state.currentPattern.tracks[1].toJson().containsKey('sends'),
      isFalse,
    );
    final old = Map<String, dynamic>.of(json)..remove('sends');
    expect(TrackModel.fromJson(old).sendLevels, [0.0, 0.0, 0.0]);
    expect(
      TrackModel.fromJson({
        ...json,
        'sends': [2, 'x', -1],
      }).sendLevels,
      [1.0, 0.0, 0.0],
    );
    expect(
      state.currentPattern.copyWithName('Copy').tracks[0].sendLevels,
      [0.25, 0.0, 1.0],
    );
  });

  for (final onMaster in [false, true]) {
    testWidgets('Phaser ${onMaster ? "master" : "track"} editing and snapshot', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1400, 1100);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final state = AppState();
      addTearDown(state.dispose);
      final phaser = <String, dynamic>{'type': 'PHASER'};
      state.setInsertSnapshot({
        'master': onMaster ? [phaser] : [],
        'tracks': onMaster
            ? []
            : [
                [phaser],
              ],
      });
      if (!onMaster) state.setTrackInsertEffectName(0, 0, 'PHASER');
      await tester.pumpWidget(
        MaterialApp(
          home: AppStateScope(
            state: state,
            child: const Scaffold(body: MixerScreen()),
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.text('PHASER'));
      await tester.pumpAndSettle();
      expect(find.text('0.25 Hz'), findsOneWidget);
      expect(find.text('70 %'), findsOneWidget);
      expect(find.text('663 Hz'), findsOneWidget);
      expect(find.text('MONO'), findsOneWidget);
      final sliders = find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byType(Slider),
      );
      expect(sliders, findsNWidgets(6));
      tester.widget<Slider>(sliders.at(2)).onChanged!(1.0);
      await tester.pump();
      expect(find.text('4.0 kHz'), findsOneWidget);
      await tester.tap(find.text('MONO'));
      await tester.pump();
      final args = calls.lastWhere((c) => c.method ==
          (onMaster ? 'setMasterPhaserParams' : 'setTrackPhaserParams'))
          .arguments as Map;
      expect(args['freq'], 1.0);
      expect(args['stereo'], 1);
      expect(args['rate'], 0.35);
      Navigator.of(tester.element(find.byType(BottomSheet))).pop();
      await tester.pumpAndSettle();
      final saved = onMaster
          ? (state.insertSnapshot['master'] as List)[0] as Map
          : ((state.insertSnapshot['tracks'] as List)[0] as List)[0] as Map;
      expect(saved['type'], 'PHASER');
      expect(saved['freq'], 1.0);
      expect(saved['stereo'], 1);
      expect(saved['dry'], 0.5);
      expect(saved['wet'], 0.5);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
