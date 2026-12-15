import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/text/ko_normalize.dart';
import '../core/text/sentence_splitter.dart';
import '../data/models/tts_models.dart';
import '../data/services/device_tts_service.dart';
import '../data/services/gemini_tts_service.dart';
import 'app_providers.dart';

const String defaultSampleScript =
    '안녕하세요. 이 앱은 입력한 문장을 자연스러운 목소리로 읽어 드려요.\n'
    '2026.12.15(화) 14:30 기준, 이 충전기의 요금은 1kWh당 324.4원이고 최대 100kW로 충전해요. 지금 배터리는 35%예요.\n'
    '충전을 시작합니다. [쉼] 충전 커넥터를 차량에 끝까지 연결해 주세요. 연결이 확인되면 결제 카드를 단말기에 대 주세요.\n'
    '충전 중에는 커넥터를 무리하게 당기지 마세요. 충전을 마치려면 화면의 종료 버튼을 누른 뒤, 커넥터를 분리해 제자리에 걸어 주세요.\n'
    '이용해 주셔서 감사합니다. [긴 쉼] 안전 운전하세요!';

class SettingsState {
  const SettingsState({
    required this.engine,
    required this.gender,
    required this.deviceVoices,
    required this.selectedDeviceVoiceF,
    required this.selectedDeviceVoiceM,
    required this.selectedGeminiVoiceF,
    required this.selectedGeminiVoiceM,
    required this.geminiApiKey,
    required this.rememberGeminiKey,
    required this.geminiReady,
    required this.geminiTesting,
    required this.geminiModelId,
    required this.geminiStyleId,
    required this.geminiCustomStyle,
    required this.clonedVoices,
    required this.normalizeEnabled,
    required this.spellCapsEnabled,
    required this.dictionaryText,
    required this.rate,
    required this.pitch,
    required this.gapSeconds,
    required this.themeMode,
    required this.scriptFontSize,
    required this.scriptText,
    this.statusMessage = '',
    this.statusIsWarning = false,
  });

  final TtsEngine engine;
  final VoiceGender gender;
  final List<VoiceOption> deviceVoices;
  final String selectedDeviceVoiceF;
  final String selectedDeviceVoiceM;
  final String selectedGeminiVoiceF;
  final String selectedGeminiVoiceM;
  final String geminiApiKey;
  final bool rememberGeminiKey;
  final bool geminiReady;
  final bool geminiTesting;
  final String geminiModelId;
  final String geminiStyleId;
  final String geminiCustomStyle;
  final List<ClonedVoice> clonedVoices;
  final bool normalizeEnabled;
  final bool spellCapsEnabled;
  final String dictionaryText;
  final double rate;
  final double pitch;
  final double gapSeconds;
  final ThemeMode themeMode;
  final double scriptFontSize;
  final String scriptText;
  final String statusMessage;
  final bool statusIsWarning;

  GeminiModel get geminiModel => GeminiTtsService.modelById(geminiModelId);

  List<VoiceOption> get geminiVoices {
    final mine = geminiModel.supportsClone
        ? clonedVoices
            .map((v) => VoiceOption(
                  id: v.id,
                  name: v.name,
                  description: '내 목소리',
                  gender: VoiceGender.unknown,
                  engine: TtsEngine.gemini,
                  isCloned: true,
                  isOnline: true,
                ))
            .toList()
        : <VoiceOption>[];
    return [...mine, ...GeminiTtsService.builtInVoices];
  }

  List<VoiceOption> get availableVoices =>
      engine == TtsEngine.gemini ? geminiVoices : deviceVoices;

  int get femaleVoiceCount =>
      availableVoices.where((v) => v.gender == VoiceGender.female).length;

  int get maleVoiceCount =>
      availableVoices.where((v) => v.gender == VoiceGender.male).length;

  String get _selectedVoiceId {
    if (engine == TtsEngine.gemini) {
      return gender == VoiceGender.male
          ? selectedGeminiVoiceM
          : selectedGeminiVoiceF;
    }
    return gender == VoiceGender.male
        ? selectedDeviceVoiceM
        : selectedDeviceVoiceF;
  }

  VoiceOption? get currentVoice {
    final list = availableVoices;
    if (list.isEmpty) return null;
    final want = _selectedVoiceId;
    if (want.isNotEmpty) {
      for (final v in list) {
        if (v.id == want) return v;
      }
    }
    // Prefer first matching-gender non-cloned voice.
    for (final v in list) {
      if (!v.isCloned && v.gender == gender) return v;
    }
    for (final v in list) {
      if (!v.isCloned) return v;
    }
    return list.first;
  }

