import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/models/tts_models.dart';
import 'app_providers.dart';

class ScriptLibraryNotifier extends Notifier<List<SavedScript>> {
  @override
  List<SavedScript> build() {
    final list = ref.read(appStorageProvider).getSavedScripts();
    final sorted = [...list]
      ..sort((a, b) => b.updatedAtMillis.compareTo(a.updatedAtMillis));
    return sorted;
  }

  Future<SavedScript> saveScript({
    required String title,
    required String content,
    String? existingId,
  }) async {
    final trimmedTitle = title.trim().isEmpty
        ? _deriveTitle(content)
        : title.trim();
    final now = DateTime.now().millisecondsSinceEpoch;
    final id = existingId ?? 'script_$now';
    final entry = SavedScript(
      id: id,
      title: trimmedTitle,
      content: content,
      updatedAtMillis: now,
    );

    final next = [
      entry,
      ...state.where((s) => s.id != id),
    ];
    state = next;
    await ref.read(appStorageProvider).saveSavedScripts(next);
    return entry;
  }

  Future<void> deleteScript(String id) async {
    final next = state.where((s) => s.id != id).toList();
    state = next;
    await ref.read(appStorageProvider).saveSavedScripts(next);
  }

  String _deriveTitle(String content) {
    final firstLine = content
        .split('\n')
        .map((l) => l.trim())
        .firstWhere((l) => l.isNotEmpty, orElse: () => '저장된 스크립트');
    return firstLine.length > 26 ? '${firstLine.substring(0, 26)}…' : firstLine;
  }
}

final scriptLibraryProvider =
    NotifierProvider<ScriptLibraryNotifier, List<SavedScript>>(
  ScriptLibraryNotifier.new,
);
