import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stria/audio/audio_engine.dart';
import 'package:stria/models/note_value.dart';
import 'package:stria/state/app_state.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const audio = MethodChannel('com.example.tracker/audio');
  const paths = MethodChannel('plugins.flutter.io/path_provider');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  late Directory dir;
  final states = <AppState>[];

  Future<AppState> start() async {
    final state = AppState();
    states.add(state);
    await state.startupDone;
    return state;
  }

  File projectFile(String slug, [String? root]) =>
      File('${root ?? '${dir.path}/songs'}/$slug/project.json');
  File backupFile(String slug) =>
      File('${dir.path}/project_backups/$slug.json');
  File recoveryFile() => File('${dir.path}/recovery/recovery.json');

  // The recovery clean-up after a save is fire-and-forget.
  Future<void> settle(bool Function() done) async {
    for (var i = 0; i < 100 && !done(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
  }

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('stria-safety-');
    messenger.setMockMethodCallHandler(audio, (call) async => null);
    messenger.setMockMethodCallHandler(paths, (_) async => dir.path);
    await AudioEngine.instance.initialize();
  });

  tearDown(() async {
    for (final state in states) {
      state.dispose();
    }
    states.clear();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    messenger.setMockMethodCallHandler(audio, null);
    messenger.setMockMethodCallHandler(paths, null);
    await dir.delete(recursive: true);
  });

  group('unsaved-change detection', () {
    test('sees edits that never bumped the song version', () async {
      final state = await start();
      state.song.name = 'Dirty Test';
      expect(await state.saveSong(), isTrue);
      expect(state.hasUnsavedChanges, isFalse);

      state.setNote(0, NoteValue.fromScrollIndex(49));
      expect(state.hasUnsavedChanges, isTrue);
      expect(await state.saveSong(), isTrue);
      expect(state.hasUnsavedChanges, isFalse);

      state.setBpm(150);
      expect(state.hasUnsavedChanges, isTrue);
      expect(await state.saveSong(), isTrue);

      state.setMasterVolume(0.5);
      expect(state.hasUnsavedChanges, isTrue);
    });

    test('returns to clean when an edit is reverted', () async {
      final state = await start();
      state.song.name = 'Revert Test';
      expect(await state.saveSong(), isTrue);
      final saved = state.bpm;
      state.setBpm(saved + 10);
      expect(state.hasUnsavedChanges, isTrue);
      state.setBpm(saved);
      expect(state.hasUnsavedChanges, isFalse);
    });

    test('playing and stopping does not count as an edit', () async {
      final state = await start();
      state.song.name = 'Play Test';
      expect(await state.saveSong(), isTrue);
      await state.play();
      state.stop();
      expect(state.hasUnsavedChanges, isFalse);
    });
  });

  group('safe saving', () {
    test(
      'writes the project and a backup copy without leaving temp files',
      () async {
        final state = await start();
        state.song.name = 'Atomic Test';
        expect(await state.saveSong(), isTrue);

        final project = projectFile('atomic_test');
        expect(jsonDecode(project.readAsStringSync()), isA<Map>());
        expect(File('${project.path}.tmp').existsSync(), isFalse);
        expect(
          backupFile('atomic_test').readAsStringSync(),
          project.readAsStringSync(),
        );
      },
    );

    test(
      'a failed write leaves the previous project intact and unsaved',
      () async {
        final state = await start();
        state.song.name = 'Atomic Test';
        expect(await state.saveSong(), isTrue);
        final project = projectFile('atomic_test');
        final before = project.readAsStringSync();

        state.setBpm(state.bpm + 10);
        // A directory in the temp file's place makes the write fail.
        final blocker = Directory('${project.path}.tmp')..createSync();
        expect(await state.saveSong(), isFalse);
        expect(project.readAsStringSync(), before);
        expect(state.hasUnsavedChanges, isTrue);

        blocker.deleteSync();
        expect(await state.saveSong(), isTrue);
        expect(project.readAsStringSync(), isNot(before));
        expect(state.hasUnsavedChanges, isFalse);
      },
    );

    test('overlapping saves finish in order with a complete file', () async {
      final state = await start();
      state.song.name = 'Overlap Test';
      final first = state.saveSong();
      state.setBpm(state.bpm + 10);
      final second = state.saveSong();
      expect(await Future.wait([first, second]), [true, true]);
      final saved = jsonDecode(projectFile('overlap_test').readAsStringSync());
      expect(saved, isA<Map>());
      expect(state.hasUnsavedChanges, isFalse);
    });

    test(
      'a new song is not started when unsaved work cannot be saved',
      () async {
        final state = await start();
        state.song.name = 'Keep Me';
        expect(await state.saveSong(), isTrue);
        state.setBpm(state.bpm + 10);
        final bpm = state.bpm;

        final blocker = Directory('${projectFile('keep_me').path}.tmp')
          ..createSync();
        expect(await state.newSongWithName('Other'), isFalse);
        expect(state.song.name, 'Keep Me');
        expect(state.bpm, bpm);
        expect(state.hasUnsavedChanges, isTrue);

        blocker.deleteSync();
        expect(await state.newSongWithName('Other'), isTrue);
        expect(state.song.name, 'Other');
      },
    );
  });

  group('damaged project file', () {
    test(
      'loads from the backup copy and stays unsaved until repaired',
      () async {
        final writer = await start();
        writer.song.name = 'Damaged Test';
        writer.setBpm(150);
        expect(await writer.saveSong(), isTrue);

        final project = projectFile('damaged_test');
        project.writeAsStringSync('{"song": {"name": "Dam');

        final state = await start();
        expect(await state.loadSongByName('Damaged Test'), isTrue);
        expect(state.bpm, 150);
        expect(state.lastLoadWarning, isNotNull);
        expect(state.hasUnsavedChanges, isTrue);

        expect(await state.saveSong(), isTrue);
        expect(jsonDecode(project.readAsStringSync()), isA<Map>());
        expect(state.hasUnsavedChanges, isFalse);
        expect(await state.loadSongByName('Damaged Test'), isTrue);
        expect(state.lastLoadWarning, isNull);
      },
    );

    test(
      'reports an error and keeps the current song without a backup',
      () async {
        final writer = await start();
        writer.song.name = 'Lost Test';
        expect(await writer.saveSong(), isTrue);
        backupFile('lost_test').deleteSync();
        projectFile('lost_test').writeAsStringSync('');

        final state = await start();
        state.song.name = 'Keep Me';
        expect(await state.loadSongByName('Lost Test'), isFalse);
        expect(state.lastLoadError, isNotEmpty);
        expect(state.song.name, 'Keep Me');
      },
    );
  });

  group('recovery snapshot', () {
    test(
      'unsaved work is offered after a restart and can be restored',
      () async {
        final crashed = await start();
        crashed.song.name = 'Crash Test';
        crashed.setBpm(150);
        await crashed.snapshotRecovery();
        expect(recoveryFile().existsSync(), isTrue);
        // The project file itself is never written by a snapshot.
        expect(projectFile('crash_test').existsSync(), isFalse);

        final state = await start();
        final offer = state.pendingRecovery;
        expect(offer, isNotNull);
        expect(offer!.songName, 'Crash Test');
        expect(state.song.name, isNot('Crash Test'));

        expect(await state.restoreRecovery(), isTrue);
        expect(state.pendingRecovery, isNull);
        expect(state.song.name, 'Crash Test');
        expect(state.bpm, 150);
        expect(state.hasUnsavedChanges, isTrue);
        expect(recoveryFile().existsSync(), isTrue);

        expect(await state.saveSong(), isTrue);
        await settle(() => !recoveryFile().existsSync());
        expect(recoveryFile().existsSync(), isFalse);
        expect(projectFile('crash_test').existsSync(), isTrue);
      },
    );

    test(
      'discarding removes the snapshot and it is not offered again',
      () async {
        final crashed = await start();
        crashed.song.name = 'Discard Test';
        crashed.setBpm(150);
        await crashed.snapshotRecovery();

        final state = await start();
        expect(state.pendingRecovery, isNotNull);
        await state.discardRecovery();
        expect(state.pendingRecovery, isNull);
        expect(recoveryFile().existsSync(), isFalse);

        final next = await start();
        expect(next.pendingRecovery, isNull);
      },
    );

    test('an unanswered offer is never overwritten or deleted', () async {
      final crashed = await start();
      crashed.song.name = 'Pending Test';
      crashed.setBpm(150);
      await crashed.snapshotRecovery();
      final before = recoveryFile().readAsStringSync();

      final state = await start();
      expect(state.pendingRecovery, isNotNull);
      await state.snapshotRecovery();
      await state.handleAppBackgrounded();
      expect(recoveryFile().readAsStringSync(), before);
    });

    test('a clean song removes a stale snapshot', () async {
      final state = await start();
      state.song.name = 'Stale Test';
      state.setBpm(150);
      await state.snapshotRecovery();
      expect(recoveryFile().existsSync(), isTrue);

      expect(await state.saveSong(), isTrue);
      await state.snapshotRecovery();
      expect(recoveryFile().existsSync(), isFalse);
    });

    test(
      'backgrounding keeps a snapshot but leaves the project alone',
      () async {
        final state = await start();
        state.song.name = 'Background Test';
        state.setBpm(150);
        await state.handleAppBackgrounded();
        expect(recoveryFile().existsSync(), isTrue);
        expect(projectFile('background_test').existsSync(), isFalse);
      },
    );

    test('backgrounding with autosave on saves the project', () async {
      final root = Directory('${dir.path}/projects')..createSync();
      File('${dir.path}/app_settings.json').writeAsStringSync(
        jsonEncode({'projectRootFolder': root.path, 'autosaveEnabled': true}),
      );
      final state = await start();
      state.song.name = 'Autosave Test';
      state.setBpm(150);
      await state.handleAppBackgrounded();
      expect(projectFile('autosave_test', root.path).existsSync(), isTrue);
      expect(state.hasUnsavedChanges, isFalse);
      await settle(() => !recoveryFile().existsSync());
      expect(recoveryFile().existsSync(), isFalse);
    });
  });
}
