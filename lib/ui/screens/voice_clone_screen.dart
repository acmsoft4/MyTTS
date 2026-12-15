import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../data/models/tts_models.dart';
import '../../data/services/gemini_tts_service.dart';
import '../../providers/settings_provider.dart';
import '../../providers/voice_clone_provider.dart';

/// Tab 3: Step-by-step Gemini 3.8 Voice Cloning Studio ("내 목소리 만들기").
class VoiceCloneScreen extends ConsumerStatefulWidget {
  const VoiceCloneScreen({
    super.key,
    required this.onJumpToTab,
  });

  final ValueChanged<int> onJumpToTab;

  @override
  ConsumerState<VoiceCloneScreen> createState() => _VoiceCloneScreenState();
}

class _VoiceCloneScreenState extends ConsumerState<VoiceCloneScreen> {
  late final TextEditingController _nameController;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(
      text: ref.read(voiceCloneProvider).voiceName,
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _confirmDelete(String id, String name) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('내 목소리 삭제'),
        content: Text('"$name" 목소리를 Google에서 영구 삭제할까요? 되돌릴 수 없어요.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('취소'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: context.booth.onAir,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('삭제'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await ref.read(voiceCloneProvider.notifier).deleteMyVoice(id, name);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final clone = ref.watch(voiceCloneProvider);
    final cloneNotifier = ref.read(voiceCloneProvider.notifier);
    final settingsNotifier = ref.read(settingsProvider.notifier);
    final booth = context.booth;

    final supportsClone = settings.geminiModel.supportsClone;
    final hasKey = settings.geminiApiKey.trim().isNotEmpty;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
      children: [
        // Policy & Model Compatibility Banner
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: booth.onAirSoft,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: booth.onAir.withValues(alpha: 0.45)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.auto_awesome, color: booth.onAir, size: 18),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Gemini 3.8 내 목소리 만들기 (미리보기)',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              const Text(
                '본인 목소리로만 만들 수 있어요. 1번 참고 녹음과 2번 동의 문장 녹음을 같은 사람이 조용한 곳에서 읽어 주세요. 녹음은 24kHz 모노 WAV로 자동 변환됩니다.',
                style: TextStyle(fontSize: 13, height: 1.5),
              ),
              if (!supportsClone || !hasKey) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (!hasKey)
                      FilledButton.tonalIcon(
                        onPressed: () => widget.onJumpToTab(3),
                        icon: const Icon(Icons.key, size: 16),
                        label: const Text('Gemini API 키 입력'),
                      ),
                    if (!supportsClone)
                      FilledButton.tonalIcon(
                        onPressed: () {
                          settingsNotifier.setEngine(TtsEngine.gemini);
                          settingsNotifier.setGeminiModel(
                            GeminiTtsService.models.first.id,
                          );
                        },
                        icon: const Icon(Icons.swap_horiz, size: 16),
                        label: const Text('Gemini 3.8 Flash로 전환'),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),

        if (clone.feedback.isNotEmpty) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: clone.feedbackIsWarning ? booth.onAirSoft : booth.panel,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: clone.feedbackIsWarning ? booth.onAir : booth.line,
              ),
            ),
            child: Text(
              clone.feedback,
              style: const TextStyle(fontSize: 13, height: 1.45),
            ),
          ),
        ],

        const SizedBox(height: 16),

        // Step 1: Source Voice Recording (10~30s)
        _RecordingStepCard(
          stepTitle: '1. 평소 말투로 10~30초 읽기',
          script: GeminiTtsService.sourceReadingScript,
          slot: ClipSlot.source,
          clip: clone.sourceClip,
          isRecording: clone.recordingSlot == ClipSlot.source,
          recordingSeconds: clone.recordingSeconds,
          isPlaying: clone.playingSlot == ClipSlot.source,
          showRangeGauge: true,
          onToggleRecord: () => cloneNotifier.toggleRecording(ClipSlot.source),
          onPickFile: () => cloneNotifier.pickAudioFile(ClipSlot.source),
          onTogglePreview: () => cloneNotifier.togglePreview(ClipSlot.source),
        ),

        const SizedBox(height: 14),

        // Step 2: Consent Recording
        _RecordingStepCard(
          stepTitle: '2. 아래 동의 문장을 그대로 읽기',
          script: GeminiTtsService.consentKo,
          slot: ClipSlot.consent,
          clip: clone.consentClip,
          isRecording: clone.recordingSlot == ClipSlot.consent,
          recordingSeconds: clone.recordingSeconds,
          isPlaying: clone.playingSlot == ClipSlot.consent,
          showRangeGauge: false,
          onToggleRecord: () => cloneNotifier.toggleRecording(ClipSlot.consent),
          onPickFile: () => cloneNotifier.pickAudioFile(ClipSlot.consent),
          onTogglePreview: () => cloneNotifier.togglePreview(ClipSlot.consent),
        ),

        const SizedBox(height: 14),

        // Step 3: Name, Ownership Confirmation, Create CTA
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  '3. 목소리 이름 및 본인 확인',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _nameController,
                  decoration: const InputDecoration(
                    labelText: '목소리 이름',
                    hintText: '예: 발표용 내 목소리',
                  ),
                  onChanged: cloneNotifier.setVoiceName,
                ),
                const SizedBox(height: 10),
                CheckboxListTile(
                  value: clone.agreed,
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  title: const Text(
                    '두 녹음 모두 제 목소리이고, 동의 문장도 제가 직접 읽었어요.',
                    style: TextStyle(fontSize: 13.5),
                  ),
                  onChanged: (v) => cloneNotifier.setAgreed(v ?? false),
                ),
                const SizedBox(height: 8),
                FilledButton.icon(
                  onPressed: (!supportsClone || clone.isSubmitting)
                      ? null
                      : cloneNotifier.createMyVoice,
                  style: FilledButton.styleFrom(
                    backgroundColor: booth.selectedBg,
                    foregroundColor: booth.selectedFg,
                    minimumSize: const Size.fromHeight(48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: clone.isSubmitting
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.auto_awesome),
                  label: Text(
                    clone.isSubmitting ? '만드는 중…' : '내 목소리 만들기',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),

        const SizedBox(height: 16),

        // Registered My Voices List
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '만든 목소리 (${settings.clonedVoices.length})',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: clone.isRefreshing
                          ? null
                          : cloneNotifier.refreshMyVoices,
                      icon: clone.isRefreshing
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.refresh, size: 16),
                      label: const Text('목록 불러오기'),
                    ),
                  ],
                ),
                if (settings.clonedVoices.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      '아직 만든 목소리가 없어요. 위 단계를 완료하거나 [목록 불러오기]로 Google 계정의 기존 목소리를 가져오세요.',
                      style: TextStyle(fontSize: 13, color: booth.muted),
                    ),
                  )
                else
                  ...settings.clonedVoices.map((v) {
                    final deleting = clone.deletingId == v.id;
                    return Column(
                      children: [
                        Divider(color: booth.line, height: 18),
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    v.name,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  Text(
                                    v.id,
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: booth.muted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            TextButton(
                              onPressed: () {
                                settingsNotifier.setEngine(TtsEngine.gemini);
                                settingsNotifier.selectVoice(v.id);
                                widget.onJumpToTab(0);
                              },
                              child: const Text('사용'),
                            ),
                            TextButton(
                              onPressed: deleting
                                  ? null
                                  : () => _confirmDelete(v.id, v.name),
                              style: TextButton.styleFrom(
                                foregroundColor: booth.onAir,
                              ),
                              child: Text(deleting ? '삭제 중…' : '지우기'),
                            ),
                          ],
                        ),
                      ],
                    );
                  }),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _RecordingStepCard extends StatelessWidget {
  const _RecordingStepCard({
    required this.stepTitle,
    required this.script,
    required this.slot,
    required this.clip,
    required this.isRecording,
    required this.recordingSeconds,
    required this.isPlaying,
    required this.showRangeGauge,
    required this.onToggleRecord,
    required this.onPickFile,
    required this.onTogglePreview,
  });

  final String stepTitle;
  final String script;
  final ClipSlot slot;
  final VoiceClipData? clip;
  final bool isRecording;
  final double recordingSeconds;
  final bool isPlaying;
  final bool showRangeGauge;
  final VoidCallback onToggleRecord;
  final VoidCallback onPickFile;
  final VoidCallback onTogglePreview;

  @override
  Widget build(BuildContext context) {
    final booth = context.booth;
    final seconds = isRecording ? recordingSeconds : (clip?.seconds ?? 0.0);

    String statusLabel;
    Color statusColor = booth.muted;
    if (isRecording) {
      statusLabel = '녹음 중 · ${seconds.toStringAsFixed(1)}초';
      statusColor = booth.onAir;
    } else if (clip == null) {
      statusLabel = '아직 없어요';
    } else if (showRangeGauge) {
      if (clip!.seconds < 10.0) {
        statusLabel = '${clip!.seconds.toStringAsFixed(1)}초 · 10초 넘게 읽어 주세요';
        statusColor = booth.onAir;
      } else if (clip!.seconds > 30.0) {
        statusLabel = '${clip!.seconds.toStringAsFixed(1)}초 · 30초 안으로 녹음해 주세요';
        statusColor = booth.onAir;
      } else {
        statusLabel = '${clip!.seconds.toStringAsFixed(1)}초 · 좋아요';
        statusColor = Colors.teal;
      }
    } else {
      statusLabel = '${clip!.seconds.toStringAsFixed(1)}초 녹음됨';
      statusColor = Colors.teal;
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    stepTitle,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Text(
                  statusLabel,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: statusColor,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                borderRadius: BorderRadius.circular(10),
                border: Border(
                  left: BorderSide(color: booth.onAir, width: 3),
                ),
              ),
              child: Text(
                script,
                style: const TextStyle(fontSize: 14.5, height: 1.65),
              ),
            ),
            if (showRangeGauge) ...[
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: SizedBox(
                  height: 8,
                  child: Stack(
                    children: [
                      Container(color: booth.line),
                      // Green valid zone (10s..30s -> 33%..100%)
                      FractionallySizedBox(
                        widthFactor: 1.0,
                        child: Row(
                          children: [
                            const Expanded(flex: 1, child: SizedBox()),
                            Expanded(
                              flex: 2,
                              child: Container(
                                color: Colors.teal.withValues(alpha: 0.22),
                              ),
                            ),
                          ],
                        ),
                      ),
                      FractionallySizedBox(
                        widthFactor: (seconds / 30.0).clamp(0.0, 1.0),
                        child: Container(
                          color: (seconds >= 10.0 && seconds <= 30.0)
                              ? Colors.teal
                              : booth.onAir,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('0초', style: TextStyle(fontSize: 11, color: booth.muted)),
                  Text('10초 (최소)', style: TextStyle(fontSize: 11, color: booth.muted)),
                  Text('30초 (최대)', style: TextStyle(fontSize: 11, color: booth.muted)),
                ],
              ),
            ],
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: onToggleRecord,
                  style: FilledButton.styleFrom(
                    backgroundColor:
                        isRecording ? booth.onAir : booth.selectedBg,
                    foregroundColor:
                        isRecording ? Colors.white : booth.selectedFg,
                  ),
                  icon: Icon(isRecording ? Icons.stop : Icons.mic, size: 18),
                  label: Text(
                    isRecording
                        ? '멈추기 (${seconds.toStringAsFixed(0)}초)'
                        : (clip == null ? '녹음' : '다시 녹음'),
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: isRecording ? null : onPickFile,
                  icon: const Icon(Icons.upload_file, size: 18),
                  label: const Text('파일 선택'),
                ),
                if (clip != null)
                  OutlinedButton.icon(
                    onPressed: isRecording ? null : onTogglePreview,
                    icon: Icon(
                      isPlaying ? Icons.stop_circle_outlined : Icons.play_arrow,
                      size: 18,
                    ),
                    label: Text(isPlaying ? '중지' : '미리듣기'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
