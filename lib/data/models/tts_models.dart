/// Supported TTS engines (Device native + Google Gemini).
enum TtsEngine {
  device,
  gemini;

  String get storageKey => name;

  static TtsEngine fromStorage(String? value) {
    return value == 'gemini' ? TtsEngine.gemini : TtsEngine.device;
  }
}

/// Speaker gender category.
enum VoiceGender {
  female,
  male,
  unknown;

  String get code => switch (this) {
        VoiceGender.female => 'F',
        VoiceGender.male => 'M',
        VoiceGender.unknown => 'U',
      };

  String get labelKo => switch (this) {
        VoiceGender.female => '여성',
        VoiceGender.male => '남성',
        VoiceGender.unknown => '성별 모름',
      };

  static VoiceGender fromCode(String? code) {
    return code == 'M' ? VoiceGender.male : VoiceGender.female;
  }
}

/// Playback lifecycle status reflected on the ON AIR badge.
enum PlaybackStatus {
  idle,
  loading,
  playing,
  paused;

  bool get isReading => this != PlaybackStatus.idle;

  String get lampLabel => switch (this) {
        PlaybackStatus.idle => '대기',
        PlaybackStatus.loading => '음성 받는 중',
        PlaybackStatus.playing => '읽는 중',
        PlaybackStatus.paused => '일시정지',
      };
}

/// Gemini TTS model metadata.
class GeminiModel {
  const GeminiModel({
    required this.id,
    required this.label,
    required this.isNewFormat,
    required this.supportsClone,
  });

  final String id;
  final String label;

  /// `true` for 3.8 models (`speech_metadata.style`, `<short/long pause>`, `voice`).
  /// `false` for 2.5 preview (`prebuiltVoiceConfig.voiceName`, prompt-prefixed style).
  final bool isNewFormat;
  final bool supportsClone;
}

/// Gemini style preset item.
class StylePreset {
  const StylePreset({
    required this.id,
    required this.label,
    required this.stylePrompt,
  });

  final String id;
  final String label;
  final String stylePrompt;
}

/// Unified voice item across Device TTS and Gemini TTS.
class VoiceOption {
  const VoiceOption({
    required this.id,
    required this.name,
    required this.gender,
    required this.engine,
    this.description = '',
    this.locale = 'ko-KR',
    this.isCloned = false,
    this.isOnline = false,
    this.rawMap,
  });

  final String id;
  final String name;
  final VoiceGender gender;
  final TtsEngine engine;
  final String description;
  final String locale;
  final bool isCloned;
  final bool isOnline;
  final Map<String, String>? rawMap;

  String get displayLabel {
    if (description.isNotEmpty) return '$name ($description)';
    if (gender == VoiceGender.unknown && !isCloned) return '$name (성별 모름)';
    return name;
  }
}

/// Persisted metadata for a Gemini replicated ("My Voice") entry.
class ClonedVoice {
  const ClonedVoice({
    required this.id,
    required this.name,
  });

  final String id;
  final String name;

  Map<String, dynamic> toJson() => {'id': id, 'name': name};

  factory ClonedVoice.fromJson(Map<String, dynamic> json) {
    return ClonedVoice(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? '내 목소리').toString(),
    );
  }
}

/// Saved script entry for the mobile/web Script Library.
class SavedScript {
  const SavedScript({
    required this.id,
    required this.title,
    required this.content,
    required this.updatedAtMillis,
  });

  final String id;
  final String title;
  final String content;
  final int updatedAtMillis;

  DateTime get updatedAt =>
      DateTime.fromMillisecondsSinceEpoch(updatedAtMillis);

  SavedScript copyWith({
    String? title,
    String? content,
    int? updatedAtMillis,
  }) {
    return SavedScript(
      id: id,
      title: title ?? this.title,
      content: content ?? this.content,
      updatedAtMillis: updatedAtMillis ?? this.updatedAtMillis,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'content': content,
        'updatedAtMillis': updatedAtMillis,
      };

  factory SavedScript.fromJson(Map<String, dynamic> json) {
    return SavedScript(
      id: (json['id'] ?? '').toString(),
      title: (json['title'] ?? '제목 없음').toString(),
      content: (json['content'] ?? '').toString(),
      updatedAtMillis: (json['updatedAtMillis'] as num?)?.toInt() ?? 0,
    );
  }
}
