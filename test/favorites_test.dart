import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:beauty_salons/core/data/mock/mock_favorites_repository.dart';
import 'package:beauty_salons/core/data/mock/mock_network.dart';
import 'package:beauty_salons/core/data/repositories/favorites_repository.dart';
import 'package:beauty_salons/core/data/repository_exception.dart';
import 'package:beauty_salons/core/services/app_state_service.dart';
import 'package:beauty_salons/core/services/favorites_controller.dart';

/// Репозиторий с управляемыми ответами: каждый запрос ждёт, пока тест его завершит
class _ManualRepo implements FavoritesRepository {
  final calls = <(bool, Completer<void>)>[];

  @override
  Future<FavoriteIds> load() async => const FavoriteIds(salonIds: {}, masterIds: {});

  @override
  Future<void> setSalonFavorite(String salonId, bool value) {
    final c = Completer<void>();
    calls.add((value, c));
    return c.future;
  }

  @override
  Future<void> setMasterFavorite(String masterId, bool value) => setSalonFavorite(masterId, value);
}

/// Избранное: «установить», а не «переключить»; оптимистичное обновление с откатом; последнее нажатие побеждает.
/// Сид: в избранном салон s-001 и мастер m-001.
void main() {
  late AppStateService state;
  late MockNetwork net;
  late MockFavoritesRepository repo;
  late FavoritesController controller;

  setUp(() {
    state = AppStateService()..resetSession();
    net = MockNetwork();
    repo = MockFavoritesRepository(network: net, state: state);
    controller = FavoritesController(repository: repo, cache: state);
  });

  tearDown(() => state.resetSession());

  group('Репозиторий', () {
    test('повторный set(true) оставляет true, повторный set(false) оставляет false', () async {
      await repo.setSalonFavorite('s-009', true);
      await repo.setSalonFavorite('s-009', true);
      expect((await repo.load()).salonIds, contains('s-009'));
      await repo.setSalonFavorite('s-009', false);
      await repo.setSalonFavorite('s-009', false);
      expect((await repo.load()).salonIds, isNot(contains('s-009')));

      await repo.setMasterFavorite('m-003', true);
      await repo.setMasterFavorite('m-003', true);
      expect((await repo.load()).masterIds, contains('m-003'));
    });

    test('сбой сети: исключение и состояние сервера не меняется', () async {
      net.failNext();
      await expectLater(repo.setSalonFavorite('s-009', true), throwsA(isA<RepositoryException>()));
      expect(state.isSalonFavorite('s-009'), isFalse);
    });
  });

  group('Оптимистичное обновление', () {
    test('сердечко меняется сразу, до ответа сервера', () async {
      final request = controller.setSalon('s-009', true);
      expect(state.isSalonFavorite('s-009'), isTrue);
      expect(await request, isTrue);
    });

    test('при ошибке состояние откатывается, запрос сообщает о неудаче', () async {
      net.failNext();
      final request = controller.setSalon('s-009', true);
      expect(state.isSalonFavorite('s-009'), isTrue, reason: 'пока ответа нет, сердечко уже закрашено');
      expect(await request, isFalse);
      expect(state.isSalonFavorite('s-009'), isFalse);

      net.failNext();
      expect(await controller.toggleMaster('m-001'), isFalse); // был в избранном, убрать не вышло
      expect(state.isMasterFavorite('m-001'), isTrue);
    });

    test('три быстрых нажатия: итог — последнее состояние, и на экране, и на сервере', () async {
      expect(state.isSalonFavorite('s-009'), isFalse);
      final r1 = controller.toggleSalon('s-009');
      expect(state.isSalonFavorite('s-009'), isTrue);
      final r2 = controller.toggleSalon('s-009');
      expect(state.isSalonFavorite('s-009'), isFalse);
      final r3 = controller.toggleSalon('s-009');
      expect(state.isSalonFavorite('s-009'), isTrue);
      expect(await Future.wait([r1, r2, r3]), [true, true, true]);
      expect((await repo.load()).salonIds, contains('s-009'));
    });
  });

  group('Устаревшие ответы', () {
    late _ManualRepo manual;
    setUp(() {
      manual = _ManualRepo();
      controller = FavoritesController(repository: manual, cache: state);
    });

    test('ошибка старого запроса не откатывает более новое нажатие', () async {
      final r1 = controller.setSalon('s-009', true);
      final r2 = controller.setSalon('s-009', false);
      manual.calls[1].$2.complete();
      manual.calls[0].$2.completeError(const RepositoryException('сбой'));
      expect(await r2, isTrue);
      expect(await r1, isTrue, reason: 'устаревший запрос не должен показывать ошибку');
      expect(state.isSalonFavorite('s-009'), isFalse);
    });

    test('ошибка последнего запроса откатывает к значению, которое подтвердил более ранний', () async {
      final r1 = controller.setSalon('s-009', true);
      final r2 = controller.setSalon('s-009', false);
      manual.calls[0].$2.complete(); // сервер принял «true»
      manual.calls[1].$2.completeError(const RepositoryException('сбой'));
      expect(await r1, isTrue);
      expect(await r2, isFalse);
      expect(state.isSalonFavorite('s-009'), isTrue);
    });

    test('запоздавший успех старого запроса не затирает подтверждение нового', () async {
      final r1 = controller.setSalon('s-009', true);
      final r2 = controller.setSalon('s-009', false);
      manual.calls[1].$2.complete();
      manual.calls[0].$2.complete();
      await Future.wait([r1, r2]);
      expect(state.isSalonFavorite('s-009'), isFalse);
    });

    test('обновление с сервера не затирает нажатия, которые ещё в пути', () async {
      final request = controller.setSalon('s-009', true);
      await controller.refresh();
      expect(state.isSalonFavorite('s-009'), isTrue);
      manual.calls.single.$2.complete();
      await request;
    });
  });
}
