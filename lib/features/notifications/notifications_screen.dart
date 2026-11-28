import '../../core/data/app_scope.dart';
import 'package:flutter/material.dart' hide Text;
import '../../core/l10n/app_text.dart';
import '../../core/services/app_state_service.dart';
import '../../core/services/notifications_controller.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';

/// Экран «Уведомления»: напоминания о визитах, баланс кредитов, акции, просьбы об отзыве.
/// Тап по уведомлению помечает его прочитанным и ведёт в связанный раздел.
class NotificationsScreen extends StatelessWidget {
  final VoidCallback onBack;
  final ValueChanged<AppNotification> onNotificationTap;

  const NotificationsScreen({super.key, required this.onBack, required this.onNotificationTap});

  @override
  Widget build(BuildContext context) {
    final appState = AppScope.read(context).appState;

    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        final items = appState.notifications;
        final unread = appState.unreadNotificationsCount;

        return Scaffold(
          backgroundColor: AppColors.canvas,
          body: Stack(
            children: [
              // Фон и лилия в углу, как в Aphra (в тёмной теме — без лилии)
              if (!AppColors.isDark) ...[
                const Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0xFFFFFAFC), Color(0xFFFFF5F9)],
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: 16,
                  right: -76,
                  width: 260,
                  height: 250,
                  child: IgnorePointer(
                    child: Opacity(
                      opacity: .62,
                      child: Image.asset(
                        'assets/images/notifications/pink_lily.png',
                        fit: BoxFit.contain,
                        excludeFromSemantics: true,
                        errorBuilder: (_, _, _) => const SizedBox.shrink(),
                      ),
                    ),
                  ),
                ),
              ],
              SafeArea(
                bottom: false,
                child: Column(
                  children: [
                    _buildHeader(context, unread),
                    Expanded(
                      child: items.isEmpty
                          ? _buildEmpty()
                          : ListView.separated(
                              padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
                              itemCount: items.length,
                              separatorBuilder: (_, _) => const SizedBox(height: 12),
                              itemBuilder: (context, index) => _buildCard(context, items[index]),
                            ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  /// Шапка: «назад» слева, заголовок по центру, «Прочитать все» справа (если есть непрочитанные)
  Widget _buildHeader(BuildContext context, int unread) {
    return SizedBox(
      height: 52,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: IconButton(
              tooltip: MaterialLocalizations.of(context).backButtonTooltip,
              onPressed: onBack,
              icon: Icon(Icons.chevron_left_rounded, size: 34, color: AppColors.ink),
            ),
          ),
          // Не наезжает на «Прочитать все»: при нехватке места слегка уменьшается
          Padding(
            padding: EdgeInsets.symmetric(horizontal: unread > 0 ? 120 : 56),
            child: const FittedBox(
              fit: BoxFit.scaleDown,
              child: Text('Уведомления', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            ),
          ),
          if (unread > 0)
            Align(
              alignment: Alignment.centerRight,
              child: Padding(
                padding: const EdgeInsets.only(right: 4),
                child: TextButton(
                  onPressed: () => _mark(context, (c) => c.markAllRead()),
                  child: Text(
                    'Прочитать все',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.primaryText),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// Карточка уведомления: непрочитанное — на розовом фоне
  Widget _buildCard(BuildContext context, AppNotification n) {
    final unreadBg = AppColors.isDark ? AppColors.primaryTint : const Color(0xFFFCE8F2);
    return Material(
      color: n.isRead ? AppColors.surface : unreadBg,
      borderRadius: BorderRadius.circular(24),
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: () {
          _mark(context, (c) => c.markRead(n.id));
          onNotificationTap(n);
        },
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 10, 14),
          child: Row(
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  // В тёмной теме плитка контрастна карточке: розовая на прочитанных, тёмная на непрочитанных
                  color: AppColors.isDark
                      ? (n.isRead ? AppColors.primaryTint : AppColors.surface)
                      : const Color(0xFFF8E1ED),
                  borderRadius: BorderRadius.circular(19),
                ),
                child: Icon(_iconFor(n.type), color: AppColors.primaryText, size: 28),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            n.title,
                            style: TextStyle(
                              fontSize: 15.5,
                              height: 1.18,
                              fontWeight: n.isRead ? FontWeight.w700 : FontWeight.w800,
                              color: AppColors.ink,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          Formatters.notificationAge(n.createdAt),
                          style: TextStyle(fontSize: 12, color: AppColors.muted),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Text(n.body, style: TextStyle(fontSize: 14, color: AppColors.muted, height: 1.3)),
                  ],
                ),
              ),
              const SizedBox(width: 4),
              Icon(Icons.chevron_right_rounded, color: AppColors.muted, size: 25),
            ],
          ),
        ),
      ),
    );
  }

  /// Пусто: колокольчик из Aphra и подпись
  Widget _buildEmpty() {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 0, 22, 60),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Image.asset(
              'assets/images/notifications/empty_bell.png',
              width: 236,
              height: 236,
              fit: BoxFit.contain,
              excludeFromSemantics: true,
              errorBuilder: (_, _, _) => Icon(Icons.notifications_none_rounded, size: 72, color: AppColors.primary),
            ),
            const SizedBox(height: 16),
            const Text(
              'Пока нет уведомлений',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
            ),
          ],
        ),
      ),
    );
  }

  /// Отметка «прочитано» сразу; если сервер не принял — отметка снимается, и показываем сообщение
  static Future<void> _mark(BuildContext context, Future<bool> Function(NotificationsController) action) async {
    final messenger = ScaffoldMessenger.of(context);
    final ok = await action(AppScope.read(context).notificationsController);
    if (ok) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          backgroundColor: AppColors.snackBackground,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          content: const Text('Не удалось отметить прочитанным'),
          duration: const Duration(seconds: 3),
        ),
      );
  }

  static IconData _iconFor(AppNotificationType type) {
    switch (type) {
      case AppNotificationType.reminder:
        return Icons.event_available_outlined;
      case AppNotificationType.credits:
        return Icons.account_balance_wallet_outlined;
      case AppNotificationType.promo:
        return Icons.local_offer_outlined;
      case AppNotificationType.review:
        return Icons.star_border_rounded;
    }
  }
}
