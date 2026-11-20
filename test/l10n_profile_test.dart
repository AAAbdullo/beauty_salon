import 'package:flutter_test/flutter_test.dart';

import 'package:beauty_salons/core/l10n/uz_strings.dart';

/// Новые тексты профиля, избранного и уведомлений есть во всех четырёх словарях.
void main() {
  const exact = <String>['Не удалось сохранить фото. Выберите другое.', 'Не удалось обновить избранное', 'Не удалось отметить прочитанным'];
  const templates = <String>['{0} мин назад', '{0} ч назад'];

  test('точные тексты есть в латинском и кириллическом словарях', () {
    for (final s in exact) {
      expect(uzExact, contains(s), reason: s);
      expect(uzCyrlExact, contains(s), reason: s);
    }
  });

  test('шаблоны есть в латинском и кириллическом словарях', () {
    for (final s in templates) {
      expect(uzTemplates, contains(s), reason: s);
      expect(uzCyrlTemplates, contains(s), reason: s);
    }
  });
}
