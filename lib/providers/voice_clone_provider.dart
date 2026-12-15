import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';
import 'package:record/record.dart';

import '../core/audio/audio_platform.dart';
import '../core/audio/wav_utils.dart';
import '../data/services/gemini_tts_service.dart';
import 'app_providers.dart';
import 'settings_provider.dart';

enum ClipSlot { source, consent }

class VoiceClipData {
  const VoiceClipData({
    required this.bytes,
    required this.seconds,
    required this.label,
  });

  final Uint8List bytes;
  final double seconds;
  final String label;
}

class VoiceCloneState {
  const VoiceCloneState({
    this.sourceClip,
    this.consentClip,
    this.recordingSlot,
    this.recordingSeconds = 0.0,
    this.playingSlot,
    this.voiceName = '내 목소리',
    this.agreed = false,
    this.isSubmitting = false,
    this.isRefreshing = false,
    this.deletingId,
    this.feedback = '',
    this.feedbackIsWarning = false,
  });

  final VoiceClipData? sourceClip;
  final VoiceClipData? consentClip;
  final ClipSlot? recordingSlot;
  final double recordingSeconds;
  final ClipSlot? playingSlot;
  final String voiceName;
  final bool agreed;
  final bool isSubmitting;
  final bool isRefreshing;
  final String? deletingId;
  final String feedback;
  final bool feedbackIsWarning;

  bool get sourceLengthValid =>
      sourceClip != null &&
      sourceClip!.seconds >= 10.0 &&
      sourceClip!.seconds <= 30.0;

  VoiceCloneState copyWith({
    VoiceClipData? sourceClip,
    bool clearSource = false,
    VoiceClipData? consentClip,
    bool clearConsent = false,
    ClipSlot? recordingSlot,
    bool clearRecordingSlot = false,
    double? recordingSeconds,
    ClipSlot? playingSlot,
    bool clearPlayingSlot = false,
    String? voiceName,
    bool? agreed,
    bool? isSubmitting,
    bool? isRefreshing,
    String? deletingId,
    bool clearDeletingId = false,
    String? feedback,
    bool? feedbackIsWarning,
  }) {
    return VoiceCloneState(
      sourceClip: clearSource ? null : (sourceClip ?? this.sourceClip),
      consentClip: clearConsent ? null : (consentClip ?? this.consentClip),
      recordingSlot:
          clearRecordingSlot ? null : (recordingSlot ?? this.recordingSlot),
      recordingSeconds: recordingSeconds ?? this.recordingSeconds,
      playingSlot: clearPlayingSlot ? null : (playingSlot ?? this.playingSlot),
      voiceName: voiceName ?? this.voiceName,
      agreed: agreed ?? this.agreed,
      isSubmitting: isSubmitting ?? this.isSubmitting,
      isRefreshing: isRefreshing ?? this.isRefreshing,
      deletingId: clearDeletingId ? null : (deletingId ?? this.deletingId),
      feedback: feedback ?? this.feedback,
      feedbackIsWarning: feedbackIsWarning ?? this.feedbackIsWarning,
    );
  }
}

class VoiceCloneNotifier extends Notifier<VoiceCloneState> {
  final AudioRecorder _recorder = AudioRecorder();
  final AudioPlayer _previewPlayer = AudioPlayer();
  StreamSubscription<PlayerState>? _previewSub;
  Timer? _recTimer;
  DateTime? _recStart;
  String? _previewHandle;

  static const int sourceLimitSeconds = 30;
  static const int consentLimitSeconds = 20;

  @override
  VoiceCloneState build() {
    ref.onDispose(() {
      _recTimer?.cancel();
      _previewSub?.cancel();
      _recorder.dispose();
      _previewPlayer.dispose();
      if (_previewHandle != null) {
        AudioPlatform.releaseHandle(_previewHandle!);
      }
    });
    return const VoiceCloneState();
  }

