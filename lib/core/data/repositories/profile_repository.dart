import '../../models/client_profile.dart';
import '../../utils/result.dart';

/// Профиль клиента и его настройки. Экраны меняют данные только через этот репозиторий;
/// `AppStateService` остаётся кэшем: после успешного ответа репозиторий обновляет его.
/// Геолокация («Показывать салоны рядом») — настройка устройства и на сервер не уходит.
/// [BACKEND NOTE]:
///   GET    /api/v1/me
///   PATCH  /api/v1/me              — { name, phone, birthDate, gender } (смена телефона — с подтверждением по SMS)
///   POST   /api/v1/me/avatar       — multipart: файл
///   DELETE /api/v1/me/avatar
abstract interface class ProfileRepository {
  Future<ClientProfile> me();

  /// Сервер проверяет имя (не пустое) и телефон (9 цифр после +998)
  Future<Result<ClientProfile, ProfileError>> updateProfile({
    required String name,
    required String phone,
    required String birthDate,
    required String gender,
  });

  /// Рассылки: `null` — не менять
  /// [BACKEND NOTE]: адрес уточнить
  Future<ClientProfile> updateNotificationSettings({bool? promo, bool? news});

  Future<Result<ClientProfile, ProfileError>> uploadAvatar(String localPath);

  Future<ClientProfile> removeAvatar();
}
