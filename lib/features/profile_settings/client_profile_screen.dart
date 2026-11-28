import '../../core/data/app_scope.dart';
import 'package:flutter/material.dart' hide Text;
import '../../core/l10n/app_text.dart';
import '../../core/services/app_state_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/avatars/avatar_image.dart';
import '../../core/widgets/badges/app_status_badge.dart';
import 'profile_sheets.dart';
import '../../core/l10n/app_locale.dart';

/// Профиль клиента: данные, статистика, абонемент, быстрые действия, последние записи
class ClientProfileScreen extends StatefulWidget {
  final VoidCallback onOpenSettings;
  final VoidCallback onOpenQr;
  final VoidCallback onOpenFavorites;
  final VoidCallback onOpenNotifications;

  /// Открыть «Мои записи» на вкладке: 0 — активные, 1 — прошедшие
  final ValueChanged<int> onOpenBookings;
  final VoidCallback onOpenCredits;
  final VoidCallback onOpenMap;

  const ClientProfileScreen({
    super.key,
    required this.onOpenSettings,
    required this.onOpenQr,
    required this.onOpenFavorites,
    required this.onOpenNotifications,
    required this.onOpenBookings,
    required this.onOpenCredits,
    required this.onOpenMap,
  });

  @override
  State<ClientProfileScreen> createState() => _ClientProfileScreenState();
}

class _ClientProfileScreenState extends State<ClientProfileScreen> {
  late final _appState = AppScope.read(context).appState;

  @override
  void initState() {
    super.initState();
    _appState.addListener(_onStateChanged);
  }

