import 'dart:async';
import 'package:flutter/material.dart' hide Text;
import '../../../core/l10n/app_text.dart';
import '../../../core/data/app_scope.dart';
import '../../../core/data/repositories/master_cabinet_repository.dart';
import '../../../core/data/repository_exception.dart';
import '../../../core/services/masters_repository.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/avatars/avatar_image.dart';
import '../../../core/utils/formatters.dart';
import '../../profile_settings/profile_sheets.dart';

/// Вкладка «Профиль» кабинета мастера (ТЗ, раздел 6 «Usta»):
/// данные мастера, показатели месяца, быстрые переходы, настройки и выход.
class MasterAccountScreen extends StatefulWidget {
  final VoidCallback onOpenSchedule;
  final VoidCallback onOpenEarnings;
  final VoidCallback onOpenScanner;
  final VoidCallback onOpenReviews;
  final VoidCallback onOpenPortfolio;
  final VoidCallback onOpenSettings;
  final VoidCallback onLogout;

  const MasterAccountScreen({
    super.key,
    required this.onOpenSchedule,
    required this.onOpenEarnings,
    required this.onOpenScanner,
    required this.onOpenReviews,
    required this.onOpenPortfolio,
    required this.onOpenSettings,
    required this.onLogout,
  });

  @override
  State<MasterAccountScreen> createState() => _MasterAccountScreenState();
}

class _MasterAccountScreenState extends State<MasterAccountScreen> {
  // Профиль мастера (специализация, рейтинг) приходит из каталога; пока он грузится — нейтральные подписи
  MasterProfileModel? _profileData;

  // Показатели месяца: пока грузятся или при сбое — прочерк
  MasterAccountStats? _stats;
  late final _appState = AppScope.read(context).appState;

  @override
  void initState() {
    super.initState();
    _appState.bookingChanges.addListener(_loadStats);
    unawaited(_loadProfile());
    unawaited(_loadStats());
  }

  @override
  void dispose() {
    _appState.bookingChanges.removeListener(_loadStats);
    super.dispose();
  }

  int _statsLoadId = 0; // ответ на устаревший запрос игнорируется

  Future<void> _loadStats() async {
    final id = ++_statsLoadId;
    try {
      final stats = await AppScope.read(context).masterCabinet.accountStats();
      if (mounted && id == _statsLoadId) setState(() => _stats = stats);
    } on RepositoryException {
      // Остаёмся с прочерками; данные подтянутся при следующем изменении записей
    }
  }

  Future<void> _loadProfile() async {
    try {
      final profile = await AppScope.read(context).catalog.getMaster(AppScope.read(context).appState.masterId);
      if (mounted) setState(() => _profileData = profile);
    } on RepositoryException {
      // Остаёмся с подписями по умолчанию
    }
  }