  void setVoiceName(String name) => state = state.copyWith(voiceName: name);
  void setAgreed(bool value) => state = state.copyWith(agreed: value);

  Future<void> toggleRecording(ClipSlot slot) async {
    if (state.recordingSlot == slot) {
      await stopRecording();
      return;
    }
    if (state.recordingSlot != null) {
      await stopRecording();
    }

    try {
      final hasPerm = await _recorder.hasPermission();
      if (!hasPerm) {
        state = state.copyWith(
          feedback: '마이크 권한이 필요해요. 기기 또는 브라우저 설정에서 마이크 권한을 허용해 주세요.',
          feedbackIsWarning: true,
        );
        return;
      }

      await stopPreview();
      final path = await AudioPlatform.createRecordingPath(slot.name);
      await _recorder.start(
        const RecordConfig(
          encoder: AudioEncoder.wav,
          sampleRate: WavUtils.defaultSampleRate,
          numChannels: 1,
          echoCancel: true,
          noiseSuppress: true,
        ),
        path: path,
      );

      _recStart = DateTime.now();
      state = state.copyWith(
        recordingSlot: slot,
        recordingSeconds: 0.0,
        feedback: '',
        feedbackIsWarning: false,
      );

      final limit = slot == ClipSlot.source
          ? sourceLimitSeconds
          : consentLimitSeconds;

      _recTimer?.cancel();
      _recTimer = Timer.periodic(const Duration(milliseconds: 200), (_) {
        if (_recStart == null) return;
        final elapsed =
            DateTime.now().difference(_recStart!).inMilliseconds / 1000.0;
        state = state.copyWith(recordingSeconds: elapsed);
        if (elapsed >= limit) {
          stopRecording();
        }
      });
    } catch (e) {
      state = state.copyWith(
        clearRecordingSlot: true,
        feedback: kIsWeb
            ? '마이크를 시작하지 못했어요. https(또는 localhost) 주소와 마이크 권한을 확인하거나, 오디오 파일을 골라 주세요.'
            : '마이크 녹음을 시작하지 못했어요: $e',
        feedbackIsWarning: true,
      );
    }
  }

  Future<void> stopRecording() async {
    final slot = state.recordingSlot;
    if (slot == null) return;
    _recTimer?.cancel();
    _recTimer = null;

    final elapsedFallback = _recStart != null
        ? DateTime.now().difference(_recStart!).inMilliseconds / 1000.0
        : state.recordingSeconds;
    _recStart = null;

    try {
      final pathOrUrl = await _recorder.stop();
      if (pathOrUrl == null || pathOrUrl.isEmpty) {
        state = state.copyWith(
          clearRecordingSlot: true,
          feedback: '녹음 파일을 저장하지 못했어요. 다시 시도해 주세요.',
          feedbackIsWarning: true,
        );
        return;
      }

      final rawBytes = await AudioPlatform.readRecordedBytes(pathOrUrl);
      final wavBytes = WavUtils.isRiffWav(rawBytes)
          ? rawBytes
          : (await AudioPlatform.decodeAudioFileToWav24k(rawBytes) ?? rawBytes);
      final info = WavUtils.parseWav(wavBytes);
      final seconds = info?.durationSeconds ?? elapsedFallback;

      final clip = VoiceClipData(
        bytes: wavBytes,
        seconds: seconds,
        label: '직접 녹음',
      );
      _assignClip(slot, clip);
    } catch (e) {
      state = state.copyWith(
        clearRecordingSlot: true,
        feedback: '녹음 처리 중 오류가 발생했어요: $e',
        feedbackIsWarning: true,
      );
    }
  }

