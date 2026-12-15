import 'dart:io';
import 'dart:typed_data';

import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';

import 'wav_utils.dart';

Future<Directory> _cacheDir() async {
  final tmp = await getTemporaryDirectory();
  final dir = Directory('${tmp.path}/mytts_audio_cache');
  if (!await dir.exists()) {
    await dir.create(recursive: true);
  }
  return dir;
}

Future<({AudioSource source, String handle})> preparePlayableWav(
  String cacheKey,
  Uint8List wavBytes,
) async {
  final dir = await _cacheDir();
  final safeName = cacheKey.hashCode.toUnsigned(32).toRadixString(16);
  final file = File('${dir.path}/tts_$safeName.wav');
  await file.writeAsBytes(wavBytes, flush: true);
  return (source: AudioSource.file(file.path), handle: file.path);
}

Future<void> releaseHandle(String handle) async {
  if (handle.isEmpty) return;
  try {
    final f = File(handle);
    if (await f.exists()) {
      await f.delete();
    }
  } catch (_) {}
}

Future<void> clearDiskCache() async {
  try {
    final dir = await _cacheDir();
    if (await dir.exists()) {
      await dir.delete(recursive: true);
    }
  } catch (_) {}
}

Future<String> createRecordingPath(String prefix) async {
  final dir = await _cacheDir();
  final ts = DateTime.now().millisecondsSinceEpoch;
  return '${dir.path}/${prefix}_$ts.wav';
}

Future<Uint8List> readRecordedBytes(String pathOrUrl) async {
  return File(pathOrUrl).readAsBytes();
}

Future<Uint8List?> decodeAudioFileToWav24k(Uint8List rawBytes) async {
  if (WavUtils.isRiffWav(rawBytes)) return rawBytes;
  return null;
}
