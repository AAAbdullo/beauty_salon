import '../../core/data/app_scope.dart';
import '../../core/data/repositories/auth_repository.dart';
import '../../core/data/repository_exception.dart';
import '../../core/utils/result.dart';
import 'dart:async';
import 'package:flutter/material.dart' hide Text;
import '../../core/l10n/app_text.dart';
import 'package:flutter/services.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/buttons/app_gradient_button.dart';
import '../../core/l10n/app_locale.dart';
import 'auth_widgets.dart';

/// Экран онбординга и регистрации клиента (ТЗ M-01, M-02)
/// Шаг 1: Номер телефона (+998 XX XXX XX XX)
/// Шаг 2: Ввод SMS-кода с таймером 00:45
/// Шаг 3: Заполнение анкеты (Имя, Фамилия, Дата рождения, Пол)
class OnboardingRegistrationScreen extends StatefulWidget {
  /// Анкета заполнена: завершить регистрацию на «сервере» (номер уже подтверждён по SMS)
  final Future<void> Function(PhoneVerification verification, RegistrationProfile profile) onCompleted;
  final VoidCallback onBackToLogin;

  const OnboardingRegistrationScreen({
    super.key,
    required this.onCompleted,
    required this.onBackToLogin,
  });

  @override
  State<OnboardingRegistrationScreen> createState() => _OnboardingRegistrationScreenState();
}

class _OnboardingRegistrationScreenState extends State<OnboardingRegistrationScreen> {
  int _currentStep = 1; // 1: Телефон, 2: SMS OTP, 3: Анкета

  // Шаг 1: Телефон
  final _phoneController = TextEditingController(text: '90 123 45 67');
  String? _phoneError;

  // Шаг 2: OTP
  final List<TextEditingController> _otpControllers = List.generate(4, (_) => TextEditingController());
  final List<FocusNode> _otpFocusNodes = List.generate(4, (_) => FocusNode());
  int _timerSeconds = 45;
  Timer? _countdownTimer;
  String? _otpError;
  bool _otpBusy = false;

  // Номер, подтверждённый по SMS: без него анкету не принимают
  PhoneVerification? _verification;

