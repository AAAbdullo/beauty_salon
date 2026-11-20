import '../../models/app_notification.dart';

/// Страница уведомлений: свежие сверху, [nextCursor] `null` на последней
class NotificationsPage {
  final List<AppNotification> items;
  final String? nextCursor;

  const NotificationsPage({required this.items, this.nextCursor});
}

/// Уведомления клиента. Сбой сети — `RepositoryException`.
/// Оптимистичную отметку «прочитано» и откат делает `NotificationsController`.
/// [BACKEND NOTE]:
///   GET   /api/v1/notifications?cursor=
///   PATCH /api/v1/notifications/:id/read
///   «Прочитать все» — адрес уточнить
abstract interface class NotificationsRepository {
  Future<NotificationsPage> list({String? cursor});

  Future<void> markRead(String id);

  Future<void> markAllRead();
}
