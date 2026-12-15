import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/audio/audio_cache_service.dart';
import '../core/storage/app_storage.dart';
import '../data/services/device_tts_service.dart';
import '../data/services/gemini_tts_service.dart';

/// Overridden in `main.dart` with an initialized [AppStorage] instance.
final appStorageProvider = Provider<AppStorage>((ref) {
  throw UnimplementedError('appStorageProvider must be overridden at startup');
});

final geminiServiceProvider = Provider<GeminiTtsService>((ref) {
  final service = GeminiTtsService();
  ref.onDispose(service.dispose);
  return service;
});

final deviceTtsServiceProvider = Provider<DeviceTtsService>((ref) {
  return DeviceTtsService();
});

final audioCacheProvider = Provider<AudioCacheService>((ref) {
  final cache = AudioCacheService();
  ref.onDispose(() {
    cache.clear();
  });
  return cache;
});