  /// Safe Gemini voice ID guaranteed to pass `GeminiTtsService.validVoice`.
  String get safeGeminiVoiceId {
    final v = currentVoice;
    if (v != null && v.engine == TtsEngine.gemini) {
      return GeminiTtsService.safeVoiceId(v.id, gender);
    }
    return GeminiTtsService.safeVoiceId(null, gender);
  }

  String get effectiveStylePrompt {
    if (geminiStyleId == 'custom') return geminiCustomStyle.trim();
    return GeminiTtsService.styleById(geminiStyleId).stylePrompt;
  }

  String get currentStyleLabel {
    if (geminiStyleId == 'custom') {
      final t = geminiCustomStyle.trim();
      return t.isEmpty ? '직접 입력' : (t.length > 14 ? '${t.substring(0, 14)}…' : t);
    }
    return GeminiTtsService.styleById(geminiStyleId).label;
  }

  double get effectivePitchShift {
    if (engine == TtsEngine.gemini) return 1.0;
    return DeviceTtsService.substitutePitchShift(
      voice: currentVoice,
      desiredGender: gender,
      allVoices: deviceVoices,
    );
  }

  String get normalizedPreview {
    return SentenceSplitter.unmarkPauses(
      SentenceSplitter.prepareForSpeech(
        scriptText,
        normalize: normalizeEnabled,
        dict: dictionaryText,
        spellCaps: spellCapsEnabled,
      ),
    );
  }

  SettingsState copyWith({
    TtsEngine? engine,
    VoiceGender? gender,
    List<VoiceOption>? deviceVoices,
    String? selectedDeviceVoiceF,
    String? selectedDeviceVoiceM,
    String? selectedGeminiVoiceF,
    String? selectedGeminiVoiceM,
    String? geminiApiKey,
    bool? rememberGeminiKey,
    bool? geminiReady,
    bool? geminiTesting,
    String? geminiModelId,
    String? geminiStyleId,
    String? geminiCustomStyle,
    List<ClonedVoice>? clonedVoices,
    bool? normalizeEnabled,
    bool? spellCapsEnabled,
    String? dictionaryText,
    double? rate,
    double? pitch,
    double? gapSeconds,
    ThemeMode? themeMode,
    double? scriptFontSize,
    String? scriptText,
    String? statusMessage,
    bool? statusIsWarning,
  }) {
    return SettingsState(
      engine: engine ?? this.engine,
      gender: gender ?? this.gender,
      deviceVoices: deviceVoices ?? this.deviceVoices,
      selectedDeviceVoiceF: selectedDeviceVoiceF ?? this.selectedDeviceVoiceF,
      selectedDeviceVoiceM: selectedDeviceVoiceM ?? this.selectedDeviceVoiceM,
      selectedGeminiVoiceF: selectedGeminiVoiceF ?? this.selectedGeminiVoiceF,
      selectedGeminiVoiceM: selectedGeminiVoiceM ?? this.selectedGeminiVoiceM,
      geminiApiKey: geminiApiKey ?? this.geminiApiKey,
      rememberGeminiKey: rememberGeminiKey ?? this.rememberGeminiKey,
      geminiReady: geminiReady ?? this.geminiReady,
      geminiTesting: geminiTesting ?? this.geminiTesting,
      geminiModelId: geminiModelId ?? this.geminiModelId,
      geminiStyleId: geminiStyleId ?? this.geminiStyleId,
      geminiCustomStyle: geminiCustomStyle ?? this.geminiCustomStyle,
      clonedVoices: clonedVoices ?? this.clonedVoices,
      normalizeEnabled: normalizeEnabled ?? this.normalizeEnabled,
      spellCapsEnabled: spellCapsEnabled ?? this.spellCapsEnabled,
      dictionaryText: dictionaryText ?? this.dictionaryText,
      rate: rate ?? this.rate,
      pitch: pitch ?? this.pitch,
      gapSeconds: gapSeconds ?? this.gapSeconds,
      themeMode: themeMode ?? this.themeMode,
      scriptFontSize: scriptFontSize ?? this.scriptFontSize,
      scriptText: scriptText ?? this.scriptText,
      statusMessage: statusMessage ?? this.statusMessage,
      statusIsWarning: statusIsWarning ?? this.statusIsWarning,
    );
  }
}

class SettingsNotifier extends Notifier<SettingsState> {
  @override
  SettingsState build() {
    final storage = ref.read(appStorageProvider);
    final savedTheme = storage.getString('themeMode', defaultValue: 'system');
    final themeMode = switch (savedTheme) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };

