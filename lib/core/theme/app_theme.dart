import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Токены дизайна. Светлая палитра — из дизайна Aphra (`core/design_system/app_tokens.dart` и экраны Aphra);
/// тёмная палитра в Aphra отсутствует и подобрана под неё: нейтральные тёмные поверхности, тот же розовый акцент.
class AppColors {
  /// Включена ли тёмная палитра. Меняется только через [AppAppearance]; после смены дерево виджетов перестраивается.
  static bool isDark = false;

  static Color _p(Color light, Color dark) => isDark ? dark : light;

  // Бренд
  static const primary = Color(0xFFC12391);
  static const primaryBright = Color(0xFFE60093);
  static const primaryDeep = Color(0xFFAC1F7D);
  static Color get primaryText => _p(const Color(0xFFC12391), const Color(0xFFFF6EC4));
  static Color get primaryTint => _p(lightPrimaryTint, darkPrimaryTint);

  // Поверхности и текст
  static Color get background => _p(lightBackground, darkBackground);
  static Color get surface => _p(lightSurface, darkSurface);
  static Color get ink => _p(lightInk, darkInk);
  static Color get muted => _p(lightMuted, darkMuted);

  /// Фон экранов-лент Aphra (главная): светло-сиреневый, на нём белые карточки
  static Color get canvas => _p(const Color(0xFFF7F5FA), darkBackground);

  /// Фон полей ввода
  static Color get input => _p(const Color(0xFFF3F3F3), const Color(0xFF24242A));

  /// Мягкая тень карточек и панелей; в тёмной теме тень не видна, поэтому её нет
  static Color get shadow => _p(const Color(0x0F2B1430), const Color(0x00000000));

  /// Фон уведомлений (SnackBar): тёмный в обеих темах, текст на нём светлый
  static Color get snackBackground => _p(lightInk, darkLine);

  /// Разделители и контуры карточек
  static Color get line => _p(lightLine, darkLine);

  /// Нейтральные элементы: «ручка» шторки, неактивные точки
  static Color get handle => _p(const Color(0xFFE6E6E6), const Color(0xFF3A3A42));

  /// Подложка нижней панели навигации (совпадает с низом [AppGradients.page])
  static Color get barBackground => _p(lightBackground, darkBackground);

  // Статусы
  static Color get successBg => _p(const Color(0xFFE3F5EC), darkSuccessBg);
  static Color get successText => _p(const Color(0xFF1C7F55), darkSuccessText);
  static const success = Color(0xFF24A46D);
  static const error = Color(0xFFDC4545);
  static const gold = Color(0xFFF7BF52);

  /// Светлая подложка акцентного цвета ([light] — цвет из светлой темы); в тёмной — приглушённый оттенок.
  static Color soft(Color light) =>
      isDark ? Color.alphaBlend(light.withValues(alpha: 0.20), darkSurface) : light;

  /// Цвет текста/иконки на [soft]-подложке: в тёмной теме осветляется, чтобы читался.
  static Color onSoft(Color light) {
    if (!isDark) return light;
    final hsl = HSLColor.fromColor(light);
    return hsl.withLightness(hsl.lightness < 0.72 ? 0.72 : hsl.lightness).toColor();
  }

  // Светлая палитра. Это константы, а не геттеры: `lightTheme` собирается один раз и не должен зависеть от
  // того, в какой теме запущено приложение (иначе после старта в тёмной теме «светлая» получала тёмные цвета).
  static const lightBackground = Color(0xFFFFFFFF);
  static const lightSurface = Color(0xFFFFFFFF);
  static const lightInk = Color(0xFF151515);
  static const lightMuted = Color(0xFF898989);
  static const lightPrimaryTint = Color(0xFFF8EAF1);
  static const lightLine = Color(0xFFE6E6E6);

