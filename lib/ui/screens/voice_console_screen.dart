import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../data/models/tts_models.dart';
import '../../data/services/gemini_tts_service.dart';
import '../../providers/playback_provider.dart';
import '../../providers/settings_provider.dart';

/// Tab 2: Voice Engine, Speaker Gender, Voice Picker, Gemini Style & Sliders.
class VoiceConsoleScreen extends ConsumerStatefulWidget {
  const VoiceConsoleScreen({
    super.key,
    required this.onJumpToTab,
  });

  final ValueChanged<int> onJumpToTab;

  @override
  ConsumerState<VoiceConsoleScreen> createState() => _VoiceConsoleScreenState();
}

class _VoiceConsoleScreenState extends ConsumerState<VoiceConsoleScreen> {
  late final TextEditingController _customStyleController;
  bool _showOtherGender = false;

  @override
  void initState() {
    super.initState();
    _customStyleController = TextEditingController(
      text: ref.read(settingsProvider).geminiCustomStyle,
    );
  }

  @override
  void dispose() {
    _customStyleController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);
    final playback = ref.read(playbackProvider.notifier);
    final booth = context.booth;

    if (_customStyleController.text != settings.geminiCustomStyle) {
      _customStyleController.text = settings.geminiCustomStyle;
    }

    final allVoices = settings.availableVoices;
    final clonedVoices = allVoices.where((v) => v.isCloned).toList();
    final ownGenderVoices =
        allVoices.where((v) => !v.isCloned && v.gender == settings.gender).toList();
    final otherVoices =
        allVoices.where((v) => !v.isCloned && v.gender != settings.gender).toList();
    final currentVoice = settings.currentVoice;
    final isGemini = settings.engine == TtsEngine.gemini;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
      children: [
        // 1. Engine Selector (Device / Gemini)
        _SectionLabel('음성 엔진'),
        const SizedBox(height: 8),
        SegmentedButton<TtsEngine>(
          segments: const [
            ButtonSegment(
              value: TtsEngine.device,
              label: Text('기기 음성 (무료)'),
              icon: Icon(Icons.phone_android, size: 18),
            ),
            ButtonSegment(
              value: TtsEngine.gemini,
              label: Text('Gemini (말투·복제)'),
              icon: Icon(Icons.auto_awesome, size: 18),
            ),
          ],
          selected: {settings.engine},
          onSelectionChanged: (sel) async {
            await playback.stop();
            notifier.setEngine(sel.first);
          },
        ),

        const SizedBox(height: 18),

        // 2. Gemini Model & Style Card
        if (isGemini) ...[
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Gemini 모델 & 말투',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (settings.geminiApiKey.trim().isEmpty)
                        TextButton(
                          onPressed: () => widget.onJumpToTab(3),
                          child: const Text('API 키 입력 ›'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    initialValue: settings.geminiModelId,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: '모델'),
                    items: GeminiTtsService.models
                        .map(
                          (m) => DropdownMenuItem(
                            value: m.id,
                            child: Text(
                              m.label,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (v) async {
                      if (v == null) return;
                      await playback.stop();
                      notifier.setGeminiModel(v);
                    },
                  ),
                  const SizedBox(height: 14),
                  Text(
                    '말투 지시 (Style)',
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
                      return ChoiceChip(
                        label: Text(s.label),
                        selected: settings.geminiStyleId == s.id,
                        onSelected: (_) {
                          notifier.setGeminiStyle(s.id);
                          playback.restartCurrentIfPlaying();
                        },
                      );
                    }).toList(),
                  ),
                  if (settings.geminiStyleId == 'custom') ...[
                    const SizedBox(height: 10),
                    TextField(
                      controller: _customStyleController,
                      maxLines: 3,
                      decoration: const InputDecoration(
                        labelText: '말투 직접 입력',
                        hintText: '예: 차분한 다큐멘터리 내레이터처럼, 조금 느리게',
                      ),
                      onChanged: notifier.setGeminiCustomStyle,
                    ),
                  ],
                  const SizedBox(height: 8),
                  Text(
                    '같은 문단의 문장을 300자 안에서 묶어 자연스럽게 이어 읽고, 다음 묶음을 미리 받아 둡니다.',
                    style: TextStyle(fontSize: 12, color: booth.muted),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),
        ],

        // 3. Gender Selector
        Row(
          children: [
            const Expanded(child: _SectionLabel('화자 성별')),
            if (!isGemini)
              TextButton.icon(
                onPressed: notifier.refreshDeviceVoices,
                icon: const Icon(Icons.refresh, size: 16),
                label: const Text('목소리 새로고침'),
                style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
              ),
          ],
        ),
        const SizedBox(height: 6),
        SegmentedButton<VoiceGender>(
          segments: [
            ButtonSegment(
              value: VoiceGender.female,
              label: Text(
                settings.femaleVoiceCount > 0
                    ? '여성 (${settings.femaleVoiceCount}개)'
                    : '여성 (대체)',
              ),
            ),
            ButtonSegment(
              value: VoiceGender.male,
              label: Text(
                settings.maleVoiceCount > 0
                    ? '남성 (${settings.maleVoiceCount}개)'
                    : '남성 (대체)',
              ),
            ),
          ],
          selected: {settings.gender},
          onSelectionChanged: (sel) {
            notifier.setGender(sel.first);
            playback.restartCurrentIfPlaying();
          },
        ),

        const SizedBox(height: 18),

        // 4. Cloned Voices (Gemini 3.8 only)
        if (isGemini) ...[
          Row(
            children: [
              const Expanded(child: _SectionLabel('내 목소리 (복제)')),
              TextButton.icon(
                onPressed: () => widget.onJumpToTab(2),
                icon: const Icon(Icons.mic_none, size: 16),
                label: const Text('내 목소리 만들기'),
                style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
              ),
            ],
          ),
          if (!settings.geminiModel.supportsClone)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                '현재 선택한 2.5 모델에서는 내 목소리를 쓸 수 없어요. Gemini 3.8 모델을 선택해 주세요.',
                style: TextStyle(fontSize: 12, color: booth.muted),
              ),
            )
          else if (clonedVoices.isEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                '아직 만든 목소리가 없어요. [내 목소리] 탭에서 본인 목소리를 등록할 수 있어요.',
                style: TextStyle(fontSize: 12, color: booth.muted),
              ),
            )
          else ...[
            const SizedBox(height: 6),
            ...clonedVoices.map(
              (v) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _VoiceTile(
                  voice: v,
                  selected: currentVoice?.id == v.id,
                  onTap: () {
                    notifier.selectVoice(v.id);
                    playback.restartCurrentIfPlaying();
                  },
                ),
              ),
            ),
            const SizedBox(height: 10),
          ],
        ],

        // 5. Voice List
        _SectionLabel(
          settings.gender == VoiceGender.female ? '여성 목소리' : '남성 목소리',
        ),
        const SizedBox(height: 8),

        if (allVoices.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Text(
                '이 기기에서 한국어 목소리 목록을 가져오지 못했어요. 그래도 [읽기]를 누르면 기기 기본 한국어 목소리로 읽습니다. 더 자연스러운 목소리는 Gemini 엔진을 사용해 보세요.',
                style: TextStyle(fontSize: 13, color: booth.muted, height: 1.5),
              ),
            ),
          )
        else ...[
          if (ownGenderVoices.isEmpty)
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: booth.onAirSoft,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: booth.onAir),
              ),
              child: Text(
                '이 기기에는 ${settings.gender.labelKo} 한국어 목소리가 없어요. 다른 목소리의 음높이를 조절해 대신 읽습니다.',
                style: const TextStyle(fontSize: 13),
              ),
            ),
          if (ownGenderVoices.isNotEmpty)
            _VoiceGrid(
              voices: ownGenderVoices,
              selectedId: currentVoice?.id,
              onSelect: (id) {
                notifier.selectVoice(id);
                playback.restartCurrentIfPlaying();
              },
            ),
          if (otherVoices.isNotEmpty) ...[
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: () =>
                  setState(() => _showOtherGender = !_showOtherGender),
              icon: Icon(
                _showOtherGender ? Icons.expand_less : Icons.expand_more,
                size: 18,
              ),
              label: Text('다른 목소리 (${otherVoices.length}개)'),
            ),
            if (_showOtherGender || ownGenderVoices.isEmpty) ...[
              const SizedBox(height: 6),
              _VoiceGrid(
                voices: otherVoices,
                selectedId: currentVoice?.id,
                onSelect: (id) {
                  notifier.selectVoice(id);
                  playback.restartCurrentIfPlaying();
                },
              ),
            ],
          ],
        ],

        const SizedBox(height: 20),

        // 6. Sliders (Rate, Pitch, Sentence Gap)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  '재생 세부 조절',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 12),
                _SliderHeader(
                  title: '속도',
                  valueLabel: '${settings.rate.toStringAsFixed(1)}배',
                ),
                Slider(
                  value: settings.rate,
                  min: 0.6,
                  max: 1.6,
                  divisions: 10,
                  onChanged: (v) {
                    notifier.setRate(v);
                    playback.applyLiveRate(v);
                  },
                ),
                const SizedBox(height: 6),
                _SliderHeader(
                  title: '음높이',
                  valueLabel: isGemini
                      ? 'Gemini는 조절 안 됨'
                      : settings.pitch < 0.95
                          ? '낮게 ${settings.pitch.toStringAsFixed(1)}'
                          : settings.pitch > 1.05
                              ? '높게 ${settings.pitch.toStringAsFixed(1)}'
                              : '보통',
                ),
                Slider(
                  value: settings.pitch,
                  min: 0.6,
                  max: 1.4,
                  divisions: 8,
                  onChanged: isGemini
                      ? null
                      : (v) {
                          notifier.setPitch(v);
                          playback.restartCurrentIfPlaying();
                        },
                ),
                const SizedBox(height: 6),
                _SliderHeader(
                  title: '문장 사이 쉼',
                  valueLabel: settings.gapSeconds > 0
                      ? '${settings.gapSeconds.toStringAsFixed(1)}초'
                      : '없음',
                ),
                Slider(
                  value: settings.gapSeconds,
                  min: 0.0,
                  max: 2.0,
                  divisions: 20,
                  onChanged: notifier.setGapSeconds,
                ),
                Text(
                  '문장 안에서는 [쉼], [긴 쉼]을 넣으면 쉬어 읽어요. 기기 음성은 표시를 지우고 읽습니다.',
                  style: TextStyle(fontSize: 12, color: booth.muted),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w700,
        color: context.booth.muted,
      ),
    );
  }
}

