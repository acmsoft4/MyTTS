import 'dart:typed_data';

import 'package:just_audio/just_audio.dart';

import 'audio_platform_io.dart'
    if (dart.library.js_interop) 'audio_platform_web.dart' as impl;

/// Platform-specific audio helpers (disk cache on Android/iOS, Blob URLs on Web).
abstract final class AudioPlatform {
  /// Converts WAV bytes into a playable [AudioSource] and returns a cleanup handle.
  static Future<({AudioSource source, String handle})> preparePlayableWav(
    String cacheKey,
    Uint8List wavBytes,
  ) =>
      impl.preparePlayableWav(cacheKey, wavBytes);

  /// Releases a previously created file or Blob URL handle.
  static Future<void> releaseHandle(String handle) => impl.releaseHandle(handle);

  /// Clears any persistent audio cache files created by this app.
  static Future<void> clearDiskCache() => impl.clearDiskCache();

  /// Returns a file path for [AudioRecorder.start] (empty string on Web).
  static Future<String> createRecordingPath(String prefix) =>
      impl.createRecordingPath(prefix);

  /// Reads bytes from a recorded file path (mobile) or Blob URL (Web).
  static Future<Uint8List> readRecordedBytes(String pathOrUrl) =>
      impl.readRecordedBytes(pathOrUrl);

  /// Decodes an uploaded audio file (MP3/M4A/WAV) to 24kHz mono WAV when supported.
  /// Returns `null` if the platform cannot transcode non-WAV audio natively.
  static Future<Uint8List?> decodeAudioFileToWav24k(Uint8List rawBytes) =>
      impl.decodeAudioFileToWav24k(rawBytes);
}
