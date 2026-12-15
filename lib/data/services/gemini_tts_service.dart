import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../../core/audio/wav_utils.dart';
import '../../core/text/sentence_splitter.dart';
import '../models/tts_models.dart';

/// Structured error kinds mapped from Gemini API responses.
enum GeminiErrorKind {
  auth,
  denied,
  limit,
  voice,
  model,
  bad,
  empty,
  network,
  http,
}

/// Exception thrown by [GeminiTtsService] with localized user guidance.
class GeminiException implements Exception {
  const GeminiException(this.kind, {this.status = 0, this.detail = ''});

  final GeminiErrorKind kind;
  final int status;
  final String detail;

  String get userMessage {
    switch (kind) {
      case GeminiErrorKind.auth:
        return 'Gemini API 키가 맞지 않아요. Google AI Studio의 API 키 화면에서 키를 다시 복사해 넣어 주세요.';
      case GeminiErrorKind.denied:
        return 'Gemini가 이 키로는 쓸 수 없다고 했어요. 키에 Gemini API 사용이 허용돼 있는지, 이 모델이나 기능을 쓸 수 있는 계정인지 확인해 주세요.${detail.isNotEmpty ? ' ($detail)' : ''}';
      case GeminiErrorKind.limit:
        return 'Gemini 요청 한도에 걸렸어요. 무료 사용량은 1분·하루 요청 수에 제한이 있어요. 잠시 뒤 다시 시도하거나 다른 모델을 골라 보세요.';
      case GeminiErrorKind.voice:
        return '"$detail"은(는) Gemini 목소리가 아니에요. 음성 엔진에서 Gemini를 고른 뒤 목소리 목록에서 다시 골라 주세요.';
      case GeminiErrorKind.model:
        return '이 모델을 찾지 못했어요. 모델 목록에서 다른 모델을 골라 주세요.';
      case GeminiErrorKind.bad:
        return 'Gemini가 요청을 거절했어요. 목소리·모델·말투 설정을 확인해 주세요.${detail.isNotEmpty ? ' ($detail)' : ''}';
      case GeminiErrorKind.empty:
        return 'Gemini가 음성을 돌려주지 않았어요${detail.isNotEmpty ? ' ($detail)' : ''}. 문장을 조금 바꾸거나 다시 시도해 주세요.';
      case GeminiErrorKind.network:
        return 'Gemini에 연결하지 못했어요. 인터넷 연결을 확인해 주세요.';
      case GeminiErrorKind.http:
        return 'Gemini 음성을 만들지 못했어요 ($status${detail.isNotEmpty ? ', $detail' : ''}).';
    }
  }

  @override
  String toString() => 'GeminiException($kind, status=$status, detail=$detail)';
}

/// Client for Google Gemini TTS generation and Voice Replication (`v1beta`).
///
/// Faithfully ports `web/gemini-tts.js` with cross-platform `package:http`
/// support for Android, iOS, and Web.
class GeminiTtsService {
  GeminiTtsService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  static const String apiBase =
      'https://generativelanguage.googleapis.com/v1beta';

  static const String consentKo =
      '나는 이 음성의 소유자이며 구글이 이 음성을 사용하여 음성 합성 모델을 생성할 것을 허용합니다.';

  static const String sourceReadingScript =
      '안녕하세요. 지금부터 제 목소리를 녹음하겠습니다. 오늘은 전기차 충전기의 사용 방법을 차례대로 안내해 드리려고 합니다. 먼저 충전 커넥터를 차량에 연결하고, 화면의 안내에 따라 결제를 진행해 주세요. 충전이 끝나면 커넥터를 분리해 제자리에 걸어 주시면 됩니다.';

  static const List<GeminiModel> models = [
    GeminiModel(
      id: 'gemini-3.8-flash-tts',
      label: 'Gemini 3.8 Flash TTS (내 목소리 가능)',
      isNewFormat: true,
      supportsClone: true,
    ),
    GeminiModel(
      id: 'gemini-3.8-flash-lite-tts',
      label: 'Gemini 3.8 Flash-Lite TTS (빠름, 내 목소리 가능)',
      isNewFormat: true,
      supportsClone: true,
    ),
    GeminiModel(
      id: 'gemini-2.5-flash-preview-tts',
      label: 'Gemini 2.5 Flash TTS 미리보기 (무료 사용량 있음)',
      isNewFormat: false,
      supportsClone: false,
    ),
  ];

