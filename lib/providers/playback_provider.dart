import 'dart:async';

import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';
import 'package:share_plus/share_plus.dart';

import '../core/audio/wav_utils.dart';
import '../core/text/sentence_splitter.dart';
import '../data/models/tts_models.dart';
import '../data/services/gemini_tts_service.dart';
import 'app_providers.dart';
import 'settings_provider.dart';

class PlaybackState {
  const PlaybackState({
    this.status = PlaybackStatus.idle,
    this.parts = const [],
    this.activeStart = 0,
    this.activeEnd = 0,
    this.isExporting = false,
    this.exportCurrent = 0,
    this.exportTotal = 0,
  });

  final PlaybackStatus status;
  final List<SentencePart> parts;
  final int activeStart;
  final int activeEnd;
  final bool isExporting;
  final int exportCurrent;
  final int exportTotal;

  bool get isReading => status.isReading;

  PlaybackState copyWith({
    PlaybackStatus? status,
    List<SentencePart>? parts,
    int? activeStart,
    int? activeEnd,
    bool? isExporting,
    int? exportCurrent,
    int? exportTotal,
  }) {
    return PlaybackState(
      status: status ?? this.status,
      parts: parts ?? this.parts,
      activeStart: activeStart ?? this.activeStart,
      activeEnd: activeEnd ?? this.activeEnd,
      isExporting: isExporting ?? this.isExporting,
      exportCurrent: exportCurrent ?? this.exportCurrent,
      exportTotal: exportTotal ?? this.exportTotal,
    );
  }
}

class PlaybackNotifier extends Notifier<PlaybackState> {
  final AudioPlayer _player = AudioPlayer();
  StreamSubscription<PlayerState>? _playerSub;
  Timer? _gapTimer;
  int _token = 0;
  bool _hasLoadedGeminiSource = false;
  bool _audioSessionConfigured = false;
  bool _deviceInitialized = false;

  @override
  PlaybackState build() {
    ref.onDispose(() {
      _gapTimer?.cancel();
      _playerSub?.cancel();
      _player.dispose();
    });
    return const PlaybackState();
  }

  Future<void> _ensureAudioSession() async {
    if (_audioSessionConfigured || kIsWeb) return;
    _audioSessionConfigured = true;
    try {
      final session = await AudioSession.instance;
      await session.configure(const AudioSessionConfiguration.speech());
    } catch (_) {}
  }

  Future<void> _ensureDeviceTts() async {
    if (_deviceInitialized) return;
    _deviceInitialized = true;
    await ref.read(deviceTtsServiceProvider).init(
          onComplete: _onDeviceSentenceComplete,
          onError: _onDeviceSentenceError,
        );
  }

  /// Starts reading from the beginning, or resumes if paused.
  Future<void> startOrResume() async {
    final settings = ref.read(settingsProvider);

    // Resume mid-chunk on Gemini when paused.
    if (state.status == PlaybackStatus.paused) {
      if (settings.engine == TtsEngine.gemini &&
          _hasLoadedGeminiSource &&
          _player.processingState != ProcessingState.completed &&
          _player.position > Duration.zero) {
        final my = ++_token;
        state = state.copyWith(status: PlaybackStatus.playing);
        await _player.setSpeed(settings.rate);
        _listenCompletion(my, state.activeEnd);
        await _player.play();
        return;
      }
      await speakFrom(state.activeStart);
      return;
    }

    final parts = SentenceSplitter.split(settings.scriptText);
    if (parts.isEmpty) {
      ref
          .read(settingsProvider.notifier)
          .setStatus('읽을 문장을 먼저 입력해 주세요.', isWarning: true);
      return;
    }

    ref.read(settingsProvider.notifier).clearStatus();
    state = state.copyWith(
      parts: parts,
      activeStart: 0,
      activeEnd: 1,
    );
    await speakFrom(0);
  }

  /// Jumps directly to sentence index [startIndex] and begins speaking.
  Future<void> speakFrom(int startIndex) async {
    final settings = ref.read(settingsProvider);
    final parts = state.parts.isNotEmpty
        ? state.parts
        : SentenceSplitter.split(settings.scriptText);
    if (parts.isEmpty) {
      await stop();
      return;
    }
    if (startIndex >= parts.length) {
      await stop();
      return;
    }

    if (settings.engine == TtsEngine.gemini) {
      await _speakGemini(parts, startIndex);
    } else {
      await _speakDevice(parts, startIndex);
    }
  }

  String _geminiCacheKey(
    SettingsState settings,
    String chunkText,
    String voiceId,
  ) {
    return [
      'gm',
      settings.geminiModelId,
      voiceId,
      settings.effectiveStylePrompt,
      chunkText,
    ].join('|');
  }

