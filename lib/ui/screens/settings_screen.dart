import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/text/ko_normalize.dart';
import '../../core/theme/app_theme.dart';
import '../../providers/app_providers.dart';
import '../../providers/settings_provider.dart';

/// Tab 4: Gemini API Key Management, Korean Normalization & Dictionary, App Preferences.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  late final TextEditingController _apiKeyController;
  late final TextEditingController _dictController;
  bool _obscureKey = true;
  bool _rawDictMode = false;

  @override
  void initState() {
    super.initState();
    final settings = ref.read(settingsProvider);
    _apiKeyController = TextEditingController(text: settings.geminiApiKey);
    _dictController = TextEditingController(text: settings.dictionaryText);
  }

  @override
  void dispose() {
    _apiKeyController.dispose();
    _dictController.dispose();
    super.dispose();
  }

  Future<void> _addDictEntryDialog() async {
    final wordCtrl = TextEditingController();
    final readCtrl = TextEditingController();
    final result = await showDialog<(String, String)>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('읽기 사전 항목 추가'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: wordCtrl,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: '원본 단어',
                hintText: '예: OCPP',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: readCtrl,
              decoration: const InputDecoration(
                labelText: '읽는 법',
                hintText: '예: 오씨피피',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('취소'),
          ),
          FilledButton(
            onPressed: () {
              final w = wordCtrl.text.trim();
              final r = readCtrl.text.trim();
              if (w.isEmpty || r.isEmpty) return;
              Navigator.pop(ctx, (w, r));
            },
            child: const Text('추가'),
          ),
        ],
      ),
    );
    wordCtrl.dispose();
    readCtrl.dispose();
    if (result == null) return;

    final current = ref.read(settingsProvider).dictionaryText.trim();
    final line = '${result.$1}=${result.$2}';
    final next = current.isEmpty ? line : '$current\n$line';
    ref.read(settingsProvider.notifier).setDictionaryText(next);
  }

  void _removeDictEntry(String keyToRemove) {
    final lines = ref
        .read(settingsProvider)
        .dictionaryText
        .split('\n')
        .where((line) {
      final idx = line.indexOf('=');
      if (idx < 1) return line.trim().isNotEmpty;
      return line.substring(0, idx).trim() != keyToRemove;
    }).join('\n');
    ref.read(settingsProvider.notifier).setDictionaryText(lines);
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);
    final cache = ref.watch(audioCacheProvider);
    final booth = context.booth;

    if (_apiKeyController.text != settings.geminiApiKey) {
      _apiKeyController.value = TextEditingValue(
        text: settings.geminiApiKey,
        selection: TextSelection.collapsed(offset: settings.geminiApiKey.length),
      );
    }
    if (_dictController.text != settings.dictionaryText) {
      _dictController.value = TextEditingValue(
        text: settings.dictionaryText,
        selection: TextSelection.collapsed(offset: settings.dictionaryText.length),
      );
    }

    final dictEntries = KoNormalize.parseDict(settings.dictionaryText);
    final cacheMb = (cache.totalBytes / (1024 * 1024)).toStringAsFixed(2);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
      children: [
        // 1. Gemini API Key Card
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Gemini API 키',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (settings.geminiReady)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.teal.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: const Text(
                          '연결됨',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: Colors.teal,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'Google AI Studio (aistudio.google.com/apikey)에서 발급한 API 키를 입력하세요. 키는 소스나 외부 서버에 저장되지 않아요.',
                  style: TextStyle(fontSize: 12.5, color: booth.muted, height: 1.45),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _apiKeyController,
                  obscureText: _obscureKey,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: InputDecoration(
                    labelText: 'API 키',
                    hintText: 'AIza...',
                    suffixIcon: IconButton(
                      tooltip: _obscureKey ? '키 보기' : '키 숨기기',
                      onPressed: () =>
                          setState(() => _obscureKey = !_obscureKey),
                      icon: Icon(
                        _obscureKey ? Icons.visibility_off : Icons.visibility,
                      ),
                    ),
                  ),
                  onChanged: notifier.setGeminiApiKey,
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  value: settings.rememberGeminiKey,
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    '이 기기에 키 기억하기',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    kIsWeb
                        ? '브라우저 보안 저장소(WebCrypto)에 저장합니다. 공용 PC에서는 끄세요.'
                        : 'Android Keystore / iOS Keychain 보안 저장소에 암호화 저장합니다.',
                    style: TextStyle(fontSize: 12, color: booth.muted),
                  ),
                  onChanged: notifier.setRememberGeminiKey,
                ),
                const SizedBox(height: 8),
                FilledButton.icon(
                  onPressed: settings.geminiTesting
                      ? null
                      : notifier.testGeminiConnection,
                  style: FilledButton.styleFrom(
                    backgroundColor: booth.selectedBg,
                    foregroundColor: booth.selectedFg,
                    minimumSize: const Size.fromHeight(44),
                  ),
                  icon: settings.geminiTesting
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.check_circle_outline, size: 18),
                  label: Text(settings.geminiTesting ? '연결 확인 중…' : '연결 확인'),
                ),
                if (settings.statusMessage.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: settings.statusIsWarning
                          ? booth.onAirSoft
                          : Theme.of(context).colorScheme.surface,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: settings.statusIsWarning
                            ? booth.onAir
                            : booth.line,
                      ),
                    ),
                    child: Text(
                      settings.statusMessage,
                      style: const TextStyle(fontSize: 12.5, height: 1.45),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),

        const SizedBox(height: 16),

        // 2. Korean Normalization & Reading Dictionary Card
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  '한국어 읽기 정규화 & 사전',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                SwitchListTile(
                  value: settings.normalizeEnabled,
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    '숫자·날짜·금액·단위 자연스럽게 읽기',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    '예: 15,000원 → 만 오천 원, 3개 → 세 개, 14:30 → 오후 두 시 삼십 분',
                    style: TextStyle(fontSize: 12, color: booth.muted),
                  ),
                  onChanged: notifier.setNormalizeEnabled,
                ),
                SwitchListTile(
                  value: settings.spellCapsEnabled,
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    '영문 대문자 약어 읽기',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    '예: QR → 큐알, EV → 이브이',
                    style: TextStyle(fontSize: 12, color: booth.muted),
                  ),
                  onChanged: settings.normalizeEnabled
                      ? notifier.setSpellCapsEnabled
                      : null,
                ),
                Divider(color: booth.line, height: 22),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '읽기 사전 (${dictEntries.length}개)',
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () =>
                          setState(() => _rawDictMode = !_rawDictMode),
                      child: Text(_rawDictMode ? '목록 보기' : '텍스트 편집'),
                    ),
                    if (!_rawDictMode)
                      TextButton.icon(
                        onPressed: _addDictEntryDialog,
                        icon: const Icon(Icons.add, size: 16),
                        label: const Text('추가'),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                if (_rawDictMode)
                  TextField(
                    controller: _dictController,
                    maxLines: 6,
                    style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
                    decoration: const InputDecoration(
                      hintText: '단어=읽는 법 (한 줄에 하나씩)\n예: OCPP=오씨피피',
                    ),
                    onChanged: notifier.setDictionaryText,
                  )
                else if (dictEntries.isEmpty)
                  Text(
                    '등록된 읽기 사전 항목이 없어요.',
                    style: TextStyle(fontSize: 13, color: booth.muted),
                  )
                else
                  Column(
                    children: dictEntries.map((entry) {
                      return Container(
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.surface,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: booth.line),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${entry.key}  →  ${entry.value}',
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            InkWell(
                              onTap: () => _removeDictEntry(entry.key),
                              child: Icon(
                                Icons.close,
                                size: 18,
                                color: booth.muted,
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
              ],
            ),
          ),
        ),

        const SizedBox(height: 16),

        // 3. App Preferences & Cache Card
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  '앱 환경 설정',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 12),
                Text(
                  '화면 테마',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: booth.muted,
                  ),
                ),
                const SizedBox(height: 6),
                SegmentedButton<ThemeMode>(
                  segments: const [
                    ButtonSegment(value: ThemeMode.system, label: Text('시스템')),
                    ButtonSegment(value: ThemeMode.light, label: Text('라이트')),
                    ButtonSegment(value: ThemeMode.dark, label: Text('다크')),
                  ],
                  selected: {settings.themeMode},
                  onSelectionChanged: (sel) => notifier.setThemeMode(sel.first),
                ),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      '스크립트 글자 크기',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    Text(
                      '${settings.scriptFontSize.round()}pt',
                      style: TextStyle(color: booth.muted, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
                Slider(
                  value: settings.scriptFontSize,
                  min: 14,
                  max: 24,
                  divisions: 10,
                  onChanged: notifier.setScriptFontSize,
                ),
                Divider(color: booth.line, height: 22),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            '오디오 임시 캐시',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                          Text(
                            '${cache.entryCount}개 항목 · $cacheMb MB 사용 중',
                            style: TextStyle(fontSize: 12, color: booth.muted),
                          ),
                        ],
                      ),
                    ),
                    OutlinedButton(
                      onPressed: () async {
                        await cache.clear();
                        if (context.mounted) {
                          setState(() {});
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('오디오 임시 캐시를 비웠어요.')),
                          );
                        }
                      },
                      child: const Text('비우기'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
