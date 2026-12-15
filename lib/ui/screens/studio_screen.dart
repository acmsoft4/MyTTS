import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/text/sentence_splitter.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/tts_models.dart';
import '../../providers/playback_provider.dart';
import '../../providers/settings_provider.dart';
import '../widgets/script_library_sheet.dart';
import '../widgets/voice_quick_sheet.dart';

/// Tab 1: Main reading studio (script editor <-> interactive ON AIR cue sheet).
class StudioScreen extends ConsumerStatefulWidget {
  const StudioScreen({
    super.key,
    required this.onJumpToTab,
  });

  final ValueChanged<int> onJumpToTab;

  @override
  ConsumerState<StudioScreen> createState() => _StudioScreenState();
}

class _StudioScreenState extends ConsumerState<StudioScreen> {
  late final TextEditingController _textController;
  final Map<int, GlobalKey> _sentenceKeys = {};
  int _lastScrolledStart = -1;
  bool _showPreview = false;

  @override
  void initState() {
    super.initState();
    _textController = TextEditingController(
      text: ref.read(settingsProvider).scriptText,
    );
  }

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  void _scrollActiveIntoView(int activeStart) {
    if (activeStart == _lastScrolledStart) return;
    _lastScrolledStart = activeStart;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _sentenceKeys[activeStart]?.currentContext;
      if (ctx != null && mounted) {
        Scrollable.ensureVisible(
          ctx,
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOut,
          alignment: 0.25,
        );
      }
    });
  }

  void _insertPauseTag(String tag) {
    final text = _textController.text;
    final sel = _textController.selection;
    final insertText = ' $tag ';
    String next;
    int newOffset;
    if (sel.isValid && sel.start >= 0 && sel.end <= text.length) {
      next = text.replaceRange(sel.start, sel.end, insertText);
      newOffset = sel.start + insertText.length;
    } else {
      next = '$text$insertText';
      newOffset = next.length;
    }
    _textController.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: newOffset),
    );
    ref.read(settingsProvider.notifier).setScriptText(next);
  }

  void _openQuickSheet() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => VoiceQuickSheet(
        onOpenConsole: () => widget.onJumpToTab(1),
        onOpenSettings: () => widget.onJumpToTab(3),
      ),
    );
  }

  void _openLibrarySheet() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => const ScriptLibrarySheet(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final playback = ref.watch(playbackProvider);
    final settingsNotifier = ref.read(settingsProvider.notifier);
    final playbackNotifier = ref.read(playbackProvider.notifier);
    final booth = context.booth;

    // Keep TextEditingController synchronized when scripts are loaded externally.
    if (_textController.text != settings.scriptText) {
      _textController.value = TextEditingValue(
        text: settings.scriptText,
        selection: TextSelection.collapsed(offset: settings.scriptText.length),
      );
    }

    final parts = playback.isReading
        ? playback.parts
        : SentenceSplitter.split(settings.scriptText);
    final charCount = settings.scriptText.length;
    final activeVoice = settings.currentVoice;
    final needsGeminiKey = settings.engine == TtsEngine.gemini &&
        settings.geminiApiKey.trim().isEmpty;

    final voiceSummary = settings.engine == TtsEngine.gemini
        ? '${activeVoice?.displayLabel ?? settings.safeGeminiVoiceId} · ${settings.currentStyleLabel}'
        : (activeVoice?.displayLabel ?? '기기 기본 한국어 목소리');

    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Active Voice Quick Strip
                Card(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: _openQuickSheet,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: booth.selectedBg,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              settings.engine == TtsEngine.gemini
                                  ? 'Gemini'
                                  : '기기 음성',
                              style: TextStyle(
                                color: booth.selectedFg,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              voiceSummary,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          Text(
                            '변경 ›',
                            style: TextStyle(
                              color: booth.onAir,
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

                // Missing Gemini Key Warning Banner
                if (needsGeminiKey) ...[
                  const SizedBox(height: 10),
                  InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => widget.onJumpToTab(3),
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: booth.onAirSoft,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: booth.onAir),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.key_outlined, color: booth.onAir, size: 18),
                          const SizedBox(width: 10),
                          const Expanded(
                            child: Text(
                              'Gemini API 키가 아직 없어요. 눌러서 [사전·설정]에서 키를 입력해 주세요.',
                              style: TextStyle(fontSize: 13),
                            ),
                          ),
                          const Icon(Icons.chevron_right, size: 18),
                        ],
                      ),
                    ),
                  ),
                ],

                // Status / Error Banner
                if (settings.statusMessage.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: settings.statusIsWarning
                          ? booth.onAirSoft
                          : booth.panel,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: settings.statusIsWarning
                            ? booth.onAir
                            : booth.line,
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            settings.statusMessage,
                            style: const TextStyle(fontSize: 13, height: 1.45),
                          ),
                        ),
                        InkWell(
                          onTap: settingsNotifier.clearStatus,
                          child: Padding(
                            padding: const EdgeInsets.only(left: 8),
                            child: Icon(
                              Icons.close,
                              size: 16,
                              color: booth.muted,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],

                const SizedBox(height: 12),

                // Script Counter + Library & Preview Controls
                Row(
                  children: [
                    Text(
                      '$charCount자 · ${parts.length}문장',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: booth.muted,
                      ),
                    ),
                    const Spacer(),
                    TextButton.icon(
                      onPressed: _openLibrarySheet,
                      icon: const Icon(Icons.bookmarks_outlined, size: 16),
                      label: const Text('저장함'),
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                    TextButton(
                      onPressed: () =>
                          setState(() => _showPreview = !_showPreview),
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                      child: Text(_showPreview ? '읽는 대로 닫기' : '읽는 대로 보기'),
                    ),
                  ],
                ),

                // Pause Tag Quick Insertion Strip (Idle / Edit mode)
                if (!playback.isReading) ...[
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        ActionChip(
                          avatar: const Icon(Icons.pause_circle_outline, size: 16),
                          label: const Text('+ [쉼]'),
                          onPressed: () => _insertPauseTag('[쉼]'),
                          visualDensity: VisualDensity.compact,
                        ),
                        const SizedBox(width: 6),
                        ActionChip(
                          avatar: const Icon(Icons.timer_outlined, size: 16),
                          label: const Text('+ [긴 쉼]'),
                          onPressed: () => _insertPauseTag('[긴 쉼]'),
                          visualDensity: VisualDensity.compact,
                        ),
                        const SizedBox(width: 6),
                        ActionChip(
                          label: const Text('예시 문장'),
                          onPressed: settingsNotifier.insertSampleScript,
                          visualDensity: VisualDensity.compact,
                        ),
                        const SizedBox(width: 6),
                        ActionChip(
                          label: const Text('지우기'),
                          onPressed: settingsNotifier.clearScript,
                          visualDensity: VisualDensity.compact,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _textController,
                    maxLines: null,
                    minLines: 10,
                    style: TextStyle(
                      fontSize: settings.scriptFontSize,
                      height: 1.75,
                    ),
                    decoration: const InputDecoration(
                      hintText:
                          '여기에 읽을 문장을 붙여 넣으세요. 한 페이지 분량까지 문장 단위로 끊어서 자연스럽게 읽어요.',
                      alignLabelWithHint: true,
                    ),
                    onChanged: settingsNotifier.setScriptText,
                  ),
                ] else ...[
                  // Interactive Cue-Sheet Mode (Playing / Paused / Loading)
                  Builder(
                    builder: (_) {
                      _scrollActiveIntoView(playback.activeStart);
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(
                          '문장을 누르면 그 문장부터 바로 읽어요.',
                          style: TextStyle(fontSize: 12, color: booth.muted),
                        ),
                      );
                    },
                  ),
                  Container(
                    constraints: const BoxConstraints(minHeight: 260),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: booth.line),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: List.generate(parts.length, (i) {
                        final isActive =
                            i >= playback.activeStart && i < playback.activeEnd;
                        final isDone = i < playback.activeStart;
                        final itemKey =
                            _sentenceKeys.putIfAbsent(i, GlobalKey.new);
                        return Padding(
                          key: itemKey,
                          padding: EdgeInsets.only(
                            bottom: parts[i].hasParagraphBreak ? 12 : 6,
                          ),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(8),
                            onTap: () => playbackNotifier.speakFrom(i),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: isActive
                                    ? booth.onAirSoft
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(8),
                                border: isActive
                                    ? Border(
                                        left: BorderSide(
                                          color: booth.onAir,
                                          width: 3.5,
                                        ),
                                      )
                                    : null,
                              ),
                              child: Text(
                                parts[i].text.trim(),
                                style: TextStyle(
                                  fontSize: settings.scriptFontSize,
                                  height: 1.7,
                                  fontWeight: isActive
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                                  color: isDone
                                      ? booth.muted
                                      : Theme.of(context).colorScheme.onSurface,
                                ),
                              ),
                            ),
                          ),
                        );
                      }),
                    ),
                  ),
                ],

                // Normalized Reading Preview Card
                if (_showPreview) ...[
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: booth.panel,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: booth.line,
                        style: BorderStyle.solid,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                '실제로 읽는 문장 (숫자·기호 정규화 결과)',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: booth.muted,
                                ),
                              ),
                            ),
                            Text(
                              settings.normalizeEnabled ? '정규화 ON' : '정규화 OFF',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: settings.normalizeEnabled
                                    ? Colors.teal
                                    : booth.muted,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        SelectableText(
                          settings.normalizedPreview.isEmpty
                              ? '(입력된 문장이 없습니다)'
                              : settings.normalizedPreview,
                          style: const TextStyle(fontSize: 15, height: 1.7),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),

        // Pinned Studio Transport Bar
        Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          decoration: BoxDecoration(
            color: booth.panel,
            border: Border(top: BorderSide(color: booth.line)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  _MiniChip(
                    label: '속도 ${settings.rate.toStringAsFixed(1)}x',
                    onTap: () => widget.onJumpToTab(1),
                  ),
                  const SizedBox(width: 6),
                  _MiniChip(
                    label: settings.gapSeconds > 0
                        ? '쉼 ${settings.gapSeconds.toStringAsFixed(1)}초'
                        : '쉼 없음',
                    onTap: () => widget.onJumpToTab(1),
                  ),
                  const Spacer(),
                  TextButton.icon(
                    onPressed: playback.isExporting
                        ? null
                        : playbackNotifier.exportAndShareWav,
                    icon: playback.isExporting
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.ios_share, size: 16),
                    label: Text(
                      playback.isExporting
                          ? '생성 중 (${playback.exportCurrent}/${playback.exportTotal})'
                          : 'WAV 저장·공유',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: FilledButton.icon(
                      onPressed: playbackNotifier.startOrResume,
                      style: FilledButton.styleFrom(
                        backgroundColor: booth.onAir,
                        foregroundColor: Colors.white,
                        minimumSize: const Size.fromHeight(48),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      icon: const Icon(Icons.play_arrow_rounded),
                      label: Text(
                        playback.status == PlaybackStatus.playing ||
                                playback.status == PlaybackStatus.loading
                            ? '처음부터'
                            : playback.status == PlaybackStatus.paused
                                ? '이어 읽기'
                                : '읽기',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: playback.status == PlaybackStatus.playing ||
                              playback.status == PlaybackStatus.loading
                          ? playbackNotifier.pause
                          : null,
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text(
                        '일시정지',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton(
                      onPressed:
                          playback.isReading ? playbackNotifier.stop : null,
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text(
                        '정지',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _MiniChip extends StatelessWidget {
  const _MiniChip({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final booth = context.booth;
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: booth.line),
        ),
        child: Text(
          label,
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}
