import '../services/app_state_service.dart';
import '../services/favorites_controller.dart';
import '../services/notifications_controller.dart';
import 'mock/mock_auth_repository.dart';
import 'mock/mock_bookings_repository.dart';
import 'mock/mock_catalog_repository.dart';
import 'mock/mock_favorites_repository.dart';
import 'mock/mock_master_cabinet_repository.dart';
import 'mock/mock_network.dart';
import 'mock/mock_notifications_repository.dart';
import 'mock/mock_payments_repository.dart';
import 'mock/mock_portfolio_repository.dart';
import 'mock/mock_profile_repository.dart';
import 'mock/mock_reviews_repository.dart';
import 'mock/mock_slots_repository.dart';
import 'mock/mock_subscription_repository.dart';
import 'mock/mock_visit_qr_repository.dart';
import 'repositories/auth_repository.dart';
import 'repositories/bookings_repository.dart';
import 'repositories/catalog_repository.dart';
import 'repositories/favorites_repository.dart';
import 'repositories/master_cabinet_repository.dart';
import 'repositories/notifications_repository.dart';
import 'repositories/payments_repository.dart';
import 'repositories/portfolio_repository.dart';
import 'repositories/profile_repository.dart';
import 'repositories/reviews_repository.dart';
import 'repositories/slots_repository.dart';
import 'repositories/subscription_repository.dart';
import 'repositories/visit_qr_repository.dart';

/// Все источники данных приложения. Экраны получают их через `AppScope`, а не через синглтоны:
/// в тестах подставляются другие реализации, а при подключении бэкенда мок-реализации
/// заменяются на Dio-реализации в одном месте.
class AppDependencies {
  final AuthRepository auth;
  final CatalogRepository catalog;
  final SlotsRepository slots;
  final BookingsRepository bookings;
  final ReviewsRepository reviews;
  final PortfolioRepository portfolio;
  final ProfileRepository profile;
  final FavoritesRepository favorites;
  final NotificationsRepository notifications;
  final PaymentsRepository payments;
  final SubscriptionRepository subscription;
  final VisitQrRepository visitQr;
  final MasterCabinetRepository masterCabinet;

  /// Локальный реактивный кэш данных пользователя (профиль, абонемент, избранное, записи).
  /// Экраны читают его только отсюда. С бэкендом его заполняют репозитории, а не мок-синглтон.
  final AppStateService appState;

  AppDependencies({
    required this.auth,
    required this.catalog,
    required this.slots,
    required this.bookings,
    required this.reviews,
    required this.portfolio,
    required this.profile,
    required this.favorites,
    required this.notifications,
    required this.payments,
    required this.subscription,
    required this.visitQr,
    required this.masterCabinet,
    required this.appState,
  });

  /// Оптимистичное избранное поверх [favorites]: экраны меняют избранное только через него
  late final FavoritesController favoritesController = FavoritesController(repository: favorites, cache: appState);

  /// Оптимистичная отметка «прочитано» поверх [notifications]
  late final NotificationsController notificationsController = NotificationsController(
    repository: notifications,
    cache: appState,
  );

  /// Мок-реализации. [network] управляет задержкой и сбоями (в тестах — без задержки).
  factory AppDependencies.mock({MockNetwork? network, TokenStorage? tokenStorage}) {
    final net = network ?? MockNetwork(latency: const Duration(milliseconds: 150));
    final slots = MockSlotsRepository(network: net);
    final payments = MockPaymentsRepository(slots: slots, network: net);
    final auth = MockAuthRepository(storage: tokenStorage, network: net);
    return AppDependencies(
      auth: auth,
      catalog: MockCatalogRepository(network: net),
      slots: slots,
      bookings: MockBookingsRepository(slots: slots, network: net, payments: payments),
      reviews: MockReviewsRepository(network: net, auth: auth),
      portfolio: MockPortfolioRepository(network: net, auth: auth),
      profile: MockProfileRepository(network: net),
      favorites: MockFavoritesRepository(network: net),
      notifications: MockNotificationsRepository(network: net),
      payments: payments,
      subscription: MockSubscriptionRepository(network: net, payments: payments),
      visitQr: MockVisitQrRepository(network: net),
      masterCabinet: MockMasterCabinetRepository(network: net),
      appState: AppStateService(),
    );
  }
}