  @override
  Widget build(BuildContext context) {
    final appState = AppScope.read(context).appState;
    final stats = _stats;
    final profile = _profileData;

    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        final workingDays = stats?.workingDays;
        return Scaffold(
          backgroundColor: AppColors.canvas,
          body: DefaultTextStyle.merge(
            style: TextStyle(height: 1.2, color: AppColors.ink),
            child: SafeArea(
              bottom: false,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 24),
                children: [
                  const SizedBox(
                    height: 48,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text('Профиль мастера', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      // Нажатие на фото — смена фото профиля (галерея, камера, удаление)
                      GestureDetector(
                        onTap: () => ProfileSheets.changePhoto(context, master: true),
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            // Фото в розово-сиреневом кольце, как в профиле Aphra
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
                                    image: avatarProvider(appState.masterAvatar),
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, _, _) =>
                                        const Icon(Icons.person, size: 44, color: AppColors.primary),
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
                              appState.masterName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 22, height: 1.1, fontWeight: FontWeight.w800),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              profile?.specialty ?? 'Мастер салона',
                              style: TextStyle(fontSize: 13.5, color: AppColors.muted),
                            ),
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
                                  Icon(Icons.storefront_outlined, size: 15, color: AppColors.primaryText),
                                  const SizedBox(width: 5),
                                  Flexible(
                                    child: Text(
                                      appState.masterSalon,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.primaryText,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      _stat('${profile?.rating ?? '—'}', 'Рейтинг', Icons.star_border_rounded),
                      const SizedBox(width: 8),
                      _stat('${stats?.visitsThisMonth ?? '—'}', 'Визитов за месяц', Icons.check_circle_outline),
                      const SizedBox(width: 8),
                      _stat('${workingDays ?? '—'}', 'Рабочих дней', Icons.event_available_outlined),
                    ],
                  ),
                  const SizedBox(height: 18),
                  // Доход за месяц — карточка с розовым градиентом, как карточка тарифа в Aphra
                  Material(
                    borderRadius: BorderRadius.circular(22),
                    clipBehavior: Clip.antiAlias,
                    child: Ink(
                      decoration: BoxDecoration(gradient: AppGradients.promo),
                      child: InkWell(
                        onTap: widget.onOpenEarnings,
                        child: Padding(
                          padding: const EdgeInsets.all(18),
                          child: Row(
                            children: [
                              Container(
                                width: 46,
                                height: 46,
                                decoration: BoxDecoration(color: AppColors.surface, shape: BoxShape.circle),
                                child: const Icon(Icons.account_balance_wallet_outlined, color: AppColors.primary),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text('Доход за месяц', style: TextStyle(fontSize: 13)),
                                    FittedBox(
                                      fit: BoxFit.scaleDown,
                                      alignment: Alignment.centerLeft,
                                      child: Text(
                                        stats == null ? '—' : Formatters.formatSum(stats.revenueThisMonth),
                                        style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
                                      ),
                                    ),
                                    Text(
                                      'Комиссия салона ${appState.salonCommissionPercent.toStringAsFixed(0)}%',
                                      style: TextStyle(fontSize: 12, color: AppColors.muted),
                                    ),
                                  ],
                                ),
                              ),
                              Icon(Icons.chevron_right_rounded, color: AppColors.muted),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  // Пункты — белая группа строк, как в настройках Aphra
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(24)),
                    child: Column(
                      children: [
                        _tile(Icons.access_time_rounded, 'Рабочий график', widget.onOpenSchedule),
                        _tile(Icons.photo_library_outlined, 'Мои работы', widget.onOpenPortfolio),
                        _tile(Icons.qr_code_scanner_rounded, 'Сканер визитов', widget.onOpenScanner),
                        _tile(Icons.bar_chart_outlined, 'Доход и выплаты', widget.onOpenEarnings),
                        _tile(Icons.star_outline_rounded, 'Отзывы', widget.onOpenReviews),
                        _tile(Icons.help_outline_rounded, 'Поддержка', () => ProfileSheets.support(context)),
                        _tile(Icons.settings_outlined, 'Настройки', widget.onOpenSettings, last: true),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  SizedBox(
                    height: 58,
                    child: OutlinedButton.icon(
                      onPressed: () => ProfileSheets.confirmLogout(context, widget.onLogout),
                      icon: const Icon(Icons.logout_rounded),
                      label: const Text('Выйти из аккаунта'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.isDark ? AppColors.primaryText : const Color(0xFFFF2D85),
                        backgroundColor: AppColors.isDark ? AppColors.primaryTint : const Color(0xFFFFEDF5),
                        side: BorderSide.none,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  /// Плитка показателя на розовом фоне (как статистика в профиле Aphra)
  Widget _stat(String value, String label, IconData icon) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
        decoration: BoxDecoration(
          color: AppColors.isDark ? AppColors.primaryTint : const Color(0xFFFFF3F9),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          children: [
            Icon(icon, size: 24, color: AppColors.primaryBright),
            const SizedBox(height: 6),
            Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 2),
            Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, color: AppColors.muted),
            ),
          ],
        ),
      ),
    );
  }

  /// Строка-переход высотой 58 с разделителем (кроме последней)
  Widget _tile(IconData icon, String title, VoidCallback onTap, {bool last = false}) {
    return Column(
      children: [
        InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 58),
            child: Row(
              children: [
                Icon(icon, size: 24, color: AppColors.ink),
                const SizedBox(width: 16),
                Expanded(child: Text(title, style: const TextStyle(fontSize: 15))),
                Icon(Icons.chevron_right_rounded, color: AppColors.muted),
              ],
            ),
          ),
        ),
        if (!last) Divider(height: 1, indent: 40, color: AppColors.isDark ? AppColors.line : const Color(0xFFEDE8EB)),
      ],
    );
  }
}
