import 'package:flutter_test/flutter_test.dart';

import 'package:beauty_salons/core/data/mock/mock_master_cabinet_repository.dart';
import 'package:beauty_salons/core/data/mock/mock_network.dart';
import 'package:beauty_salons/core/data/mock/mock_profile_repository.dart';
import 'package:beauty_salons/core/data/repository_exception.dart';
import 'package:beauty_salons/core/services/app_state_service.dart';
import 'package:beauty_salons/core/services/profile_photo_storage.dart';
import 'package:beauty_salons/core/utils/result.dart';

class _FakePhotos implements ProfilePhotos {
  bool fail = false;
  final cleared = <PhotoOwner>[];

  @override
  Future<String> save(String sourcePath, PhotoOwner owner) async {
    if (fail) throw Exception('disk');
    return '/app/${owner.name}_photo.jpg';
  }

  @override
  Future<void> clear(PhotoOwner owner) async => cleared.add(owner);
}

/// Профиль, фото и настройки рассылок через репозитории: проверки «сервера», кэш не меняется при сбое сети,
/// геолокация (настройка устройства) на сервер не уходит.
void main() {
  late AppStateService state;
  late MockNetwork net;
  late _FakePhotos photos;
  late MockProfileRepository repo;
  late MockMasterCabinetRepository master;

  setUp(() {
    state = AppStateService()..resetSession();
    state.useLocationEnabled = true;
    net = MockNetwork();
    photos = _FakePhotos();
    repo = MockProfileRepository(network: net, state: state, photos: photos);
    master = MockMasterCabinetRepository(network: net, state: state, photos: photos);
  });

  tearDown(() {
    state.useLocationEnabled = true;
    state.resetSession();
  });

  Future<Result<dynamic, ProfileError>> save({String name = 'Новая Имя', String phone = '+998 90 111 22 33'}) =>
      repo.updateProfile(name: name, phone: phone, birthDate: '01.02.1999', gender: 'Женский');

  group('Анкета', () {
    test('пустое имя отклоняется на сервере, кэш не меняется', () async {
      final before = state.clientName;
      final r = await save(name: '   ');
      expect((r.errorOrNull as ProfileError).code, ProfileErrorCode.nameRequired);
      expect(state.clientName, before);
    });

    test('телефон не из 9 цифр отклоняется, кэш не меняется', () async {
      final before = state.clientPhone;
      final r = await save(phone: '+998 90 111 22');
      expect((r.errorOrNull as ProfileError).code, ProfileErrorCode.phoneInvalid);
      expect(state.clientPhone, before);
    });

    test('верная анкета сохраняется, телефон приводится к виду +998 xx xxx xx xx', () async {
      final r = await save(name: '  Мира Тест ', phone: '998901112233');
      expect(r.isSuccess, isTrue);
      expect(state.clientName, 'Мира Тест');
      expect(state.clientPhone, '+998 90 111 22 33');
      expect((await repo.me()).name, 'Мира Тест');
    });

    test('сбой сети: исключение, кэш не меняется, повтор проходит', () async {
      final before = state.clientProfile;
      net.failNext();
      await expectLater(save(), throwsA(isA<RepositoryException>()));
      expect(state.clientProfile, before);
      expect((await save()).isSuccess, isTrue);
      expect(state.clientName, 'Новая Имя');
    });
  });

  group('Рассылки и геолокация', () {
    test('настройки рассылок сохраняются; незаданная не меняется', () async {
      state.updateSettings(promo: true, news: true);
      final p = await repo.updateNotificationSettings(promo: false);
      expect(p.promoNotifications, isFalse);
      expect(p.newsNotifications, isTrue);
      expect(state.promoNotificationsEnabled, isFalse);
      expect((await repo.me()).promoNotifications, isFalse);
    });

    test('сбой сети: рассылки не меняются', () async {
      state.updateSettings(promo: true);
      net.failNext();
      await expectLater(repo.updateNotificationSettings(promo: false), throwsA(isA<RepositoryException>()));
      expect(state.promoNotificationsEnabled, isTrue);
    });

    test('геолокация на сервер не уходит: профиль от неё не зависит, смена рассылок её не трогает, выход не сбрасывает', () async {
      final before = await repo.me();
      state.useLocationEnabled = false;
      expect(await repo.me(), before);

      await repo.updateNotificationSettings(promo: false, news: false);
      expect(state.useLocationEnabled, isFalse);

      state.resetSession();
      expect(state.useLocationEnabled, isFalse, reason: 'настройка устройства переживает выход из аккаунта');
    });
  });

  group('Фото', () {
    test('загрузка фото клиента обновляет кэш; сбой хранилища — отказ без изменений', () async {
      final before = state.clientAvatar;
      photos.fail = true;
      final bad = await repo.uploadAvatar('/tmp/a.jpg');
      expect((bad.errorOrNull as ProfileError).code, ProfileErrorCode.photoUnavailable);
      expect(state.clientAvatar, before);

      photos.fail = false;
      expect((await repo.uploadAvatar('/tmp/a.jpg')).isSuccess, isTrue);
      expect(state.clientAvatar, '/app/client_photo.jpg');
    });

    test('сбой сети при загрузке: фото не меняется', () async {
      final before = state.clientAvatar;
      net.failNext();
      await expectLater(repo.uploadAvatar('/tmp/a.jpg'), throwsA(isA<RepositoryException>()));
      expect(state.clientAvatar, before);
    });

    test('удаление возвращает стандартный аватар и чистит хранилище', () async {
      await repo.uploadAvatar('/tmp/a.jpg');
      final p = await repo.removeAvatar();
      expect(p.avatar, state.clientAvatar);
      expect(state.clientAvatar, isNot('/app/client_photo.jpg'));
      expect(photos.cleared, [PhotoOwner.client]);
    });

    test('фото мастера: загрузка и удаление идут через кабинет мастера', () async {
      final r = await master.updateAvatar('/tmp/m.jpg');
      expect(r.valueOrNull, '/app/master_photo.jpg');
      expect(state.masterAvatar, '/app/master_photo.jpg');

      net.failNext();
      await expectLater(master.removeAvatar(), throwsA(isA<RepositoryException>()));
      expect(state.masterAvatar, '/app/master_photo.jpg');

      await master.removeAvatar();
      expect(state.masterAvatar, isNot('/app/master_photo.jpg'));
      expect(photos.cleared, [PhotoOwner.master]);
    });
  });
}
