import 'dart:typed_data';

/// The WAV sample encodings the sampler can read.
///
/// Must accept the same files and decode them to the same values as the
/// native loader `AudioEngine::loadWavMono16OrFloat` in audio_engine.cpp.
class WavFormat {
  static const int pcm = 1;
  static const int float = 3;
  static const int _extensible = 0xFFFE;

  /// Format tag of the `fmt ` chunk whose body starts at [offset] and is
  /// [size] bytes long. WAVE_FORMAT_EXTENSIBLE keeps the real tag in the
  /// first two bytes of its SubFormat GUID.
  static int tag(ByteData data, int offset, int size) {
    final tag = data.getUint16(offset, Endian.little);
    if (tag == _extensible && size >= 40) {
      return data.getUint16(offset + 24, Endian.little);
    }
    return tag;
  }

  /// 8/16/24/32-bit integer PCM and 32-bit float.
  static bool isSupported(int tag, int bits) =>
      (tag == pcm && (bits == 8 || bits == 16 || bits == 24 || bits == 32)) ||
      (tag == float && bits == 32);

  /// One sample scaled to -1..1 (float data is returned as stored), or 0.0
  /// when the format is not supported.
  static double sample(ByteData data, int offset, int tag, int bits) {
    if (tag == float) {
      return bits == 32 ? data.getFloat32(offset, Endian.little) : 0.0;
    }
    if (tag != pcm) return 0.0;
    switch (bits) {
      case 8:
        return (data.getUint8(offset) - 128) / 128.0;
      case 16:
        return data.getInt16(offset, Endian.little) / 32768.0;
      case 24:
        int raw =
            data.getUint16(offset, Endian.little) |
            (data.getUint8(offset + 2) << 16);
        if (raw & 0x800000 != 0) raw |= ~0xFFFFFF;
        return raw / 8388608.0;
      case 32:
        return data.getInt32(offset, Endian.little) / 2147483648.0;
    }
    return 0.0;
  }
}
