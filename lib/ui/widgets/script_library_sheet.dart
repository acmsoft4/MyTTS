import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../providers/playback_provider.dart';
import '../../providers/script_library_provider.dart';
import '../../providers/settings_provider.dart';

/// Modal bottom sheet showing saved scripts (스크립트 저장함) with save/load/delete.
class ScriptLibrarySheet extends ConsumerWidget {
  const ScriptLibrarySheet({super.key});

  String _formatDate(DateTime dt) {
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    final h = dt.hour.toString().padLeft(2, '0');
    final min = dt.minute.toString().padLeft(2, '0');
    return '${dt.year}.$m.$d $h:$min';
  }

  Future<void> _saveCurrentDialog(BuildContext context, WidgetRef ref) async {
    final currentText = ref.read(settingsProvider).scriptText.trim();
    if (currentText.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('저장할 스크립트 내용이 비어 있어요.')),
      );
      return;
    }

    final controller = TextEditingController();
    final title = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('현재 스크립트 저장'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: '제목 (비워 두면 첫 문장으로 자동 지정)',
            hintText: '예: 충전기 안내 멘트 v2',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('취소'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text),
            child: const Text('저장'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (title == null) return;

    await ref.read(scriptLibraryProvider.notifier).saveScript(
          title: title,
          content: currentText,
        );
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('스크립트 저장함에 저장했어요.')),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scripts = ref.watch(scriptLibraryProvider);
    final booth = context.booth;

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.65,
      minChildSize: 0.4,
      maxChildSize: 0.9,
      builder: (context, scrollController) {
        return SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 14, 8),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text(
                        '스크립트 저장함',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    FilledButton.tonalIcon(
                      onPressed: () => _saveCurrentDialog(context, ref),
                      icon: const Icon(Icons.bookmark_add_outlined, size: 18),
                      label: const Text('현재 글 저장'),
                    ),
                  ],
                ),
              ),
              Divider(height: 1, color: booth.line),
              Expanded(
                child: scripts.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.library_books_outlined,
                                size: 42,
                                color: booth.muted,
                              ),
                              const SizedBox(height: 10),
                              Text(
                                '아직 저장된 스크립트가 없어요.',
                                style: TextStyle(
                                  color: booth.muted,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '자주 읽는 안내문이나 발표 대본을 저장해 두고 필요할 때 바로 불러오세요.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: booth.muted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    : ListView.separated(
                        controller: scrollController,
                        padding: const EdgeInsets.all(16),
                        itemCount: scripts.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (context, index) {
                          final item = scripts[index];
                          final preview = item.content
                              .replaceAll('\n', ' ')
                              .trim();
                          return Card(
                            child: InkWell(
                              borderRadius: BorderRadius.circular(14),
                              onTap: () async {
                                await ref
                                    .read(playbackProvider.notifier)
                                    .stop();
                                ref
                                    .read(settingsProvider.notifier)
                                    .setScriptText(item.content);
                                if (context.mounted) {
                                  Navigator.pop(context);
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text('"${item.title}" 불러왔어요.'),
                                    ),
                                  );
                                }
                              },
                              child: Padding(
                                padding: const EdgeInsets.all(14),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            item.title,
                                            style: const TextStyle(
                                              fontSize: 15,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            preview,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 13,
                                              color: booth.muted,
                                            ),
                                          ),
                                          const SizedBox(height: 6),
                                          Text(
                                            '${_formatDate(item.updatedAt)} · ${item.content.length}자',
                                            style: TextStyle(
                                              fontSize: 11,
                                              color: booth.muted,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: '삭제',
                                      onPressed: () {
                                        ref
                                            .read(
                                              scriptLibraryProvider.notifier,
                                            )
                                            .deleteScript(item.id);
                                      },
                                      icon: Icon(
                                        Icons.delete_outline,
                                        size: 20,
                                        color: booth.muted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}
