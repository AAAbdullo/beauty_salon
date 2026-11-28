import 'dart:async';
import 'package:flutter/material.dart' hide Text;
import '../../core/l10n/app_text.dart';
import '../../core/data/app_dependencies.dart';
import '../../core/data/app_scope.dart';
import '../../core/data/repository_exception.dart';
import '../../core/services/masters_repository.dart';
import '../../core/services/salons_repository.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/states/async_screen.dart';
import 'favorite_actions.dart';
import '../../core/l10n/app_locale.dart';

/// Экран «Избранное» (ТЗ M-15: Избранные салоны и мастера)
class FavoritesScreen extends StatefulWidget {
  final VoidCallback onBack;
  final ValueChanged<String> onSalonTap;
  final ValueChanged<String> onMasterTap;
  final ValueChanged<String> onBookSalon;

  const FavoritesScreen({
    super.key,
    required this.onBack,
    required this.onSalonTap,
    required this.onMasterTap,
    required this.onBookSalon,
  });

  @override
  State<FavoritesScreen> createState() => _FavoritesScreenState();
}

class _FavoritesScreenState extends State<FavoritesScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  late final _appState = AppScope.read(context).appState;
  late final AppDependencies _deps;

  // Избранное хранится как id; сами салоны и мастера приходят из каталога
  List<SalonModel> _allSalons = const [];
  List<MasterProfileModel> _allMasters = const [];
  bool _loading = true;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _deps = AppScope.read(context);
    _tabController = TabController(length: 2, vsync: this);
    _appState.addListener(_onStateChanged);
    _appState.reviewChanges.addListener(_refreshRatings);
    unawaited(_load());
    unawaited(_deps.favoritesController.refresh().catchError((_) {})); // тихо: ошибка сети не мешает экрану
  }

  /// Отзыв оставили или изменили: рейтинги перечитываются без индикатора загрузки
  Future<void> _refreshRatings() async {
    try {
      final results = await Future.wait([_deps.catalog.getSalons(), _deps.catalog.getMasters()]);
      if (!mounted) return;
      setState(() {
        _allSalons = results[0] as List<SalonModel>;
        _allMasters = results[1] as List<MasterProfileModel>;
      });
    } on RepositoryException {
      // Остаются прежние числа
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([_deps.catalog.getSalons(), _deps.catalog.getMasters()]);
      if (!mounted) return;
      setState(() {
        _allSalons = results[0] as List<SalonModel>;
        _allMasters = results[1] as List<MasterProfileModel>;
        _loading = false;
      });
    } on RepositoryException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e;
      });
    }
  }

  void _onStateChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _appState.removeListener(_onStateChanged);
    _appState.reviewChanges.removeListener(_refreshRatings);
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Получаем избранные салоны и мастера
    final favoriteSalons = _allSalons.where((s) => _appState.isSalonFavorite(s.id)).toList();
    final favoriteMasters = _allMasters.where((m) => _appState.isMasterFavorite(m.id)).toList();

    return Scaffold(
      backgroundColor: AppColors.canvas,
      body: DefaultTextStyle.merge(
        style: TextStyle(height: 1.2, color: AppColors.ink),
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              _buildTop(salonsCount: favoriteSalons.length, mastersCount: favoriteMasters.length),
              const SizedBox(height: 12),
              Expanded(
                child: _loading || _error != null
                    ? AsyncSection(
                        isLoading: _loading,
                        error: _error,
                        onRetry: () => unawaited(_load()),
                        minHeight: 240,
                        child: const SizedBox.shrink(),
                      )
                    : TabBarView(
                        controller: _tabController,
                        children: [_buildSalonsList(favoriteSalons), _buildMastersList(favoriteMasters)],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Шапка Aphra: круглая «назад», заголовок, сердечки справа (в светлой теме) и вкладки-плитки
  Widget _buildTop({required int salonsCount, required int mastersCount}) {
    return Stack(
      children: [
        if (!AppColors.isDark)
          Positioned(
            top: 25.5,
            right: 0,
            child: Image.asset(
              'assets/images/favorites/hearts.png',
              width: 134,
              excludeFromSemantics: true,
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            ),
          ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
              child: Material(
                color: AppColors.surface,
                shape: const CircleBorder(),
                elevation: 1.5,
                shadowColor: const Color(0x339A1F55),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: widget.onBack,
                  child: SizedBox.square(
                    dimension: 40,
                    child: Icon(Icons.arrow_back_rounded, color: AppColors.ink, size: 21),
                  ),
                ),
              ),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(21, 10, 130, 0),
              child: Text('Избранное', style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800, letterSpacing: -.2)),
            ),
            const SizedBox(height: 14),
            AnimatedBuilder(
              animation: _tabController,
              builder: (context, _) => Container(
                margin: const EdgeInsets.symmetric(horizontal: 9),
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: AppColors.surface.withValues(alpha: AppColors.isDark ? 1 : .72),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.isDark ? AppColors.line : Colors.white),
                  boxShadow: const [BoxShadow(color: Color(0x0D9A1F55), blurRadius: 16, offset: Offset(0, 4))],
                ),
                child: Row(
                  children: [
                    Expanded(child: _buildTabTile(0, Icons.storefront_outlined, 'Салоны', salonsCount)),
                    const SizedBox(width: 8),
                    Expanded(child: _buildTabTile(1, Icons.person_outline_rounded, 'Мастера', mastersCount)),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  /// Вкладка-плитка: значок и подпись; выбранная — с розовым градиентом; число — в белом кружке
  Widget _buildTabTile(int index, IconData icon, String label, int count) {
    final selected = _tabController.index == index;
    final color = selected ? Colors.white : AppColors.primaryText;
    return Semantics(
      selected: selected,
      button: true,
      child: Container(
        height: 50,
        decoration: BoxDecoration(
          color: selected ? null : AppColors.primaryTint,
          gradient: selected
              ? const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFFDC3A9F), Color(0xFFC0177F)],
                )
              : null,
          borderRadius: BorderRadius.circular(12),
          boxShadow: selected
              ? const [BoxShadow(color: Color(0x40CC1F8D), blurRadius: 10, offset: Offset(0, 4))]
              : null,
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => _tabController.animateTo(index),
            child: Stack(
              children: [
                Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(icon, color: color, size: 19),
                      const SizedBox(height: 4),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          label,
                          style: TextStyle(
                            color: selected ? Colors.white : AppColors.ink,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (count > 0)
                  Positioned(
                    top: 4,
                    right: 6,
                    child: Container(
                      constraints: const BoxConstraints(minWidth: 17),
                      height: 17,
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(9)),
                      child: Text(
                        '$count',
                        style: const TextStyle(color: AppColors.primary, fontSize: 9.5, fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Карточки по две в ряд, как в Aphra
  Widget _buildGrid(List<Widget> cards) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(9.5, 4, 9.5, 24),
      children: [
        for (var start = 0; start < cards.length; start += 2) ...[
          if (start > 0) const SizedBox(height: 11),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: cards[start]),
              const SizedBox(width: 10.5),
              Expanded(child: start + 1 < cards.length ? cards[start + 1] : const SizedBox()),
            ],
          ),
        ],
      ],
    );
  }

  /// Карточка избранного: фото с сердечком «убрать», название, подзаголовок, рейтинг, сумма и действие
  Widget _buildCard({
    required Widget image,
    required String title,
    required String subtitle,
    required double rating,
    required String ratingNote,
    required String amount,
    required IconData actionIcon,
    required String actionLabel,
    required VoidCallback onOpen,
    required VoidCallback onRemove,
    required VoidCallback onAction,
  }) {
    final hint = TextStyle(color: AppColors.muted, fontSize: 10.5);
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(11),
        boxShadow: AppColors.isDark
            ? null
            : const [BoxShadow(color: Color(0x129A1F55), blurRadius: 12, offset: Offset(0, 3))],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(11),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onOpen,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AspectRatio(
                aspectRatio: 374 / 203,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ColoredBox(color: AppColors.primaryTint, child: image),
                    Positioned(
                      top: 4.5,
                      right: 6.5,
                      child: Material(
                        color: Colors.white,
                        shape: const CircleBorder(),
                        elevation: 1,
                        shadowColor: const Color(0x33000000),
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: onRemove,
                          child: const SizedBox.square(
                            dimension: 28,
                            child: Icon(Icons.favorite, color: AppColors.primary, size: 16),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(9.5, 8, 9.5, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 2),
                    Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: hint),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        const Icon(Icons.star_rounded, color: AppColors.primaryBright, size: 14),
                        const SizedBox(width: 2),
                        Text('$rating', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                        Expanded(
                          child: Text(' $ratingNote', maxLines: 1, overflow: TextOverflow.ellipsis, style: hint),
                        ),
                      ],
                    ),
                    const SizedBox(height: 7),
                    Row(
                      children: [
                        Expanded(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(amount, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Material(
                          color: AppColors.isDark ? AppColors.primaryTint : const Color(0xFFF9E3F1),
                          borderRadius: BorderRadius.circular(12),
                          child: InkWell(
                            onTap: onAction,
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              height: 26,
                              padding: const EdgeInsets.symmetric(horizontal: 9),
                              constraints: const BoxConstraints(maxWidth: 104),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(actionIcon, color: AppColors.primaryText, size: 13),
                                  const SizedBox(width: 4),
                                  Flexible(
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        actionLabel,
                                        style: TextStyle(
                                          color: AppColors.primaryText,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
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

  Widget _buildSalonsList(List<SalonModel> salons) {
    if (salons.isEmpty) {
      return _buildEmptyState(
        icon: Icons.storefront_outlined,
        title: 'Нет избранных салонов',
        subtitle: 'Нажимайте на сердечко на странице салона, чтобы добавить его сюда.',
      );
    }
    return _buildGrid([
      for (final s in salons)
        _buildCard(
          image: Image.asset(
            s.imageAsset,
            fit: BoxFit.cover,
            cacheWidth: 500,
            errorBuilder: (_, _, _) => const Center(child: Icon(Icons.storefront_rounded, color: AppColors.primary)),
          ),
          title: s.name,
          subtitle: '${s.district} · ${s.address}',
          rating: s.rating,
          ratingNote: '(${s.reviewsCount})',
          amount: s.minPriceLabel,
          actionIcon: Icons.calendar_today_outlined,
          actionLabel: 'Записаться',
          onOpen: () => widget.onSalonTap(s.id),
          onAction: () => widget.onBookSalon(s.id),
          onRemove: () {
            final favorites = FavoriteActions.of(context);
            favorites.toggleSalon(s.id);
            _showUndo('«${s.name}» удален из избранного', () => favorites.toggleSalon(s.id));
          },
        ),
    ]);
  }

  Widget _buildMastersList(List<MasterProfileModel> masters) {
    if (masters.isEmpty) {
      return _buildEmptyState(
        icon: Icons.person_outline,
        title: 'Нет избранных мастеров',
        subtitle: 'Добавляйте лучших мастеров в избранное, чтобы быстро записываться к ним.',
      );
    }
    return _buildGrid([
      for (final m in masters)
        _buildCard(
          // Круглый портрет на мягком розовом фоне: фото мастера слишком мелкое, чтобы заполнить карточку
          image: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: AppColors.isDark
                    ? AppGradients.promo.colors
                    : const [Color(0xFFFCEFF7), Color(0xFFF5D9EA)],
              ),
            ),
            child: Center(
              child: Container(
                width: 74,
                height: 74,
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(color: AppColors.surface, shape: BoxShape.circle),
                child: ClipOval(
                  child: Image.asset(
                    m.avatarAsset,
                    fit: BoxFit.cover,
                    cacheWidth: 200,
                    errorBuilder: (_, _, _) => const Icon(Icons.person, size: 30, color: AppColors.primary),
                  ),
                ),
              ),
            ),
          ),
          title: m.name,
          subtitle: m.specialty,
          rating: m.rating,
          ratingNote: '· ${m.salonName}',
          amount: 'Стаж ${Formatters.years(m.experienceYears)}',
          actionIcon: Icons.person_outline_rounded,
          actionLabel: 'Профиль',
          onOpen: () => widget.onMasterTap(m.id),
          onAction: () => widget.onMasterTap(m.id),
          onRemove: () {
            final favorites = FavoriteActions.of(context);
            favorites.toggleMaster(m.id);
            _showUndo('Удалено из избранного: ${m.name}', () => favorites.toggleMaster(m.id));
          },
        ),
    ]);
  }

  /// Уведомление об удалении с кнопкой «Отменить»
  void _showUndo(String message, VoidCallback undo) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: AppColors.snackBackground,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        content: Text(message),
        action: SnackBarAction(label: tr('Отменить'), textColor: AppColors.primaryBright, onPressed: undo),
      ),
    );
  }

  Widget _buildEmptyState({required IconData icon, required String title, required String subtitle}) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(32, 48, 32, 24),
      children: [
        Center(
          child: Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(color: AppColors.primaryTint, shape: BoxShape.circle),
            child: Icon(icon, color: AppColors.primary, size: 32),
          ),
        ),
        const SizedBox(height: 16),
        Text(
          title,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        Text(subtitle, textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted, fontSize: 13)),
        const SizedBox(height: 18),
        Center(
          child: FilledButton(
            onPressed: widget.onBack,
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 42),
              padding: const EdgeInsets.symmetric(horizontal: 22),
              textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
            ),
            child: const Text('В каталог'),
          ),
        ),
      ],
    );
  }
}
