import 'package:flutter/material.dart';

import '../api.dart';
import '../app_state.dart';
import '../common.dart';

import '../validators.dart';

/// Runs [action] for a signed-in user. Opens the login screen first when needed, and once more if the
/// session turns out to be expired, then carries on with the same action. Returns null if the user backs out.
Future<T?> withAuth<T>(
  BuildContext context,
  Future<T> Function() action,
) async {
  for (var attempt = 0; ; attempt++) {
    if (!app.loggedIn) {
      if (!context.mounted) return null;
      final ok = await Navigator.of(context)
          .push<bool>(MaterialPageRoute(builder: (_) => const LoginScreen()));
      if (ok != true) return null;
    }
    try {
      return await action();
    } on ApiException catch (e) {
      if (e.code != 'UNAUTHENTICATED' || attempt > 0) rethrow;
    }
  }
}

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _register = false;
  bool _submitting = false;
  bool _showPassword = false;
  String? _emailError;
  String? _passwordError;
  String? _formError;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    setState(() {
      _emailError = validateEmail(_email.text);
      _passwordError = validatePassword(_password.text, register: _register);
      _formError = null;
    });
    if (_emailError != null || _passwordError != null) return;

    setState(() => _submitting = true);
    try {
      final result = await app.api.authenticate(
        _email.text.trim(),
        _password.text,
        register: _register,
      );
      await app.signIn(result);
      if (mounted) Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _emailError = e.fields['email'];
        _passwordError = e.fields['password'];
        if (e.fields.isEmpty) _formError = e.code;
      });
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(_register ? 'Tạo tài khoản' : 'Đăng nhập')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
          children: [
            Text(
              app.sessionExpired
                  ? 'Phiên đăng nhập đã hết hạn. Đăng nhập lại để tiếp tục, áo và ảnh bạn chọn vẫn được giữ.'
                  : _register
                  ? 'Tạo tài khoản để thử đồ và lưu kết quả.'
                  : 'Đăng nhập để thử đồ và xem lại lịch sử của bạn.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 28),
            TextField(
              controller: _email,
              enabled: !_submitting,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              autocorrect: false,
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(
                labelText: 'Email',
                prefixIcon: const Icon(Icons.mail_outline),

                errorText: _emailError == null
                    ? null
                    : errorMessage(_emailError!),
                errorMaxLines: 3,
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _password,
              enabled: !_submitting,
              obscureText: !_showPassword,
              autofillHints: [
                _register ? AutofillHints.newPassword : AutofillHints.password,
              ],
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                labelText: 'Mật khẩu',
                prefixIcon: const Icon(Icons.lock_outline),
                helperText: _register ? 'Từ 8 đến 128 ký tự' : null,

                errorText: _passwordError == null
                    ? null
                    : errorMessage(_passwordError!),
                errorMaxLines: 3,
                suffixIcon: IconButton(
                  tooltip: _showPassword ? 'Ẩn mật khẩu' : 'Hiện mật khẩu',
                  icon: Icon(
                    _showPassword
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                  ),
                  onPressed: () =>
                      setState(() => _showPassword = !_showPassword),
                ),
              ),
            ),
            if (_formError != null) ...[
              const SizedBox(height: 16),
              ErrorNote(_formError!),
            ],
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _submitting ? null : _submit,
              child: _submitting
                  ? const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                        SizedBox(width: 12),
                        Text('Đang gửi…'),
                      ],
                    )
                  : Text(_register ? 'Tạo tài khoản' : 'Đăng nhập'),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: _submitting
                  ? null
                  : () => setState(() {
                      _register = !_register;
                      _emailError = _passwordError = _formError = null;
                    }),
              child: Text(
                _register
                    ? 'Đã có tài khoản? Đăng nhập'
                    : 'Chưa có tài khoản? Tạo tài khoản',
              ),
            ),
          ],
        ),
      ),
    );
  }
}