  Future<({AudioSource source, Uint8List bytes})> _fetchGeminiChunk(
    SettingsState settings,
    List<SentencePart> parts,
    int startIndex,
    int endIndex,
  ) {
    final voiceId = settings.safeGeminiVoiceId;
    final chunkText = SentenceSplitter.buildChunkText(
      parts,
      startIndex,
      endIndex,
      normalize: settings.normalizeEnabled,
      dict: settings.dictionaryText,
      gapSeconds: settings.gapSeconds,
      spellCaps: settings.spellCapsEnabled,
    );
    final key = _geminiCacheKey(settings, chunkText, voiceId);
    return ref.read(audioCacheProvider).getOrFetch(
          key,
          () => ref.read(geminiServiceProvider).synthesize(
                apiKey: settings.geminiApiKey,
                modelId: settings.geminiModelId,
                voice: voiceId,
                text: chunkText,
                style: settings.effectiveStylePrompt,
              ),
        );
  }

  Future<void> _speakGemini(List<SentencePart> parts, int startIndex) async {
    final settings = ref.read(settingsProvider);
    if (settings.geminiApiKey.trim().isEmpty) {
      ref.read(settingsProvider.notifier).setStatus(
            'Gemini API 키가 필요해요. [사전·설정] 탭에서 키를 입력해 주세요.',
            isWarning: true,
          );
      state = state.copyWith(
        status: state.isReading ? PlaybackStatus.paused : PlaybackStatus.idle,
      );
      return;
    }

    await _ensureAudioSession();
    _gapTimer?.cancel();
    _playerSub?.cancel();
    await ref.read(deviceTtsServiceProvider).stop();
    await _player.pause();

    final my = ++_token;
    final endIndex = SentenceSplitter.geminiChunkEnd(parts, startIndex);
    state = state.copyWith(
      parts: parts,
      activeStart: startIndex,
      activeEnd: endIndex,
      status: PlaybackStatus.loading,
    );

    try {
      final result = await _fetchGeminiChunk(settings, parts, startIndex, endIndex);
      if (my != _token) return;

      await _player.setAudioSource(result.source);
      await _player.setSpeed(settings.rate);
      _hasLoadedGeminiSource = true;

      if (my != _token) return;
      state = state.copyWith(status: PlaybackStatus.playing);
      _listenCompletion(my, endIndex);

      // Prefetch the next chunk in the background for seamless transitions.
      if (endIndex < parts.length) {
        final nextEnd = SentenceSplitter.geminiChunkEnd(parts, endIndex);
        unawaited(
          _fetchGeminiChunk(settings, parts, endIndex, nextEnd)
              .then((_) {}, onError: (_) {}),
        );
      }

      await _player.play();
    } on GeminiException catch (e) {
      if (my != _token) return;
      ref
          .read(settingsProvider.notifier)
          .setStatus(e.userMessage, isWarning: true);
      state = state.copyWith(status: PlaybackStatus.paused);
    } catch (e) {
      if (my != _token) return;
      ref
          .read(settingsProvider.notifier)
          .setStatus('오디오 재생에 실패했어요: $e', isWarning: true);
      state = state.copyWith(status: PlaybackStatus.paused);
    }
  }

  void _listenCompletion(int myToken, int nextIndex) {
    _playerSub?.cancel();
    _playerSub = _player.playerStateStream.listen((ps) {
      if (myToken != _token) return;
      if (ps.processingState == ProcessingState.completed &&
          state.status == PlaybackStatus.playing) {
        _playerSub?.cancel();
        _scheduleNext(myToken, nextIndex);
      }
    });
  }

  Future<void> _speakDevice(List<SentencePart> parts, int startIndex) async {
    await _ensureDeviceTts();
    _gapTimer?.cancel();
    _playerSub?.cancel();
    await _player.pause();

    final my = ++_token;
    final settings = ref.read(settingsProvider);
    state = state.copyWith(
      parts: parts,
      activeStart: startIndex,
      activeEnd: startIndex + 1,
      status: PlaybackStatus.playing,
    );

    final prepared = SentenceSplitter.prepareForSpeech(
      parts[startIndex].text,
      normalize: settings.normalizeEnabled,
      dict: settings.dictionaryText,
      spellCaps: settings.spellCapsEnabled,
    );
    final spoken = SentenceSplitter.stripPauses(prepared);
    if (spoken.isEmpty) {
      _scheduleNext(my, startIndex + 1);
      return;
    }

    final effectivePitch =
        (settings.pitch * settings.effectivePitchShift).clamp(0.5, 2.0);
    await ref.read(deviceTtsServiceProvider).speak(
          text: spoken,
          rate: settings.rate,
          pitch: effectivePitch,
          voice: settings.currentVoice,
        );
  }

  void _onDeviceSentenceComplete() {
    if (state.status != PlaybackStatus.playing) return;
    if (ref.read(settingsProvider).engine != TtsEngine.device) return;
    _scheduleNext(_token, state.activeStart + 1);
  }

  void _onDeviceSentenceError(String error) {
    if (state.status != PlaybackStatus.playing) return;
    if (error.toLowerCase().contains('interrupted') ||
        error.toLowerCase().contains('cancel')) {
      return;
    }
    ref.read(settingsProvider.notifier).setStatus(
          '기기 음성 읽기가 중단됐어요 ($error). 다시 읽기를 눌러 주세요.',
          isWarning: true,
        );
    state = state.copyWith(status: PlaybackStatus.paused);
  }