    final savedModel = storage.getString(
      'gmModel',
      defaultValue: GeminiTtsService.models.first.id,
    );
    final validModel = GeminiTtsService.models.any((m) => m.id == savedModel)
        ? savedModel
        : GeminiTtsService.models.first.id;

    final savedStyle = storage.getString('gmStyle', defaultValue: 'anchor');
    final validStyle = GeminiTtsService.styles.any((s) => s.id == savedStyle)
        ? savedStyle
        : 'anchor';

    final initial = SettingsState(
      engine: TtsEngine.fromStorage(storage.getString('engine')),
      gender: VoiceGender.fromCode(storage.getString('gender', defaultValue: 'F')),
      deviceVoices: const [],
      selectedDeviceVoiceF: storage.getString('vF'),
      selectedDeviceVoiceM: storage.getString('vM'),
      selectedGeminiVoiceF:
          storage.getString('gmF', defaultValue: 'Kore'),
      selectedGeminiVoiceM:
          storage.getString('gmM', defaultValue: 'Charon'),
      geminiApiKey: '',
      rememberGeminiKey: storage.getRememberGeminiKey(),
      geminiReady: false,
      geminiTesting: false,
      geminiModelId: validModel,
      geminiStyleId: validStyle,
      geminiCustomStyle: storage.getString('gmCustom'),
      clonedVoices: storage.getClonedVoices(),
      normalizeEnabled: storage.getBool('norm', defaultValue: true),
      spellCapsEnabled: storage.getBool('spellCaps', defaultValue: true),
      dictionaryText:
          storage.getString('dict', defaultValue: KoNormalize.defaultDict),
      rate: storage.getDouble('rate', defaultValue: 1.0).clamp(0.6, 1.6),
      pitch: storage.getDouble('pitch', defaultValue: 1.0).clamp(0.6, 1.4),
      gapSeconds: storage.getDouble('gap', defaultValue: 0.0).clamp(0.0, 2.0),
      themeMode: themeMode,
      scriptFontSize:
          storage.getDouble('fontSize', defaultValue: 17.0).clamp(14.0, 24.0),
      scriptText:
          storage.getString('text', defaultValue: defaultSampleScript),
    );

