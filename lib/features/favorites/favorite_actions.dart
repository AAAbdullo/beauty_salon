import 'package:flutter/material.dart' hide Text;
import '../../core/data/app_scope.dart';
import '../../core/l10n/app_text.dart';
import '../../core/services/favorites_controller.dart';
import '../../core/theme/app_theme.dart';

/// Избранное для экранов: меняет через `FavoritesController` (сразу, с откатом) и при сбое показывает сообщение.
/// Контроллер и `ScaffoldMessenger` берутся заранее: после нажатия карточка может исчезнуть из списка,
/// а кнопка «Отменить» в сообщении сработает уже без неё.
class FavoriteActions {
  FavoriteActions._(this._controller, this._messenger);

  final FavoritesController _controller;
  final ScaffoldMessengerState _messenger;

  static FavoriteActions of(BuildContext context) =>
      FavoriteActions._(AppScope.read(context).favoritesController, ScaffoldMessenger.of(context));

  Future<void> toggleSalon(String id) => _report(_controller.toggleSalon(id));

  Future<void> toggleMaster(String id) => _report(_controller.toggleMaster(id));

  Future<void> _report(Future<bool> request) async {
    if (await request) return;
    _messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          backgroundColor: AppColors.snackBackground,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          content: const Text('Не удалось обновить избранное'),
          duration: const Duration(seconds: 3),
        ),
      );
  }
}