  static const List<StylePreset> styles = [
    StylePreset(
      id: 'anchor',
      label: '아나운서 (뉴스)',
      stylePrompt:
          'A professional Korean TV news anchor. Clear, confident and trustworthy, standard Seoul pronunciation, measured pace, crisp articulation, calm and neutral tone.',
    ),
    StylePreset(
      id: 'pt',
      label: 'PT 발표',
      stylePrompt:
          'A confident business presenter giving a slide presentation to an audience. Clear and engaging, steady pace, light emphasis on key numbers and keywords, natural pauses between points.',
    ),
    StylePreset(
      id: 'guide',
      label: '차분한 안내 방송',
      stylePrompt:
          'A calm and polite public guidance announcement, like a station or EV charger voice guide. Slow, clear and reassuring.',
    ),
    StylePreset(
      id: 'friendly',
      label: '밝고 친근하게',
      stylePrompt: 'Warm, bright and friendly, natural conversational tone.',
    ),
    StylePreset(
      id: 'none',
      label: '지정하지 않음',
      stylePrompt: '',
    ),
    StylePreset(
      id: 'custom',
      label: '직접 입력',
      stylePrompt: '',
    ),
  ];

  /// Built-in 30 Gemini voices (14 female + 16 male, Chirp 3 HD gender alignment).
  static const List<VoiceOption> builtInVoices = [
    VoiceOption(id: 'Kore', name: 'Kore', description: '단단한', gender: VoiceGender.female, engine: TtsEngine.gemini, isOnline: true),
    VoiceOption(id: 'Zephyr', name: 'Zephyr', description: '밝은', gender: VoiceGender.female, engine: TtsEngine.gemini, isOnline: true),
    VoiceOption(id: 'Leda', name: 'Leda', description: '젊은', gender: VoiceGender.female, engine: TtsEngine.gemini, isOnline: true),
    VoiceOption(id: 'Aoede', name: 'Aoede', description: '산뜻한', gender: VoiceGender.female, engine: TtsEngine.gemini, isOnline: true),
    VoiceOption(id: 'Callirrhoe', name: 'Callirrhoe', description: '편안한', gender: VoiceGender.female, engine: TtsEngine.gemini, isOnline: true),
    VoiceOption(id: 'Autonoe', name: 'Autonoe', description: '밝은', gender: VoiceGender.female, engine: TtsEngine.gemini, isOnline: true),
    VoiceOption(id: 'Despina', name: 'Despina', description: '부드러운', gender: VoiceGender.female, engine: TtsEngine.gemini, isOnline: true),
    VoiceOption(id: 'Erinome', name: 'Erinome', description: '또렷한', gender: VoiceGender.female, engine: TtsEngine.gemini, isOnline: true),
    VoiceOption(id: 'Laomedeia', name: 'Laomedeia', description: '경쾌한', gender: VoiceGender.female, engine: TtsEngine.gemini, isOnline: true),
    VoiceOption(id: 'Achernar', name: 'Achernar', description: '여린', gender: VoiceGender.female, engine: TtsEngine.gemini, isOnline: true),
    VoiceOption(id: 'Gacrux', name: 'Gacrux', description: '성숙한', gender: VoiceGender.female, engine: TtsEngine.gemini, isOnline: true),
    VoiceOption(id: 'Pulcherrima', name: 'Pulcherrima', description: '힘 있는', gender: VoiceGender.female, engine: TtsEngine.gemini, isOnline: true),
    VoiceOption(id: 'Vindemiatrix', name: 'Vindemiatrix', description: '온화한', gender: VoiceGender.female, engine: TtsEngine.gemini, isOnline: true),
    VoiceOption(id: 'Sulafat', name: 'Sulafat', description: '따뜻한', gender: VoiceGender.female, engine: TtsEngine.gemini, isOnline: true),
    VoiceOption(id: 'Charon', name: 'Charon', description: '정보 전달형', gender: VoiceGender.male, engine: TtsEngine.gemini, isOnline: true),
    VoiceOption(id: 'Orus', name: 'Orus', description: '단단한', gender: VoiceGender.male, engine: TtsEngine.gemini, isOnline: true),
    VoiceOption(id: 'Puck', name: 'Puck', description: '경쾌한', gender: VoiceGender.male, engine: TtsEngine.gemini, isOnline: true),
    VoiceOption(id: 'Fenrir', name: 'Fenrir', description: '들뜬', gender: VoiceGender.male, engine: TtsEngine.gemini, isOnline: true),
    VoiceOption(id: 'Iapetus', name: 'Iapetus', description: '또렷한', gender: VoiceGender.male, engine: TtsEngine.gemini, isOnline: true),
    VoiceOption(id: 'Alnilam', name: 'Alnilam', description: '단단한', gender: VoiceGender.male, engine: TtsEngine.gemini, isOnline: true),
    VoiceOption(id: 'Rasalgethi', name: 'Rasalgethi', description: '정보 전달형', gender: VoiceGender.male, engine: TtsEngine.gemini, isOnline: true),
    VoiceOption(id: 'Sadaltager', name: 'Sadaltager', description: '박식한', gender: VoiceGender.male, engine: TtsEngine.gemini, isOnline: true),
    VoiceOption(id: 'Schedar', name: 'Schedar', description: '고른', gender: VoiceGender.male, engine: TtsEngine.gemini, isOnline: true),
    VoiceOption(id: 'Algieba', name: 'Algieba', description: '부드러운', gender: VoiceGender.male, engine: TtsEngine.gemini, isOnline: true),
    VoiceOption(id: 'Umbriel', name: 'Umbriel', description: '편안한', gender: VoiceGender.male, engine: TtsEngine.gemini, isOnline: true),
    VoiceOption(id: 'Enceladus', name: 'Enceladus', description: '숨결 섞인', gender: VoiceGender.male, engine: TtsEngine.gemini, isOnline: true),
    VoiceOption(id: 'Algenib', name: 'Algenib', description: '거친', gender: VoiceGender.male, engine: TtsEngine.gemini, isOnline: true),
    VoiceOption(id: 'Achird', name: 'Achird', description: '친근한', gender: VoiceGender.male, engine: TtsEngine.gemini, isOnline: true),
    VoiceOption(id: 'Zubenelgenubi', name: 'Zubenelgenubi', description: '가벼운', gender: VoiceGender.male, engine: TtsEngine.gemini, isOnline: true),
    VoiceOption(id: 'Sadachbia', name: 'Sadachbia', description: '활기찬', gender: VoiceGender.male, engine: TtsEngine.gemini, isOnline: true),
  ];

