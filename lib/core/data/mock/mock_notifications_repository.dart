import '../../services/app_state_service.dart';
import '../repositories/notifications_repository.dart';
import 'mock_network.dart';

/// Мок уведомлений. «Сервер» — список в `AppStateService` (он же кэш экранов).
class MockNotificationsRepository implements NotificationsRepository {
  MockNotificationsRepository({MockNetwork? network, AppStateService? state})
    : _network = network ?? MockNetwork(),
      _state = state ?? AppStateService();

  static const pageSize = 20;

  final MockNetwork _network;
  final AppStateService _state;

  @override
  Future<NotificationsPage> list({String? cursor}) => _network(() {
    final all = [..._state.notifications]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final start = int.tryParse(cursor ?? '') ?? 0;
    final end = (start + pageSize).clamp(0, all.length);
    return NotificationsPage(
      items: all.sublist(start.clamp(0, all.length), end),
      nextCursor: end < all.length ? '$end' : null,
    );
  });

  @override
  Future<void> markRead(String id) => _network(() => _state.setNotificationsRead([id], true));

  @override
  Future<void> markAllRead() =>
      _network(() => _state.setNotificationsRead(_state.notifications.map((n) => n.id), true));
}