  // Шаг 3: Анкета
  final _firstNameController = TextEditingController(text: 'Азиза');
  final _lastNameController = TextEditingController(text: 'Каримова');
  final _birthDateController = TextEditingController(text: '14.05.1998');
  String _selectedGender = 'Женский';
  String? _profileError;

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _phoneController.dispose();
    for (final c in _otpControllers) {
      c.dispose();
    }
    for (final f in _otpFocusNodes) {
      f.dispose();
    }
    _firstNameController.dispose();
    _lastNameController.dispose();
    _birthDateController.dispose();
    super.dispose();
  }

  void _startTimer([int seconds = 45]) {
    _countdownTimer?.cancel();
    setState(() => _timerSeconds = seconds);
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_timerSeconds > 0) {
        setState(() => _timerSeconds--);
      } else {
        timer.cancel();
      }
    });
  }

  String get _fullPhone => '+998 ${_phoneController.text.trim()}';

  Future<void> _submitPhone() async {
    final raw = _phoneController.text.replaceAll(RegExp(r'\D'), '');
    if (raw.length != UzPhoneInputFormatter.digitsCount) {
      setState(() => _phoneError = 'Введите корректный 9-значный номер');
      return;
    }
    FocusScope.of(context).unfocus();
    final challenge = await _requestOtp((message) => setState(() => _phoneError = message));
    if (challenge == null || !mounted) return;
    for (final c in _otpControllers) {
      c.clear();
    }
    setState(() {
      _phoneError = null;
      _otpError = null;
      _currentStep = 2;
    });
    _startTimer(challenge.resendAfter.inSeconds);
    // Фокус на первое поле SMS
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_otpFocusNodes[0].canRequestFocus) {
        _otpFocusNodes[0].requestFocus();
      }
    });
  }

  /// Запросить SMS-код; при отказе сервера [onError] получает причину, при обрыве связи — её же
  Future<OtpChallenge?> _requestOtp(void Function(String message) onError) async {
    try {
      final result = await AppScope.read(context).auth.requestOtp(phone: _fullPhone);
      if (!mounted) return null;
      switch (result) {
        case Success(:final value):
          return value;
        case Failure(:final error):
          onError(error.message);
          return null;
      }
    } on RepositoryException catch (e) {
      if (mounted) onError(e.message);
      return null;
    }
  }

  Future<void> _resendOtp() async {
    final challenge = await _requestOtp((message) => setState(() => _otpError = message));
    if (challenge == null || !mounted) return;
    for (final c in _otpControllers) {
      c.clear();
    }
    setState(() => _otpError = null);
    _startTimer(challenge.resendAfter.inSeconds);
    _otpFocusNodes[0].requestFocus();
  }

  Future<void> _submitOtp() async {
    if (_otpBusy) return; // код приходит из автозаполнения и по кнопке: проверяем один раз
    final code = _otpControllers.map((c) => c.text).join();
    if (code.length < 4) {
      setState(() => _otpError = 'Введите 4-значный код из SMS');
      return;
    }
    FocusScope.of(context).unfocus();
    // Вернулись с анкеты на шаг SMS: этот номер уже подтверждён, повторно проверять код нельзя (он одноразовый)
    if (_verification?.phone == _fullPhone) {
      _countdownTimer?.cancel();
      setState(() {
        _otpError = null;
        _currentStep = 3;
      });
      return;
    }
    _otpBusy = true;
    try {
      final result = await AppScope.read(context).auth.verifyOtp(phone: _fullPhone, code: code);
      if (!mounted) return;
      switch (result) {
        case Success(:final value):
          _countdownTimer?.cancel();
          setState(() {
            _verification = value;
            _otpError = null;
            _currentStep = 3;
          });
        case Failure(:final error):
          for (final c in _otpControllers) {
            c.clear();
          }
          setState(() => _otpError = error.message);
          _otpFocusNodes[0].requestFocus();
      }
    } on RepositoryException catch (e) {
      if (mounted) setState(() => _otpError = e.message);
    } finally {
      _otpBusy = false;
    }
  }

  Future<void> _selectBirthDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _parseBirthDate() ?? DateTime(1998, 5, 14),
      firstDate: DateTime(1940),
      lastDate: DateTime.now(),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: ColorScheme.light(
              primary: AppColors.primary,
              onPrimary: Colors.white,
              onSurface: AppColors.ink,
            ),
          ),
          child: child!,
        );
      },
    );
    if (picked != null) {
      final day = picked.day.toString().padLeft(2, '0');
      final month = picked.month.toString().padLeft(2, '0');
      final year = picked.year.toString();
      setState(() {
        _birthDateController.text = '$day.$month.$year';
      });
    }
  }

  DateTime? _parseBirthDate() {
    final parts = _birthDateController.text.split('.');
    if (parts.length != 3) return null;
    final d = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    final y = int.tryParse(parts[2]);
    if (d == null || m == null || y == null) return null;
    final date = DateTime(y, m, d);
    return date.isAfter(DateTime.now()) ? null : date;
  }

  void _showSocialUnavailable(String provider) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          backgroundColor: AppColors.snackBackground,
          content: Text('Вход через $provider появится после подключения сервера. Используйте номер телефона.'),
        ),
      );
  }

  Future<void> _submitProfile() async {
    final first = _firstNameController.text.trim();
    final last = _lastNameController.text.trim();
    final verification = _verification;
    if (first.isEmpty) {
      setState(() => _profileError = 'Пожалуйста, введите ваше имя');
      return;
    }
    if (verification == null) {
      // Сюда не попасть без SMS-шага; на случай возврата назад по стеку — вернуть на проверку номера
      setState(() {
        _profileError = null;
        _currentStep = 1;
      });
      return;
    }
    setState(() => _profileError = null);
    await widget.onCompleted(
      verification,
      RegistrationProfile(
        phone: _fullPhone,
        firstName: first,
        lastName: last,
        birthDate: _birthDateController.text,
        gender: _selectedGender,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: AppGradients.page,
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(authScreenPadding, 12, authScreenPadding, 0),
            child: Column(
              children: [
                _buildTopBar(),
                const SizedBox(height: 18),
                AuthStepDots(step: _currentStep, total: 3),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.only(top: 38, bottom: 20),
                    child: _buildCurrentStepContent(),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTopBar() {
    return Row(
      children: [
        AuthBackButton(
          onPressed: () {
            if (_currentStep > 1) {
              setState(() => _currentStep--);
            } else {
              widget.onBackToLogin();
            }
          },
        ),
        const Spacer(),
        TextButton(
          onPressed: widget.onBackToLogin,
          child: const Text('Войти', style: TextStyle(color: AppColors.primary, fontWeight: FontWeight.w600)),
        ),
      ],
    );
  }

  Widget _buildCurrentStepContent() {
    switch (_currentStep) {
      case 1:
        return _buildPhoneStep();
      case 2:
        return _buildOtpStep();
      case 3:
      default:
        return _buildProfileStep();
    }
  }

  // ШАГ 1: Ввод номера
  Widget _buildPhoneStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Регистрация', style: authTitleStyle),
        const SizedBox(height: 10),
        Text(
          'Введите ваш номер телефона для входа в приложение и получения кода подтверждения',
          style: authSubtitleStyle,
        ),
        const SizedBox(height: 34),
        Container(
          height: 66,
          decoration: authBoxDecoration,
          child: Row(
            children: [
              const Padding(
                padding: EdgeInsets.only(left: 16),
                child: Text('🇺🇿', style: TextStyle(fontSize: 25)),
              ),
              const SizedBox(width: 9),
              Text('+998', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: AppColors.ink)),
              VerticalDivider(width: 26, indent: 18, endIndent: 18, color: AppColors.line),
              Expanded(
                child: TextField(
                  controller: _phoneController,
                  keyboardType: TextInputType.phone,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _submitPhone(),
                  inputFormatters: const [UzPhoneInputFormatter()],
                  autofillHints: const [AutofillHints.telephoneNumberNational],
                  style: TextStyle(fontSize: 17, color: AppColors.ink),
                  decoration: const InputDecoration(
                    hintText: '90 123 45 67',
                    filled: false,
                    border: InputBorder.none,
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (_phoneError != null)
          Padding(
            padding: const EdgeInsets.only(top: 7),
            child: Text(_phoneError!, style: authErrorStyle),
          ),
        const SizedBox(height: 24),
        AppGradientButton(
          text: 'Получить код',
          onPressed: _submitPhone,
        ),
        const SizedBox(height: 46),
        Center(child: Text('Или продолжить через', style: authSubtitleStyle)),
        const SizedBox(height: 24),
        Row(
          children: [
            Expanded(
              child: AuthSocialButton(
                label: 'Google',
                onTap: () => _showSocialUnavailable('Google'),
                child: const Text(
                  'G',
                  style: TextStyle(color: Color(0xFF4285F4), fontSize: 27, fontWeight: FontWeight.w700),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: AuthSocialButton(
                label: 'Apple',
                onTap: () => _showSocialUnavailable('Apple'),
                child: Icon(Icons.apple, size: 32, color: AppColors.ink),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: AuthSocialButton(
                label: 'Telegram',
                onTap: () => _showSocialUnavailable('Telegram'),
                child: const Icon(Icons.send_rounded, color: Color(0xFF2AABEE), size: 30),
              ),
            ),
          ],
        ),
      ],
    );
  }

  // ШАГ 2: Ввод SMS OTP
  Widget _buildOtpStep() {
    final timerText = '00:${_timerSeconds.toString().padLeft(2, '0')}';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Код подтверждения', style: authTitleStyle),
        const SizedBox(height: 10),
        Text(
          'Мы отправили 4-значный SMS-код на номер +998 ${_phoneController.text}',
          style: authSubtitleStyle,
        ),
        if (AppScope.read(context).auth case final DemoOtpHint hint) ...[
          const SizedBox(height: 6),
          Text(
            'Демо-режим: код из SMS — ${hint.demoOtpCode}',
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.primary),
          ),
        ],
        const SizedBox(height: 34),
        Row(
          children: List.generate(4, (index) {
            return Expanded(
              child: Container(
                height: 58,
                margin: EdgeInsets.only(right: index == 3 ? 0 : 8),
                alignment: Alignment.center,
                decoration: authBoxDecoration,
                child: TextField(
                  controller: _otpControllers[index],
                  focusNode: _otpFocusNodes[index],
                  keyboardType: TextInputType.number,
                  textAlign: TextAlign.center,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  autofillHints: index == 0 ? const [AutofillHints.oneTimeCode] : null,
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600, color: AppColors.ink),
                  decoration: const InputDecoration(
                    counterText: '',
                    filled: false,
                    border: InputBorder.none,
                  ),
                  onChanged: (val) {
                    // Вставка/автозаполнение всего кода в одно поле — раскладываем по ячейкам
                    if (val.length > 1) {
                      final digits = val.split('');
                      for (var i = 0; i < 4; i++) {
                        final src = index + i < 4 ? i : -1;
                        if (src >= 0 && src < digits.length) {
                          _otpControllers[index + i].text = digits[src];
                        }
                      }
                      setState(() {});
                      final filled = _otpControllers.every((c) => c.text.isNotEmpty);
                      if (filled) {
                        _submitOtp();
                      } else {
                        final next = (index + digits.length).clamp(0, 3);
                        _otpFocusNodes[next].requestFocus();
                      }
                      return;
                    }
                    setState(() {});
                    if (val.isNotEmpty && index < 3) {
                      _otpFocusNodes[index + 1].requestFocus();
                    } else if (val.isEmpty && index > 0) {
                      _otpFocusNodes[index - 1].requestFocus();
                    }
                    if (val.isNotEmpty && _otpControllers.every((c) => c.text.isNotEmpty)) {
                      _submitOtp();
                    }
                  },
                ),
              ),
            );
          }),
        ),
        if (_otpError != null)
          Padding(
            padding: const EdgeInsets.only(top: 7),
            child: Text(_otpError!, style: authErrorStyle),
          ),
        const SizedBox(height: 30),
        Center(
          child: _timerSeconds > 0
              ? _buildResendCountdown(timerText)
              : TextButton(
                  onPressed: _resendOtp,
                  child: const Text('Отправить код повторно'),
                ),
        ),
        const SizedBox(height: 24),
        AppGradientButton(
          text: 'Подтвердить код',
          onPressed: _submitOtp,
        ),
      ],
    );
  }

  /// «Отправить код повторно через 00:45»: фраза переводится целиком, время выделено розовым
  Widget _buildResendCountdown(String timerText) {
    final phrase = tr('Отправить код повторно через $timerText');
    final at = phrase.lastIndexOf(timerText);
    return RichText(
      text: TextSpan(
        style: authSubtitleStyle,
        children: at < 0
            ? [TextSpan(text: phrase)]
            : [
                TextSpan(text: phrase.substring(0, at)),
                TextSpan(
                  text: timerText,
                  style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.w600),
                ),
                TextSpan(text: phrase.substring(at + timerText.length)),
              ],
      ),
    );
  }

  // ШАГ 3: Заполнение анкеты
  Widget _buildProfileStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Заполните анкету', style: authTitleStyle),
        const SizedBox(height: 8),
        Text(
          'Расскажите немного о себе, чтобы салоны и мастера обращались к вам правильно',
          style: authSubtitleStyle,
        ),
        const SizedBox(height: 18),

        // Аватар (загрузка фото появится вместе с бэкендом — пока без кнопки камеры,
        // чтобы не показывать нерабочее действие)
        Center(
          child: CircleAvatar(
            radius: 50,
            backgroundColor: AppColors.primaryTint,
            child: const Icon(Icons.person_outline, size: 52, color: AppColors.primary),
          ),
        ),
        const SizedBox(height: 16),

        AuthField(
          label: 'Имя',
          controller: _firstNameController,
          hintText: 'Ваше имя',
          textInputAction: TextInputAction.next,
          textCapitalization: TextCapitalization.words,
        ),
        const SizedBox(height: 12),
        AuthField(
          label: 'Фамилия',
          controller: _lastNameController,
          hintText: 'Ваша фамилия (необязательно)',
          textInputAction: TextInputAction.done,
          textCapitalization: TextCapitalization.words,
        ),
        const SizedBox(height: 12),
        AuthField(
          label: 'Дата рождения',
          controller: _birthDateController,
          hintText: 'ДД.ММ.ГГГГ',
          readOnly: true,
          onTap: _selectBirthDate,
          suffixIcon: Icon(Icons.calendar_month_outlined, color: AppColors.muted),
        ),
        const SizedBox(height: 12),

        Text('Пол', style: authLabelStyle),
        const SizedBox(height: 7),
        // Пока приложение только для женщин: единственный вариант
        AuthChoiceButton(
          label: 'Женский',
          icon: Icons.female,
          selected: _selectedGender == 'Женский',
          onTap: () => setState(() => _selectedGender = 'Женский'),
        ),

        if (_profileError != null)
          Padding(
            padding: const EdgeInsets.only(top: 7),
            child: Text(_profileError!, style: authErrorStyle),
          ),

        const SizedBox(height: 24),
        AppGradientButton(
          text: 'Завершить регистрацию',
          onPressed: _submitProfile,
        ),
      ],
    );
  }
}
