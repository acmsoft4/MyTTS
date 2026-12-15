import 'dart:typed_data';

/// Parsed metadata and PCM payload from a RIFF WAV byte buffer.
class WavInfo {
  const WavInfo({
    required this.sampleRate,
    required this.channels,
    required this.bitsPerSample,
    required this.pcmData,
    required this.durationSeconds,
  });

  final int sampleRate;
  final int channels;
  final int bitsPerSample;
  final Uint8List pcmData;
  final double durationSeconds;
}

/// Low-level PCM16 and RIFF WAV helpers used by Gemini TTS and voice cloning.
class WavUtils {
  static const int defaultSampleRate = 24000;

  /// Wraps raw 16-bit signed little-endian PCM bytes with a standard 44-byte WAV header.
  static Uint8List wavFromPcm16(
    Uint8List pcm, {
    int sampleRate = defaultSampleRate,
    int channels = 1,
  }) {
    final buf = ByteData(44 + pcm.length);
    void writeAscii(int offset, String s) {
      for (var i = 0; i < s.length; i++) {
        buf.setUint8(offset + i, s.codeUnitAt(i));
      }
    }

    writeAscii(0, 'RIFF');
    buf.setUint32(4, 36 + pcm.length, Endian.little);
    writeAscii(8, 'WAVE');
    writeAscii(12, 'fmt ');
    buf.setUint32(16, 16, Endian.little); // PCM fmt chunk size
    buf.setUint16(20, 1, Endian.little); // AudioFormat = 1 (PCM)
    buf.setUint16(22, channels, Endian.little);
    buf.setUint32(24, sampleRate, Endian.little);
    buf.setUint32(28, sampleRate * channels * 2, Endian.little);
    buf.setUint16(32, channels * 2, Endian.little);
    buf.setUint16(34, 16, Endian.little);
    writeAscii(36, 'data');
    buf.setUint32(40, pcm.length, Endian.little);

    final out = buf.buffer.asUint8List();
    out.setRange(44, 44 + pcm.length, pcm);
    return out;
  }

  /// Encodes normalized Float32 samples `[-1.0, 1.0]` into 16-bit mono WAV bytes.
  static Uint8List encodeWavFromFloat32(
    Float32List samples, {
    int sampleRate = defaultSampleRate,
  }) {
    final pcm = Uint8List(samples.length * 2);
    final view = ByteData.sublistView(pcm);
    for (var i = 0; i < samples.length; i++) {
      final s = samples[i].clamp(-1.0, 1.0);
      final intVal = s < 0 ? (s * 0x8000).round() : (s * 0x7fff).round();
      view.setInt16(i * 2, intVal, Endian.little);
    }
    return wavFromPcm16(pcm, sampleRate: sampleRate, channels: 1);
  }

  /// Checks whether [bytes] begins with a RIFF WAVE header.
  static bool isRiffWav(Uint8List bytes) {
    return bytes.length > 12 &&
        bytes[0] == 0x52 && // R
        bytes[1] == 0x49 && // I
        bytes[2] == 0x46 && // F
        bytes[3] == 0x46 && // F
        bytes[8] == 0x57 && // W
        bytes[9] == 0x41 && // A
        bytes[10] == 0x56 && // V
        bytes[11] == 0x45; // E
  }

  /// Parses RIFF WAV header chunks (`fmt ` and `data`) and computes duration.
  /// Returns `null` if [bytes] is not a valid PCM WAV buffer.
  static WavInfo? parseWav(Uint8List bytes) {
    if (!isRiffWav(bytes) || bytes.length < 44) return null;
    final view = ByteData.sublistView(bytes);
    var offset = 12;
    int? sampleRate;
    int? channels;
    int? bitsPerSample;
    Uint8List? pcmData;

    while (offset + 8 <= bytes.length) {
      final chunkId = String.fromCharCodes(bytes.sublist(offset, offset + 4));
      final chunkSize = view.getUint32(offset + 4, Endian.little);
      final dataStart = offset + 8;
      final dataEnd = (dataStart + chunkSize).clamp(dataStart, bytes.length);

      if (chunkId == 'fmt ' && dataEnd - dataStart >= 16) {
        channels = view.getUint16(dataStart + 2, Endian.little);
        sampleRate = view.getUint32(dataStart + 4, Endian.little);
        bitsPerSample = view.getUint16(dataStart + 14, Endian.little);
      } else if (chunkId == 'data') {
        pcmData = Uint8List.sublistView(bytes, dataStart, dataEnd);
      }

      // Chunks are word-aligned (even byte boundaries).
      final advance = 8 + chunkSize + (chunkSize.isOdd ? 1 : 0);
      if (advance <= 8) break;
      offset += advance;
    }

    if (sampleRate == null ||
        sampleRate <= 0 ||
        channels == null ||
        channels <= 0 ||
        bitsPerSample == null ||
        bitsPerSample <= 0 ||
        pcmData == null) {
      return null;
    }

    final bytesPerSecond = sampleRate * channels * (bitsPerSample ~/ 8);
    final duration = bytesPerSecond > 0 ? pcmData.length / bytesPerSecond : 0.0;

    return WavInfo(
      sampleRate: sampleRate,
      channels: channels,
      bitsPerSample: bitsPerSample,
      pcmData: pcmData,
      durationSeconds: duration,
    );
  }

  /// Concatenates multiple PCM16 WAV buffers into a single WAV file,
  /// optionally inserting [gapSeconds] of silence between chunks.
  static Uint8List concatWavChunks(
    List<Uint8List> wavChunks, {
    double gapSeconds = 0.0,
  }) {
    if (wavChunks.isEmpty) {
      return wavFromPcm16(Uint8List(0));
    }
    if (wavChunks.length == 1) {
      return wavChunks.first;
    }

    final parsed = <WavInfo>[];
    for (final chunk in wavChunks) {
      final info = parseWav(chunk);
      if (info != null) {
        parsed.add(info);
      }
    }
    if (parsed.isEmpty) return wavChunks.first;

    final rate = parsed.first.sampleRate;
    final channels = parsed.first.channels;
    final bytesPerSample = (parsed.first.bitsPerSample ~/ 8).clamp(1, 4);
    final gapByteCount = gapSeconds > 0
        ? (rate * channels * bytesPerSample * gapSeconds).round()
        : 0;
    final alignedGapBytes = gapByteCount - (gapByteCount % (channels * bytesPerSample));

    final builder = BytesBuilder(copy: false);
    for (var i = 0; i < parsed.length; i++) {
      builder.add(parsed[i].pcmData);
      if (i < parsed.length - 1 && alignedGapBytes > 0) {
        builder.add(Uint8List(alignedGapBytes));
      }
    }

    return wavFromPcm16(
      builder.toBytes(),
      sampleRate: rate,
      channels: channels,
    );
  }
}