class _SliderHeader extends StatelessWidget {
  const _SliderHeader({required this.title, required this.valueLabel});
  final String title;
  final String valueLabel;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
        Text(
          valueLabel,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: context.booth.muted,
          ),
        ),
      ],
    );
  }
}

class _VoiceTile extends StatelessWidget {
  const _VoiceTile({
    required this.voice,
    required this.selected,
    required this.onTap,
  });

  final VoiceOption voice;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final booth = context.booth;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: selected ? booth.onAirSoft : booth.panel,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? booth.onAir : booth.line,
            width: selected ? 1.8 : 1,
          ),
        ),
        child: Row(
          children: [
            Icon(
              voice.isCloned ? Icons.record_voice_over : Icons.graphic_eq,
              size: 18,
              color: selected ? booth.onAir : booth.muted,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    voice.name,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  if (voice.description.isNotEmpty)
                    Text(
                      voice.description,
                      style: TextStyle(fontSize: 12, color: booth.muted),
                    ),
                ],
              ),
            ),
            if (selected)
              Icon(Icons.check_circle, size: 20, color: booth.onAir),
          ],
        ),
      ),
    );
  }
}

class _VoiceGrid extends StatelessWidget {
  const _VoiceGrid({
    required this.voices,
    required this.selectedId,
    required this.onSelect,
  });

  final List<VoiceOption> voices;
  final String? selectedId;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final booth = context.booth;
    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = constraints.maxWidth > 620 ? 3 : 2;
        final itemWidth = (constraints.maxWidth - (cols - 1) * 8) / cols;
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: voices.map((v) {
            final selected = v.id == selectedId;
            return SizedBox(
              width: itemWidth,
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => onSelect(v.id),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: selected ? booth.onAirSoft : booth.panel,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: selected ? booth.onAir : booth.line,
                      width: selected ? 1.8 : 1,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              v.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          if (selected)
                            Icon(
                              Icons.check_circle,
                              size: 16,
                              color: booth.onAir,
                            ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        v.description.isNotEmpty
                            ? v.description
                            : v.gender.labelKo,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, color: booth.muted),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }).toList(),
        );
      },
    );
  }
}