  // Тёмная палитра (в Aphra её нет — подобрана под светлую)
  static const darkBackground = Color(0xFF0F0F12);
  static const darkSurface = Color(0xFF1B1B20);
  static const darkLine = Color(0xFF2E2E35);
  static const darkInk = Color(0xFFF1F1F3);
  static const darkMuted = Color(0xFF9D9DA7);
  static const darkPrimaryTint = Color(0xFF3A1A30);
  static const darkSuccessBg = Color(0xFF12352A);
  static const darkSuccessText = Color(0xFF5FD3A0);
}

class AppSizes {
  static const screenPadding = 16.0;
  static const buttonHeight = 56.0;
  static const cardRadius = 16.0;
  static const chipRadius = 20.0;
  static const slotWidth = 83.0;
  static const slotHeight = 37.0;
  static const dateWidth = 48.0;
  static const dateHeight = 60.0;
  static const iconTile = 47.0;
  static const backButton = 44.0;
}

class AppGradients {
  /// Кнопка действия. В Aphra кнопки сплошные, поэтому оба цвета одинаковые.
  static const cta = LinearGradient(
    colors: [AppColors.primary, AppColors.primary],
  );

  /// Акцентная карточка (абонемент, кредиты): в тёмной теме — глубокий розово-сливовый вместо светло-розового.
  static LinearGradient get promo => LinearGradient(
    colors: AppColors.isDark
        ? const [Color(0xFF3A1C32), Color(0xFF2A1626)]
        : const [Color(0xFFFFEEF7), Color(0xFFFFD4E9)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  /// Фон экрана. В Aphra он однотонный, поэтому оба цвета одинаковые.
  static LinearGradient get page => LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: AppColors.isDark
        ? const [AppColors.darkBackground, AppColors.darkBackground]
        : const [AppColors.lightBackground, AppColors.lightBackground],
  );
}

TextTheme _textTheme(Color ink, Color muted) {
  // google_fonts 9 возвращает TextTheme из пакета material_ui, который не совместим
  // с TextTheme из flutter/material. TextStyle у них общий, поэтому шрифт Manrope
  // применяем к каждому стилю вручную (GoogleFonts.manrope подгружает нужную толщину).
  final themed = _textThemeBase(ink, muted);
  TextStyle? manrope(TextStyle? style) => style == null ? null : GoogleFonts.manrope(textStyle: style);
  return TextTheme(
    displayLarge: manrope(themed.displayLarge),
    displayMedium: manrope(themed.displayMedium),
    displaySmall: manrope(themed.displaySmall),
    headlineLarge: manrope(themed.headlineLarge),
    headlineMedium: manrope(themed.headlineMedium),
    headlineSmall: manrope(themed.headlineSmall),
    titleLarge: manrope(themed.titleLarge),
    titleMedium: manrope(themed.titleMedium),
    titleSmall: manrope(themed.titleSmall),
    bodyLarge: manrope(themed.bodyLarge),
    bodyMedium: manrope(themed.bodyMedium),
    bodySmall: manrope(themed.bodySmall),
    labelLarge: manrope(themed.labelLarge),
    labelMedium: manrope(themed.labelMedium),
    labelSmall: manrope(themed.labelSmall),
  );
}

TextTheme _textThemeBase(Color ink, Color muted) {
  final base = ThemeData(brightness: ink == AppColors.darkInk ? Brightness.dark : Brightness.light).textTheme;
  return base.copyWith(
    headlineLarge: base.headlineLarge?.copyWith(fontSize: 26, fontWeight: FontWeight.w800, color: ink),
    headlineMedium: base.headlineMedium?.copyWith(fontSize: 22, fontWeight: FontWeight.w800, color: ink),
    titleLarge: base.titleLarge?.copyWith(fontSize: 18, fontWeight: FontWeight.w800, color: ink),
    titleMedium: base.titleMedium?.copyWith(fontSize: 16, fontWeight: FontWeight.w700, color: ink),
    bodyMedium: base.bodyMedium?.copyWith(fontSize: 14, fontWeight: FontWeight.w500, color: ink),
    bodySmall: base.bodySmall?.copyWith(fontSize: 12, fontWeight: FontWeight.w500, color: muted),
    labelLarge: base.labelLarge?.copyWith(fontSize: 16, fontWeight: FontWeight.w700),
    labelMedium: base.labelMedium?.copyWith(fontSize: 13, fontWeight: FontWeight.w700),
    labelSmall: base.labelSmall?.copyWith(fontSize: 11, fontWeight: FontWeight.w600),
  );
}

ThemeData _build({
  required Brightness brightness,
  required Color background,
  required Color surface,
  required Color ink,
  required Color muted,
  required Color tint,
  required Color line,
}) {
  final scheme = ColorScheme.fromSeed(
    seedColor: AppColors.primary,
    brightness: brightness,
  ).copyWith(
    primary: AppColors.primary,
    onPrimary: Colors.white,
    secondary: AppColors.primaryDeep,
    surface: surface,
    onSurface: ink,
    onSurfaceVariant: muted,
    primaryContainer: tint,
    outlineVariant: line,
  );

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: background,
    textTheme: _textTheme(ink, muted),
    dividerColor: line,
    cardTheme: CardThemeData(
      color: surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppSizes.cardRadius)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(AppSizes.buttonHeight),
        shape: const StadiumBorder(),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        textStyle: GoogleFonts.manrope(fontSize: 17, fontWeight: FontWeight.w700),
        disabledBackgroundColor: AppColors.primary.withValues(alpha: 0.35),
        disabledForegroundColor: Colors.white,
      ),
    ),
    // В тёмной теме стандартное уведомление светлое и слепит: делаем его тёмным, в тон карточкам
    snackBarTheme: brightness == Brightness.dark
        ? SnackBarThemeData(
            backgroundColor: line,
            contentTextStyle: GoogleFonts.manrope(fontSize: 14, fontWeight: FontWeight.w600, color: ink),
            actionTextColor: AppColors.primaryText,
          )
        : null,
    chipTheme: ChipThemeData(
      backgroundColor: surface,
      selectedColor: AppColors.primary,
      side: BorderSide(color: line),
      shape: const StadiumBorder(),
      labelStyle: GoogleFonts.manrope(fontSize: 13, fontWeight: FontWeight.w700, color: ink),
      secondaryLabelStyle: GoogleFonts.manrope(fontSize: 13, fontWeight: FontWeight.w700, color: Colors.white),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: surface, // поля внутри своих контейнеров сливаются с ними; серый фон Aphra — у AppTextField
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(999),
        borderSide: BorderSide.none,
      ),
      hintStyle: TextStyle(color: muted),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: surface,
      indicatorColor: tint,
      height: 64,
      labelTextStyle: WidgetStatePropertyAll(
        GoogleFonts.manrope(fontSize: 11, fontWeight: FontWeight.w600),
      ),
    ),
    // Переключатель: состояние читается без подсказок.
    // Включён — розовая дорожка, белый ползунок справа с галочкой.
    // Выключен — серая дорожка с контуром, серый ползунок слева с крестиком.
    switchTheme: SwitchThemeData(
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected)
            ? AppColors.primary
            : (brightness == Brightness.dark ? const Color(0xFF2A2A31) : const Color(0xFFE6E6E6)),
      ),
      trackOutlineColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? Colors.transparent : muted,
      ),
      trackOutlineWidth: const WidgetStatePropertyAll(1.5),
      thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Colors.white : muted),
      thumbIcon: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected)
            ? const Icon(Icons.check, color: AppColors.primary)
            : Icon(Icons.close, color: surface),
      ),
    ),
  );
}

final ThemeData lightTheme = _build(
  brightness: Brightness.light,
  background: AppColors.lightBackground,
  surface: AppColors.lightSurface,
  ink: AppColors.lightInk,
  muted: AppColors.lightMuted,
  tint: AppColors.lightPrimaryTint,
  line: AppColors.lightLine,
);

final ThemeData darkTheme = _build(
  brightness: Brightness.dark,
  background: AppColors.darkBackground,
  surface: AppColors.darkSurface,
  ink: AppColors.darkInk,
  muted: AppColors.darkMuted,
  tint: AppColors.darkPrimaryTint,
  line: AppColors.darkLine,
);
