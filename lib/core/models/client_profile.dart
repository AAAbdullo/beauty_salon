import 'package:flutter/foundation.dart';

/// Профиль клиента, как его отдаёт сервер (GET /me). Геолокация сюда не входит: это настройка устройства.
@immutable
class ClientProfile {
  final String id;
  final String name;

  /// «+998 90 123 45 67»
  final String phone;

  /// «14.05.1998»
  final String birthDate;
  final String gender;

  /// Ресурс приложения (`assets/...`) или путь к файлу фото
  final String avatar;
  final bool promoNotifications;
  final bool newsNotifications;

  const ClientProfile({
    required this.id,
    required this.name,
    required this.phone,
    required this.birthDate,
    required this.gender,
    required this.avatar,
    required this.promoNotifications,
    required this.newsNotifications,
  });

  @override
  bool operator ==(Object other) =>
      other is ClientProfile &&
      other.id == id &&
      other.name == name &&
      other.phone == phone &&
      other.birthDate == birthDate &&
      other.gender == gender &&
      other.avatar == avatar &&
      other.promoNotifications == promoNotifications &&
      other.newsNotifications == newsNotifications;

  @override
  int get hashCode =>
      Object.hash(id, name, phone, birthDate, gender, avatar, promoNotifications, newsNotifications);
}

enum ProfileErrorCode { nameRequired, phoneInvalid, photoUnavailable }

/// Отказ сервера по профилю: код для логики, текст для показа
class ProfileError {
  final ProfileErrorCode code;
  final String message;

  const ProfileError(this.code, this.message);

  @override
  String toString() => 'ProfileError($code, $message)';
}
