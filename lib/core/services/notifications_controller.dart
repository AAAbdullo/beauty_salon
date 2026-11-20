import '../data/repositories/notifications_repository.dart';
import '../data/repository_exception.dart';
import 'app_state_service.dart';

/// Оптимистичные уведомления: отметка «прочитано» и бейдж меняются сразу, запрос уходит в репозиторий,
/// при ошибке отметка возвращается.
class NotificationsController {
  NotificationsController({required NotificationsRepository repository, required AppStateService cache})
    : _repository = repository,
      _cache = cache;

  final NotificationsRepository _repository;
  final AppStateService _cache;
  int _inFlight = 0;

  /// `false` — запрос не прошёл, отметка снята обратно
  Future<bool> markRead(String id) async {
    final wasUnread = _cache.notifications.any((n) => n.id == id && !n.isRead);
    if (!wasUnread) return true; // уже прочитано: запрос не нужен
    return _mark([id], () => _repository.markRead(id));
  }

  Future<bool> markAllRead() async {
    final unread = [for (final n in _cache.notifications) if (!n.isRead) n.id];
    if (unread.isEmpty) return true;
    return _mark(unread, _repository.markAllRead);
  }

  Future<bool> _mark(List<String> ids, Future<void> Function() send) async {
    _cache.setNotificationsRead(ids, true);
    _inFlight++;
    try {
      await send();
      return true;
    } on RepositoryException {
      _cache.setNotificationsRead(ids, false); // возвращаем только то, что отметили мы
      return false;
    } finally {
      _inFlight--;
    }
  }

  /// Подтянуть первую страницу с сервера. Пока идут отметки, не трогаем: экран уже показывает более свежее состояние.
  Future<void> refresh() async {
    if (_inFlight > 0) return;
    final page = await _repository.list();
    if (_inFlight > 0) return;
    _cache.replaceNotifications(page.items);
  }
}
