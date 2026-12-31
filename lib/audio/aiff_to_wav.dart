import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

/// Why an AIFF file could not be converted. [message] is shown to the user.
class AiffFormatException implements Exception {
  final String message;
  const AiffFormatException(this.message);

  @override
  String toString() => message;
}

/// Converts AIFF and AIFF-C files to WAV. This runs in Dart because Android
/// has no AIFF decoder.
///
/// Reads big-endian integer PCM, little-endian `sowt` PCM and 32-bit float
/// (`fl32`). Samples are copied unchanged apart from byte order, and 8-bit
/// samples become unsigned as WAV requires. Compressed AIFF-C is rejected.
class AiffToWav {
  static const _bigEndianPcm = {'NONE', 'twos', 'in24', 'in32'};
  static const _chunkBytes = 1 << 16;

  /// Writes at most [maxSeconds] of [source] to [target] as a WAV file.
  /// [target] only appears once it is complete.
  static Future<void> convertFile(
    File source,
    File target, {
    required int maxSeconds,
  }) async {
    final input = await source.open();
    final part = File(
      '${target.path}.${DateTime.now().microsecondsSinceEpoch}.part',
    );
    RandomAccessFile? output;
    try {
      final length = await input.length();
      final form = await input.read(12);
      final kind = form.length == 12 ? _id(form, 8) : '';
      if (_id(form, 0) != 'FORM' || (kind != 'AIFF' && kind != 'AIFC')) {
        throw const AiffFormatException('not an AIFF file');
      }

      int? channels, frames, bits, rate;
      var compression = 'NONE';
      var dataStart = 0;
      var dataEnd = 0;
      var position = 12;
      while (position + 8 <= length) {
        await input.setPosition(position);
        final header = await input.read(8);
        final size = ByteData.sublistView(header).getUint32(4);
        final body = position + 8;
        if (_id(header, 0) == 'COMM') {
          final comm = ByteData.sublistView(
            await input.read(math.min(size, 64)),
          );
          if (comm.lengthInBytes < 18) {
            throw const AiffFormatException('damaged AIFF header');
          }
          channels = comm.getUint16(0);
          frames = comm.getUint32(2);
          bits = comm.getUint16(6);
          rate = _extended(comm, 8).round();
          if (kind == 'AIFC' && comm.lengthInBytes >= 22) {
            compression = _id(Uint8List.sublistView(comm), 18);
          }
        } else if (_id(header, 0) == 'SSND' && size >= 8) {
          final ssnd = ByteData.sublistView(await input.read(8));
          dataStart = body + 8 + ssnd.getUint32(0);
          dataEnd = math.min(body + size, length);
        }
        position = body + size + (size & 1);
      }

      if (channels == null || frames == null || bits == null || rate == null) {
        throw const AiffFormatException('damaged AIFF header');
      }
      final float = compression == 'fl32' || compression == 'FL32';
      final littleEndian = compression == 'sowt';
      if (!float && !littleEndian && !_bigEndianPcm.contains(compression)) {
        throw AiffFormatException(
          'compressed AIFF ("${compression.trim()}") is not supported',
        );
      }
      if (channels < 1 ||
          channels > 64 ||
          rate < 1 ||
          rate > 1000000 ||
          bits < 1 ||
          bits > 32 ||
          (float && bits != 32)) {
        throw const AiffFormatException('unsupported AIFF sample format');
      }

      final width = (bits + 7) ~/ 8;
      final frameBytes = width * channels;
      final stored = math.max(0, dataEnd - dataStart) ~/ frameBytes;
      final total = math.min(math.min(frames, stored), rate * maxSeconds);
      if (total <= 0) throw const AiffFormatException('the file has no audio');
      final dataBytes = total * frameBytes;
      if (dataBytes > 0x7FFF0000) {
        throw const AiffFormatException('the file is too large');
      }

      output = await part.open(mode: FileMode.write);
      await output.writeFrom(
        _wavHeader(float ? 3 : 1, channels, rate, width * 8, dataBytes),
      );
      await input.setPosition(dataStart);
      final step = math.max(1, _chunkBytes ~/ frameBytes) * frameBytes;
      for (var done = 0; done < dataBytes; done += step) {
        final want = math.min(step, dataBytes - done);
        final chunk = await input.read(want);
        if (chunk.length != want) {
          throw const AiffFormatException('the file is cut short');
        }
        _toWavOrder(chunk, width, swap: !littleEndian);
        await output.writeFrom(chunk);
      }
      if (dataBytes.isOdd) await output.writeByte(0);
      await output.close();
      output = null;
      await part.rename(target.path);
    } catch (_) {
      try {
        await output?.close();
        if (part.existsSync()) part.deleteSync();
      } catch (_) {}
      rethrow;
    } finally {
      await input.close();
    }
  }

  static String _id(Uint8List bytes, int at) => bytes.length < at + 4
      ? ''
      : String.fromCharCodes(bytes.sublist(at, at + 4));

  /// The 80-bit IEEE extended float AIFF uses for the sample rate.
  static double _extended(ByteData data, int at) {
    final signAndExponent = data.getUint16(at);
    final exponent = signAndExponent & 0x7FFF;
    final mantissa =
        data.getUint32(at + 2) * 4294967296.0 + data.getUint32(at + 6);
    if (exponent == 0 || mantissa == 0) return 0;
    final value = mantissa * math.pow(2, exponent - 16383 - 63);
    if (!value.isFinite) return 0;
    return signAndExponent & 0x8000 != 0 ? -value : value;
  }

  static void _toWavOrder(Uint8List bytes, int width, {required bool swap}) {
    if (width == 1) {
      for (var i = 0; i < bytes.length; i++) {
        bytes[i] ^= 0x80;
      }
      return;
    }
    if (!swap) return;
    for (var i = 0; i < bytes.length; i += width) {
      for (var a = i, z = i + width - 1; a < z; a++, z--) {
        final t = bytes[a];
        bytes[a] = bytes[z];
        bytes[z] = t;
      }
    }
  }

  static Uint8List _wavHeader(
    int tag,
    int channels,
    int rate,
    int bits,
    int dataBytes,
  ) {
    final header = ByteData(44);
    void id(int at, String text) {
      for (var i = 0; i < 4; i++) {
        header.setUint8(at + i, text.codeUnitAt(i));
      }
    }

    final frameBytes = channels * bits ~/ 8;
    id(0, 'RIFF');
    header.setUint32(4, 36 + dataBytes + (dataBytes & 1), Endian.little);
    id(8, 'WAVE');
    id(12, 'fmt ');
    header.setUint32(16, 16, Endian.little);
    header.setUint16(20, tag, Endian.little);
    header.setUint16(22, channels, Endian.little);
    header.setUint32(24, rate, Endian.little);
    header.setUint32(28, rate * frameBytes, Endian.little);
    header.setUint16(32, frameBytes, Endian.little);
    header.setUint16(34, bits, Endian.little);
    id(36, 'data');
    header.setUint32(40, dataBytes, Endian.little);
    return header.buffer.asUint8List();
  }
}
