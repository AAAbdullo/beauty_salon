import 'package:flutter/material.dart' hide Text;
import '../../core/l10n/app_text.dart';
import 'package:flutter/services.dart';
import '../../core/data/app_scope.dart';
import '../../core/data/repositories/catalog_repository.dart';
import '../../core/models/master_review.dart';
import '../../core/models/portfolio_work.dart';
import '../../core/widgets/avatars/avatar_image.dart';
import '../../core/services/masters_repository.dart';
import '../../core/services/salons_repository.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/buttons/app_gradient_button.dart';
import '../../core/widgets/sheets/app_sheet.dart';
import '../../core/widgets/states/async_screen.dart';
import '../../core/widgets/states/not_found_screen.dart';
import '../reviews/review_widgets.dart';
import 'photo_viewer.dart';
import '../favorites/favorite_actions.dart';
import '../../core/l10n/app_locale.dart';

/// Запись из карточки салона: можно сразу передать мастера и/или услугу
typedef SalonBookCallback = void Function({String? masterId, MasterServiceItem? service});

/// Детальная страница салона (ТЗ M-06): галерея, удобства, вкладки Услуги / Мастера / Отзывы / О салоне
class SalonDetailScreen extends StatelessWidget {
  final String salonId;
  final VoidCallback onBack;
  final SalonBookCallback onBook;

  /// Тап по мастеру: передаётся id мастера
  final ValueChanged<String> onMasterTap;

  /// «На карте»: передаётся id салона
  final ValueChanged<String> onShowOnMap;

  const SalonDetailScreen({
    super.key,
    required this.salonId,
    required this.onBack,
    required this.onBook,
    required this.onMasterTap,
    required this.onShowOnMap,
  });

  @override
  Widget build(BuildContext context) {
    // Салон грузится из каталога: загрузка → данные / «не найдено» / ошибка с повтором
    return AsyncScreen<SalonDetails?>(
      title: 'Салон',
      onBack: onBack,
      reloadKey: salonId,
      load: () => AppScope.read(context).catalog.getSalonDetails(salonId),
      builder: (context, details) {
        if (details == null) {
          return NotFoundScreen(
            title: 'Салон',
            message: 'Салон не найден. Возможно, он больше не работает с Go\'zallik.',
            onBack: onBack,
          );
        }
        return _SalonDetailView(
          key: ValueKey(details.salon.id),
          details: details,
          onBack: onBack,
          onBook: onBook,
          onMasterTap: onMasterTap,
          onShowOnMap: onShowOnMap,
        );
      },
    );
  }
}

class _SalonDetailView extends StatefulWidget {
  final SalonDetails details;
  final VoidCallback onBack;
  final SalonBookCallback onBook;
  final ValueChanged<String> onMasterTap;
  final ValueChanged<String> onShowOnMap;

  const _SalonDetailView({
    super.key,
    required this.details,
    required this.onBack,
    required this.onBook,
    required this.onMasterTap,
    required this.onShowOnMap,
  });

  @override
  State<_SalonDetailView> createState() => _SalonDetailViewState();
}

