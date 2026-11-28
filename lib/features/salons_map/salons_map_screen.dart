import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart' show rootBundle;
import '../../core/l10n/app_text.dart';
import 'package:yandex_mapkit/yandex_mapkit.dart';
import '../../core/data/app_dependencies.dart';
import '../../core/data/app_scope.dart';
import '../../core/data/repository_exception.dart';
import '../../core/models/salon_filter_params.dart';
import '../../core/services/location_permission_service.dart';
import '../../core/services/salons_repository.dart';
import '../../core/services/turn_announcement.dart';
import '../../core/services/voice_guidance_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/badges/info_chip.dart';
import '../../core/widgets/buttons/app_gradient_button.dart';
import '../../core/widgets/sheets/app_sheet.dart';
import '../../core/widgets/ticker_mode_listener.dart';
import '../client_home/search_filter_modal.dart';
import '../../core/l10n/app_locale.dart';

/// Генератор стилизованных векторных пинов салонов для карты Yandex MapKit
class SalonPinHelper {
  static final Map<String, BitmapDescriptor> _cache = {};
  static BitmapDescriptor? _userPinCache;

  /// Векторный маркер локации пользователя с пульсирующим ореолом
  static Future<BitmapDescriptor> getUserLocationPin() async {
    if (_userPinCache != null) return _userPinCache!;

    final pictureRecorder = ui.PictureRecorder();
    final canvas = Canvas(pictureRecorder);
    const double size = 96.0;
    const double center = 48.0;

    final paint = Paint()..isAntiAlias = true;

    // 1. Внешний полупрозрачный ореол
    paint.color = AppColors.primary.withValues(alpha: 0.22);
    paint.style = PaintingStyle.fill;
    canvas.drawCircle(const Offset(center, center), 42, paint);

    // 2. Мягкая тень под центральным маркером
    final shadowPaint = Paint()
      ..color = Colors.black.withValues(alpha: 0.25)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5);
    canvas.drawCircle(const Offset(center, center + 2), 22, shadowPaint);

    // 3. Белый контрастный ободок
    paint.color = Colors.white;
    paint.style = PaintingStyle.fill;
    canvas.drawCircle(const Offset(center, center), 22, paint);

    // 4. Фирменный акцентный маркер пользователя
    paint.color = AppColors.primary;
    canvas.drawCircle(const Offset(center, center), 17, paint);

    // 5. Внутренняя белая точка
    paint.color = Colors.white;
    canvas.drawCircle(const Offset(center, center), 6, paint);

