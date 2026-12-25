import 'package:flutter/material.dart';

import '../../../../data/services/local_auth_database.dart';
import '../../../../domain/models/user_account.dart';
import '../../../core/app_theme.dart';
import '../../../core/widgets/game_ui_kit.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({
    super.key,
    required this.authDatabase,
    required this.onAuthenticated,
  });

  final LocalAuthDatabase authDatabase;
  final ValueChanged<UserAccount> onAuthenticated;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  bool _isRegisterMode = false;
  bool _obscurePassword = true;
  bool _rememberMe = true;
  bool _isSubmitting = false;
  String? _errorMessage;

  late final TextEditingController _emailController;
  late final TextEditingController _nicknameController;
  late final TextEditingController _passwordController;
  late final TextEditingController _confirmPasswordController;

  @override
  void initState() {
    super.initState();
    _emailController = TextEditingController();
    _nicknameController = TextEditingController();
    _passwordController = TextEditingController();
    _confirmPasswordController = TextEditingController();
    if (widget.authDatabase.allUsers.isNotEmpty) {
      _emailController.text = widget.authDatabase.allUsers.last.email;
    }
  }

  @override
  void dispose() {
    _emailController.dispose();
    _nicknameController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_isSubmitting) return;
    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    final email = _emailController.text.trim();
    final password = _passwordController.text;

    final AuthResult result;
    if (_isRegisterMode) {
      final confirm = _confirmPasswordController.text;
      if (password != confirm) {
        setState(() {
          _isSubmitting = false;
          _errorMessage = 'Пароли не совпадают.';
        });
        return;
      }
      result = await widget.authDatabase.register(
        email: email,
        password: password,
        nickname: _nicknameController.text,
        rememberMe: _rememberMe,
      );
    } else {
      result = await widget.authDatabase.login(
        email: email,
        password: password,
        rememberMe: _rememberMe,
      );
    }

    if (!mounted) return;
    if (result.success && result.user != null) {
      setState(() => _isSubmitting = false);
      widget.onAuthenticated(result.user!);
    } else {
      setState(() {
        _isSubmitting = false;
        _errorMessage = result.errorMessage ?? 'Ошибка авторизации.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final savedUsers = widget.authDatabase.allUsers;

    return Scaffold(
      body: Container(
        decoration: AppTheme.screenBackdropDecoration,
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: GlassPanel(
                  padding: const EdgeInsets.all(22),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Container(
                            width: 48,
                            height: 48,
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                colors: <Color>[
                                  AppTheme.gold,
                                  AppTheme.emerald,
                                ],
                              ),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: const Icon(
                              Icons.account_balance_rounded,
                              color: Color(0xFF04111F),
                              size: 26,
                            ),
                          ),
                          const SizedBox(width: 14),
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  'РУССКИЙ МИЛЛИОНЕР',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: 0.8,
                                    color: AppTheme.goldLight,
                                  ),
                                ),
                                SizedBox(height: 2),
                                Text(
                                  'Вход и регистрация по e-mail',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: AppTheme.mutedText,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      SegmentedButton<bool>(
                        showSelectedIcon: false,
                        segments: const <ButtonSegment<bool>>[
                          ButtonSegment<bool>(
                            value: false,
                            label: Text('Вход'),
                            icon: Icon(Icons.login_rounded, size: 17),
                          ),
                          ButtonSegment<bool>(
                            value: true,
                            label: Text('Регистрация'),
                            icon: Icon(Icons.person_add_rounded, size: 17),
                          ),
                        ],
                        selected: <bool>{_isRegisterMode},
                        onSelectionChanged: (sel) {
                          setState(() {
                            _isRegisterMode = sel.first;
                            _errorMessage = null;
                          });
                        },
                      ),
                      if (!_isRegisterMode && savedUsers.isNotEmpty) ...<Widget>[
                        const SizedBox(height: 14),
                        const Text(
                          'Сохранённые аккаунты:',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.mutedText,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: <Widget>[
                            for (final u in savedUsers)
                              ActionChip(
                                avatar: const Icon(
                                  Icons.person_outline_rounded,
                                  size: 15,
                                  color: AppTheme.goldLight,
                                ),
                                label: Text(
                                  '${u.nickname} (${u.email})',
                                  style: const TextStyle(fontSize: 11.5),
                                ),
                                backgroundColor: AppTheme.surfaceElevated,
                                side: const BorderSide(color: Colors.white12),
                                onPressed: () {
                                  setState(() {
                                    _emailController.text = u.email;
                                    _errorMessage = null;
                                  });
                                },
                              ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 16),
                      TextField(
                        controller: _emailController,
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.next,
                        decoration: const InputDecoration(
                          labelText: 'Электронная почта (логин)',
                          hintText: 'name@example.ru',
                          prefixIcon: Icon(Icons.alternate_email_rounded),
                        ),
                      ),
                      if (_isRegisterMode) ...<Widget>[
                        const SizedBox(height: 12),
                        TextField(
                          controller: _nicknameController,
                          maxLength: 24,
                          textInputAction: TextInputAction.next,
                          decoration: const InputDecoration(
                            labelText: 'Имя игрока (никнейм)',
                            hintText: 'Например: Алексей',
                            counterText: '',
                            prefixIcon: Icon(Icons.badge_rounded),
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),
                      TextField(
                        controller: _passwordController,
                        obscureText: _obscurePassword,
                        textInputAction: _isRegisterMode
                            ? TextInputAction.next
                            : TextInputAction.done,
                        onSubmitted: _isRegisterMode ? null : (_) => _submit(),
                        decoration: InputDecoration(
                          labelText: 'Пароль',
                          hintText: 'Минимум 6 символов',
                          prefixIcon: const Icon(Icons.lock_outline_rounded),
                          suffixIcon: IconButton(
                            onPressed: () => setState(
                              () => _obscurePassword = !_obscurePassword,
                            ),
                            icon: Icon(
                              _obscurePassword
                                  ? Icons.visibility_rounded
                                  : Icons.visibility_off_rounded,
                            ),
                          ),
                        ),
                      ),
                      if (_isRegisterMode) ...<Widget>[
                        const SizedBox(height: 12),
                        TextField(
                          controller: _confirmPasswordController,
                          obscureText: _obscurePassword,
                          textInputAction: TextInputAction.done,
                          onSubmitted: (_) => _submit(),
                          decoration: const InputDecoration(
                            labelText: 'Повторите пароль',
                            prefixIcon: Icon(Icons.lock_reset_rounded),
                          ),
                        ),
                      ],
                      const SizedBox(height: 10),
                      CheckboxListTile(
                        value: _rememberMe,
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        dense: true,
                        title: const Text(
                          'Запомнить вход на этом устройстве',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: AppTheme.mutedText,
                          ),
                        ),
                        onChanged: (v) =>
                            setState(() => _rememberMe = v ?? true),
                      ),
                      if (_errorMessage != null) ...<Widget>[
                        const SizedBox(height: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: AppTheme.danger.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: AppTheme.dangerLight.withValues(alpha: 0.5),
                            ),
                          ),
                          child: Row(
                            children: <Widget>[
                              const Icon(
                                Icons.error_outline_rounded,
                                size: 18,
                                color: AppTheme.dangerLight,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  _errorMessage!,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: AppTheme.dangerLight,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      GameActionButton(
                        label: _isSubmitting
                            ? 'Подождите…'
                            : (_isRegisterMode
                                ? 'Зарегистрироваться и войти'
                                : 'Войти в игру'),
                        icon: _isRegisterMode
                            ? Icons.person_add_alt_1_rounded
                            : Icons.login_rounded,
                        variant: GameButtonVariant.primary,
                        expand: true,
                        onPressed: _isSubmitting ? null : _submit,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