class _SalonDetailViewState extends State<_SalonDetailView> with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  late final _appState = AppScope.read(context).appState;

  late final SalonModel _salon;
  late final List<MasterServiceItem> _services;
  late final List<MasterProfileModel> _masters;
  late final List<MasterReview> _reviews;
  late final Map<String, List<PortfolioWork>> _masterWorks;
  late final List<String> _photos;
  int _photoIndex = 0;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    final details = widget.details;
    _salon = details.salon;
    _services = details.services;
    _masters = details.masters;
    _reviews = details.reviews;
    _masterWorks = details.masterWorks;
    _photos = details.photos;
    _appState.addListener(_onStateChanged);
  }

  void _onStateChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _appState.removeListener(_onStateChanged);
    _tabController.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // Действия
  // ---------------------------------------------------------------------------

  void _toggleFavorite() {
    final wasFav = _appState.isSalonFavorite(_salon.id);
    FavoriteActions.of(context).toggleSalon(_salon.id);
    showAppSnack(
      context,
      wasFav ? 'Салон «${_salon.name}» удалён из Избранного' : 'Салон «${_salon.name}» добавлен в Избранное',
    );
  }

  void _share() {
    // [BACKEND NOTE]: ссылка-приглашение будет вести на deep link / Telegram Mini App
    final link = 'https://gozallik.uz/salon/${_salon.id}';
    Clipboard.setData(ClipboardData(text: '${_salon.name} — $link'));
    showAppSnack(context, 'Ссылка на салон скопирована');
  }

  void _showContacts() {
    showAppSheet<void>(
      context: context,
      title: 'Связаться с салоном',
      subtitle: '${_salon.name} · ${_salon.workingHours}',
      builder: (ctx) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
        children: [
          ListTile(
            leading: const Icon(Icons.phone_outlined, color: AppColors.primary),
            title: Text(_salon.phone, style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: const Text('Нажмите, чтобы скопировать номер'),
            onTap: () {
              Clipboard.setData(ClipboardData(text: _salon.phone));
              Navigator.pop(ctx);
              showAppSnack(context, 'Номер салона скопирован');
            },
          ),
          ListTile(
            leading: const Icon(Icons.location_on_outlined, color: AppColors.primary),
            title: Text(_salon.address, style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text('${_salon.district} район · ${_salon.distance}'),
            trailing: Icon(Icons.chevron_right, color: AppColors.muted),
            onTap: () {
              Navigator.pop(ctx);
              widget.onShowOnMap(_salon.id);
            },
          ),
        ],
      ),
    );
  }

  void _openPhotos(int index) => PhotoViewer.show(context, photos: _photos, initialIndex: index);

  // ---------------------------------------------------------------------------
  // UI
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.canvas,
      // Как в Aphra: межстрочный интервал карточек плотнее, чем у основного текста темы
      body: DefaultTextStyle.merge(
        style: TextStyle(height: 1.2, color: AppColors.ink),
        child: CustomScrollView(
          slivers: [
            _buildSliverAppBar(),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildHeaderInfo(),
                    const SizedBox(height: 16),
                    _buildAmenities(),
                    const SizedBox(height: 18),
                    _buildTabs(),
                    const SizedBox(height: 16),
                  ],
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              sliver: SliverToBoxAdapter(
                child: AnimatedBuilder(
                  animation: _tabController,
                  builder: (context, _) {
                    switch (_tabController.index) {
                      case 0:
                        return _buildServicesTab();
                      case 1:
                        return _buildMastersTab();
                      case 2:
                        return _buildReviewsTab();
                      default:
                        return _buildAboutTab();
                    }
                  },
                ),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: _buildBottomAction(),
    );
  }

  /// Круглая белая кнопка поверх фото (как в Aphra)
  Widget _roundButton({required Widget child, required VoidCallback onTap, required double size, String? tooltip}) {
    final button = Material(
      color: AppColors.surface,
      shape: const CircleBorder(),
      elevation: 2,
      shadowColor: const Color(0x332B1430),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox.square(dimension: size, child: Center(child: child)),
      ),
    );
    return tooltip == null ? button : Tooltip(message: tr(tooltip), child: button);
  }

  Widget _buildSliverAppBar() {
    final isFav = _appState.isSalonFavorite(_salon.id);
    return SliverAppBar(
      expandedHeight: 260,
      pinned: true,
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      automaticallyImplyLeading: false,
      leadingWidth: 62,
      leading: Center(
        child: _roundButton(
          size: 38,
          onTap: widget.onBack,
          child: Icon(Icons.arrow_back_rounded, color: AppColors.ink, size: 21),
        ),
      ),
      actions: [
        _roundButton(
          size: 34,
          onTap: _share,
          child: Icon(Icons.ios_share_rounded, color: AppColors.ink, size: 18),
        ),
        const SizedBox(width: 8),
        _roundButton(
          size: 34,
          onTap: _toggleFavorite,
          child: Icon(
            isFav ? Icons.favorite_rounded : Icons.favorite_border_rounded,
            color: AppColors.primaryText,
            size: 19,
          ),
        ),
        const SizedBox(width: 16),
      ],
      // Содержимое страницы заходит на фото листом со скруглёнными углами
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(22),
        child: Container(
          height: 22,
          decoration: BoxDecoration(
            color: AppColors.canvas,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
          ),
        ),
      ),
      flexibleSpace: FlexibleSpaceBar(
        background: Stack(
          fit: StackFit.expand,
          children: [
            PageView.builder(
              itemCount: _photos.length,
              onPageChanged: (i) => setState(() => _photoIndex = i),
              itemBuilder: (context, index) => GestureDetector(
                onTap: () => _openPhotos(index),
                child: Image.asset(
                  _photos[index],
                  fit: BoxFit.cover,
                  alignment: const Alignment(0.5, 0),
                  cacheWidth: 1200,
                  errorBuilder: (_, _, _) => Container(
                    color: AppColors.primaryTint,
                    child: const Center(child: Icon(Icons.storefront, size: 80, color: AppColors.primary)),
                  ),
                ),
              ),
            ),
            Positioned(
              right: 10,
              bottom: 34,
              child: GestureDetector(
                onTap: () => _openPhotos(_photoIndex),
                child: Container(
                  height: 22,
                  padding: const EdgeInsets.symmetric(horizontal: 9),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.photo_outlined, size: 14, color: Colors.white),
                      const SizedBox(width: 6),
                      Text(
                        '${_photoIndex + 1}/${_photos.length}',
                        style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Плашка-«таблетка» шапки салона
  Widget _pill({required Widget child, required Color color, Color? border, double height = 24, VoidCallback? onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: height,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(height / 2),
          border: border == null ? null : Border.all(color: border, width: 0.8),
        ),
        child: Center(widthFactor: 1, child: child),
      ),
    );
  }

  Widget _buildHeaderInfo() {
    final muted = TextStyle(color: AppColors.muted, fontSize: 13.5);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          _salon.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w800),
                        ),
                      ),
                      const SizedBox(width: 5),
                      Icon(Icons.verified, color: AppColors.primaryText, size: 19),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(_salon.services, maxLines: 1, overflow: TextOverflow.ellipsis, style: muted),
                  const SizedBox(height: 7),
                  GestureDetector(
                    onTap: () => _tabController.animateTo(2),
                    child: Row(
                      children: [
                        const Icon(Icons.star_rounded, color: AppColors.primaryBright, size: 18),
                        const SizedBox(width: 4),
                        Text('${_salon.rating}', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                        Flexible(
                          child: Text(
                            '  (${Formatters.reviews(_salon.reviewsCount)})',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            // Справа: кредиты клиента и часы работы; не помещаются — слегка сжимаются
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.topRight,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    const SizedBox(height: 4),
                    if (_salon.creditsAccepted)
                      _pill(
                        color: AppColors.soft(const Color(0xFFFCF4DC)),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const CustomPaint(size: Size(15, 12), painter: _CrownPainter()),
                            const SizedBox(width: 5),
                            Text(
                              'У вас ${_appState.clientCredits} кр.',
                              style: TextStyle(
                                color: AppColors.onSoft(const Color(0xFF8B6B2E)),
                                fontSize: 11.5,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    const SizedBox(height: 14),
                    _pill(
                      height: 26,
                      color: AppColors.soft(const Color(0xFFE3F5EE)),
                      child: Text(
                        _salon.workingHours,
                        style: TextStyle(
                          color: AppColors.onSoft(const Color(0xFF1E4A3D)),
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 7),
        Row(
          children: [
            Icon(Icons.location_on_outlined, color: AppColors.muted, size: 17),
            const SizedBox(width: 3),
            Flexible(
              child: Text(
                '${_salon.distance} · ${_salon.address}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: muted,
              ),
            ),
            const SizedBox(width: 8),
            _pill(
              color: AppColors.soft(const Color(0xFFFFEEF8)),
              border: AppColors.isDark ? null : const Color(0xFFFAD6EA),
              onTap: () => widget.onShowOnMap(_salon.id),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'На карте',
                    style: TextStyle(color: AppColors.primaryText, fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                  Icon(Icons.chevron_right_rounded, color: AppColors.primaryText, size: 15),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  /// Удобства — из реальных атрибутов салона (M-04): плитки Aphra со значком и подписью снизу
  Widget _buildAmenities() {
    final amenities = <(IconData, String)>[
      if (_salon.creditsAccepted) (Icons.account_balance_wallet_outlined, 'Кредиты'),
      if (_salon.onlyWomen) (Icons.female, 'Женский зал'),
      if (_salon.homeVisit) (Icons.home_outlined, 'Выезд на дом'),
      if (_salon.availableToday) (Icons.event_available_outlined, 'Свободно сегодня'),
      (Icons.credit_card, 'Оплата картой'),
    ];

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (index, (icon, label)) in amenities.indexed)
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(left: index == 0 ? 0 : 10),
              child: Column(
                children: [
                  Container(
                    height: 32,
                    decoration: BoxDecoration(color: AppColors.primaryTint, borderRadius: BorderRadius.circular(9)),
                    child: Center(child: Icon(icon, color: AppColors.primaryText, size: 21)),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    label,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    style: TextStyle(color: AppColors.muted, fontSize: 10, height: 1.25),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  /// Вкладки — «таблетки» Aphra; выбранная залита розовым градиентом
  Widget _buildTabs() {
    const labels = ['Услуги', 'Мастера', 'Отзывы', 'О салоне'];
    return AnimatedBuilder(
      animation: _tabController,
      builder: (context, _) => Row(
        children: [
          for (final (index, label) in labels.indexed)
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(left: index == 0 ? 0 : 7),
                child: Semantics(
                  button: true,
                  selected: _tabController.index == index,
                  child: GestureDetector(
                    onTap: () => _tabController.animateTo(index),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      height: 32,
                      decoration: BoxDecoration(
                        gradient: _tabController.index == index
                            ? const LinearGradient(colors: [Color(0xFFE557B5), Color(0xFFD8409F)])
                            : null,
                        color: _tabController.index == index ? null : AppColors.surface,
                        borderRadius: BorderRadius.circular(16),
                        border: _tabController.index == index ? null : Border.all(color: AppColors.line),
                        boxShadow: [
                          if (_tabController.index == index)
                            const BoxShadow(color: Color(0x33DF4CAE), blurRadius: 10, offset: Offset(0, 4)),
                        ],
                      ),
                      child: Center(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            label,
                            style: TextStyle(
                              color: _tabController.index == index ? Colors.white : AppColors.ink,
                              fontSize: 13,
                              fontWeight: _tabController.index == index ? FontWeight.w600 : FontWeight.w500,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// Белая карточка Aphra с мягкой тенью
  Widget _card({required Widget child, EdgeInsetsGeometry padding = const EdgeInsets.all(14), VoidCallback? onTap}) {
    final radius = BorderRadius.circular(14);
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: radius,
        boxShadow: [BoxShadow(color: AppColors.shadow, blurRadius: 10, offset: const Offset(0, 3))],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: InkWell(onTap: onTap, child: Padding(padding: padding, child: child)),
      ),
    );
  }

  /// Квадратная розовая подложка под значок (строки «О салоне», услуги)
  Widget _iconTile(IconData icon) {
    return Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(color: AppColors.primaryTint, borderRadius: BorderRadius.circular(10)),
      child: Icon(icon, color: AppColors.primaryText, size: 20),
    );
  }

  // --- Вкладка «Услуги»
  Widget _buildServicesTab() {
    if (_services.isEmpty) {
      return const _EmptyTab(icon: Icons.spa_outlined, text: 'Салон пока не добавил услуги');
    }
    return Column(
      children: _services.map((s) {
        final showCredits = _salon.creditsAccepted && s.creditsPrice > 0;
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: _card(
            padding: const EdgeInsets.all(12),
            onTap: () => widget.onBook(service: s),
            child: Row(
              children: [
                _iconTile(Icons.spa_outlined),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(s.name, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(Icons.schedule_rounded, color: AppColors.muted, size: 13),
                          const SizedBox(width: 3),
                          Flexible(
                            child: Text(
                              '${s.duration} · ${Formatters.formatSum(s.sumPrice)}',
                              style: TextStyle(fontSize: 12, color: AppColors.muted),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                // При крупном шрифте цена и кнопка слегка сжимаются, а не вылезают за край карточки
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 116),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        if (showCredits)
                          Text(
                            Formatters.formatCredits(s.creditsPrice),
                            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.primaryText),
                          ),
                        const SizedBox(height: 6),
                        _bookChip(() => widget.onBook(service: s)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }

  /// Маленькая розовая кнопка «Записаться»
  Widget _bookChip(VoidCallback onPressed) {
    return FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        minimumSize: const Size(0, 30),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
      ),
      child: const Text('Записаться'),
    );
  }

  // --- Вкладка «Мастера»
  Widget _buildMastersTab() {
    if (_masters.isEmpty) {
      return _EmptyTab(
        icon: Icons.groups_2_outlined,
        text: 'Салон подберёт свободного мастера под вашу услугу',
        action: _bookChip(() => widget.onBook()),
      );
    }
    return Column(
      children: _masters.map((m) {
        final isFav = _appState.isMasterFavorite(m.id);
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: _card(
            padding: const EdgeInsets.all(12),
            onTap: () => widget.onMasterTap(m.id),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    // Фото мастера в розовом кольце, как в Aphra
                    Container(
                      padding: const EdgeInsets.all(3.5),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: AppColors.isDark ? AppColors.primary : const Color(0xFFF3B9DD),
                          width: 1.4,
                        ),
                      ),
                      child: CircleAvatar(
                        radius: 26,
                        backgroundColor: AppColors.primaryTint,
                        backgroundImage: AssetImage(m.avatarAsset),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(m.name, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                          const SizedBox(height: 2),
                          Text(m.specialty, style: TextStyle(fontSize: 12.5, color: AppColors.muted)),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              const Icon(Icons.star_rounded, size: 14, color: AppColors.primaryBright),
                              const SizedBox(width: 2),
                              Flexible(
                                child: Text(
                                  '${m.rating} · ${Formatters.reviews(m.reviewsCount)} · опыт ${Formatters.years(m.experienceYears)}',
                                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: Icon(
                        isFav ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                        color: AppColors.primaryText,
                        size: 21,
                      ),
                      onPressed: () => FavoriteActions.of(context).toggleMaster(m.id),
                    ),
                  ],
                ),
                // До 3 миниатюр работ: закреплённые, а если их нет — самые свежие
                if ((_masterWorks[m.id] ?? const <PortfolioWork>[]).isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      for (final w in _masterWorks[m.id]!)
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: Image(
                              image: ResizeImage.resizeIfNeeded(200, null, avatarProvider(w.imageRef)),
                              width: 56,
                              height: 56,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => Container(
                                width: 56,
                                height: 56,
                                color: AppColors.primaryTint,
                                child: const Icon(Icons.photo_outlined, color: AppColors.primary, size: 20),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        );
      }).toList(),
    );
  }

  // --- Вкладка «Отзывы»
  Widget _buildReviewsTab() {
    return Column(
      children: [
        _card(
          child: Row(
            children: [
              Text('${_salon.rating}', style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: List.generate(
                        5,
                        (i) => Icon(
                          Icons.star_rounded,
                          size: 16,
                          color: i < _salon.rating.round() ? AppColors.primaryBright : AppColors.line,
                        ),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'На основе ${Formatters.reviews(_salon.reviewsCount)} после подтверждённых визитов',
                      style: TextStyle(fontSize: 12.5, color: AppColors.muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        if (_reviews.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Text('Отзывов пока нет', style: TextStyle(color: AppColors.muted, fontSize: 13)),
          ),
        for (final r in _reviews) ReviewCard(review: r, showMaster: true),
      ],
    );
  }

  // --- Вкладка «О салоне»
  Widget _buildAboutTab() {
    Widget row(IconData icon, String title, String value, {VoidCallback? onTap, String? action}) {
      return InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Row(
          children: [
            _iconTile(icon),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(value, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 2),
                  Text(title, style: TextStyle(color: AppColors.muted, fontSize: 12)),
                ],
              ),
            ),
            if (action != null)
              _pill(
                color: AppColors.soft(const Color(0xFFFFEEF8)),
                height: 28,
                onTap: onTap,
                child: Text(
                  action,
                  style: TextStyle(color: AppColors.primaryText, fontSize: 12.5, fontWeight: FontWeight.w600),
                ),
              ),
          ],
        ),
      );
    }

    final divider = Divider(height: 22, color: AppColors.line);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _card(
          child: Column(
            children: [
              row(
                Icons.location_on_outlined,
                'Адрес',
                '${_salon.address}, ${_salon.district} район',
                onTap: () => widget.onShowOnMap(_salon.id),
                action: 'На карте',
              ),
              divider,
              row(Icons.schedule_rounded, 'Часы работы', _salon.workingHours),
              divider,
              row(Icons.phone_outlined, 'Телефон', _salon.phone, onTap: _showContacts),
              divider,
              row(
                Icons.payments_outlined,
                'Цены',
                _salon.creditsAccepted && _salon.minCredits > 0
                    ? 'от ${_salon.minCredits} кр. или ${Formatters.formatSum(_salon.minPriceSum)}'
                    : 'от ${Formatters.formatSum(_salon.minPriceSum)}',
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),
        const Text('Фото салона и работ', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
        const SizedBox(height: 10),
        _buildGalleryRow(),
      ],
    );
  }

  /// Ряд фото как в Aphra: первое шире, не больше пяти; на последнем — «+N», если фото больше
  Widget _buildGalleryRow() {
    const visible = 5;
    final shown = _photos.length < visible ? _photos.length : visible;
    final hidden = _photos.length - shown;
    return SizedBox(
      height: 62,
      child: Row(
        children: [
          for (var index = 0; index < shown; index++)
            Expanded(
              flex: index == 0 ? 3 : 2,
              child: Padding(
                padding: EdgeInsets.only(left: index == 0 ? 0 : 6),
                child: GestureDetector(
                  onTap: () => _openPhotos(index),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Image.asset(
                          _photos[index],
                          fit: BoxFit.cover,
                          cacheWidth: 400,
                          errorBuilder: (_, _, _) => Container(
                            color: AppColors.primaryTint,
                            child: const Icon(Icons.camera_alt_outlined, color: AppColors.primary),
                          ),
                        ),
                        if (hidden > 0 && index == shown - 1)
                          ColoredBox(
                            color: Colors.black.withValues(alpha: 0.5),
                            child: Center(
                              child: Text(
                                '+${hidden + 1}',
                                style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w700),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// Нижняя панель: «Позвонить» и «Записаться» (как в Aphra)
  Widget _buildBottomAction() {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
        boxShadow: const [BoxShadow(color: Color(0x122B1430), blurRadius: 18, offset: Offset(0, -4))],
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            SizedBox(
              width: 88,
              height: 52,
              child: Material(
                color: AppColors.surface,
                elevation: 2,
                shadowColor: const Color(0x332B1430),
                borderRadius: BorderRadius.circular(14),
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: _showContacts,
                  child: Tooltip(
                    message: tr('Связаться с салоном'),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.phone_rounded, color: AppColors.ink, size: 21),
                        const SizedBox(height: 3),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text('Позвонить', style: TextStyle(fontSize: 11.5, color: AppColors.ink)),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: AppGradientButton(
                text: 'Записаться',
                height: 52,
                icon: const Icon(Icons.calendar_month_outlined, color: Colors.white, size: 21),
                onPressed: () => widget.onBook(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Корона на плашке кредитов (как в Aphra)
class _CrownPainter extends CustomPainter {
  const _CrownPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final paint = Paint()..color = const Color(0xFFE49201);
    canvas
      ..drawPath(
        Path()
          ..moveTo(0, h * 0.2)
          ..lineTo(w * 0.3, h * 0.5)
          ..lineTo(w * 0.5, 0)
          ..lineTo(w * 0.7, h * 0.5)
          ..lineTo(w, h * 0.2)
          ..lineTo(w * 0.88, h * 0.78)
          ..lineTo(w * 0.12, h * 0.78)
          ..close(),
        paint,
      )
      ..drawRRect(RRect.fromLTRBR(w * 0.12, h * 0.86, w * 0.88, h, const Radius.circular(1)), paint);
  }

  @override
  bool shouldRepaint(_CrownPainter oldDelegate) => false;
}

class _EmptyTab extends StatelessWidget {
  final IconData icon;
  final String text;
  final Widget? action;

  const _EmptyTab({required this.icon, required this.text, this.action});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Center(
        child: Column(
          children: [
            Icon(icon, size: 44, color: AppColors.muted.withValues(alpha: 0.6)),
            const SizedBox(height: 10),
            Text(
              text,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: AppColors.muted),
            ),
            if (action != null) ...[const SizedBox(height: 12), action!],
          ],
        ),
      ),
    );
  }
}
