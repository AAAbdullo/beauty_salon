import 'dart:async';
import 'package:flutter/material.dart' hide Text;
import '../../core/l10n/app_text.dart';
import '../../core/models/salon_filter_params.dart';
import '../../core/data/app_dependencies.dart';
import '../../core/data/app_scope.dart';
import '../../core/data/repository_exception.dart';
import '../../core/services/masters_repository.dart';
import '../../core/services/salons_repository.dart';
import '../../core/widgets/sheets/app_sheet.dart';
import '../../core/widgets/states/async_screen.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/layout/fixed_height_box.dart';
import '../../core/widgets/avatars/avatar_image.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/cards/app_card.dart';
import 'search_filter_modal.dart';
import '../../core/l10n/app_locale.dart';

class ClientHomeScreen extends StatefulWidget {
  final VoidCallback onOpenMap;
  final ValueChanged<String> onSalonTap;
  final ValueChanged<String> onMasterTap;
  final VoidCallback onOpenFavorites;
  final VoidCallback onOpenNotifications;
  final VoidCallback onOpenCredits;
  final VoidCallback onOpenProfile;

  const ClientHomeScreen({
    super.key,
    required this.onOpenMap,
    required this.onSalonTap,
    required this.onMasterTap,
    required this.onOpenFavorites,
    required this.onOpenNotifications,
    required this.onOpenCredits,
    required this.onOpenProfile,
  });

  @override
  State<ClientHomeScreen> createState() => _ClientHomeScreenState();
}

/// Популярная услуга на главной: [query] — ключ поиска по полю `services` салона.
class _PopularService {
  final String name;
  final String query;
  final String price;
  final String time;
  final IconData icon;

  /// Фото услуги для карточки; если не загрузилось, показывается иконка
  final String imageAsset;

  const _PopularService(this.name, this.query, this.price, this.time, this.icon, this.imageAsset);
}

class _ClientHomeScreenState extends State<ClientHomeScreen> {
  late final AppDependencies _deps;
  late final _appState = AppScope.read(context).appState;
  final _searchController = TextEditingController();

  SalonFilterParams _filterParams = const SalonFilterParams();
  String _searchQuery = '';

  // Салоны (по текущим фильтрам) и мастера (для поиска) приходят из каталога
  List<SalonModel> _salons = const [];
  List<MasterProfileModel> _masters = const [];
  bool _salonsLoading = true;
  Object? _salonsError;
  int _salonsRequestId = 0;

  static const _popularServices = [
    _PopularService(
      'Маникюр комплекс',
      'Маникюр',
      '34 кр.',
      '60 мин',
      Icons.back_hand_outlined,
      'assets/images/services/service_manicure.jpg',
    ),
    _PopularService(
      'Женская стрижка',
      'Стрижки',
      '40 кр.',
      '45 мин',
      Icons.content_cut,
      'assets/images/services/service_haircut.jpg',
    ),
    _PopularService(
      'Ламинирование ресниц',
      'Ресницы',
      '28 кр.',
      '90 мин',
      Icons.remove_red_eye_outlined,
      'assets/images/services/service_lashes.jpg',
    ),
    _PopularService(
      'Окрашивание волос',
      'Окрашивание',
      '75 кр.',
      '120 мин',
      Icons.palette_outlined,
      'assets/images/services/service_coloring.jpg',
    ),
  ];

  @override
  void initState() {
    super.initState();
    _deps = AppScope.read(context);
    _appState.addListener(_onAppStateChanged);
    _appState.reviewChanges.addListener(_refreshRatings);
    unawaited(_loadSalons());
    unawaited(_loadMasters());
  }

  /// Отзыв оставили или изменили: рейтинги салонов и мастеров перечитываются без индикатора загрузки
  Future<void> _refreshRatings() async {
    final requestId = ++_salonsRequestId;
    try {
      final salons = await _deps.catalog.getSalons(_filterParams);
      final masters = await _deps.catalog.getMasters();
      if (!mounted || requestId != _salonsRequestId) return;
      setState(() {
        _salons = salons;
        _masters = masters;
      });
    } on RepositoryException {
      // Остаются прежние числа; они обновятся при следующей загрузке
    }
  }

  /// Любое изменение фильтров: сохраняем и перезагружаем список салонов
  void _setFilter(SalonFilterParams params) {
    setState(() => _filterParams = params);
    unawaited(_loadSalons());
  }