  static GeminiModel modelById(String? id) {
    for (final m in models) {
      if (m.id == id) return m;
    }
    return models.first;
  }

  static StylePreset styleById(String? id) {
    for (final s in styles) {
      if (s.id == id) return s;
    }
    return styles.first;
  }

  /// Validates that [voice] is either one of the 30 Gemini built-in voices
  /// or a replicated voice ID (`voice_…` / `voicekey_…`).
  static bool validVoice(String? voice) {
    if (voice == null || voice.isEmpty) return false;
    if (RegExp(r'^voice(key)?_').hasMatch(voice)) return true;
    return builtInVoices.any((v) => v.id == voice);
  }

  /// Resolves a safe Gemini voice name, falling back to `Kore` (F) / `Charon` (M).
  static String safeVoiceId(String? voice, VoiceGender gender) {
    if (validVoice(voice)) return voice!;
    return gender == VoiceGender.male ? 'Charon' : 'Kore';
  }

  /// Builds the JSON request body for `models/{model}:generateContent`.
  static Map<String, dynamic> buildGenerateBody({
    required String modelId,
    required String voice,
    required String text,
    String style = '',
  }) {
    final m = modelById(modelId);
    final trimmedStyle = style.trim();
    final formattedText = m.isNewFormat
        ? SentenceSplitter.toGeminiNewPauseTags(text)
        : SentenceSplitter.toGeminiLegacyPauseTags(text);

    final part = <String, dynamic>{'text': formattedText};
    if (m.isNewFormat) {
      if (trimmedStyle.isNotEmpty) {
        part['speech_metadata'] = {'style': trimmedStyle};
      }
    } else if (trimmedStyle.isNotEmpty) {
      part['text'] =
          'Read the following Korean text aloud in this style: $trimmedStyle\nText: $formattedText';
    }

    final voiceConfig = m.isNewFormat
        ? <String, dynamic>{'voice': voice}
        : <String, dynamic>{
            'prebuiltVoiceConfig': {'voiceName': voice},
          };

    return {
      'contents': [
        {
          'role': 'user',
          'parts': [part],
        },
      ],
      'generationConfig': {
        'responseModalities': ['AUDIO'],
        'speechConfig': {'voiceConfig': voiceConfig},
      },
    };
  }

