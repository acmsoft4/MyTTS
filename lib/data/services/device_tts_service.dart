import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';

import '../models/tts_models.dart';

/// Cross-platform wrapper around [FlutterTts] (Android, iOS, and Web Speech API).
class DeviceTtsService {
  DeviceTtsService({FlutterTts? tts}) : _tts = tts ?? FlutterTts();

  final FlutterTts _tts;
  bool _initialized = false;

  static final RegExp _femaleRe = RegExp(
    r'sunhi|heami|yuna|jian|suhyun|sora|seoyeon|google 한국의|한국어 ?[12]\b|x-kob|x-ism|female|여성|woman',
    caseSensitive: false,
  );
  static final RegExp _maleRe = RegExp(
    r'injoon|hyunsu|minsu|bongjin|gookmin|한국어 ?[34]\b|x-koc|x-kod|\bmale\b|남성|\bman\b',
    caseSensitive: false,
  );

  Future<void> init({
    required VoidCallback onComplete,
    required void Function(String error) onError,
  }) async {
    if (_initialized) return;
    _initialized = true;

    _tts.setCompletionHandler(onComplete);
    _tts.setErrorHandler((dynamic msg) => onError(msg.toString()));

    try {
      await _tts.setLanguage('ko-KR');
    } catch (_) {}

    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
      try {
        await _tts.setSharedInstance(true);
        await _tts.setIosAudioCategory(
          IosTextToSpeechAudioCategory.playback,
          [
            IosTextToSpeechAudioCategoryOptions.allowBluetooth,
            IosTextToSpeechAudioCategoryOptions.allowBluetoothA2DP,
            IosTextToSpeechAudioCategoryOptions.mixWithOthers,
          ],
          IosTextToSpeechAudioMode.voicePrompt,
        );
      } catch (_) {}
    }
  }

  /// Classifies a device voice name into Female / Male / Unknown.
  static VoiceGender classifyGender(String name) {
    if (_femaleRe.hasMatch(name)) return VoiceGender.female;
    if (_maleRe.hasMatch(name)) return VoiceGender.male;
    return VoiceGender.unknown;
  }

  static int _qualityScore(String name) {
    var score = 0;
    if (RegExp(r'natural|online', caseSensitive: false).hasMatch(name)) {
      score += 4;
    }
    if (RegExp(r'neural|premium|enhanced|향상|고품질', caseSensitive: false)
        .hasMatch(name)) {
      score += 2;
    }
    if (RegExp(r'compact', caseSensitive: false).hasMatch(name)) {
      score -= 1;
    }
    return score;
  }

  static String _cleanLabel(String rawName) {
    return rawName
        .replaceFirst(RegExp(r'^Microsoft '), '')
        .replaceFirst(RegExp(r' - Korean \(Korea\)'), '')
        .replaceFirst(
          RegExp(r'Android Speech Recognition and Synthesis from Google '),
          'Google ',
        );
  }

  /// Fetches available Korean voices sorted by quality.
  Future<List<VoiceOption>> loadKoreanVoices() async {
    try {
      final raw = await _tts.getVoices;
      if (raw is! List) return const [];
      final entries = <(VoiceOption, int)>[];
      for (final item in raw) {
        if (item is! Map) continue;
        final name = (item['name'] ?? '').toString();
        final locale = (item['locale'] ?? item['lang'] ?? '').toString();
        if (name.isEmpty) continue;
        final isKo = RegExp(r'^ko', caseSensitive: false)
                .hasMatch(locale.replaceAll('_', '-')) ||
            RegExp(r'korean|한국', caseSensitive: false).hasMatch(name);
        if (!isKo) continue;

        final rawMap = <String, String>{
          'name': name,
          if (locale.isNotEmpty) 'locale': locale,
        };
        final option = VoiceOption(
          id: name,
          name: _cleanLabel(name),
          gender: classifyGender(name),
          engine: TtsEngine.device,
          locale: locale.isEmpty ? 'ko-KR' : locale,
          isOnline: RegExp(r'natural|online', caseSensitive: false).hasMatch(name),
          rawMap: rawMap,
        );
        entries.add((option, _qualityScore(name)));
      }
      entries.sort((a, b) => b.$2.compareTo(a.$2));
      return entries.map((e) => e.$1).toList();
    } catch (_) {
      return const [];
    }
  }

  /// Calculates pitch shift when substituting a different-gender voice.
  static double substitutePitchShift({
    required VoiceOption? voice,
    required VoiceGender desiredGender,
    required List<VoiceOption> allVoices,
  }) {
    if (voice == null || voice.isCloned) return 1.0;
    final hasOwn = allVoices.any((v) => v.gender == desiredGender);
    final isSub = voice.gender != desiredGender &&
        (voice.gender != VoiceGender.unknown || !hasOwn);
    if (!isSub) return 1.0;
    return desiredGender == VoiceGender.male ? 0.72 : 1.25;
  }

  /// Speaks [text] with normalized cross-platform speech rate and pitch.
  Future<void> speak({
    required String text,
    required double rate,
    required double pitch,
    VoiceOption? voice,
  }) async {
    await _tts.stop();
    if (voice?.rawMap != null) {
      try {
        await _tts.setVoice(voice!.rawMap!);
      } catch (_) {}
    } else {
      try {
        await _tts.setLanguage('ko-KR');
      } catch (_) {}
    }

    // Web Speech API uses 1.0 as normal speed; mobile flutter_tts uses 0.5 as normal speed.
    final platformRate = kIsWeb
        ? rate.clamp(0.5, 2.0)
        : (rate * 0.5).clamp(0.2, 0.95);
    await _tts.setSpeechRate(platformRate);
    await _tts.setPitch(pitch.clamp(0.5, 2.0));
    await _tts.speak(text);
  }

  Future<void> stop() async {
    try {
      await _tts.stop();
    } catch (_) {}
  }
}
