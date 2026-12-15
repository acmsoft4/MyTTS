import 'dart:collection';
import 'dart:typed_data';

import 'package:just_audio/just_audio.dart';

import 'audio_platform.dart';

class _CacheEntry {
  _CacheEntry({
    required this.bytes,
    required this.source,
    required this.handle,
  });

  final Uint8List bytes;
  final AudioSource source;
  final String handle;
}

/// Bounded LRU audio cache that works identically on Android, iOS, and Web.
class AudioCacheService {
  AudioCacheService({this.maxBytes = 40 * 1024 * 1024});

  final int maxBytes;
  final LinkedHashMap<String, _CacheEntry> _entries =
      LinkedHashMap<String, _CacheEntry>();
  final Map<String, Future<_CacheEntry>> _inflight = {};
  int _totalBytes = 0;

  int get totalBytes => _totalBytes;
  int get entryCount => _entries.length;

  /// Returns cached WAV bytes if already synthesized.
  Uint8List? getBytes(String key) {
    final hit = _entries.remove(key);
    if (hit == null) return null;
    _entries[key] = hit;
    return hit.bytes;
  }

  /// Gets or computes a playable [AudioSource] + raw WAV bytes, deduplicating
  /// concurrent requests for the same key (prefetch-friendly).
  Future<({AudioSource source, Uint8List bytes})> getOrFetch(
    String key,
    Future<Uint8List> Function() fetcher,
  ) async {
    final existing = _entries.remove(key);
    if (existing != null) {
      _entries[key] = existing;
      return (source: existing.source, bytes: existing.bytes);
    }

    final pending = _inflight[key];
    if (pending != null) {
      final entry = await pending;
      return (source: entry.source, bytes: entry.bytes);
    }

    final future = () async {
      final wavBytes = await fetcher();
      final prepared = await AudioPlatform.preparePlayableWav(key, wavBytes);
      final entry = _CacheEntry(
        bytes: wavBytes,
        source: prepared.source,
        handle: prepared.handle,
      );
      _entries[key] = entry;
      _totalBytes += wavBytes.length;
      await _evictIfNeeded();
      return entry;
    }();

    _inflight[key] = future;
    try {
      final entry = await future;
      return (source: entry.source, bytes: entry.bytes);
    } finally {
      _inflight.remove(key);
    }
  }

  Future<void> _evictIfNeeded() async {
    while (_totalBytes > maxBytes && _entries.length > 1) {
      final oldestKey = _entries.keys.first;
      final oldest = _entries.remove(oldestKey)!;
      _totalBytes -= oldest.bytes.length;
      await AudioPlatform.releaseHandle(oldest.handle);
    }
  }

  Future<void> clear() async {
    final handles = _entries.values.map((e) => e.handle).toList();
    _entries.clear();
    _inflight.clear();
    _totalBytes = 0;
    for (final h in handles) {
      await AudioPlatform.releaseHandle(h);
    }
    await AudioPlatform.clearDiskCache();
  }
}