    // Load secure API key and device voices asynchronously after build.
    Future.microtask(_hydrateAsync);
    return initial;
  }

  Future<void> _hydrateAsync() async {
    final storage = ref.read(appStorageProvider);
    final key = await storage.readGeminiApiKey();
    final voices = await ref.read(deviceTtsServiceProvider).loadKoreanVoices();
    state = state.copyWith(
      geminiApiKey: key,
      deviceVoices: voices,
    );
  }

  Future<void> refreshDeviceVoices() async {
    final voices = await ref.read(deviceTtsServiceProvider).loadKoreanVoices();
    state = state.copyWith(deviceVoices: voices);
  }

  void setEngine(TtsEngine engine) {
    state = state.copyWith(engine: engine, statusMessage: '', statusIsWarning: false);
    ref.read(appStorageProvider).setString('engine', engine.storageKey);
  }

  void setGender(VoiceGender gender) {
    state = state.copyWith(gender: gender);
    ref.read(appStorageProvider).setString('gender', gender.code);
  }

  void selectVoice(String voiceId) {
    final storage = ref.read(appStorageProvider);
    if (state.engine == TtsEngine.gemini) {
      if (state.gender == VoiceGender.male) {
        state = state.copyWith(selectedGeminiVoiceM: voiceId);
        storage.setString('gmM', voiceId);
      } else {
        state = state.copyWith(selectedGeminiVoiceF: voiceId);
        storage.setString('gmF', voiceId);
      }
    } else {
      if (state.gender == VoiceGender.male) {
        state = state.copyWith(selectedDeviceVoiceM: voiceId);
        storage.setString('vM', voiceId);
      } else {
        state = state.copyWith(selectedDeviceVoiceF: voiceId);
        storage.setString('vF', voiceId);
      }
    }
  }

  Future<void> setGeminiApiKey(String key) async {
    final trimmed = key.trim();
    state = state.copyWith(
      geminiApiKey: trimmed,
      geminiReady: false,
      statusMessage: '',
      statusIsWarning: false,
    );
    await ref.read(audioCacheProvider).clear();
    await ref.read(appStorageProvider).writeGeminiApiKey(
          trimmed,
          remember: state.rememberGeminiKey,
        );
  }

  Future<void> setRememberGeminiKey(bool remember) async {
    state = state.copyWith(rememberGeminiKey: remember);
    await ref.read(appStorageProvider).writeGeminiApiKey(
          state.geminiApiKey,
          remember: remember,
        );
  }

  Future<void> testGeminiConnection() async {
    final key = state.geminiApiKey.trim();
    if (key.isEmpty) {
      setStatus('먼저 Gemini API 키를 입력해 주세요.', isWarning: true);
      return;
    }
    state = state.copyWith(geminiTesting: true, statusMessage: '', statusIsWarning: false);
    try {
      await ref.read(geminiServiceProvider).testConnection(
            apiKey: key,
            modelId: state.geminiModelId,
            voice: state.safeGeminiVoiceId,
          );
      state = state.copyWith(
        geminiReady: true,
        geminiTesting: false,
        statusMessage: '연결됐어요. 이 키로 ${state.geminiModel.label} 모델을 쓸 수 있어요.',
        statusIsWarning: false,
      );
    } on GeminiException catch (e) {
      state = state.copyWith(
        geminiReady: false,
        geminiTesting: false,
        statusMessage: e.userMessage,
        statusIsWarning: true,
      );
    } catch (e) {
      state = state.copyWith(
        geminiReady: false,
        geminiTesting: false,
        statusMessage: '연결 확인 중 오류가 발생했어요: $e',
        statusIsWarning: true,
      );
    }
  }

  void setGeminiModel(String modelId) {
    state = state.copyWith(geminiModelId: modelId, geminiReady: false);
    ref.read(appStorageProvider).setString('gmModel', modelId);
  }

  void setGeminiStyle(String styleId) {
    state = state.copyWith(geminiStyleId: styleId);
    ref.read(appStorageProvider).setString('gmStyle', styleId);
  }

  void setGeminiCustomStyle(String custom) {
    state = state.copyWith(geminiCustomStyle: custom);
    ref.read(appStorageProvider).setString('gmCustom', custom);
  }

  Future<void> setClonedVoices(List<ClonedVoice> voices) async {
    state = state.copyWith(clonedVoices: voices);
    await ref.read(appStorageProvider).saveClonedVoices(voices);
  }

  Future<void> addClonedVoice(ClonedVoice voice) async {
    final updated = [
      ...state.clonedVoices.where((v) => v.id != voice.id),
      voice,
    ];
    await setClonedVoices(updated);
    selectVoice(voice.id);
  }

  Future<void> removeClonedVoice(String voiceId) async {
    final updated = state.clonedVoices.where((v) => v.id != voiceId).toList();
    await setClonedVoices(updated);
  }

  void setNormalizeEnabled(bool enabled) {
    state = state.copyWith(normalizeEnabled: enabled);
    ref.read(appStorageProvider).setBool('norm', enabled);
  }

  void setSpellCapsEnabled(bool enabled) {
    state = state.copyWith(spellCapsEnabled: enabled);
    ref.read(appStorageProvider).setBool('spellCaps', enabled);
  }

  void setDictionaryText(String text) {
    state = state.copyWith(dictionaryText: text);
    ref.read(appStorageProvider).setString('dict', text);
  }

  void setRate(double rate) {
    final clamped = double.parse(rate.clamp(0.6, 1.6).toStringAsFixed(1));
    state = state.copyWith(rate: clamped);
    ref.read(appStorageProvider).setDouble('rate', clamped);
  }

  void setPitch(double pitch) {
    final clamped = double.parse(pitch.clamp(0.6, 1.4).toStringAsFixed(1));
    state = state.copyWith(pitch: clamped);
    ref.read(appStorageProvider).setDouble('pitch', clamped);
  }

  void setGapSeconds(double gap) {
    final clamped = double.parse(gap.clamp(0.0, 2.0).toStringAsFixed(1));
    state = state.copyWith(gapSeconds: clamped);
    ref.read(appStorageProvider).setDouble('gap', clamped);
  }

  void setThemeMode(ThemeMode mode) {
    state = state.copyWith(themeMode: mode);
    ref.read(appStorageProvider).setString('themeMode', mode.name);
  }

  void setScriptFontSize(double size) {
    final clamped = size.clamp(14.0, 24.0);
    state = state.copyWith(scriptFontSize: clamped);
    ref.read(appStorageProvider).setDouble('fontSize', clamped);
  }

  void setScriptText(String text) {
    state = state.copyWith(scriptText: text);
    ref.read(appStorageProvider).setString('text', text);
  }

  void insertSampleScript() => setScriptText(defaultSampleScript);

  void clearScript() => setScriptText('');

  void setStatus(String message, {bool isWarning = false}) {
    state = state.copyWith(statusMessage: message, statusIsWarning: isWarning);
  }

  void clearStatus() {
    state = state.copyWith(statusMessage: '', statusIsWarning: false);
  }
}

final settingsProvider = NotifierProvider<SettingsNotifier, SettingsState>(
  SettingsNotifier.new,
);