  Future<void> _loadSalons() async {
    final requestId = ++_salonsRequestId;
    setState(() {
      _salonsLoading = true;
      _salonsError = null;
    });
    try {
      final result = await _deps.catalog.getSalons(_filterParams);
      // Ответ на устаревший запрос (фильтр успели сменить) отбрасываем
      if (!mounted || requestId != _salonsRequestId) return;
      setState(() {
        _salons = result;
        _salonsLoading = false;
      });
    } on RepositoryException catch (e) {
      if (!mounted || requestId != _salonsRequestId) return;
      setState(() {
        _salonsLoading = false;
        _salonsError = e;
      });
    }
  }

  /// Мастера нужны только для поиска; если загрузить не удалось, поиск идёт по салонам
  Future<void> _loadMasters() async {
    try {
      final masters = await _deps.catalog.getMasters();
      if (mounted) setState(() => _masters = masters);
    } on RepositoryException {
      // не критично
    }
  }

  void _onAppStateChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _appState.removeListener(_onAppStateChanged);
    _appState.reviewChanges.removeListener(_refreshRatings);
    _searchController.dispose();
    super.dispose();
  }

  /// Мастера, подходящие под поисковый запрос (по имени или специализации)
  List<MasterProfileModel> _matchingMasters() {
    if (_searchQuery.isEmpty) return const [];
    final q = _searchQuery.toLowerCase();
    return _masters.where((m) => m.name.toLowerCase().contains(q) || m.specialty.toLowerCase().contains(q)).toList();
  }

  /// Выбор района из шапки — тот же фильтр district, что и в модалке фильтров
  void _openDistrictPicker() {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) {
        final options = <String?>[null, ...SalonsRepository.tashkentDistricts];
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.75),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    margin: const EdgeInsets.only(top: 10),
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(color: AppColors.handle, borderRadius: BorderRadius.circular(2)),
                  ),
                ),
                Padding(
                  padding: EdgeInsets.fromLTRB(20, 16, 20, 8),
                  child: Text(
                    'Район Ташкента',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.ink),
                  ),
                ),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    padding: const EdgeInsets.only(bottom: 12),
                    children: options.map((district) {
                      final isSelected = _filterParams.district == district;
                      return ListTile(
                        contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                        leading: Icon(
                          district == null ? Icons.location_city_outlined : Icons.place_outlined,
                          color: isSelected ? AppColors.primary : AppColors.muted,
                        ),
                        title: Text(
                          district ?? 'Все районы',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                            color: isSelected ? AppColors.primary : AppColors.ink,
                          ),
                        ),
                        trailing: isSelected ? const Icon(Icons.check, color: AppColors.primary) : null,
                        onTap: () {
                          Navigator.pop(ctx);
                          _setFilter(
                            district == null
                                ? _filterParams.copyWith(clearDistrict: true)
                                : _filterParams.copyWith(district: district),
                          );
                        },
                      );
                    }).toList(),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// Где сделать популярную услугу: список салонов, у которых она есть
  Future<void> _openServiceSalons(_PopularService service) async {
    final List<SalonModel> salons;
    try {
      salons = (await _deps.catalog.getSalons())
          .where((s) => s.services.toLowerCase().contains(service.query.toLowerCase()))
          .toList();
    } on RepositoryException catch (e) {
      if (mounted) showAppSnack(context, e.message);
      return;
    }
    if (!mounted) return;

    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.7),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  margin: const EdgeInsets.only(top: 10),
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(color: AppColors.handle, borderRadius: BorderRadius.circular(2)),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
                child: Text(
                  service.name,
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.ink),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text(
                  'от ${service.price} · ${service.time} · ${Formatters.plural(salons.length, 'салон', 'салона', 'салонов')}',
                  style: TextStyle(fontSize: 12, color: AppColors.muted),
                ),
              ),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  padding: const EdgeInsets.only(bottom: 12),
                  itemCount: salons.length,
                  itemBuilder: (_, index) {
                    final s = salons[index];
                    return ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 2),
                      leading: ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image.asset(
                          s.imageAsset,
                          width: 52,
                          height: 52,
                          fit: BoxFit.cover,
                          cacheWidth: 200,
                          errorBuilder: (_, _, _) => Container(
                            width: 52,
                            height: 52,
                            color: AppColors.primaryTint,
                            child: const Icon(Icons.storefront, color: AppColors.primary),
                          ),
                        ),
                      ),
                      title: Text(
                        s.name,
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.ink),
                      ),
                      subtitle: Text(
                        '★ ${s.rating} · ${s.district} · ${s.distance}',
                        style: TextStyle(fontSize: 12, color: AppColors.muted),
                      ),
                      trailing: Icon(Icons.chevron_right, color: AppColors.muted),
                      onTap: () {
                        Navigator.pop(ctx);
                        widget.onSalonTap(s.id);
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openFilterModal() {
    SearchFilterModal.show(context: context, currentParams: _filterParams, onApply: _setFilter);
  }

  @override
  Widget build(BuildContext context) {
    final matchingMasters = _matchingMasters();
    final masterSalonNames = matchingMasters.map((m) => m.salonName).toSet();

    // Получаем список салонов через репозиторий с учетом фильтров.
    // Поиск: название, услуги, район или мастер, работающий в салоне.
    final filteredSalons = _salons.where((s) {
      if (_searchQuery.isEmpty) return true;
      final q = _searchQuery.toLowerCase();
      return s.name.toLowerCase().contains(q) ||
          s.services.toLowerCase().contains(q) ||
          s.district.toLowerCase().contains(q) ||
          masterSalonNames.contains(s.name);
    }).toList();

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Container(
        color: AppColors.canvas,
        // Как в Aphra: межстрочный интервал карточек плотнее, чем у основного текста темы
        child: DefaultTextStyle.merge(
          style: const TextStyle(height: 1.2),
          child: SafeArea(
            bottom: false,
            child: GestureDetector(
              onTap: () => FocusScope.of(context).unfocus(),
              behavior: HitTestBehavior.translucent,
              child: SingleChildScrollView(
                keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.only(bottom: 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildHeader(),
                    const SizedBox(height: 12),
                    _buildSearchBar(),
                    if (_filterParams.hasActiveFilters) ...[const SizedBox(height: 10), _buildActiveFilterChips()],
                    if (matchingMasters.isNotEmpty) ...[
                      const SizedBox(height: 20),
                      _buildMatchingMasters(matchingMasters),
                    ],
                    const SizedBox(height: 12),
                    _buildPromoBanner(),
                    const SizedBox(height: 22),
                    _buildCategoriesList(),
                    const SizedBox(height: 26),
                    _buildPopularSalons(context, filteredSalons),
                    const SizedBox(height: 14),
                    _buildPopularServices(),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMatchingMasters(List<MasterProfileModel> masters) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSizes.screenPadding),
          child: Text(
            'Мастера (${masters.length})',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.ink),
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 76,
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: AppSizes.screenPadding),
            scrollDirection: Axis.horizontal,
            itemCount: masters.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (context, index) {
              final m = masters[index];
              return AppCard(
                padding: const EdgeInsets.fromLTRB(8, 8, 14, 8),
                onTap: () => widget.onMasterTap(m.id),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 26,
                      backgroundColor: AppColors.primaryTint,
                      backgroundImage: AssetImage(m.avatarAsset),
                    ),
                    const SizedBox(width: 10),
                    Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          m.name,
                          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.ink),
                        ),
                        const SizedBox(height: 2),
                        Text('${m.specialty} · ${m.salonName}', style: TextStyle(fontSize: 11, color: AppColors.muted)),
                      ],
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  /// Заголовок раздела в стиле Aphra; [action] — розовая ссылка справа со стрелкой
  Widget _buildSectionHeader(String title, {String? action, VoidCallback? onAction}) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSizes.screenPadding),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: AppColors.ink, fontSize: 18, letterSpacing: -0.2, fontWeight: FontWeight.w800),
            ),
          ),
          if (action != null)
            InkWell(
              onTap: onAction,
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      action,
                      style: TextStyle(color: AppColors.primaryText, fontSize: 12.5, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(width: 5),
                    Icon(Icons.arrow_forward_rounded, color: AppColors.primaryText, size: 16),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSizes.screenPadding, 6, 8, 0),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Row(
          children: [
            GestureDetector(
              onTap: widget.onOpenProfile,
              child: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.primaryTint,
                  border: Border.all(color: AppColors.primary, width: 1.5),
                ),
                child: ClipOval(
                  child: Image(
                    image: avatarProvider(_appState.clientAvatar),
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const Icon(Icons.person, color: AppColors.primary, size: 24),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: InkWell(
                onTap: _openDistrictPicker,
                borderRadius: BorderRadius.circular(12),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
                  child: Row(
                    children: [
                      const Icon(Icons.location_on_rounded, color: AppColors.primary, size: 25),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Ташкент', style: TextStyle(color: AppColors.muted, fontSize: 11)),
                            Text(
                              _filterParams.district ?? 'Все районы',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: AppColors.ink, fontSize: 16, fontWeight: FontWeight.w500),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 2),
                      const Icon(Icons.keyboard_arrow_down_rounded, color: AppColors.primary, size: 22),
                    ],
                  ),
                ),
              ),
            ),
            IconButton(
              onPressed: widget.onOpenFavorites,
              icon: Icon(Icons.favorite_border_rounded, color: AppColors.ink, size: 26),
            ),
            IconButton(
              onPressed: widget.onOpenNotifications,
              icon: _buildBadgedIcon(Icons.notifications_none_rounded, _appState.unreadNotificationsCount),
            ),
          ],
        ),
      ),
    );
  }

  /// Иконка с числом непрочитанных в розовом кружке
  Widget _buildBadgedIcon(IconData icon, int badge) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Icon(icon, color: AppColors.ink, size: 27),
        if (badge > 0)
          Positioned(
            right: -5,
            top: -4,
            child: Container(
              constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
              padding: const EdgeInsets.symmetric(horizontal: 4),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: AppColors.primaryBright,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppColors.canvas, width: 1.5),
              ),
              child: Text(
                badge > 9 ? '9+' : '$badge',
                style: const TextStyle(color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.w700),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildSearchBar() {
    final activeCount = _filterParams.activeFiltersCount;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSizes.screenPadding),
      child: SizedBox(
        height: 44,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Container(
                padding: const EdgeInsets.only(left: 16),
                decoration: ShapeDecoration(
                  color: AppColors.surface,
                  shape: StadiumBorder(side: BorderSide(color: AppColors.line)),
                ),
                child: Row(
                  children: [
                    Icon(Icons.search_rounded, color: AppColors.ink, size: 22),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        controller: _searchController,
                        onChanged: (val) => setState(() => _searchQuery = val.trim()),
                        style: TextStyle(color: AppColors.ink, fontSize: 14.5),
                        decoration: InputDecoration(
                          hintText: tr('Услуга, салон или мастер'),
                          hintStyle: TextStyle(color: AppColors.muted, fontSize: 14.5),
                          filled: false,
                          isDense: true,
                          contentPadding: EdgeInsets.zero,
                          border: InputBorder.none,
                          suffixIcon: _searchQuery.isNotEmpty
                              ? IconButton(
                                  icon: Icon(Icons.clear, size: 18, color: AppColors.muted),
                                  onPressed: () {
                                    _searchController.clear();
                                    setState(() => _searchQuery = '');
                                  },
                                )
                              : null,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 10),
            Material(
              color: activeCount > 0 ? AppColors.primary : AppColors.surface,
              shape: CircleBorder(side: BorderSide(color: activeCount > 0 ? AppColors.primary : AppColors.line)),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: _openFilterModal,
                child: SizedBox.square(
                  dimension: 44,
                  child: Stack(
                    clipBehavior: Clip.none,
                    alignment: Alignment.center,
                    children: [
                      Icon(Icons.tune_rounded, color: activeCount > 0 ? Colors.white : AppColors.ink, size: 21),
                      if (activeCount > 0)
                        Positioned(
                          right: -2,
                          top: -2,
                          child: Container(
                            padding: const EdgeInsets.all(5),
                            decoration: BoxDecoration(color: AppColors.ink, shape: BoxShape.circle),
                            child: Text(
                              '$activeCount',
                              style: TextStyle(color: AppColors.surface, fontSize: 9, fontWeight: FontWeight.bold),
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
      ),
    );
  }

  Widget _buildActiveFilterChips() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSizes.screenPadding),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            if (_filterParams.district != null)
              _buildFilterChip('Район: ${_filterParams.district}', () {
                _setFilter(_filterParams.copyWith(clearDistrict: true));
              }),
            if (_filterParams.onlyWomen)
              _buildFilterChip('Только для женщин', () {
                _setFilter(_filterParams.copyWith(onlyWomen: false));
              }),
            if (_filterParams.homeVisit)
              _buildFilterChip('Выезд на дом', () {
                _setFilter(_filterParams.copyWith(homeVisit: false));
              }),
            if (_filterParams.creditsOnly)
              _buildFilterChip('По кредитам', () {
                _setFilter(_filterParams.copyWith(creditsOnly: false));
              }),
            if (_filterParams.availableToday)
              _buildFilterChip('Свободно сегодня', () {
                _setFilter(_filterParams.copyWith(availableToday: false));
              }),
          ],
        ),
      ),
    );
  }

  Widget _buildFilterChip(String label, VoidCallback onRemove) {
    return Container(
      margin: const EdgeInsets.only(right: 6),
      padding: const EdgeInsets.fromLTRB(10, 4, 6, 4),
      decoration: BoxDecoration(
        color: AppColors.primaryTint,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.primaryText),
          ),
          const SizedBox(width: 4),
          InkWell(
            onTap: onRemove,
            child: Icon(Icons.close, size: 14, color: AppColors.primaryText),
          ),
        ],
      ),
    );
  }

  /// Промо единого абонемента: баннер Aphra (розовый градиент, фото справа, кнопка-«таблетка»)
  Widget _buildPromoBanner() {
    final colors = AppColors.isDark ? AppGradients.promo.colors : const [Color(0xFFFAEAF4), Color(0xFFF8DFEC)];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSizes.screenPadding),
      child: GestureDetector(
        onTap: widget.onOpenCredits,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AppSizes.cardRadius),
          child: SizedBox(
            height: 142,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final imageWidth = constraints.maxWidth * 0.5;
                return DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: colors),
                  ),
                  child: Stack(
                    children: [
                      Positioned(
                        top: 0,
                        right: 0,
                        bottom: 0,
                        width: imageWidth,
                        child: Image.asset(
                          'assets/images/home/hero_woman.jpg',
                          fit: BoxFit.cover,
                          alignment: Alignment.centerLeft,
                          errorBuilder: (_, _, _) => const SizedBox.shrink(),
                        ),
                      ),
                      // Левый край фото плавно переходит в фон баннера
                      Positioned(
                        top: 0,
                        bottom: 0,
                        right: imageWidth - 36,
                        width: 48,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(colors: [colors.first, colors.first.withValues(alpha: 0)]),
                          ),
                        ),
                      ),
                      Positioned(
                        left: 18,
                        top: 14,
                        bottom: 14,
                        width: constraints.maxWidth - imageWidth + 12,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'ЕДИНЫЙ АБОНЕМЕНТ',
                                style: TextStyle(
                                  color: AppColors.muted,
                                  fontSize: 9,
                                  height: 1.3,
                                  letterSpacing: 1.4,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              const SizedBox(height: 7),
                              Text(
                                'Все салоны красоты\nв одной подписке',
                                style: TextStyle(
                                  color: AppColors.ink,
                                  fontSize: 21,
                                  height: 1.08,
                                  letterSpacing: -0.2,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'От 249 000 сум/мес за 60 кредитов',
                                style: TextStyle(color: AppColors.muted, fontSize: 12, fontWeight: FontWeight.w500),
                              ),
                              const SizedBox(height: 12),
                              FilledButton(
                                onPressed: widget.onOpenCredits,
                                style: FilledButton.styleFrom(
                                  backgroundColor: AppColors.primary,
                                  foregroundColor: Colors.white,
                                  minimumSize: const Size(0, 31),
                                  padding: const EdgeInsets.symmetric(horizontal: 14),
                                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                  shape: const StadiumBorder(),
                                  textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                                ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text('Кредиты'),
                                    SizedBox(width: 6),
                                    Icon(Icons.arrow_forward_rounded, size: 15),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  /// Категории — плитки Aphra 50×50 со сглаженными углами; выбранная обведена розовым
  Widget _buildCategoriesList() {
    const categories = [
      ('Все', null, Icons.apps),
      ('Маникюр', 'assets/images/home/cat_nails.jpg', Icons.brush),
      ('Стрижки', 'assets/images/home/cat_hair.jpg', Icons.content_cut),
      ('Брови', null, Icons.remove_red_eye_outlined),
      ('Макияж', 'assets/images/home/cat_makeup.jpg', Icons.face),
      ('Уход', 'assets/images/home/cat_care.jpg', Icons.spa),
    ];
    const tileShape = ContinuousRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(36)));

    Widget tile(String name, String? image, IconData icon) {
      if (name == 'Все') {
        return DecoratedBox(
          decoration: ShapeDecoration(
            color: AppColors.surface,
            shape: ContinuousRectangleBorder(
              borderRadius: const BorderRadius.all(Radius.circular(36)),
              side: BorderSide(color: AppColors.line, width: 1.2),
            ),
          ),
          child: const Center(child: _MoreIcon()),
        );
      }
      final fallback = DecoratedBox(
        decoration: ShapeDecoration(color: AppColors.primaryTint, shape: tileShape),
        child: Center(child: Icon(icon, color: AppColors.primary, size: 24)),
      );
      if (image == null) return fallback;
      return ClipPath(
        clipper: const ShapeBorderClipper(shape: tileShape),
        child: Image.asset(image, fit: BoxFit.cover, errorBuilder: (_, _, _) => fallback),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionHeader('Категории'),
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSizes.screenPadding),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (name, image, icon) in categories)
                Builder(
                  builder: (context) {
                    final isSelected = (_filterParams.serviceCategory ?? 'Все') == name;
                    return SizedBox(
                      width: 54,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          // Повторный тап по активной категории сбрасывает её на «Все»
                          _setFilter(
                            (isSelected || name == 'Все')
                                ? _filterParams.copyWith(clearCategory: true)
                                : _filterParams.copyWith(serviceCategory: name),
                          );
                        },
                        child: Column(
                          children: [
                            Container(
                              width: 54,
                              height: 54,
                              padding: const EdgeInsets.all(2),
                              decoration: ShapeDecoration(
                                shape: ContinuousRectangleBorder(
                                  borderRadius: const BorderRadius.all(Radius.circular(40)),
                                  side: BorderSide(
                                    color: isSelected ? AppColors.primary : Colors.transparent,
                                    width: 2,
                                  ),
                                ),
                              ),
                              child: tile(name, image, icon),
                            ),
                            const SizedBox(height: 6),
                            // Длинная подпись может выйти за ширину плитки, как в Aphra
                            SizedBox(
                              height: 28,
                              child: OverflowBox(
                                maxWidth: 84,
                                alignment: Alignment.topCenter,
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.topCenter,
                                  child: Text(
                                    name,
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: isSelected ? AppColors.primaryText : AppColors.ink,
                                      fontSize: 11,
                                      height: 1.25,
                                      fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildPopularSalons(BuildContext context, List<SalonModel> salons) {
    return Column(
      children: [
        _buildSectionHeader('Салоны (${salons.length})', action: 'На карте', onAction: widget.onOpenMap),
        const SizedBox(height: 12),
        if (_salonsLoading || _salonsError != null)
          AsyncSection(
            isLoading: _salonsLoading,
            error: _salonsError,
            onRetry: () => unawaited(_loadSalons()),
            minHeight: 140,
            child: const SizedBox.shrink(),
          )
        else if (salons.isEmpty)
          Container(
            padding: const EdgeInsets.all(24),
            margin: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(14)),
            child: Center(
              child: Text(
                'По выбранным фильтрам ничего не найдено.\nПопробуйте сбросить некоторые условия.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.muted, fontSize: 13),
              ),
            ),
          )
        else
          FixedHeightBox(
            height: 240,
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(AppSizes.screenPadding, 0, AppSizes.screenPadding, 6),
              clipBehavior: Clip.none,
              scrollDirection: Axis.horizontal,
              itemCount: salons.length,
              separatorBuilder: (_, index) => const SizedBox(width: 10),
              itemBuilder: (context, index) =>
                  Align(alignment: Alignment.topCenter, child: _buildSalonTile(salons[index])),
            ),
          ),
      ],
    );
  }

  /// Карточка салона Aphra: фото во всю ширину, рейтинг слева сверху, ниже название и плашки
  Widget _buildSalonTile(SalonModel s) {
    final secondary = TextStyle(color: AppColors.muted, fontSize: 11);
    final radius = BorderRadius.circular(14);
    return Container(
      width: 160,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: radius,
        boxShadow: [BoxShadow(color: AppColors.shadow, blurRadius: 14, offset: const Offset(0, 4))],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => widget.onSalonTap(s.id),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AspectRatio(
                aspectRatio: 1.5,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Image.asset(
                      s.imageAsset,
                      fit: BoxFit.cover,
                      cacheWidth: 600,
                      errorBuilder: (_, _, _) => Container(
                        color: AppColors.primaryTint,
                        child: const Center(child: Icon(Icons.storefront, size: 36, color: AppColors.primary)),
                      ),
                    ),
                    Positioned(
                      left: 7,
                      top: 6,
                      child: Container(
                        height: 21,
                        padding: const EdgeInsets.symmetric(horizontal: 7),
                        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10)),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.star_rounded, color: AppColors.primaryBright, size: 13),
                            const SizedBox(width: 3),
                            Text(
                              '${s.rating}',
                              style: const TextStyle(
                                color: Color(0xFF2F2F33),
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (s.onlyWomen)
                      Positioned(
                        right: 7,
                        top: 6,
                        child: Container(
                          height: 21,
                          padding: const EdgeInsets.symmetric(horizontal: 7),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(color: AppColors.primary, borderRadius: BorderRadius.circular(10)),
                          child: const Text(
                            'Женский',
                            style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: AppColors.ink, fontSize: 13.5, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${s.district} · ${s.distance}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: secondary,
                    ),
                    const SizedBox(height: 7),
                    _buildInfoChip(
                      s.workingHours,
                      background: AppColors.isDark ? AppColors.darkSuccessBg : const Color(0xFFDFF4EF),
                      foreground: AppColors.isDark ? AppColors.darkSuccessText : const Color(0xFF1F9D80),
                    ),
                    const SizedBox(height: 6),
                    _buildInfoChip(
                      s.minPriceLabel,
                      background: AppColors.isDark ? AppColors.darkPrimaryTint : const Color(0xFFFCE4EF),
                      foreground: AppColors.primaryText,
                      bold: true,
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

  /// Плашка-«таблетка» карточки салона (часы работы, цена)
  Widget _buildInfoChip(String label, {required Color background, required Color foreground, bool bold = false}) {
    return Container(
      height: 22,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(11)),
      child: Center(
        widthFactor: 1,
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: foreground,
            fontSize: bold ? 12 : 11,
            fontWeight: bold ? FontWeight.w700 : FontWeight.w600,
          ),
        ),
      ),
    );
  }

  Widget _buildPopularServices() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionHeader('Популярные услуги'),
        const SizedBox(height: 12),
        FixedHeightBox(
          height: 142,
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(AppSizes.screenPadding, 0, AppSizes.screenPadding, 4),
            clipBehavior: Clip.none,
            scrollDirection: Axis.horizontal,
            itemCount: _popularServices.length,
            separatorBuilder: (_, index) => const SizedBox(width: 9),
            itemBuilder: (context, index) {
              final s = _popularServices[index];
              final radius = BorderRadius.circular(11);
              return Container(
                width: 108,
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: radius,
                  boxShadow: [BoxShadow(color: AppColors.shadow, blurRadius: 10, offset: const Offset(0, 3))],
                ),
                child: Material(
                  color: Colors.transparent,
                  borderRadius: radius,
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => _openServiceSalons(s),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          height: 58,
                          width: double.infinity,
                          child: Image.asset(
                            s.imageAsset,
                            fit: BoxFit.cover,
                            cacheWidth: 400,
                            errorBuilder: (_, _, _) => Container(
                              color: AppColors.primaryTint,
                              child: Center(child: Icon(s.icon, color: AppColors.primary, size: 26)),
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(9, 7, 6, 0),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SizedBox(
                                height: 29,
                                child: Text(
                                  s.name,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: AppColors.ink,
                                    fontSize: 11,
                                    height: 1.25,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(s.time, style: TextStyle(color: AppColors.muted, fontSize: 11)),
                              Text(
                                'от ${s.price}',
                                style: TextStyle(
                                  color: AppColors.primaryText,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

/// Значок плитки «Все»: четыре кольца 2×2, как на плитке «ещё» в Aphra
class _MoreIcon extends StatelessWidget {
  const _MoreIcon();

  @override
  Widget build(BuildContext context) {
    Widget ring() => Container(
      width: 9,
      height: 9,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: AppColors.muted, width: 1.6),
      ),
    );
    Widget pair() => Row(mainAxisSize: MainAxisSize.min, children: [ring(), const SizedBox(width: 3.5), ring()]);
    return Column(mainAxisSize: MainAxisSize.min, children: [pair(), const SizedBox(height: 3.5), pair()]);
  }
}
