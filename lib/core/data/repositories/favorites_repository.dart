/// Избранное клиента: идентификаторы салонов и мастеров
class FavoriteIds {
  final Set<String> salonIds;
  final Set<String> masterIds;

  const FavoriteIds({required this.salonIds, required this.masterIds});
}

/// Избранное. Операции — «установить», а не «переключить»: повтор запроса не инвертирует состояние.
/// Сбой сети — `RepositoryException`. Оптимистичное обновление и откат делает `FavoritesController`.
/// [BACKEND NOTE]:
///   GET           /api/v1/favorites
///   PUT / DELETE  /api/v1/favorites/salons/:id
///   PUT / DELETE  /api/v1/favorites/masters/:id
abstract interface class FavoritesRepository {
  Future<FavoriteIds> load();

  Future<void> setSalonFavorite(String salonId, bool value);

  Future<void> setMasterFavorite(String masterId, bool value);
}
