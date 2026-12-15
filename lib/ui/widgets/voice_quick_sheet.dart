import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../data/models/tts_models.dart';
import '../../data/services/gemini_tts_service.dart';
import '../../providers/playback_provider.dart';
import '../../providers/settings_provider.dart';

/// Quick modal bottom sheet for switching engine, gender, and Gemini style
/// without leaving the Studio screen.
class VoiceQuickSheet extends ConsumerWidget {
  const VoiceQuickSheet({
    super.key,
    required this.onOpenConsole,
    required this.onOpenSettings,
  });

  final VoidCallback onOpenConsole;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);
    final playback = ref.read(playbackProvider.notifier);
    final booth = context.booth;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    '빠른 음성 · 말투 설정',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                  ),
                ),
                TextButton(
                  onPressed: () {
                    Navigator.pop(context);
                    onOpenConsole();
                  },
                  child: const Text('전체 콘솔 ›'),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              '음성 엔진',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: booth.muted,
              ),
            ),
            const SizedBox(height: 6),
            SegmentedButton<TtsEngine>(
              segments: const [
                ButtonSegment(
                  value: TtsEngine.device,
                  label: Text('기기 음성'),
                  icon: Icon(Icons.phone_android, size: 16),
                ),
                ButtonSegment(
                  value: TtsEngine.gemini,
                  label: Text('Gemini'),
                  icon: Icon(Icons.auto_awesome, size: 16),
                ),
              ],
              selected: {settings.engine},
              onSelectionChanged: (sel) async {
                await playback.stop();
                notifier.setEngine(sel.first);
              },
            ),
            const SizedBox(height: 14),
            Text(
              '화자 성별',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: booth.muted,
              ),
            ),
            const SizedBox(height: 6),
            SegmentedButton<VoiceGender>(
              segments: [
                ButtonSegment(
                  value: VoiceGender.female,
                  label: Text('여성 (${settings.femaleVoiceCount})'),
                ),
                ButtonSegment(
                  value: VoiceGender.male,
                  label: Text('남성 (${settings.maleVoiceCount})'),
                ),
              ],
              selected: {settings.gender},
              onSelectionChanged: (sel) {
                notifier.setGender(sel.first);
                playback.restartCurrentIfPlaying();
              },
            ),
            if (settings.engine == TtsEngine.gemini) ...[
              const SizedBox(height: 14),
              Text(
                'Gemini 말투',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: booth.muted,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: GeminiTtsService.styles.map((s) {
                  final selected = settings.geminiStyleId == s.id;
                  return ChoiceChip(
                    label: Text(s.label),
                    selected: selected,
                    onSelected: (_) {
                      notifier.setGeminiStyle(s.id);
                      playback.restartCurrentIfPlaying();
                    },
                  );
                }).toList(),
              ),
              if (settings.geminiApiKey.trim().isEmpty) ...[
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () {
                    Navigator.pop(context);
                    onOpenSettings();
                  },
                  icon: const Icon(Icons.key, size: 18),
                  label: const Text('Gemini API 키 입력하러 가기'),
                ),
              ],
            ],
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }
}
