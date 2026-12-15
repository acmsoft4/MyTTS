import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/theme/app_theme.dart';
import 'data/models/tts_models.dart';
import 'providers/playback_provider.dart';
import 'providers/settings_provider.dart';
import 'ui/screens/settings_screen.dart';
import 'ui/screens/studio_screen.dart';
import 'ui/screens/voice_clone_screen.dart';
import 'ui/screens/voice_console_screen.dart';
import 'ui/widgets/on_air_badge.dart';

class MyTtsApp extends ConsumerWidget {
  const MyTtsApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(settingsProvider.select((s) => s.themeMode));

    return MaterialApp(
      title: 'MyTTS — 문장 읽어 주기',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: themeMode,
      home: const _HomeShell(),
    );
  }
}

class _HomeShell extends ConsumerStatefulWidget {
  const _HomeShell();

  @override
  ConsumerState<_HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<_HomeShell> {
  int _tabIndex = 0;

  static const _titles = [
    '문장 읽어 주기',
    '음성 · 말투 콘솔',
    '내 목소리 만들기',
    '사전 · 설정',
  ];

  void _jumpToTab(int index) {
    setState(() => _tabIndex = index);
  }

  @override
  Widget build(BuildContext context) {
    final playbackStatus = ref.watch(playbackProvider.select((s) => s.status));
    final engine = ref.watch(settingsProvider.select((s) => s.engine));
    final modelLabel = ref.watch(
      settingsProvider.select((s) => s.geminiModel.id),
    );

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _titles[_tabIndex],
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            Text(
              engine == TtsEngine.gemini ? modelLabel : '기기 내장 TTS',
              style: TextStyle(
                fontSize: 11.5,
                color: Colors.white.withValues(alpha: 0.72),
              ),
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 14),
            child: OnAirBadge(status: playbackStatus),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 920),
          child: IndexedStack(
            index: _tabIndex,
            children: [
              StudioScreen(onJumpToTab: _jumpToTab),
              VoiceConsoleScreen(onJumpToTab: _jumpToTab),
              VoiceCloneScreen(onJumpToTab: _jumpToTab),
              const SettingsScreen(),
            ],
          ),
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tabIndex,
        onDestinationSelected: _jumpToTab,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.mic_none_outlined),
            selectedIcon: Icon(Icons.mic),
            label: '읽기',
          ),
          NavigationDestination(
            icon: Icon(Icons.tune_outlined),
            selectedIcon: Icon(Icons.tune),
            label: '음성·말투',
          ),
          NavigationDestination(
            icon: Icon(Icons.record_voice_over_outlined),
            selectedIcon: Icon(Icons.record_voice_over),
            label: '내 목소리',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings),
            label: '사전·설정',
          ),
        ],
      ),
    );
  }
}