  /// Extracts playable WAV bytes from a Gemini `generateContent` JSON payload.
  /// Automatically wraps raw PCM16 (`audio/L16`) responses with a 44-byte WAV header.
  static Uint8List extractAudioWavBytes(Map<String, dynamic> json) {
    final candidates = json['candidates'];
    if (candidates is List && candidates.isNotEmpty) {
      final first = candidates.first;
      if (first is Map<String, dynamic>) {
        final content = first['content'];
        final parts = content is Map<String, dynamic> ? content['parts'] : null;
        if (parts is List) {
          for (final item in parts) {
            if (item is! Map<String, dynamic>) continue;
            final inline = item['inlineData'] ?? item['inline_data'];
            if (inline is Map<String, dynamic> && inline['data'] is String) {
              final rawBytes = base64Decode(inline['data'] as String);
              final mime =
                  (inline['mimeType'] ?? inline['mime_type'] ?? '').toString();
              if (WavUtils.isRiffWav(rawBytes) ||
                  RegExp(r'wav', caseSensitive: false).hasMatch(mime)) {
                return rawBytes;
              }
              final rateMatch = RegExp(r'rate=(\d+)').firstMatch(mime);
              final rate = rateMatch != null
                  ? int.parse(rateMatch.group(1)!)
                  : WavUtils.defaultSampleRate;
              return WavUtils.wavFromPcm16(rawBytes, sampleRate: rate, channels: 1);
            }
          }
        }
        final finishReason = (first['finishReason'] ?? '').toString();
        throw GeminiException(
          GeminiErrorKind.empty,
          status: 200,
          detail: finishReason,
        );
      }
    }

    final feedback = json['promptFeedback'];
    final blockReason = feedback is Map<String, dynamic>
        ? (feedback['blockReason'] ?? '').toString()
        : '';
    throw GeminiException(
      GeminiErrorKind.empty,
      status: 200,
      detail: blockReason,
    );
  }

