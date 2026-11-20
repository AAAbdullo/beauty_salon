import 'package:flutter/foundation.dart';

enum AppNotificationType { reminder, credits, promo, review }

/// Уведомление клиента. Неизменяемое: «прочитано» меняется копией ([copyWith]).
/// Подпись времени («10 мин назад») считается при показе по [createdAt] — см. `Formatters.notificationAge`.
@immutable
class AppNotification {
  final String id;
  final AppNotificationType type;
  final String title;
  final String body;
  final DateTime createdAt;

  /// Салон, на который ведёт уведомление (если есть)
  final String? salonId;
  final bool isRead;

  const AppNotification({
    required this.id,
    required this.type,
    required this.title,
    required this.body,
    required this.createdAt,
    this.salonId,
    this.isRead = false,
  });

  AppNotification copyWith({bool? isRead}) => AppNotification(
    id: id,
    type: type,
    title: title,
    body: body,
    createdAt: createdAt,
    salonId: salonId,
    isRead: isRead ?? this.isRead,
  );

  @override
  bool operator ==(Object other) =>
      other is AppNotification &&
      other.id == id &&
      other.type == type &&
      other.title == title &&
      other.body == body &&
      other.createdAt == createdAt &&
      other.salonId == salonId &&
      other.isRead == isRead;

  @override
  int get hashCode => Object.hash(id, type, title, body, createdAt, salonId, isRead);
}
