import 'dart:js_interop';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:just_audio/just_audio.dart';
import 'package:web/web.dart' as web;

import 'wav_utils.dart';

Future<({AudioSource source, String handle})> preparePlayableWav(
  String cacheKey,
  Uint8List wavBytes,
) async {
  final jsPart = wavBytes.toJS;
  final blob = web.Blob(
    <JSAny>[jsPart].toJS,
    web.BlobPropertyBag(type: 'audio/wav'),
  );
  final url = web.URL.createObjectURL(blob);
  return (source: AudioSource.uri(Uri.parse(url)), handle: url);
}

Future<void> releaseHandle(String handle) async {
  if (handle.startsWith('blob:')) {
    try {
      web.URL.revokeObjectURL(handle);
    } catch (_) {}
  }
}

Future<void> clearDiskCache() async {
  // Web uses in-memory Blob URLs managed by AudioCacheService.
}

Future<String> createRecordingPath(String prefix) async {
  // record_web ignores the file path and returns a Blob URL from stop().
  return '${prefix}_${DateTime.now().millisecondsSinceEpoch}.wav';
}

Future<Uint8List> readRecordedBytes(String pathOrUrl) async {
  final res = await http.get(Uri.parse(pathOrUrl));
  if (res.statusCode < 200 || res.statusCode >= 300) {
    throw StateError('Failed to read recorded audio blob (${res.statusCode})');
  }
  return res.bodyBytes;
}

Future<Uint8List?> decodeAudioFileToWav24k(Uint8List rawBytes) async {
  if (WavUtils.isRiffWav(rawBytes)) return rawBytes;
  try {
    final ctx = web.AudioContext();
    try {
      final copied = Uint8List.fromList(rawBytes);
      final decoded =
          await ctx.decodeAudioData(copied.buffer.toJS).toDart;
      const targetRate = WavUtils.defaultSampleRate;
      final frameLen = (decoded.duration * targetRate).ceil().clamp(1, 24000 * 600);
      final offline = web.OfflineAudioContext(
        1.toJS,
        frameLen,
        targetRate,
      );
      final src = offline.createBufferSource();
      src.buffer = decoded;
      src.connect(offline.destination);
      src.start(0);
      final rendered = await offline.startRendering().toDart;
      final channelData = rendered.getChannelData(0).toDart;
      return WavUtils.encodeWavFromFloat32(
        Float32List.fromList(channelData),
        sampleRate: targetRate,
      );
    } finally {
      await ctx.close().toDart;
    }
  } catch (_) {
    return null;
  }
}