  Future<void> pickAudioFile(ClipSlot slot) async {
    try {
      await stopPreview();
      final picked = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['wav', 'mp3', 'm4a', 'aac', 'ogg', 'flac'],
      );
      if (picked == null) return;

      final rawBytes = await picked.readAsBytes();
      final wavBytes = await AudioPlatform.decodeAudioFileToWav24k(rawBytes);
      if (wavBytes == null) {
        state = state.copyWith(
          feedback:
              '모바일 앱에서 외부 파일을 불러올 때는 WAV 파일(16비트 PCM)을 사용해 주세요. MP3·M4A는 직접 녹음하거나 WAV로 변환해 올려 주세요.',
          feedbackIsWarning: true,
        );
        return;
      }
      final info = WavUtils.parseWav(wavBytes);
      if (info == null) {
        state = state.copyWith(
          feedback: 'WAV 오디오 형식을 읽지 못했어요. 표준 16비트 PCM WAV 파일을 선택해 주세요.',
          feedbackIsWarning: true,
        );
        return;
      }

      final clip = VoiceClipData(
        bytes: wavBytes,
        seconds: info.durationSeconds,
        label: picked.name,
      );
      _assignClip(slot, clip);
    } catch (e) {
      state = state.copyWith(
        feedback: '파일을 불러오지 못했어요: $e',
        feedbackIsWarning: true,
      );
    }
  }

  void _assignClip(ClipSlot slot, VoiceClipData clip) {
    if (slot == ClipSlot.source) {
      state = state.copyWith(
        sourceClip: clip,
        clearRecordingSlot: true,
        feedback: '',
        feedbackIsWarning: false,
      );
    } else {
      state = state.copyWith(
        consentClip: clip,
        clearRecordingSlot: true,
        feedback: '',
        feedbackIsWarning: false,
      );
    }
  }

  Future<void> togglePreview(ClipSlot slot) async {
    if (state.playingSlot == slot) {
      await stopPreview();
      return;
    }
    final clip = slot == ClipSlot.source ? state.sourceClip : state.consentClip;
    if (clip == null) return;

    await stopPreview();
    try {
      final prepared = await AudioPlatform.preparePlayableWav(
        'preview_${slot.name}_${DateTime.now().millisecondsSinceEpoch}',
        clip.bytes,
      );
      _previewHandle = prepared.handle;
      await _previewPlayer.setAudioSource(prepared.source);
      state = state.copyWith(playingSlot: slot);
      _previewSub = _previewPlayer.playerStateStream.listen((ps) {
        if (ps.processingState == ProcessingState.completed) {
          stopPreview();
        }
      });
      await _previewPlayer.play();
    } catch (e) {
      state = state.copyWith(
        clearPlayingSlot: true,
        feedback: '미리듣기 재생에 실패했어요: $e',
        feedbackIsWarning: true,
      );
    }
  }

  Future<void> stopPreview() async {
    _previewSub?.cancel();
    _previewSub = null;
    await _previewPlayer.stop();
    if (_previewHandle != null) {
      await AudioPlatform.releaseHandle(_previewHandle!);
      _previewHandle = null;
    }
    if (state.playingSlot != null) {
      state = state.copyWith(clearPlayingSlot: true);
    }
  }

  Future<void> createMyVoice() async {
    final settings = ref.read(settingsProvider);
    final key = settings.geminiApiKey.trim();
    if (key.isEmpty) {
      state = state.copyWith(
        feedback: '먼저 [사전·설정] 탭에서 Gemini API 키를 입력해 주세요.',
        feedbackIsWarning: true,
      );
      return;
    }
    if (!settings.geminiModel.supportsClone) {
      state = state.copyWith(
        feedback: '내 목소리는 Gemini 3.8 모델에서만 만들 수 있어요. 모델을 3.8로 바꿔 주세요.',
        feedbackIsWarning: true,
      );
      return;
    }
    if (!state.sourceLengthValid) {
      state = state.copyWith(
        feedback: '1번 참고 녹음을 10~30초 길이로 준비해 주세요.',
        feedbackIsWarning: true,
      );
      return;
    }
    if (state.consentClip == null) {
      state = state.copyWith(
        feedback: '2번 동의 문장 녹음을 준비해 주세요.',
        feedbackIsWarning: true,
      );
      return;
    }
    if (!state.agreed) {
      state = state.copyWith(
        feedback: '두 녹음이 본인 목소리인지 확인하는 칸에 체크해 주세요.',
        feedbackIsWarning: true,
      );
      return;
    }

    state = state.copyWith(
      isSubmitting: true,
      feedback: '',
      feedbackIsWarning: false,
    );

    try {
      final created = await ref.read(geminiServiceProvider).createVoice(
            apiKey: key,
            modelId: settings.geminiModelId,
            name: state.voiceName,
            sourceWavBytes: state.sourceClip!.bytes,
            consentWavBytes: state.consentClip!.bytes,
          );
      await ref.read(settingsProvider.notifier).addClonedVoice(created);
      state = state.copyWith(
        isSubmitting: false,
        feedback:
            '"${created.name}" 목소리를 만들었어요. 이제 [음성·말투] 목록 맨 위에서 바로 쓸 수 있어요.',
        feedbackIsWarning: false,
      );
    } on GeminiException catch (e) {
      state = state.copyWith(
        isSubmitting: false,
        feedback: e.userMessage,
        feedbackIsWarning: true,
      );
    } catch (e) {
      state = state.copyWith(
        isSubmitting: false,
        feedback: '내 목소리 생성 중 오류가 발생했어요: $e',
        feedbackIsWarning: true,
      );
    }
  }

  Future<void> refreshMyVoices() async {
    final key = ref.read(settingsProvider).geminiApiKey.trim();
    if (key.isEmpty) {
      state = state.copyWith(
        feedback: '먼저 [사전·설정] 탭에서 Gemini API 키를 입력해 주세요.',
        feedbackIsWarning: true,
      );
      return;
    }
    state = state.copyWith(isRefreshing: true, feedback: '', feedbackIsWarning: false);
    try {
      final list = await ref.read(geminiServiceProvider).listMyVoices(key);
      await ref.read(settingsProvider.notifier).setClonedVoices(list);
      state = state.copyWith(
        isRefreshing: false,
        feedback: 'Google에 저장된 내 목소리 ${list.length}개를 불러왔어요.',
        feedbackIsWarning: false,
      );
    } on GeminiException catch (e) {
      state = state.copyWith(
        isRefreshing: false,
        feedback: e.userMessage,
        feedbackIsWarning: true,
      );
    } catch (e) {
      state = state.copyWith(
        isRefreshing: false,
        feedback: '목록을 불러오지 못했어요: $e',
        feedbackIsWarning: true,
      );
    }
  }

  Future<void> deleteMyVoice(String id, String name) async {
    final key = ref.read(settingsProvider).geminiApiKey.trim();
    state = state.copyWith(deletingId: id, feedback: '', feedbackIsWarning: false);
    try {
      if (key.isNotEmpty) {
        try {
          await ref.read(geminiServiceProvider).deleteVoice(key, id);
        } on GeminiException catch (e) {
          if (e.status != 404) rethrow;
        }
      }
      await ref.read(settingsProvider.notifier).removeClonedVoice(id);
      state = state.copyWith(
        clearDeletingId: true,
        feedback: '"$name" 목소리를 지웠어요.',
        feedbackIsWarning: false,
      );
    } on GeminiException catch (e) {
      state = state.copyWith(
        clearDeletingId: true,
        feedback: e.userMessage,
        feedbackIsWarning: true,
      );
    } catch (e) {
      state = state.copyWith(
        clearDeletingId: true,
        feedback: '삭제 중 오류가 발생했어요: $e',
        feedbackIsWarning: true,
      );
    }
  }
}

final voiceCloneProvider =
    NotifierProvider<VoiceCloneNotifier, VoiceCloneState>(
  VoiceCloneNotifier.new,
);
