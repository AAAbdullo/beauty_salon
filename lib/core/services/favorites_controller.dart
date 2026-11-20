import '../data/repositories/favorites_repository.dart';
import '../data/repository_exception.dart';
import 'app_state_service.dart';

/// Оптимистичное избранное: сердечко меняется сразу, запрос уходит в репозиторий.
/// Побеждает последнее нажатие: ответы устаревших запросов состояние не трогают.
/// Если последний запрос не прошёл, состояние откатывается к последнему подтверждённому сервером.
class FavoritesController {
  FavoritesController({required FavoritesRepository repository, required AppStateService cache})
    : _repository = repository,
      _cache = cache;

  final FavoritesRepository _repository;
  final AppStateService _cache;

  final Map<String, int> _latest = {}; // номер последнего запроса по ключу
  final Map<String, bool> _confirmed = {}; // последнее значение, подтверждённое сервером
  final Map<String, int> _confirmedFrom = {}; // номер запроса, давшего подтверждение
  int _inFlight = 0;

  /// Переключить относительно того, что сейчас видно на экране. `false` — запрос не прошёл, состояние откатилось.
  Future<bool> toggleSalon(String id) => setSalon(id, !_cache.isSalonFavorite(id));

  Future<bool> toggleMaster(String id) => setMaster(id, !_cache.isMasterFavorite(id));

  Future<bool> setSalon(String id, bool value) => _set(
    's:$id',
    value,
    read: () => _cache.isSalonFavorite(id),
    write: (v) => _cache.setSalonFavorite(id, v),
    send: (v) => _repository.setSalonFavorite(id, v),
  );

  Future<bool> setMaster(String id, bool value) => _set(
    'm:$id',
    value,
    read: () => _cache.isMasterFavorite(id),
    write: (v) => _cache.setMasterFavorite(id, v),
    send: (v) => _repository.setMasterFavorite(id, v),
  );

  Future<bool> _set(
    String key,
    bool value, {
    required bool Function() read,
    required void Function(bool) write,
    required Future<void> Function(bool) send,
  }) async {
    _confirmed.putIfAbsent(key, read); // значение до первого изменения — к нему откатываемся
    write(value);
    final number = _latest[key] = (_latest[key] ?? 0) + 1;
    _inFlight++;
    try {
      await send(value);
      if (number >= (_confirmedFrom[key] ?? 0)) {
        _confirmed[key] = value;
        _confirmedFrom[key] = number;
      }
      return true;
    } on RepositoryException {
      if (_latest[key] != number) return true; // устаревший запрос: итог решает последний
      write(_confirmed[key]!);
      return false;
    } finally {
      _inFlight--;
      if (_latest[key] == number) {
        _latest.remove(key);
        _confirmed.remove(key);
        _confirmedFrom.remove(key);
      }
    }
  }

  /// Подтянуть избранное с сервера. Пока идут нажатия, не трогаем: экран уже показывает более свежее состояние.
  Future<void> refresh() async {
    if (_inFlight > 0) return;
    final ids = await _repository.load();
    if (_inFlight > 0) return;
    for (final id in {..._cache.favoriteSalonIds, ...ids.salonIds}) {
      _cache.setSalonFavorite(id, ids.salonIds.contains(id));
    }
    for (final id in {..._cache.favoriteMasterIds, ...ids.masterIds}) {
      _cache.setMasterFavorite(id, ids.masterIds.contains(id));
    }
  }
}
