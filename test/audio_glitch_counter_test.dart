import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stria/audio/audio_engine.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('com.example.tracker/audio');
  final calls = <String>[];
  Object? xrunReply;

  setUp(() async {
    calls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call.method);
          return call.method == 'getXRunCount' ? xrunReply : null;
        });
    await AudioEngine.instance.initialize();
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('getXRunCount returns the native count', () async {
    xrunReply = 7;
    expect(await AudioEngine.instance.getXRunCount(), 7);
  });

  test('getXRunCount reports unsupported as -1', () async {
    xrunReply = -1;
    expect(await AudioEngine.instance.getXRunCount(), -1);
    xrunReply = null;
    expect(await AudioEngine.instance.getXRunCount(), -1);
  });

  test('resetXRunCount calls the native reset', () async {
    await AudioEngine.instance.resetXRunCount();
    expect(calls, contains('resetXRunCount'));
  });
}