  void _scheduleNext(int myToken, int nextIndex) {
    _gapTimer?.cancel();
    if (nextIndex >= state.parts.length) {
      stop();
      return;
    }
    final gap = ref.read(settingsProvider).gapSeconds;
    if (gap > 0) {
      _gapTimer = Timer(Duration(milliseconds: (gap * 1000).round()), () {
        if (myToken == _token && state.status == PlaybackStatus.playing) {
          speakFrom(nextIndex);
        }
      });
    } else {
      speakFrom(nextIndex);
    }
  }

  /// Updates Gemini playback rate live while audio is playing.
  Future<void> applyLiveRate(double rate) async {
    final settings = ref.read(settingsProvider);
    if (settings.engine == TtsEngine.gemini && state.isReading) {
      try {
        await _player.setSpeed(rate.clamp(0.6, 1.6));
      } catch (_) {}
    } else if (settings.engine == TtsEngine.device &&
        state.status == PlaybackStatus.playing) {
      await speakFrom(state.activeStart);
    }
  }

  /// Restarts the active sentence/chunk if currently playing (e.g. voice or style changed).
  Future<void> restartCurrentIfPlaying() async {
    if (state.status == PlaybackStatus.playing) {
      await speakFrom(state.activeStart);
    }
  }

  Future<void> pause() async {
    _token++;
    _gapTimer?.cancel();
    _playerSub?.cancel();
    await ref.read(deviceTtsServiceProvider).stop();
    await _player.pause();
    if (state.status != PlaybackStatus.idle) {
      state = state.copyWith(status: PlaybackStatus.paused);
    }
  }

  Future<void> stop() async {
    _token++;
    _gapTimer?.cancel();
    _playerSub?.cancel();
    _hasLoadedGeminiSource = false;
    await ref.read(deviceTtsServiceProvider).stop();
    await _player.stop();
    state = state.copyWith(
      status: PlaybackStatus.idle,
      activeStart: 0,
      activeEnd: 0,
    );
  }

  /// Synthesizes all chunks of the current script via Gemini, merges them into
  /// a single 24kHz WAV file, and triggers native share sheet (mobile) or file download (Web).
  Future<void> exportAndShareWav() async {
    final settings = ref.read(settingsProvider);
    if (settings.engine != TtsEngine.gemini) {
      ref.read(settingsProvider.notifier).setStatus(
            'WAV 파일 저장·공유는 Gemini 엔진에서만 지원돼요. 엔진을 Gemini로 전환해 주세요.',
            isWarning: true,
          );
      return;
    }
    if (settings.geminiApiKey.trim().isEmpty) {
      ref.read(settingsProvider.notifier).setStatus(
            'Gemini API 키를 먼저 입력해 주세요.',
            isWarning: true,
          );
      return;
    }

    final parts = SentenceSplitter.split(settings.scriptText);
    if (parts.isEmpty) {
      ref
          .read(settingsProvider.notifier)
          .setStatus('내보낼 문장을 먼저 입력해 주세요.', isWarning: true);
      return;
    }

    // Calculate all chunk ranges up front for accurate progress indicator.
    final ranges = <(int, int)>[];
    var cursor = 0;
    while (cursor < parts.length) {
      final end = SentenceSplitter.geminiChunkEnd(parts, cursor);
      ranges.add((cursor, end));
      cursor = end;
    }

    state = state.copyWith(
      isExporting: true,
      exportCurrent: 0,
      exportTotal: ranges.length,
    );

    try {
      final wavChunks = <Uint8List>[];
      for (var i = 0; i < ranges.length; i++) {
        state = state.copyWith(exportCurrent: i + 1);
        final (s, e) = ranges[i];
        final res = await _fetchGeminiChunk(settings, parts, s, e);
        wavChunks.add(res.bytes);
      }

      final combined = WavUtils.concatWavChunks(
        wavChunks,
        gapSeconds: settings.gapSeconds,
      );
      final now = DateTime.now();
      final stamp =
          '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}_${now.hour.toString().padLeft(2, '0')}${now.minute.toString().padLeft(2, '0')}';
      final fileName = 'mytts_$stamp.wav';

      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(
              combined,
              mimeType: 'audio/wav',
              name: fileName,
            ),
          ],
          text: 'MyTTS 생성 음성 ($fileName)',
          downloadFallbackEnabled: true,
        ),
      );
      ref.read(settingsProvider.notifier).setStatus(
            '$fileName (${(combined.length / 1024).toStringAsFixed(0)} KB) 내보내기를 완료했어요.',
          );
    } on GeminiException catch (e) {
      ref
          .read(settingsProvider.notifier)
          .setStatus(e.userMessage, isWarning: true);
    } catch (e) {
      ref
          .read(settingsProvider.notifier)
          .setStatus('WAV 내보내기 중 오류가 발생했어요: $e', isWarning: true);
    } finally {
      state = state.copyWith(isExporting: false, exportCurrent: 0, exportTotal: 0);
    }
  }
}

final playbackProvider = NotifierProvider<PlaybackNotifier, PlaybackState>(
  PlaybackNotifier.new,
);