    final picture = pictureRecorder.endRecording();
    final image = await picture.toImage(size.toInt(), size.toInt());
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    final descriptor = BitmapDescriptor.fromBytes(byteData!.buffer.asUint8List());
    _userPinCache = descriptor;
    return descriptor;
  }

  /// Точка привязки отметки к координате салона: розовая точка под фото (доли ширины и высоты)
  static const salonMarkerAnchor = Offset(36 / 148, 91 / 102);

  /// Отметка салона в стиле Aphra: круглое фото, облачко с названием, плашка рейтинга и розовая точка.
  /// Выбранный салон — с розовым ободком вокруг фото.
  static Future<BitmapDescriptor> getSalonMarker(SalonModel salon, {bool isSelected = false}) async {
    final key = '${salon.id}_${salon.name}_${salon.rating}_$isSelected';
    final cached = _cache[key];
    if (cached != null) return cached;

    const k = 3.0; // рисуем в 3 раза крупнее логического размера, чтобы отметка была чёткой
    const width = 148.0;
    const height = 102.0;
    final photo = await _loadPhoto(salon.imageAsset, (66 * k).round());

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(k);
    final paint = Paint()..isAntiAlias = true;
    Paint shadow(Color color, double blur) => Paint()
      ..color = color
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, blur);

    // Облачко с названием справа от фото
    final bubble = RRect.fromRectAndRadius(const Rect.fromLTWH(54, 24, 94, 56), const Radius.circular(18));
    canvas.drawRRect(bubble.shift(const Offset(0, 3)), shadow(const Color(0x330D172A), 5));
    canvas.drawRRect(bubble, paint..color = Colors.white);
    final name = TextPainter(
      text: TextSpan(
        text: salon.name,
        style: const TextStyle(color: Color(0xFF151B26), fontSize: 10, fontWeight: FontWeight.w700, height: 1.1),
      ),
      maxLines: 2,
      ellipsis: '…',
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: 94 - 31 - 8);
    name.paint(canvas, const Offset(54 + 31, 24 + 10));

    // Плашка рейтинга над облачком
    final ratingText = TextPainter(
      text: TextSpan(
        text: salon.rating.toStringAsFixed(1),
        style: const TextStyle(color: Color(0xFF151B26), fontSize: 11, fontWeight: FontWeight.w800),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final star = TextPainter(
      text: TextSpan(
        text: String.fromCharCode(Icons.star_rounded.codePoint),
        style: TextStyle(
          fontSize: 16,
          fontFamily: Icons.star_rounded.fontFamily,
          package: Icons.star_rounded.fontPackage,
          color: AppColors.primaryBright,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final pillWidth = 8 + star.width + 2 + ratingText.width + 8;
    final pill = RRect.fromRectAndRadius(Rect.fromLTWH(58, 0, pillWidth, 27), const Radius.circular(14));
    canvas.drawRRect(pill.shift(const Offset(0, 2)), shadow(const Color(0x1F0D172A), 4));
    canvas.drawRRect(pill, paint..color = Colors.white);
    star.paint(canvas, Offset(58 + 8, (27 - star.height) / 2));
    ratingText.paint(canvas, Offset(58 + 8 + star.width + 2, (27 - ratingText.height) / 2));

    // Круглое фото в белом (у выбранного — розовом) ободке
    const center = Offset(36, 50);
    canvas.drawCircle(center + const Offset(0, 3), 36, shadow(const Color(0x500D172A), 5));
    canvas.drawCircle(center, 36, paint..color = isSelected ? AppColors.primary : Colors.white);
    const photoRadius = 33.0;
    if (photo != null) {
      final side = math.min(photo.width, photo.height).toDouble();
      final src = Rect.fromLTWH((photo.width - side) / 2, (photo.height - side) / 2, side, side);
      canvas.save();
      canvas.clipPath(Path()..addOval(Rect.fromCircle(center: center, radius: photoRadius)));
      canvas.drawImageRect(photo, src, Rect.fromCircle(center: center, radius: photoRadius), paint);
      canvas.restore();
    } else {
      canvas.drawCircle(center, photoRadius, paint..color = AppColors.lightPrimaryTint);
    }

    // Розовая точка — место салона на карте
    const dot = Offset(36, 91);
    canvas.drawCircle(dot, 10, paint..color = Colors.white);
    canvas.drawCircle(dot, 6, paint..color = AppColors.primary);

    final image = await recorder.endRecording().toImage((width * k).round(), (height * k).round());
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final descriptor = BitmapDescriptor.fromBytes(bytes!.buffer.asUint8List());
    _cache[key] = descriptor;
    return descriptor;
  }

  /// Фото салона для отметки; если не загрузилось — `null` (вместо фото будет розовый круг)
  static Future<ui.Image?> _loadPhoto(String asset, int targetWidth) async {
    try {
      final data = await rootBundle.load(asset);
      final codec = await ui.instantiateImageCodec(data.buffer.asUint8List(), targetWidth: targetWidth);
      return (await codec.getNextFrame()).image;
    } catch (_) {
      return null;
    }
  }
}

class SalonsMapScreen extends StatefulWidget {
  final ValueChanged<String> onSelectSalon; // id салона
  final VoidCallback onBack;
  final String? initialSalonId;

  const SalonsMapScreen({super.key, required this.onSelectSalon, required this.onBack, this.initialSalonId});

  @override
  State<SalonsMapScreen> createState() => _SalonsMapScreenState();
}

class _SalonsMapScreenState extends State<SalonsMapScreen> {
  late final AppDependencies _deps;
  final LocationPermissionService _locationPermission = LocationPermissionService();
  YandexMapController? _mapController;

  // Локация пользователя (по умолчанию: сквер Амира Темура в центре Ташкента)
  Point _userLocation = const Point(latitude: 41.311081, longitude: 69.279737);

  bool _isRealGpsActive = false;

  int _selectedCategoryIndex = 0;
  final List<String> _categories = const [
    'Все',
    'Маникюр',
    'Педикюр',
    'Брови',
    'Стрижки',
    'Макияж',
    'Спа',
    'Косметология',
  ];

  // Фильтры
  SalonFilterParams _filterParams = const SalonFilterParams();

  // Список салонов для отображения
  // Салоны приходят из каталога асинхронно
  List<SalonModel> _salons = const [];
  bool _salonsLoading = true;
  Object? _salonsError;
  int _salonsRequestId = 0;

  // Выбранный салон (для мини-окна)
  SalonModel? _selectedSalon;

  // Данные активных сессий маршрутизации Yandex MapKit (сохраняем ссылки по ТЗ Yandex)
  DrivingSession? _drivingSession;
  PedestrianSession? _pedestrianSession;

  // Данные активных маршрутов (по ТЗ и туториалам Yandex MapKit)
  PolylineMapObject? _primaryRoutePolyline;
  PolylineMapObject? _alternativeRoutePolyline;
  PlacemarkMapObject? _routeFinishPlacemark;

  bool _isBuildingRoute = false;
  bool _isWalkingRoute = false; // false = Авто, true = Пешком
  bool _hasAlternative = false;

  String? _primaryRouteDistance;
  String? _primaryRouteDuration;
  String? _alternativeRouteDuration;

  final VoiceGuidanceService _voiceGuidance = VoiceGuidanceService();

  /// Последняя озвученная подсказка поворота: не повторяем её на каждом тике GPS
  TurnAnnouncement? _lastTurnAnnouncement;

  // Режим активной 3D навигации (как в Яндекс Навигаторе)
  static const double _sheetInitialExtent = 0.30;
  final DraggableScrollableController _sheetController = DraggableScrollableController();
  bool _isNavigating = false;

  /// Во время навигации камера следует за пользователем. Как только пользователь сам двинул карту
  /// (жест), слежение выключается, пока он не нажмёт кнопку возврата в панели навигации.
  bool _followUser = true;
  int _navStepIndex = 0;
  Timer? _navTrackingTimer;
  double _currentSpeedKmh = 0.0;
  double _currentHeading = 0.0;
  String _nextManeuverText = 'Двигайтесь по улице';
  String _nextManeuverDistanceText = '250 м';
  IconData _nextManeuverIcon = Icons.straight;
  List<Point> _currentRoutePoints = [];

  List<MapObject> _mapObjects = const [];
  int _refreshGeneration = 0;

  // Реальное сопровождение: позиция берётся у слоя геолокации Yandex MapKit (GPS устройства)
  Point? _lastFix;
  DateTime? _lastFixAt;
  bool _trackingBusy = false;
  int _offRouteStreak = 0;
  DateTime? _lastRerouteAt;
  static const _arrivalRadiusMeters = 40.0;
  static const _offRouteMeters = 60.0;
  static const _rerouteCooldown = Duration(seconds: 20);

  // Номер текущего запроса маршрута: ответ устаревшего запроса (переключили «пешком»/«авто», выбрали
  // другой салон, сбросили маршрут) игнорируется и не перезаписывает новый маршрут
  int _routeRequestId = 0;

  @override
  void initState() {
    super.initState();
    _deps = AppScope.read(context);
    _deps.appState.reviewChanges.addListener(_refreshRatings);
    unawaited(_loadSalons(selectInitial: true));
  }

  /// Отзыв оставили или изменили: рейтинги в карточках перечитываются, карта и выбор салона не сбрасываются
  Future<void> _refreshRatings() async {
    try {
      final salons = await _deps.catalog.getSalons(_filterParams);
      if (!mounted) return;
      setState(() {
        _salons = salons;
        final selected = _selectedSalon;
        if (selected != null) {
          _selectedSalon = salons.where((s) => s.id == selected.id).firstOrNull ?? selected;
        }
      });
    } on RepositoryException {
      // Остаются прежние числа
    }
  }

  /// Загрузка салонов по текущим фильтрам. Ответ на устаревший запрос отбрасывается.
  Future<void> _loadSalons({bool selectInitial = false}) async {
    final requestId = ++_salonsRequestId;
    setState(() {
      _salonsLoading = true;
      _salonsError = null;
    });
    try {
      final salons = await _deps.catalog.getSalons(_filterParams);
      if (!mounted || requestId != _salonsRequestId) return;
      setState(() {
        _salons = salons;
        _salonsLoading = false;
        if (selectInitial && widget.initialSalonId != null) {
          final found = salons.where((s) => s.id == widget.initialSalonId);
          if (found.isNotEmpty) _selectedSalon = found.first;
        }
      });
      await _refreshMapObjects();
      // Пришли с «На карте» из карточки салона — показываем его, когда данные загрузились
      final focus = _selectedSalon;
      if (selectInitial && focus != null && _mapController != null) {
        await _zoomToPoint(focus.point, zoom: 15.5);
      }
    } on RepositoryException catch (e) {
      if (!mounted || requestId != _salonsRequestId) return;
      setState(() {
        _salonsLoading = false;
        _salonsError = e;
      });
    }
  }

  @override
  void dispose() {
    _deps.appState.reviewChanges.removeListener(_refreshRatings);
    _sheetController.dispose();
    _navTrackingTimer?.cancel();
    _voiceGuidance.stop();
    _drivingSession?.close();
    _pedestrianSession?.close();
    super.dispose();
  }

  /// Обновление списка пинов и объектов на карте
  ///
  /// Метод вызывают параллельно (таймер навигации, тап по пину, GPS, маршрут), а внутри есть `await`.
  /// Поэтому новый список собирается локально и подставляется целиком, а результат устаревшего вызова
  /// отбрасывается (счётчик поколений): карта никогда не получает полусобранный список или дубли id.
  Future<void> _refreshMapObjects() async {
    final generation = ++_refreshGeneration;
    final next = <MapObject>[];

    // 1. Пин текущей геолокации пользователя (гарантированное отображение векторного Retina-пина)
    final userPin = await SalonPinHelper.getUserLocationPin();
    if (!mounted || generation != _refreshGeneration) return;
    next.add(
      PlacemarkMapObject(
        mapId: const MapObjectId('user_location_marker'),
        point: _userLocation,
        opacity: 1.0,
        zIndex: 10.0,
        icon: PlacemarkIcon.single(PlacemarkIconStyle(image: userPin, scale: 0.85)),
      ),
    );

    // 2. Стилизованные кастомные пины салонов (по категориям)
    for (final salon in _salons) {
      final isSelected = _selectedSalon?.id == salon.id;
      final pinDescriptor = await SalonPinHelper.getSalonMarker(salon, isSelected: isSelected);
      if (!mounted || generation != _refreshGeneration) return;

      next.add(
        PlacemarkMapObject(
          mapId: MapObjectId('salon_${salon.id}'),
          point: salon.point,
          opacity: 1.0,
          zIndex: isSelected ? 8.0 : 4.0,
          onTap: (PlacemarkMapObject self, Point point) {
            _onSalonPinTapped(salon);
          },
          icon: PlacemarkIcon.single(
            PlacemarkIconStyle(image: pinDescriptor, anchor: SalonPinHelper.salonMarkerAnchor, scale: isSelected ? 1.1 : 1.0),
          ),
        ),
      );
    }

    // 3. Линии маршрутов (основной и альтернативный)
    if (_alternativeRoutePolyline != null) {
      next.add(_alternativeRoutePolyline!);
    }
    if (_primaryRoutePolyline != null) {
      next.add(_primaryRoutePolyline!);
    }

    // 4. Финишная отметка маршрута
    if (_routeFinishPlacemark != null) {
      next.add(_routeFinishPlacemark!);
    }

    if (!mounted || generation != _refreshGeneration) return;
    setState(() => _mapObjects = next);
  }

  /// Тап по пину салона на карте
  void _onSalonPinTapped(SalonModel salon) {
    setState(() {
      _selectedSalon = salon;
    });

    _refreshMapObjects();
    _zoomToPoint(salon.point, zoom: 15.2);
  }

  /// Слой геолокации до первого GPS-фикса отдаёт точку (0, 0) — «позиции ещё нет». Её нельзя
  /// принимать за положение пользователя: маршрут от (0, 0) Яндекс не строит и отвечает «Network error».
  bool _isUsablePoint(Point? p) => p != null && (p.latitude.abs() > 0.0001 || p.longitude.abs() > 0.0001);

  /// Свежая позиция пользователя от слоя геолокации или `null`, если GPS-фикса ещё нет
  Future<Point?> _freshUserPoint() async {
    try {
      final target = (await _mapController?.getUserCameraPosition())?.target;
      return _isUsablePoint(target) ? target : null;
    } catch (_) {
      return null;
    }
  }

  /// Центрирование и анимация камеры
  Future<void> _zoomToPoint(Point point, {double zoom = 15.5}) async {
    if (_mapController == null) return;
    await _mapController!.moveCamera(
      CameraUpdate.newCameraPosition(CameraPosition(target: point, zoom: zoom)),
      animation: const MapAnimation(type: MapAnimationType.smooth, duration: 0.6),
    );
  }

  /// Можно ли пользоваться геолокацией: включена настройка и есть разрешение системы.
  /// Системное окно разрешения показывается здесь, при открытии карты, а не при запуске приложения.
  /// [showFeedback] — объяснить пользователю, почему геолокация недоступна (только по кнопке).
  Future<bool> _ensureLocationAccess({required bool showFeedback}) async {
    if (!AppScope.read(context).appState.useLocationEnabled) {
      if (showFeedback && mounted) {
        showAppSnack(context, 'Геолокация выключена в настройках приложения («Показывать салоны рядом со мной»).');
      }
      return false;
    }
    // Открытие карты спрашивает только впервые; повторный запрос после отказа — по явной кнопке пользователя
    var status = await _locationPermission.status();
    if (status == LocationPermissionStatus.notDetermined ||
        (showFeedback && status == LocationPermissionStatus.denied)) {
      status = await _locationPermission.request();
    }
    if (status == LocationPermissionStatus.granted) return true;
    if (showFeedback && mounted && status != LocationPermissionStatus.unsupported) {
      showAppSnack(context, 'Нет доступа к геолокации. Разрешите его в настройках телефона.');
    }
    return false;
  }

  /// Определение реальной геопозиции пользователя через Yandex MapKit UserLocation
  /// [showFeedback] — сообщать, если геопозицию определить не удалось (только по кнопке)
  Future<void> _detectAndCenterRealLocation({bool showFeedback = true}) async {
    if (_mapController == null) return;
    if (!await _ensureLocationAccess(showFeedback: showFeedback)) return;
    if (!mounted) return;

    try {
      await _mapController!.toggleUserLayer(visible: true, headingEnabled: true, autoZoomEnabled: false);
    } catch (_) {}

    for (int attempt = 0; attempt < 6; attempt++) {
      try {
        final userPos = await _mapController?.getUserCameraPosition();
        if (!mounted) return;
        if (userPos != null && _isUsablePoint(userPos.target)) {
          setState(() {
            _userLocation = userPos.target;
            _isRealGpsActive = true;
          });
          await _zoomToPoint(_userLocation, zoom: 16.0);
          await _refreshMapObjects();
          return;
        }
      } catch (_) {}
      await Future.delayed(const Duration(milliseconds: 500));
      if (!mounted) return;
    }

    // Если всё еще null (в симуляторе или пока GPS ищет сигнал)
    await _zoomToPoint(_userLocation, zoom: 15.0);
    await _refreshMapObjects();
    if (!mounted || !showFeedback) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Не удалось определить местоположение — показываем центр Ташкента.'),
        duration: Duration(seconds: 3),
      ),
    );
  }

  /// Кадрирование камеры для отображения маршрута целиком (Bounds)
  Future<void> _fitRouteBounds(Point p1, Point p2) async {
    if (_mapController == null) return;

    final minLat = math.min(p1.latitude, p2.latitude);
    final maxLat = math.max(p1.latitude, p2.latitude);
    final minLon = math.min(p1.longitude, p2.longitude);
    final maxLon = math.max(p1.longitude, p2.longitude);

    final center = Point(latitude: (minLat + maxLat) / 2, longitude: (minLon + maxLon) / 2);

    final dLat = (maxLat - minLat).abs();
    final dLon = (maxLon - minLon).abs();
    final maxDelta = math.max(dLat, dLon);

    double zoom = 14.0;
    if (maxDelta > 0.08) {
      zoom = 11.6;
    } else if (maxDelta > 0.04) {
      zoom = 12.6;
    } else if (maxDelta > 0.02) {
      zoom = 13.6;
    } else if (maxDelta > 0.01) {
      zoom = 14.5;
    } else {
      zoom = 15.3;
    }

    await _mapController!.moveCamera(
      CameraUpdate.newCameraPosition(CameraPosition(target: center, zoom: zoom)),
      animation: const MapAnimation(type: MapAnimationType.smooth, duration: 0.8),
    );
  }

  /// Построение маршрутов по официальной документации Yandex MapKit (map_routing & map_routes)
  Future<void> _buildRouteToSalon(SalonModel salon, {required bool isWalking}) async {
    final requestId = ++_routeRequestId;
    bool isStale() => !mounted || requestId != _routeRequestId;

    // 1. Отменяем и закрываем предыдущую сессию по документации Yandex MapKit
    await _drivingSession?.cancel();
    await _drivingSession?.close();
    _drivingSession = null;

    await _pedestrianSession?.cancel();
    await _pedestrianSession?.close();
    _pedestrianSession = null;
    if (isStale()) return;

    setState(() {
      _isBuildingRoute = true;
      _isWalkingRoute = isWalking;
    });

    // Старт маршрута — реальная позиция, если GPS-фикс есть; иначе последняя известная (по умолчанию центр Ташкента)
    final fresh = await _freshUserPoint();
    if (isStale()) return;
    if (fresh != null) _userLocation = fresh;

    List<Point> primaryPoints = [];
    List<Point> alternativePoints = [];
    String? distanceText;
    String? durationText;
    String? altDurationText;

    // 2. Запрос к роутеру Yandex MapKit (Driving или Pedestrian)
    try {
      if (isWalking) {
        // Пешеходная маршрутизация YMKPedestrianRouter (YandexPedestrian)
        final sessionWithResult = await YandexPedestrian.requestRoutes(
          points: [
            RequestPoint(point: _userLocation, requestPointType: RequestPointType.wayPoint),
            RequestPoint(point: salon.point, requestPointType: RequestPointType.wayPoint),
          ],
          fitnessOptions: const FitnessOptions(avoidSteep: false, avoidStairs: false),
          timeOptions: TimeOptions(departureTime: DateTime.now()),
        );
        if (isStale()) {
          // Запрос уже не нужен: сессию, пришедшую с опозданием, закрываем и ничего не рисуем
          unawaited(sessionWithResult.$1.close());
          return;
        }
        _pedestrianSession = sessionWithResult.$1;
        final result = await sessionWithResult.$2;
        if (isStale()) return;

        if (result.error != null) {
          debugPrint('YandexPedestrian error: ${result.error}');
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Маршрут пешком: ${result.error}')));
          }
        } else if (result.routes != null && result.routes!.isNotEmpty) {
          final first = result.routes!.first;
          primaryPoints = first.geometry.points;
          final weight = first.metadata.weight;
          distanceText = weight.walkingDistance.text;
          durationText = '${weight.time.text} пешком';

          if (result.routes!.length > 1) {
            final second = result.routes![1];
            alternativePoints = second.geometry.points;
            altDurationText = '${second.metadata.weight.time.text} пешком';
          }
        }
      } else {
        // Автомобильная маршрутизация YMKDrivingRouter (YandexDriving)
        final sessionWithResult = await YandexDriving.requestRoutes(
          points: [
            RequestPoint(point: _userLocation, requestPointType: RequestPointType.wayPoint),
            RequestPoint(point: salon.point, requestPointType: RequestPointType.wayPoint),
          ],
          drivingOptions: const DrivingOptions(
            routesCount: 2, // Основной и альтернативный варианты
            avoidanceFlags: DrivingAvoidanceFlags(),
          ),
        );
        if (isStale()) {
          unawaited(sessionWithResult.$1.close());
          return;
        }
        _drivingSession = sessionWithResult.$1;
        final result = await sessionWithResult.$2;
        if (isStale()) return;

        if (result.error != null) {
          debugPrint('YandexDriving error: ${result.error}');
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Маршрут на авто: ${result.error}')));
          }
        } else if (result.routes != null && result.routes!.isNotEmpty) {
          final first = result.routes![0];
          primaryPoints = first.geometry.points;
          distanceText = first.metadata.weight.distance.text;
          durationText = '${first.metadata.weight.timeWithTraffic.text} (с пробками)';

          if (result.routes!.length > 1) {
            final second = result.routes![1];
            alternativePoints = second.geometry.points;
            altDurationText = second.metadata.weight.timeWithTraffic.text;
          }
        }
      }
    } catch (e) {
      debugPrint('Routing exception: $e');
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Ошибка построения маршрута Yandex MapKit: $e')));
      }
    }

    if (isStale()) return;
    if (primaryPoints.isEmpty) {
      setState(() {
        _isBuildingRoute = false;
      });
      return;
    }

    // 3. Создаем полилинии маршрутов строго по геометрии Yandex MapKit
    final primaryPolyline = PolylineMapObject(
      mapId: const MapObjectId('route_primary'),
      polyline: Polyline(points: primaryPoints),
      strokeColor: isWalking ? const Color(0xFF247659) : AppColors.primary,
      strokeWidth: 6.0,
      outlineColor: Colors.white,
      outlineWidth: 2.0,
      zIndex: 10.0,
    );

    // Альтернативный маршрут: приглушенный цвет, кликабелен для смены
    PolylineMapObject? alternativePolyline;
    if (alternativePoints.isNotEmpty) {
      alternativePolyline = PolylineMapObject(
        mapId: const MapObjectId('route_alternative'),
        polyline: Polyline(points: alternativePoints),
        strokeColor: const Color(0xFFB4A8BA),
        strokeWidth: 4.5,
        outlineColor: Colors.white,
        outlineWidth: 1.5,
        zIndex: 8.0,
        onTap: (PolylineMapObject self, Point p) {
          _swapActiveRoute();
        },
      );
    }

    // Финишная отметка
    final finishIcon = await SalonPinHelper.getSalonMarker(salon, isSelected: true);
    if (isStale()) return;

    final finishPlacemark = PlacemarkMapObject(
      mapId: const MapObjectId('route_finish_placemark'),
      point: salon.point,
      zIndex: 12.0,
      icon: PlacemarkIcon.single(
        PlacemarkIconStyle(image: finishIcon, anchor: SalonPinHelper.salonMarkerAnchor, scale: 1.1),
      ),
    );

    setState(() {
      _isBuildingRoute = false;
      _primaryRoutePolyline = primaryPolyline;
      _alternativeRoutePolyline = alternativePolyline;
      _routeFinishPlacemark = finishPlacemark;
      _primaryRouteDistance = distanceText;
      _primaryRouteDuration = durationText;
      _alternativeRouteDuration = altDurationText;
      _hasAlternative = alternativePoints.isNotEmpty;
      _currentRoutePoints = primaryPoints;
    });

    await _refreshMapObjects();
    if (isStale()) return;
    await _fitRouteBounds(_userLocation, salon.point);
  }

  /// Переключение между основным и альтернативным маршрутом (по tutorial: map_routes.html)
  void _swapActiveRoute() {
    if (_primaryRoutePolyline == null || _alternativeRoutePolyline == null) return;

    final tempPolyline = _primaryRoutePolyline!.polyline;
    final tempDuration = _primaryRouteDuration;

    setState(() {
      _primaryRoutePolyline = _primaryRoutePolyline!.copyWith(polyline: _alternativeRoutePolyline!.polyline);
      _alternativeRoutePolyline = _alternativeRoutePolyline!.copyWith(polyline: tempPolyline);
      _primaryRouteDuration = _alternativeRouteDuration;
      _alternativeRouteDuration = tempDuration;
      _currentRoutePoints = _primaryRoutePolyline!.polyline.points;
    });

    _refreshMapObjects();
  }

  /// Сброс текущего маршрута
  void _clearRoute() {
    _routeRequestId++; // запрос маршрута, который ещё идёт, больше не нужен
    _stopNavigationMode(isCompleted: false);
    _drivingSession?.close();
    _drivingSession = null;
    _pedestrianSession?.close();
    _pedestrianSession = null;

    setState(() {
      _isBuildingRoute = false;
      _primaryRoutePolyline = null;
      _alternativeRoutePolyline = null;
      _routeFinishPlacemark = null;
      _primaryRouteDistance = null;
      _primaryRouteDuration = null;
      _alternativeRouteDuration = null;
      _hasAlternative = false;
      _isWalkingRoute = false;
      _currentRoutePoints = [];
    });

    _refreshMapObjects();
  }

  /// Расчет азимута (направления в градусах 0-360) между двумя координатами
  double _calculateBearing(Point from, Point to) {
    final lat1 = from.latitude * math.pi / 180.0;
    final lon1 = from.longitude * math.pi / 180.0;
    final lat2 = to.latitude * math.pi / 180.0;
    final lon2 = to.longitude * math.pi / 180.0;
    final dLon = lon2 - lon1;

    final y = math.sin(dLon) * math.cos(lat2);
    final x = math.cos(lat1) * math.sin(lat2) - math.sin(lat1) * math.cos(lat2) * math.cos(dLon);
    final radians = math.atan2(y, x);
    return (radians * 180.0 / math.pi + 360.0) % 360.0;
  }

  /// Расчет расстояния в метрах (формула Haversine)
  double _calculateDistanceMeters(Point p1, Point p2) {
    const earthRadius = 6371000.0; // метры
    final dLat = (p2.latitude - p1.latitude) * math.pi / 180.0;
    final dLon = (p2.longitude - p1.longitude) * math.pi / 180.0;
    final a =
        math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(p1.latitude * math.pi / 180.0) *
            math.cos(p2.latitude * math.pi / 180.0) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);
    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return earthRadius * c;
  }

  /// Запуск режима активной 3D навигации по РЕАЛЬНОЙ геопозиции устройства.
  /// Позиция берётся у слоя геолокации MapKit и опрашивается раз в секунду; без GPS-фикса навигация не стартует.
  /// (В симуляторе iOS: Features → Location → City Run / Freeway Drive — позиция будет двигаться.)
  Future<void> _startNavigationMode() async {
    if (_currentRoutePoints.isEmpty || _isNavigating) return;
    if (!await _ensureLocationAccess(showFeedback: true)) return;
    final controller = _mapController;
    if (controller == null || !mounted) return;

    CameraPosition? fix;
    try {
      fix = await controller.getUserCameraPosition();
    } catch (_) {}
    if (!mounted) return;
    if (fix == null || !_isUsablePoint(fix.target)) {
      showAppSnack(context, 'Не удаётся определить ваше местоположение. Включите GPS и выйдите на открытое место.');
      return;
    }

    final start = fix.target;
    final startIndex = _locateOnRoute(start, from: 0, window: _currentRoutePoints.length).index;
    // Начальный азимут: курс устройства, а если его нет — направление на следующую точку маршрута
    var heading = fix.azimuth;
    if (heading == 0.0 && startIndex + 1 < _currentRoutePoints.length) {
      heading = _calculateBearing(start, _currentRoutePoints[startIndex + 1]);
    }

    setState(() {
      _userLocation = start;
      _isRealGpsActive = true;
      _isNavigating = true;
      _followUser = true;
      _navStepIndex = startIndex;
      _currentHeading = heading;
      _currentSpeedKmh = 0.0;
      _offRouteStreak = 0;
    });
    _lastFix = start;
    _lastFixAt = DateTime.now();

    unawaited(
      controller.moveCamera(
        CameraUpdate.newCameraPosition(CameraPosition(target: start, zoom: 17.8, tilt: 55.0, azimuth: heading)),
        animation: const MapAnimation(type: MapAnimationType.smooth, duration: 1.2),
      ),
    );
    _lastTurnAnnouncement = null;
    _voiceGuidance.speak('Маршрут построен');
    _updateNextManeuver(_navStepIndex);

    _navTrackingTimer?.cancel();
    _navTrackingTimer = Timer.periodic(const Duration(seconds: 1), (_) => unawaited(_trackPosition()));
  }

  /// Ближайшая к [point] точка маршрута в окне [window] точек начиная с [from] и расстояние до неё
  ({int index, double distance}) _locateOnRoute(Point point, {required int from, required int window}) {
    var bestIndex = from.clamp(0, _currentRoutePoints.length - 1);
    var bestDistance = double.infinity;
    final end = math.min(_currentRoutePoints.length, from + window);
    for (var i = from; i < end; i++) {
      final d = _calculateDistanceMeters(point, _currentRoutePoints[i]);
      if (d < bestDistance) {
        bestDistance = d;
        bestIndex = i;
      }
    }
    return (index: bestIndex, distance: bestDistance);
  }

  /// Один шаг сопровождения: реальная позиция → скорость, курс, прогресс по маршруту, прибытие, уход с маршрута
  Future<void> _trackPosition() async {
    if (!mounted || !_isNavigating || _trackingBusy) return;
    _trackingBusy = true;
    try {
      final fix = await _mapController?.getUserCameraPosition();
      if (!mounted || !_isNavigating || fix == null || !_isUsablePoint(fix.target)) {
        return; // нет фикса — остаёмся на последней точке
      }
      final point = fix.target;
      final now = DateTime.now();

      var speed = _currentSpeedKmh;
      var heading = _currentHeading;
      final previous = _lastFix;
      final previousAt = _lastFixAt;
      if (previous != null && previousAt != null) {
        final meters = _calculateDistanceMeters(previous, point);
        final seconds = now.difference(previousAt).inMilliseconds / 1000.0;
        if (seconds > 0.2) {
          final instant = meters / seconds * 3.6;
          speed = _currentSpeedKmh * 0.5 + instant * 0.5; // сглаживание шума GPS
        }
        // Курс меняем только при заметном перемещении: на месте GPS «дрожит»
        if (meters >= 3.0) heading = _calculateBearing(previous, point);
      }
      _lastFix = point;
      _lastFixAt = now;

      // Прогресс по маршруту: ищем ближайшую точку впереди (и немного позади — из-за шума GPS)
      final from = math.max(0, _navStepIndex - 3);
      final located = _locateOnRoute(point, from: from, window: 60);
      final destination = _selectedSalon?.point;
      final toDestination = destination == null ? double.infinity : _calculateDistanceMeters(point, destination);

      setState(() {
        _userLocation = point;
        _isRealGpsActive = true;
        _currentHeading = heading;
        _currentSpeedKmh = speed < 1.0 ? 0.0 : speed;
        if (located.index > _navStepIndex) _navStepIndex = located.index;
      });

      if (toDestination <= _arrivalRadiusMeters) {
        _voiceGuidance.speak('Вы прибыли в салон ${_selectedSalon?.name ?? ""}');
        _stopNavigationMode(isCompleted: true);
        return;
      }

      // Камера следует за пользователем в 3D, пока он сам не сдвинул карту
      if (_followUser) {
        unawaited(
          _mapController?.moveCamera(
            CameraUpdate.newCameraPosition(CameraPosition(target: point, zoom: 17.8, tilt: 55.0, azimuth: heading)),
            animation: const MapAnimation(type: MapAnimationType.smooth, duration: 1.0),
          ),
        );
      }
      _updateNextManeuver(_navStepIndex);
      unawaited(_refreshMapObjects());

      // Ушли с маршрута: несколько подряд измерений далеко от линии — перестраиваем от текущей позиции
      _offRouteStreak = located.distance > _offRouteMeters ? _offRouteStreak + 1 : 0;
      final cooledDown = _lastRerouteAt == null || now.difference(_lastRerouteAt!) > _rerouteCooldown;
      if (_offRouteStreak >= 4 && cooledDown && _selectedSalon != null) {
        await _rerouteFromCurrentPosition(_selectedSalon!);
      }
    } catch (_) {
      // Сбой одного опроса не должен останавливать навигацию
    } finally {
      _trackingBusy = false;
    }
  }

  Future<void> _rerouteFromCurrentPosition(SalonModel salon) async {
    _lastRerouteAt = DateTime.now();
    _offRouteStreak = 0;
    _voiceGuidance.speak('Вы отклонились от маршрута. Перестраиваю.');
    await _buildRouteToSalon(salon, isWalking: _isWalkingRoute);
    if (!mounted || !_isNavigating) return;
    setState(() => _navStepIndex = 0);
    _lastTurnAnnouncement = null;
    _updateNextManeuver(0);
    if (_followUser) _recenterNavigationCamera();
  }

  /// Обновление карточки следующего маневра и озвучки поворотов
  void _updateNextManeuver(int currentIndex) {
    if (_currentRoutePoints.length <= currentIndex + 1) {
      _nextManeuverText = 'Пункт назначения';
      _nextManeuverDistanceText = '0 м';
      _nextManeuverIcon = Icons.flag;
      return;
    }

    int turnIndex = -1;
    double turnBearing = _currentHeading;
    double distToTurn = 0.0;

    for (int i = currentIndex; i < _currentRoutePoints.length - 1; i++) {
      distToTurn += _calculateDistanceMeters(_currentRoutePoints[i], _currentRoutePoints[i + 1]);
      final b1 = _calculateBearing(_currentRoutePoints[i], _currentRoutePoints[i + 1]);
      if (i + 2 < _currentRoutePoints.length) {
        final b2 = _calculateBearing(_currentRoutePoints[i + 1], _currentRoutePoints[i + 2]);
        final diff = (b2 - b1 + 540) % 360 - 180;
        if (diff.abs() > 25) {
          turnIndex = i + 1;
          turnBearing = diff;
          break;
        }
      }
    }

    if (turnIndex != -1) {
      final isRight = turnBearing > 0;
      _nextManeuverIcon = isRight ? Icons.turn_right : Icons.turn_left;
      _nextManeuverDistanceText = distToTurn > 1000
          ? '${(distToTurn / 1000).toStringAsFixed(1)} км'
          : '${distToTurn.round()} м';
      _nextManeuverText = isRight ? 'Поворот направо' : 'Поворот налево';

      // Озвучка при приближении к повороту
      final toSpeak = announcementToSpeak(turnIndex: turnIndex, distanceMeters: distToTurn, last: _lastTurnAnnouncement);
      if (toSpeak != null) {
        _lastTurnAnnouncement = toSpeak;
        final turn = isRight ? 'направо' : 'налево';
        _voiceGuidance.speak(toSpeak.stage == TurnStage.far ? 'Через 150 метров поверните $turn' : 'Поверните $turn');
      }
    } else {
      _nextManeuverIcon = Icons.straight;
      _nextManeuverDistanceText = 'Прямо';
      _nextManeuverText = 'Двигайтесь по улице';
    }
  }

  /// Центрирование камеры в 3D ракурсе позади пользователя (и возврат к слежению за ним)
  void _recenterNavigationCamera() {
    if (!_followUser && mounted) setState(() => _followUser = true);
    _mapController?.moveCamera(
      CameraUpdate.newCameraPosition(
        CameraPosition(target: _userLocation, zoom: 17.8, tilt: 55.0, azimuth: _currentHeading),
      ),
      animation: const MapAnimation(type: MapAnimationType.smooth, duration: 0.8),
    );
  }

  /// Остановка режима навигации и сброс камеры в 2D обзор
  void _stopNavigationMode({bool isCompleted = false}) {
    _navTrackingTimer?.cancel();
    _navTrackingTimer = null;
    _lastTurnAnnouncement = null;
    _voiceGuidance.stop();

    final lastPoint = _userLocation;
    setState(() {
      _isNavigating = false;
      _followUser = true;
      _currentSpeedKmh = 0.0;
    });

    _mapController?.moveCamera(
      CameraUpdate.newCameraPosition(CameraPosition(target: lastPoint, zoom: 15.5, tilt: 0.0, azimuth: 0.0)),
      animation: const MapAnimation(type: MapAnimationType.smooth, duration: 1.0),
    );

    if (isCompleted && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppColors.primary,
          content: Text('Вы успешно прибыли в салон ${_selectedSalon?.name ?? ""}!'),
        ),
      );
    }

    _refreshMapObjects();
  }

  /// Открытие модального окна фильтров
  void _openFilters() {
    SearchFilterModal.show(
      context: context,
      currentParams: _filterParams,
      onApply: (params) {
        setState(() {
          _filterParams = params;
          _selectedCategoryIndex = 0;
        });
        unawaited(_loadSalons());
      },
    );
  }

  /// Фильтрация по категории табов сверху
  void _onCategorySelected(int index) {
    setState(() {
      _selectedCategoryIndex = index;
      final category = _categories[index];

      _filterParams = _filterParams.copyWith(
        serviceCategory: category == 'Все' ? null : category,
        clearCategory: category == 'Все',
      );
    });

    unawaited(_loadSalons());
  }

  @override
  Widget build(BuildContext context) {
    // Нижний бар — штатный bottomNavigationBar, тело карты заканчивается над ним,
    // поэтому нужен только небольшой отступ (+ системный, если бар скрыт).
    final bottomNavOffset = MediaQuery.paddingOf(context).bottom + 12.0;

    return TickerModeListener(
      onChanged: _onVisibilityChanged,
      child: Scaffold(
        body: Stack(
          children: [
            // 1. Полноценная карта YandexMap с поддержкой UserLocationLayer
            YandexMap(
              nightModeEnabled: AppColors.isDark,
              mapObjects: _mapObjects,
              onMapCreated: (YandexMapController controller) async {
                _mapController = controller;

                // Автоматически включаем отображение пробок на карте
                try {
                  await controller.toggleTrafficLayer(visible: true);
                } catch (_) {}

                // Слой пользователя включаем, только если разрешена настройка и дано разрешение системы
                final useLocation = await _ensureLocationAccess(showFeedback: false);
                if (!mounted) return;

                if (useLocation) {
                  try {
                    await controller.toggleUserLayer(visible: true, headingEnabled: true, autoZoomEnabled: false);
                  } catch (_) {}
                }

                // Пришли с «На карте» из карточки салона — показываем этот салон, а не пользователя.
                // Решаем по `initialSalonId`, а не по `_selectedSalon`: салоны могут ещё не загрузиться,
                // и тогда камеру потом всё равно наведёт `_loadSalons`, когда данные придут.
                final focus = _selectedSalon;
                final openedForSalon = widget.initialSalonId != null;
                if (focus != null || !openedForSalon) {
                  await controller.moveCamera(
                    CameraUpdate.newCameraPosition(
                      CameraPosition(target: focus?.point ?? _userLocation, zoom: focus != null ? 15.5 : 13.5),
                    ),
                  );
                }

                if (useLocation && !openedForSalon) {
                  _detectAndCenterRealLocation(showFeedback: false);
                }
              },
              onCameraPositionChanged: (position, reason, finished) {
                // Пользователь сам двигает карту во время навигации — перестаём тянуть камеру к нему
                if (_isNavigating && _followUser && reason == CameraUpdateReason.gestures && mounted) {
                  setState(() => _followUser = false);
                }
              },
              onUserLocationAdded: (UserLocationView view) async {
                if (mounted && _isUsablePoint(view.pin.point)) {
                  setState(() {
                    _userLocation = view.pin.point;
                    _isRealGpsActive = true;
                  });
                  _refreshMapObjects();
                }
                return view.copyWith(
                  pin: view.pin.copyWith(opacity: 1.0),
                  arrow: view.arrow.copyWith(opacity: 1.0),
                  accuracyCircle: view.accuracyCircle.copyWith(
                    fillColor: AppColors.primary.withValues(alpha: 0.15),
                    strokeColor: AppColors.primary.withValues(alpha: 0.5),
                  ),
                );
              },
            ),

            // 2. Верхняя шапка с поиском и фильтрами (или HUD навигации)
            if (!_isNavigating)
              Positioned(top: 0, left: 0, right: 0, child: _buildHeader(context))
            else
              _buildNavigationTopHud(context),

            // 3–4. Кнопка геопозиции и мини-окно выбранного салона: кнопка всегда лежит над карточкой
            if (!_isNavigating && _selectedSalon != null)
              Positioned(
                left: 16,
                right: 16,
                bottom: bottomNavOffset,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [_buildMapControls(), const SizedBox(height: 12), _buildSalonMiniWindow(_selectedSalon!)],
                ),
              ),

            // Кнопка геопозиции без выбранного салона: едет вместе с выдвижным списком
            if (!_isNavigating && _selectedSalon == null)
              Positioned.fill(
                child: LayoutBuilder(
                  builder: (context, box) => ListenableBuilder(
                    listenable: _sheetController,
                    builder: (context, _) {
                      final extent = _sheetController.isAttached ? _sheetController.size : _sheetInitialExtent;
                      // не выше верхней шапки и не ниже безопасной зоны
                      final maxBottom = box.maxHeight - MediaQuery.paddingOf(context).top - 190;
                      final bottom = (box.maxHeight * extent + 12).clamp(
                        bottomNavOffset,
                        maxBottom < bottomNavOffset ? bottomNavOffset : maxBottom,
                      );
                      return Stack(
                        children: [Positioned(right: 16, bottom: bottom, child: _buildMapControls())],
                      );
                    },
                  ),
                ),
              ),

            // 5. Нижний HUD навигатора со спидометром
            if (_isNavigating) _buildNavigationBottomHud(context),

            // 6. Выдвижной нижний список (когда салон не выбран и нет навигации)
            if (!_isNavigating && _selectedSalon == null) _buildDraggableSalonsList(bottomNavOffset),
          ],
        ),
      ),
    );
  }

  /// Вкладка карты скрыта (переключились на другую): навигацию, голос и опрос GPS останавливаем
  void _onVisibilityChanged(bool visible) {
    if (!visible && _isNavigating) _stopNavigationMode();
  }

  /// Верхняя панель: круглые кнопки по краям и плашка «Салоны рядом» в центре, ниже категории (как в Aphra)
  Widget _buildHeader(BuildContext context) {
    final statusColor = _isRealGpsActive ? AppColors.success : AppColors.muted;
    return Padding(
      padding: EdgeInsets.only(top: MediaQuery.of(context).padding.top + 8, bottom: 12),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SizedBox(
              height: 72,
              child: Row(
                children: [
                  _buildRoundAction(icon: Icons.arrow_back_rounded, onPressed: widget.onBack),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Container(
                        height: 68,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(32),
                          color: AppColors.isDark ? AppColors.surface.withValues(alpha: 0.94) : null,
                          gradient: AppColors.isDark
                              ? null
                              : const LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: [Color(0xE8FFF9FC), Color(0xDAFFF0F8), Color(0xE4FFF9FC)],
                                ),
                          boxShadow: AppColors.isDark
                              ? null
                              : const [BoxShadow(color: Color(0x5CFFB6DC), blurRadius: 25, spreadRadius: 4)],
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                'Салоны рядом',
                                style: TextStyle(
                                  color: AppColors.ink,
                                  fontSize: 22,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -.4,
                                ),
                              ),
                            ),
                            const SizedBox(height: 3),
                            GestureDetector(
                              // При ошибке тап по подзаголовку повторяет загрузку
                              onTap: _salonsError != null ? () => unawaited(_loadSalons()) : null,
                              behavior: HitTestBehavior.opaque,
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      _salonsLoading
                                          ? 'Загружаем салоны…'
                                          : _salonsError != null
                                          ? 'Не удалось загрузить · Повторить'
                                          : _isRealGpsActive
                                          ? 'GPS активен (${Formatters.plural(_salons.length, 'салон', 'салона', 'салонов')})'
                                          : 'Ташкент (${Formatters.plural(_salons.length, 'салон', 'салона', 'салонов')})',
                                      style: TextStyle(color: statusColor, fontSize: 14, fontWeight: FontWeight.w500),
                                    ),
                                    const SizedBox(width: 2),
                                    Icon(
                                      Icons.location_on_rounded,
                                      color: _isRealGpsActive ? AppColors.success : AppColors.primaryBright,
                                      size: 17,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  _buildRoundAction(
                    icon: Icons.tune_rounded,
                    onPressed: _openFilters,
                    active: _filterParams.hasActiveFilters,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          // Список категорий
          SizedBox(
            height: 42,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              clipBehavior: Clip.none,
              scrollDirection: Axis.horizontal,
              itemCount: _categories.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final isSelected = index == _selectedCategoryIndex;
                return Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () => _onCategorySelected(index),
                    borderRadius: BorderRadius.circular(999),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 15),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: isSelected ? AppColors.primary : AppColors.surface,
                        borderRadius: BorderRadius.circular(999),
                        boxShadow: const [BoxShadow(color: Color(0x12000000), blurRadius: 8, offset: Offset(0, 3))],
                      ),
                      child: Text(
                        _categories[index],
                        style: TextStyle(
                          color: isSelected ? Colors.white : AppColors.ink,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  /// Круглая белая кнопка над картой; [active] — розовая (например, включены фильтры)
  Widget _buildRoundAction({
    required IconData icon,
    required VoidCallback onPressed,
    bool active = false,
    Color? iconColor,
  }) {
    return Material(
      color: active ? AppColors.primary : AppColors.surface,
      elevation: 5,
      shadowColor: const Color(0x1AEB78B5),
      shape: const CircleBorder(),
      child: InkWell(
        onTap: onPressed,
        customBorder: const CircleBorder(),
        child: SizedBox(
          width: 48,
          height: 48,
          child: Icon(icon, size: 25, color: active ? Colors.white : (iconColor ?? AppColors.ink)),
        ),
      ),
    );
  }

  /// Кнопка управления картой (центрирование геопозиции пользователя)
  Widget _buildMapControls() {
    return _buildRoundAction(
      icon: Icons.my_location_rounded,
      iconColor: AppColors.primaryBright,
      onPressed: () => _detectAndCenterRealLocation(),
    );
  }

  /// Интерактивное МИНИ-ОКНО выбранного салона (по образцу карточки салона на карте Aphra)
  Widget _buildSalonMiniWindow(SalonModel salon) {
    final isRouteActive = _primaryRoutePolyline != null;
    final secondary = TextStyle(color: AppColors.muted, fontSize: 14, height: 1.25);

    return Material(
      color: Colors.transparent,
      child: Container(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(28),
          boxShadow: const [BoxShadow(color: Color(0x290D172A), blurRadius: 24, offset: Offset(0, 8))],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Хедер карточки
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: Image.asset(
                    salon.imageAsset,
                    width: 80,
                    height: 80,
                    fit: BoxFit.cover,
                    cacheWidth: 300,
                    errorBuilder: (_, _, _) => Container(
                      width: 80,
                      height: 80,
                      color: AppColors.primaryTint,
                      child: const Icon(Icons.storefront, color: AppColors.primary, size: 30),
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        salon.name,
                        style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AppColors.ink),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 5),
                      Row(
                        children: [
                          const Icon(Icons.star_rounded, color: AppColors.primaryBright, size: 21),
                          const SizedBox(width: 3),
                          Text(
                            salon.rating.toString(),
                            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16, color: AppColors.ink),
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              '(${Formatters.reviews(salon.reviewsCount)})',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: secondary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(Icons.location_on_outlined, size: 19, color: AppColors.muted),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              '${salon.district} район · ${salon.address}',
                              style: secondary,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: Icon(Icons.close_rounded, color: AppColors.muted, size: 22),
                  visualDensity: VisualDensity.compact,
                  onPressed: () {
                    setState(() {
                      _selectedSalon = null;
                      _clearRoute();
                    });
                    _refreshMapObjects();
                  },
                ),
              ],
            ),

            const SizedBox(height: 12),

            // Чипсы статусов
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                InfoChip.hours(salon.workingHours),
                if (salon.creditsAccepted && salon.minCredits > 0) InfoChip.price('💳 ${salon.minCredits} кр.'),
                if (salon.onlyWomen)
                  InfoChip(
                    label: '🌸 Faqat ayollar',
                    background: AppColors.soft(const Color(0xFFF3E8FF)),
                    foreground: AppColors.onSoft(const Color(0xFF7E22CE)),
                  ),
                if (salon.homeVisit)
                  InfoChip(
                    label: '🚗 Uyga chiqish',
                    background: AppColors.soft(const Color(0xFFE0F2FE)),
                    foreground: AppColors.onSoft(const Color(0xFF0369A1)),
                  ),
              ],
            ),

            const SizedBox(height: 10),

            // Услуги
            Text(
              salon.services,
              style: TextStyle(fontSize: 12, color: AppColors.muted),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),

            const SizedBox(height: 14),

            // Выбор типа маршрута Yandex MapKit: Авто или Пешком
            Row(
              children: [
                Expanded(
                  child: _buildRouteTypeButton(
                    salon: salon,
                    isWalking: false,
                    label: 'На авто',
                    icon: Icons.directions_car,
                    isActive: isRouteActive && !_isWalkingRoute,
                    isLoading: _isBuildingRoute && !_isWalkingRoute,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _buildRouteTypeButton(
                    salon: salon,
                    isWalking: true,
                    label: 'Пешком',
                    icon: Icons.directions_walk,
                    isActive: isRouteActive && _isWalkingRoute,
                    isLoading: _isBuildingRoute && _isWalkingRoute,
                  ),
                ),
                if (isRouteActive) ...[
                  const SizedBox(width: 8),
                  Material(
                    color: AppColors.soft(const Color(0xFFFDECEC)),
                    shape: const CircleBorder(),
                    child: InkWell(
                      onTap: _clearRoute,
                      customBorder: const CircleBorder(),
                      child: SizedBox.square(
                        dimension: 46,
                        child: Icon(Icons.close_rounded, color: AppColors.onSoft(AppColors.error), size: 20),
                      ),
                    ),
                  ),
                ],
              ],
            ),

            // Информационный блок рассчитанного маршрута
            if (isRouteActive) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: AppColors.canvas,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          child: Row(
                            children: [
                              Icon(
                                _isWalkingRoute ? Icons.directions_walk : Icons.directions_car,
                                size: 16,
                                color: _isWalkingRoute ? AppColors.success : AppColors.primary,
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  _primaryRouteDuration ?? 'Маршрут построен',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.ink,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          _primaryRouteDistance ?? salon.distance,
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.muted),
                        ),
                      ],
                    ),
                    if (_hasAlternative && !_isWalkingRoute) ...[
                      const SizedBox(height: 6),
                      InkWell(
                        onTap: _swapActiveRoute,
                        child: Row(
                          children: [
                            const Icon(Icons.alt_route, size: 14, color: AppColors.primary),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                '2-й вариант (${_alternativeRouteDuration ?? ""}) · нажмите, чтобы переключить',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11,
                                  color: AppColors.primaryText,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],

            const SizedBox(height: 12),

            // Кнопка перехода к активной навигации или записи
            if (isRouteActive) ...[
              Row(
                children: [
                  Expanded(
                    flex: 4,
                    child: AppGradientButton(
                      text: _isWalkingRoute ? 'Пойти' : 'Поехали',
                      icon: const Icon(Icons.navigation_rounded, color: Colors.white, size: 18),
                      height: 52,
                      onPressed: _startNavigationMode,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 3,
                    child: OutlinedButton(
                      onPressed: () => widget.onSelectSalon(salon.id),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.primaryBright,
                        side: BorderSide(color: AppColors.isDark ? AppColors.primary : const Color(0xFFFFB9DF)),
                        minimumSize: const Size.fromHeight(52),
                        shape: const StadiumBorder(),
                      ),
                      child: const Text(
                        'Записаться',
                        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ],
              ),
            ] else ...[
              AppGradientButton(
                text: 'Записаться в салон',
                height: 52,
                onPressed: () => widget.onSelectSalon(salon.id),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// Верхний HUD активного навигатора (карточка маневра, звук и завершение)
  Widget _buildNavigationTopHud(BuildContext context) {
    return Positioned(
      top: MediaQuery.of(context).padding.top + 8,
      left: 16,
      right: 16,
      child: Material(
        color: Colors.transparent,
        child: Container(
          // Тёмная плашка ради читаемости в пути; скругления и акценты — как в Aphra
          padding: const EdgeInsets.fromLTRB(12, 12, 8, 12),
          decoration: BoxDecoration(
            color: const Color(0xFF1B1B20),
            borderRadius: BorderRadius.circular(28),
            boxShadow: const [BoxShadow(color: Color(0x660D172A), blurRadius: 20, offset: Offset(0, 8))],
          ),
          child: Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: (_isWalkingRoute ? AppColors.success : AppColors.primary),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Icon(_nextManeuverIcon, color: Colors.white, size: 28),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _nextManeuverDistanceText,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -0.5,
                      ),
                    ),
                    Text(
                      _nextManeuverText,
                      style: const TextStyle(color: Color(0xFFB3B3BD), fontSize: 13, fontWeight: FontWeight.w600),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: Icon(
                  _voiceGuidance.isMuted ? Icons.volume_off : Icons.volume_up,
                  color: _voiceGuidance.isMuted ? Colors.white38 : AppColors.gold,
                ),
                tooltip: tr(_voiceGuidance.isMuted ? 'Включить озвучку' : 'Отключить озвучку'),
                onPressed: () {
                  setState(() {
                    _voiceGuidance.toggleMute();
                  });
                  if (!_voiceGuidance.isMuted) {
                    _voiceGuidance.speak('Озвучка включена');
                  }
                },
              ),
              IconButton(
                icon: const Icon(Icons.close, color: Colors.white70),
                tooltip: tr('Завершить маршрут'),
                onPressed: () => _stopNavigationMode(isCompleted: false),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Нижний HUD активного навигатора со спидометром и временем прибытия
  Widget _buildNavigationBottomHud(BuildContext context) {
    return Positioned(
      left: 16,
      right: 16,
      bottom: 24,
      child: Material(
        color: Colors.transparent,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(28),
            boxShadow: const [BoxShadow(color: Color(0x290D172A), blurRadius: 24, offset: Offset(0, 8))],
          ),
          child: Row(
            children: [
              // Спидометр
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: AppColors.primaryTint,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _isWalkingRoute ? _currentSpeedKmh.toStringAsFixed(1) : _currentSpeedKmh.round().toString(),
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                        color: _currentSpeedKmh > 60 ? Colors.redAccent : AppColors.ink,
                      ),
                    ),
                    Text(
                      'км/ч',
                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: AppColors.muted),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              // Время, дистанция и пункт назначения
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            _primaryRouteDuration ?? 'В пути',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.ink),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          width: 4,
                          height: 4,
                          decoration: BoxDecoration(color: AppColors.muted, shape: BoxShape.circle),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          _primaryRouteDistance ?? '',
                          maxLines: 1,
                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.muted),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Цель: ${_selectedSalon?.name ?? "Салон"}',
                      style: TextStyle(fontSize: 12.5, color: AppColors.primaryText, fontWeight: FontWeight.w700),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              // Кнопка возврата камеры к пользователю (в 3D). Если карту двигали вручную — подсвечена
              IconButton.filledTonal(
                style: IconButton.styleFrom(
                  fixedSize: const Size.square(48),
                  backgroundColor: _followUser ? AppColors.primaryTint : AppColors.primary,
                  foregroundColor: _followUser ? AppColors.primary : Colors.white,
                ),
                onPressed: _recenterNavigationCamera,
                icon: Icon(_followUser ? Icons.navigation_outlined : Icons.my_location, size: 22),
                tooltip: tr(_followUser ? 'По центру в 3D' : 'Вернуться к моему положению'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Кнопка выбора режима маршрута (На авто / Пешком): контурная «таблетка» Aphra, выбранная — залита
  Widget _buildRouteTypeButton({
    required SalonModel salon,
    required bool isWalking,
    required String label,
    required IconData icon,
    required bool isActive,
    required bool isLoading,
  }) {
    final activeColor = isWalking ? AppColors.success : AppColors.primary;
    final idleBorder = AppColors.isDark ? AppColors.line : const Color(0xFFFFB9DF);

    return InkWell(
      onTap: isLoading ? null : () => _buildRouteToSalon(salon, isWalking: isWalking),
      borderRadius: BorderRadius.circular(999),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        height: 46,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: isActive ? activeColor : AppColors.surface,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: isActive ? activeColor : idleBorder),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (isLoading)
              SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor: AlwaysStoppedAnimation<Color>(isActive ? Colors.white : activeColor),
                ),
              )
            else
              Icon(icon, size: 18, color: isActive ? Colors.white : AppColors.primaryBright),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: isActive ? Colors.white : AppColors.primaryBright,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Выдвижной нижний лист со списком салонов (карточки-строки Aphra: фото слева, справа данные)
  Widget _buildDraggableSalonsList(double bottomNavOffset) {
    return DraggableScrollableSheet(
      controller: _sheetController,
      initialChildSize: _sheetInitialExtent,
      minChildSize: 0.14,
      maxChildSize: 0.82,
      builder: (context, scrollController) {
        return Container(
          decoration: BoxDecoration(
            color: AppColors.canvas,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
            boxShadow: const [BoxShadow(color: Color(0x290D172A), blurRadius: 18, offset: Offset(0, -3))],
          ),
          child: ListView.builder(
            controller: scrollController,
            padding: EdgeInsets.fromLTRB(16, 10, 16, bottomNavOffset + 16),
            itemCount: _salons.length + 1,
            itemBuilder: (context, index) {
              if (index == 0) {
                return Center(
                  child: Container(
                    width: 42,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(
                      color: AppColors.isDark ? AppColors.handle : const Color(0xFFD7D9DF),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                );
              }
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _buildSalonRowCard(_salons[index - 1]),
              );
            },
          ),
        );
      },
    );
  }

  /// Карточка салона в списке: фото 96×96 с рейтингом, название, услуги, адрес, плашки и действия
  Widget _buildSalonRowCard(SalonModel salon) {
    final secondary = TextStyle(color: AppColors.muted, fontSize: 12);
    final radius = BorderRadius.circular(16);
    return Container(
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
          onTap: () => _onSalonPinTapped(salon),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: SizedBox.square(
                    dimension: 96,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Image.asset(
                          salon.imageAsset,
                          fit: BoxFit.cover,
                          cacheWidth: 300,
                          errorBuilder: (_, _, _) => Container(
                            color: AppColors.primaryTint,
                            child: const Icon(Icons.storefront, color: AppColors.primary, size: 30),
                          ),
                        ),
                        Positioned(left: 6, top: 6, child: RatingPill(rating: salon.rating)),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        salon.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: AppColors.ink, fontSize: 15, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 3),
                      Text(salon.services, maxLines: 1, overflow: TextOverflow.ellipsis, style: secondary),
                      const SizedBox(height: 3),
                      Row(
                        children: [
                          Icon(Icons.location_on_outlined, color: AppColors.muted, size: 14),
                          const SizedBox(width: 2),
                          Expanded(
                            child: Text(
                              '${salon.distance} · ${salon.district} район',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: secondary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      InfoChip.hours(salon.workingHours),
                      const SizedBox(height: 6),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(Icons.directions_outlined, color: AppColors.primaryBright, size: 21),
                            onPressed: () {
                              _onSalonPinTapped(salon);
                              _buildRouteToSalon(salon, isWalking: false);
                            },
                          ),
                          const SizedBox(width: 4),
                          FilledButton(
                            onPressed: () => widget.onSelectSalon(salon.id),
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.primary,
                              foregroundColor: Colors.white,
                              minimumSize: const Size(0, 32),
                              padding: const EdgeInsets.symmetric(horizontal: 16),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                            ),
                            child: const Text('Записаться'),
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
      ),
    );
  }
}