  void _onStateChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _appState.removeListener(_onStateChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.canvas,
      body: DefaultTextStyle.merge(
        style: TextStyle(height: 1.2, color: AppColors.ink),
        child: SafeArea(
          bottom: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildTopBar(),
                const SizedBox(height: 14),
                _buildUserCard(),
                const SizedBox(height: 18),
                _buildStatsRow(),
                const SizedBox(height: 18),
                _buildSubscriptionCard(),
                const SizedBox(height: 12),
                _buildQuickActionsGrid(),
                const SizedBox(height: 22),
                _buildRecentBookings(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Белая круглая кнопка шапки (как в Aphra)
  Widget _circleButton({required IconData icon, required VoidCallback onTap, required String tooltip}) {
    return Tooltip(
      message: tr(tooltip),
      child: Material(
        color: AppColors.surface,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox.square(dimension: 48, child: Icon(icon, size: 25, color: AppColors.ink)),
        ),
      ),
    );
  }

  Widget _buildTopBar() {
    final unread = _appState.unreadNotificationsCount;
    return Row(
      children: [
        const Expanded(
          child: Text('Профиль', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
        ),
        Stack(
          clipBehavior: Clip.none,
          children: [
            _circleButton(
              icon: Icons.notifications_none_rounded,
              onTap: widget.onOpenNotifications,
              tooltip: 'Уведомления',
            ),
            if (unread > 0)
              Positioned(
                right: -2,
                top: -2,
                child: Container(
                  constraints: const BoxConstraints(minWidth: 20),
                  height: 20,
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: AppColors.primaryBright, borderRadius: BorderRadius.circular(10)),
                  child: Text(
                    '$unread',
                    style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(width: 10),
        _circleButton(icon: Icons.qr_code_2_rounded, onTap: widget.onOpenQr, tooltip: 'QR визита'),
      ],
    );
  }

  Widget _buildUserCard() {
    return Row(
      children: [
        GestureDetector(
          onTap: () => ProfileSheets.changePhoto(context),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              // Фото в розово-сиреневом кольце, как в Aphra
              Container(
                width: 88,
                height: 88,
                padding: const EdgeInsets.all(3),
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(colors: [AppColors.primaryBright, Color(0xFFB74EF0)]),
                ),
                child: Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(color: AppColors.surface, shape: BoxShape.circle),
                  child: ClipOval(
                    child: Image(
                      image: avatarProvider(_appState.clientAvatar),
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => Container(
                        color: AppColors.primaryTint,
                        child: const Icon(Icons.person, size: 45, color: AppColors.primary),
                      ),
                    ),
                  ),
                ),
              ),
              const Positioned(right: -2, bottom: 2, child: PhotoEditBadge()),
            ],
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _appState.clientName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 24, height: 1.1, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              Text(_appState.clientPhone, style: const TextStyle(fontSize: 15)),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: AppColors.isDark ? AppColors.primaryTint : const Color(0xFFFBE6F3),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.workspace_premium, color: AppColors.primaryText, size: 16),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        'Тариф ${_appState.subscriptionPlan}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: AppColors.primaryText, fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        TextButton(
          onPressed: () => ProfileSheets.editProfile(context),
          child: Row(
            children: [
              Text('Изменить', style: TextStyle(fontSize: 12.5, color: AppColors.muted)),
              Icon(Icons.chevron_right_rounded, size: 18, color: AppColors.muted),
            ],
          ),
        ),
      ],
    );
  }

  /// Четыре плитки статистики на розовом фоне (как в Aphra)
  Widget _buildStatsRow() {
    final stats = <(String, String, IconData, VoidCallback)>[
      (
        '${_appState.activeBookings.length}',
        'Предстоящих',
        Icons.calendar_month_outlined,
        () => widget.onOpenBookings(0),
      ),
      ('${_appState.completedBookings.length}', 'Визитов', Icons.check_circle_outline, () => widget.onOpenBookings(1)),
      ('${_appState.totalFavoritesCount}', 'Избранных', Icons.favorite_border_rounded, widget.onOpenFavorites),
      ('${_appState.clientCredits}', 'Кредитов', Icons.account_balance_wallet_outlined, widget.onOpenCredits),
    ];

    return Row(
      children: [
        for (var i = 0; i < stats.length; i++)
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(right: i == stats.length - 1 ? 0 : 8),
              child: Material(
                color: AppColors.isDark ? AppColors.primaryTint : const Color(0xFFFFF3F9),
                borderRadius: BorderRadius.circular(20),
                child: InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: stats[i].$4,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 4),
                    child: Column(
                      children: [
                        Icon(stats[i].$3, color: AppColors.primaryBright, size: 28),
                        const SizedBox(height: 6),
                        Text(stats[i].$1, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 2),
                        Text(
                          stats[i].$2,
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: AppColors.muted, fontSize: 11.5, fontWeight: FontWeight.w500),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  /// Карточка тарифа: розовый градиент, крупная корона-водяной знак, прогресс использованных кредитов
  Widget _buildSubscriptionCard() {
    final total = _appState.planTotalCredits;
    final used = _appState.usedPlanCredits;
    return Material(
      borderRadius: BorderRadius.circular(22),
      clipBehavior: Clip.antiAlias,
      child: Ink(
        decoration: BoxDecoration(gradient: AppGradients.promo),
        child: InkWell(
          onTap: widget.onOpenCredits,
          child: Stack(
            children: [
              Positioned(
                right: 6,
                top: 6,
                child: Icon(
                  Icons.workspace_premium_rounded,
                  size: 86,
                  color: AppColors.primaryBright.withValues(alpha: 0.26),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 46,
                          height: 46,
                          decoration: const BoxDecoration(color: Color(0xFFFFC44F), shape: BoxShape.circle),
                          child: const Icon(Icons.workspace_premium, color: Colors.white),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Ваш тариф', style: TextStyle(fontSize: 13.5)),
                              Text(
                                _appState.subscriptionPlan,
                                style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
                              ),
                              Text(
                                'Действует до ${_appState.subscriptionExpiry}',
                                style: TextStyle(fontSize: 13, color: AppColors.muted),
                              ),
                            ],
                          ),
                        ),
                        if (_appState.isFrozen)
                          AppStatusBadge(
                            text: 'Заморожен',
                            backgroundColor: AppColors.soft(const Color(0xFFE3F0FF)),
                            textColor: AppColors.onSoft(const Color(0xFF1565C0)),
                          ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: total == 0 ? 0 : used / total,
                        minHeight: 7,
                        backgroundColor: AppColors.isDark ? Colors.white24 : Colors.white,
                        valueColor: const AlwaysStoppedAnimation<Color>(AppColors.primaryBright),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Использовано $used из $total кредитов · осталось ${_appState.clientCredits}',
                      style: TextStyle(fontSize: 12.5, color: AppColors.muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Сетка пунктов 4×2: белые карточки, значок слева сверху и стрелка, подпись снизу (как в Aphra)
  Widget _buildQuickActionsGrid() {
    final actions = <(String, IconData, VoidCallback)>[
      ('Мои записи', Icons.calendar_month_outlined, () => widget.onOpenBookings(0)),
      ('Кредиты и оплата', Icons.account_balance_wallet_outlined, widget.onOpenCredits),
      ('Избранное', Icons.favorite_border_rounded, widget.onOpenFavorites),
      ('Мои отзывы', Icons.chat_bubble_outline_rounded, () => widget.onOpenBookings(1)),
      ('Салоны на карте', Icons.location_on_outlined, widget.onOpenMap),
      ('Вопросы', Icons.quiz_outlined, () => ProfileSheets.faq(context)),
      ('Поддержка', Icons.help_outline_rounded, () => ProfileSheets.support(context)),
      ('Настройки', Icons.settings_outlined, widget.onOpenSettings),
    ];

    return GridView.builder(
      shrinkWrap: true,
      padding: EdgeInsets.zero,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: actions.length,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 4,
        crossAxisSpacing: 8,
        mainAxisSpacing: 8,
        // Ячейка растёт с размером шрифта: подписи пунктов не обрезаются
        childAspectRatio: 1.05 / MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 2.0),
      ),
      itemBuilder: (context, index) {
        final item = actions[index];
        return Material(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(17),
          child: InkWell(
            borderRadius: BorderRadius.circular(17),
            onTap: item.$3,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(9, 8, 7, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Icon(item.$2, color: AppColors.primaryBright, size: 24),
                      Icon(Icons.chevron_right_rounded, color: AppColors.muted, size: 18),
                    ],
                  ),
                  const Spacer(),
                  Text(
                    item.$1,
                    maxLines: 2,
                    style: const TextStyle(fontSize: 11.5, height: 1.12, fontWeight: FontWeight.w500),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildRecentBookings() {
    final recent = [..._appState.activeBookings, ..._appState.completedBookings].take(3).toList();

    return Column(
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'Недавние записи',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800),
              ),
            ),
            TextButton(
              onPressed: () => widget.onOpenBookings(0),
              child: Text(
                'Все записи',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.primaryText),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        if (recent.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Text('Записей пока нет', style: TextStyle(color: AppColors.muted)),
          ),
        ...recent.map((b) {
          final isActive = b.status == BookingStatus.active;
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Material(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(19),
              child: InkWell(
                borderRadius: BorderRadius.circular(19),
                onTap: () => widget.onOpenBookings(isActive ? 0 : 1),
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Row(
                    children: [
                      Container(
                        width: 56,
                        height: 56,
                        decoration: BoxDecoration(color: AppColors.primaryTint, borderRadius: BorderRadius.circular(13)),
                        child: Icon(
                          isActive ? Icons.event_available_outlined : Icons.check_circle_outline,
                          color: AppColors.primary,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              b.serviceName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${b.salonName} · ${b.masterName}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 12, color: AppColors.muted),
                            ),
                            const SizedBox(height: 2),
                            Text('${b.date} · ${b.time}', style: TextStyle(fontSize: 11, color: AppColors.muted)),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                        decoration: BoxDecoration(
                          color: isActive ? AppColors.successBg : AppColors.soft(const Color(0xFFF0EEF3)),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          isActive ? 'Предстоит' : 'Завершено',
                          style: TextStyle(
                            color: isActive ? AppColors.successText : AppColors.muted,
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Icon(Icons.chevron_right_rounded, color: AppColors.muted, size: 18),
                    ],
                  ),
                ),
              ),
            ),
          );
        }),
      ],
    );
  }
}
