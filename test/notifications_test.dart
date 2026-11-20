import 'package:flutter_test/flutter_test.dart';

import 'package:beauty_salons/core/data/mock/mock_network.dart';
import 'package:beauty_salons/core/data/mock/mock_notifications_repository.dart';
import 'package:beauty_salons/core/data/repository_exception.dart';
import 'package:beauty_salons/core/services/app_state_service.dart';
import 'package:beauty_salons/core/services/notifications_controller.dart';
import 'package:beauty_salons/core/utils/clock.dart';
import 'package:beauty_salons/core/utils/formatters.dart';

/// Уведомления клиента: подпись времени считается при показе, «прочитано» — оптимистично с откатом.
/// Сид (на момент 11 ноября 2026, 10:00): n-001 10 мин назад, n-002 2 ч назад, n-003 вчера, n-004 3 дня назад (прочитано).
void main() {
  late AppStateService state;
  late MockNetwork net;
  late MockNotificationsRepository repo;
  late NotificationsController controller;

  setUp(() {
    AppClock.current = FixedClock(DateTime(2026, 11, 11, 10));
    state = AppStateService()..resetSession();
    net = MockNetwork();
    repo = MockNotificationsRepository(network: net, state: state);
    controller = NotificationsController(repository: repo, cache: state);
  });

  tearDown(() {
    AppClock.reset();
    state.resetSession();
  });

  group('Подпись времени', () {
    final now = DateTime(2026, 11, 11, 10);
    String age(DateTime created) => Formatters.notificationAge(created, now: now);

    test('«Только что», «N мин назад», «N ч назад»', () {
      expect(age(now), 'Только что');
      expect(age(now.subtract(const Duration(seconds: 59))), 'Только что');
      expect(age(now.subtract(const Duration(minutes: 1))), '1 мин назад');
      expect(age(now.subtract(const Duration(minutes: 10))), '10 мин назад');
      expect(age(now.subtract(const Duration(minutes: 59))), '59 мин назад');
      expect(age(now.subtract(const Duration(hours: 2))), '2 ч назад');
      expect(age(now.subtract(const Duration(hours: 10))), '10 ч назад');
    });

    test('«Вчера» по календарному дню, дальше дни и дата', () {
      expect(age(DateTime(2026, 11, 10, 23, 30)), 'Вчера');
      expect(age(DateTime(2026, 11, 10, 8)), 'Вчера');
      expect(age(DateTime(2026, 11, 8, 12)), '3 дня назад');
      expect(age(DateTime(2026, 11, 4, 12)), '4 ноя');
      expect(age(DateTime(2025, 12, 31, 12)), '31 дек 2025');
    });

    test('подпись стареет вместе с часами, а не фиксируется при создании', () {
      final created = now.subtract(const Duration(minutes: 10));
      expect(Formatters.notificationAge(created, now: now), '10 мин назад');
      expect(Formatters.notificationAge(created, now: now.add(const Duration(hours: 3))), '3 ч назад');
    });

    test('сид показывает прежние подписи', () {
      final labels = state.notifications.map((n) => Formatters.notificationAge(n.createdAt)).toList();
      expect(labels, ['10 мин назад', '2 ч назад', 'Вчера', '3 дня назад']);
    });
  });

  group('Модель', () {
    test('неизменяемая: copyWith даёт копию, исходная не меняется', () {
      final n = state.notifications.first;
      final read = n.copyWith(isRead: true);
      expect(n.isRead, isFalse);
      expect(read.isRead, isTrue);
      expect(read.id, n.id);
      expect(read.createdAt, n.createdAt);
    });
  });

  group('Отметка «прочитано»', () {
    test('markRead уменьшает бейдж сразу и не трогает остальные', () async {
      expect(state.unreadNotificationsCount, 3);
      final request = controller.markRead('n-001');
      expect(state.unreadNotificationsCount, 2, reason: 'бейдж обновился до ответа сервера');
      expect(await request, isTrue);
      expect(state.notifications.firstWhere((n) => n.id == 'n-002').isRead, isFalse);
    });

    test('при ошибке отметка откатывается и бейдж возвращается', () async {
      net.failNext();
      final request = controller.markRead('n-001');
      expect(state.unreadNotificationsCount, 2);
      expect(await request, isFalse);
      expect(state.unreadNotificationsCount, 3);
      expect(state.notifications.first.isRead, isFalse);
    });

    test('уже прочитанное: запрос не уходит', () async {
      net.failNext();
      expect(await controller.markRead('n-004'), isTrue);
      // сбой остался нетронутым: следующий запрос его получит
      await expectLater(repo.markRead('n-001'), throwsA(isA<RepositoryException>()));
    });

    test('markAllRead обнуляет бейдж', () async {
      expect(await controller.markAllRead(), isTrue);
      expect(state.unreadNotificationsCount, 0);
      expect(state.notifications.every((n) => n.isRead), isTrue);
    });

    test('сбой markAllRead возвращает непрочитанными только те, что отметили мы', () async {
      await controller.markRead('n-001');
      net.failNext();
      expect(await controller.markAllRead(), isFalse);
      expect(state.unreadNotificationsCount, 2);
      expect(state.notifications.firstWhere((n) => n.id == 'n-001').isRead, isTrue);
      expect(state.notifications.firstWhere((n) => n.id == 'n-004').isRead, isTrue);
    });
  });

  group('Список', () {
    test('страницы свежие сверху, курсор ведёт дальше', () async {
      final page = await repo.list();
      expect(page.items.map((n) => n.id), ['n-001', 'n-002', 'n-003', 'n-004']);
      expect(page.nextCursor, isNull);
    });

    test('refresh кладёт в кэш страницу сервера', () async {
      await controller.refresh();
      expect(state.notifications, hasLength(4));
    });

    test('новый клиент начинает без уведомлений', () async {
      state.startNewClient(name: 'Тест', phone: '+998 90 000 00 00', birthDate: '01.01.2000', gender: 'Женский');
      expect((await repo.list()).items, isEmpty);
      expect(state.unreadNotificationsCount, 0);
    });
  });
}
