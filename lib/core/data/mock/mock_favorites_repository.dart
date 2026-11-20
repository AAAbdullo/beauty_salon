import '../../services/app_state_service.dart';
import '../repositories/favorites_repository.dart';
import 'mock_network.dart';

/// Мок избранного. «Сервер» — списки в `AppStateService` (он же кэш экранов).
class MockFavoritesRepository implements FavoritesRepository {
  MockFavoritesRepository({MockNetwork? network, AppStateService? state})
    : _network = network ?? MockNetwork(),
      _state = state ?? AppStateService();

  final MockNetwork _network;
  final AppStateService _state;

  @override
  Future<FavoriteIds> load() =>
      _network(() => FavoriteIds(salonIds: _state.favoriteSalonIds, masterIds: _state.favoriteMasterIds));

  @override
  Future<void> setSalonFavorite(String salonId, bool value) =>
      _network(() => _state.setSalonFavorite(salonId, value));

  @override
  Future<void> setMasterFavorite(String masterId, bool value) =>
      _network(() => _state.setMasterFavorite(masterId, value));
}