  Future<Map<String, dynamic>> _call(
    String url,
    String apiKey, {
    String method = 'GET',
    Map<String, dynamic>? body,
  }) async {
    final headers = <String, String>{
      'x-goog-api-key': apiKey.trim(),
    };
    String? encodedBody;
    if (body != null) {
      headers['Content-Type'] = 'application/json';
      encodedBody = jsonEncode(body);
    }

    http.Response res;
    try {
      final uri = Uri.parse(url);
      switch (method) {
        case 'POST':
          res = await _client.post(uri, headers: headers, body: encodedBody);
        case 'DELETE':
          res = await _client.delete(uri, headers: headers);
        default:
          res = await _client.get(uri, headers: headers);
      }
    } catch (e) {
      throw GeminiException(GeminiErrorKind.network, detail: e.toString());
    }

    final responseText = utf8.decode(res.bodyBytes, allowMalformed: true);
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw _classifyHttpError(res.statusCode, responseText);
    }
    if (res.statusCode == 204 || responseText.trim().isEmpty) {
      return <String, dynamic>{};
    }
    final decoded = jsonDecode(responseText);
    return decoded is Map<String, dynamic> ? decoded : <String, dynamic>{};
  }

  GeminiException _classifyHttpError(int status, String bodyText) {
    String message = '';
    String reasons = '';
    try {
      final parsed = jsonDecode(bodyText);
      if (parsed is Map<String, dynamic>) {
        final err = parsed['error'];
        if (err is Map<String, dynamic>) {
          message = (err['message'] ?? '').toString();
          reasons = jsonEncode(err['details'] ?? '');
        }
      }
    } catch (_) {}

    final combined = '$message $reasons';
    GeminiErrorKind kind = GeminiErrorKind.http;
    if (RegExp(r'API_KEY_INVALID|API key', caseSensitive: false)
            .hasMatch(combined) ||
        status == 401) {
      kind = GeminiErrorKind.auth;
    } else if (status == 403) {
      kind = GeminiErrorKind.denied;
    } else if (status == 429) {
      kind = GeminiErrorKind.limit;
    } else if (status == 404) {
      kind = GeminiErrorKind.model;
    } else if (status == 400) {
      kind = GeminiErrorKind.bad;
    }
    return GeminiException(kind, status: status, detail: message);
  }

  /// Synthesizes [text] into 24kHz mono WAV bytes.
  Future<Uint8List> synthesize({
    required String apiKey,
    required String modelId,
    required String voice,
    required String text,
    String style = '',
  }) async {
    if (!validVoice(voice)) {
      throw GeminiException(GeminiErrorKind.voice, detail: voice);
    }
    final m = modelById(modelId);
    final url = '$apiBase/models/${Uri.encodeComponent(m.id)}:generateContent';
    final json = await _call(
      url,
      apiKey,
      method: 'POST',
      body: buildGenerateBody(
        modelId: m.id,
        voice: voice,
        text: text,
        style: style,
      ),
    );
    return extractAudioWavBytes(json);
  }

  /// Verifies API key and model connectivity with a short Korean utterance.
  Future<Uint8List> testConnection({
    required String apiKey,
    required String modelId,
    String voice = 'Kore',
  }) {
    return synthesize(
      apiKey: apiKey,
      modelId: modelId,
      voice: voice,
      text: '연결 확인',
    );
  }

  /// Creates a replicated voice ("내 목소리") on Gemini 3.8 models.
  Future<ClonedVoice> createVoice({
    required String apiKey,
    required String modelId,
    required String name,
    required Uint8List sourceWavBytes,
    required Uint8List consentWavBytes,
  }) async {
    final m = modelById(modelId);
    final displayName = name.trim().isEmpty ? '내 목소리' : name.trim();
    final json = await _call(
      '$apiBase/voices',
      apiKey,
      method: 'POST',
      body: {
        'store': true,
        'voice': {
          'model': m.id,
          'type': 'replicated',
          'display_name': displayName,
          'replicated': {
            'source_audio': {
              'mime_type': 'audio/wav',
              'data': base64Encode(sourceWavBytes),
            },
            'consent_audio': {
              'mime_type': 'audio/wav',
              'data': base64Encode(consentWavBytes),
            },
          },
        },
      },
    );

    final rawName = json['name']?.toString();
    final id = (json['id'] ??
            rawName?.replaceFirst(RegExp(r'^voices/'), '') ??
            json['key'] ??
            '')
        .toString();
    if (id.isEmpty) {
      throw const GeminiException(
        GeminiErrorKind.empty,
        status: 200,
        detail: 'no voice id',
      );
    }
    final resolvedName =
        (json['display_name'] ?? json['displayName'] ?? displayName).toString();
    return ClonedVoice(id: id, name: resolvedName);
  }

  /// Lists replicated voices stored under the current Gemini API project.
  Future<List<ClonedVoice>> listMyVoices(String apiKey) async {
    final json = await _call('$apiBase/voices?type=replicated', apiKey);
    final raw = json['voices'] ?? json['items'];
    if (raw is! List) return const [];
    final out = <ClonedVoice>[];
    for (final item in raw) {
      if (item is! Map<String, dynamic>) continue;
      final id = (item['id'] ??
              (item['name'] ?? '')
                  .toString()
                  .replaceFirst(RegExp(r'^voices/'), ''))
          .toString();
      if (id.isEmpty) continue;
      final name =
          (item['display_name'] ?? item['displayName'] ?? id).toString();
      out.add(ClonedVoice(id: id, name: name));
    }
    return out;
  }

  /// Permanently deletes a replicated voice from Google.
  Future<void> deleteVoice(String apiKey, String voiceId) async {
    await _call(
      '$apiBase/voices/${Uri.encodeComponent(voiceId)}',
      apiKey,
      method: 'DELETE',
    );
  }

  void dispose() {
    _client.close();
  }
}
