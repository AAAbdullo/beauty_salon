import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Защита от возврата к старому: экраны (lib/features) не меняют данные через AppStateService напрямую.
/// Любое изменение профиля, избранного, уведомлений и записей идёт через репозитории и контроллеры.
/// main.dart (заполнение кэша при запуске) и core/ в проверку не входят.
///
/// Разрешено присваивание `useLocationEnabled`: это настройка устройства, на сервер она не уходит.
void main() {
  final mutating = RegExp(r'^(toggle|update|reset|mark|set)[A-Z]\w*$|^startNewClient$');

  /// Кто в файле — это AppStateService: `appState`, `AppStateService()` и переменные, в которые он записан
  List<String> receivers(String source) {
    final names = <String>{'appState', '_appState'};
    for (final m in RegExp(r'\b(\w+)\s*=\s*[^;=]*\bappState\s*;').allMatches(source)) {
      names.add(m.group(1)!);
    }
    return names.toList();
  }

  List<String> violations(String path, String source) {
    final found = <String>[];
    final names = receivers(source).map(RegExp.escape).join('|');
    final calls = RegExp('(?:\\b(?:$names)|AppStateService\\(\\))\\s*\\.\\s*(\\w+)\\s*\\(');
    for (final m in calls.allMatches(source)) {
      if (mutating.hasMatch(m.group(1)!)) found.add('$path: ${m.group(0)}');
    }
    final assigns = RegExp('\\b(?:$names)\\s*\\.\\s*(\\w+)\\s*=(?!=)');
    for (final m in assigns.allMatches(source)) {
      if (m.group(1) != 'useLocationEnabled') found.add('$path: ${m.group(0)}');
    }
    return found;
  }

  test('экраны не вызывают изменяющие методы AppStateService', () {
    final files = Directory('lib/features')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .toList();
    expect(files, isNotEmpty);
    final all = <String>[];
    for (final f in files) {
      all.addAll(violations(f.path, f.readAsStringSync()));
    }
    expect(all, isEmpty, reason: 'меняйте данные через репозитории/контроллеры:\n${all.join('\n')}');
  });

  group('сама проверка распознаёт старые вызовы', () {
    test('прямые вызовы и псевдонимы', () {
      expect(violations('a.dart', '_appState.toggleSalonFavorite(id);'), isNotEmpty);
      expect(violations('a.dart', 'appState.markNotificationRead(n.id);'), isNotEmpty);
      expect(violations('a.dart', 'AppStateService().updateClientAvatar(p);'), isNotEmpty);
      expect(violations('a.dart', 'final state = AppScope.read(context).appState;\nstate.resetClientAvatar();'), isNotEmpty);
      expect(violations('a.dart', '_appState.startNewClient(name: n);'), isNotEmpty);
      expect(violations('a.dart', '_appState.clientName = "x";'), isNotEmpty);
    });

    test('чтение и слушатели разрешены, геолокация — локальная настройка', () {
      expect(violations('a.dart', '_appState.isSalonFavorite(id); _appState.addListener(f); appState.removeListener(f);'), isEmpty);
      expect(violations('a.dart', '_appState.useLocationEnabled = v;'), isEmpty);
      expect(violations('a.dart', 'map.update(k, f); controller.reset();'), isEmpty);
    });
  });
}
