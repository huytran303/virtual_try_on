import 'package:flutter/material.dart';

import '../api.dart';
import '../app_state.dart';
import '../common.dart';
import '../theme.dart';
import '../validators.dart';
import 'auth.dart';

class AccountScreen extends StatefulWidget {
  const AccountScreen({super.key});

  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  bool _busy = false;
  String? _error;

  void _toCatalog(String message) {
    final messenger = ScaffoldMessenger.of(context);
    Navigator.of(context).popUntil((route) => route.isFirst);
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _signOut() async {
    setState(() => _busy = true);
    await app.signOut();
    if (mounted) _toCatalog('Đã đăng xuất.');
  }

  Future<void> _delete() async {
    var password = '';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Xóa tài khoản?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Tài khoản, toàn bộ lịch sử và ảnh thử trên máy chủ sẽ bị xóa vĩnh viễn, kể cả lượt thử đang xử lý. '
              'Không thể khôi phục.',
            ),
            const SizedBox(height: 16),
            TextField(
              obscureText: true,
              autofocus: true,
              onChanged: (value) => password = value,
              decoration: const InputDecoration(
                labelText: 'Nhập mật khẩu để xác nhận',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Giữ tài khoản'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              minimumSize: const Size(0, 40),
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Xóa vĩnh viễn'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    if (password.isEmpty) {
      setState(() => _error = 'PASSWORD_REQUIRED');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await app.api.deleteAccount(password);
      await app.forgetAccount();
      if (mounted) _toCatalog('Đã xóa tài khoản và toàn bộ lượt thử.');
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.code);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) => Scaffold(
        appBar: AppBar(title: const Text('Tài khoản')),
        body: SafeArea(
          // While signing out or deleting, the list stays until the screen closes.
          child: !app.loggedIn && !_busy
              ? Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const ErrorNote('UNAUTHENTICATED'),
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: () => Navigator.of(context).pushReplacement(
                          MaterialPageRoute(
                            builder: (_) => const LoginScreen(),
                          ),
                        ),
                        child: const Text('Đăng nhập lại'),
                      ),
                    ],
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    Center(
                      child: CircleAvatar(
                        radius: 40,
                        backgroundColor: ink,
                        child: Text(
                          (app.email ?? '?').characters.first.toUpperCase(),
                          style: display(32).copyWith(color: Colors.white),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      app.email ?? '',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Email đăng nhập',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 28),
                    Panel(
                      child: Column(
                        children: [
                          ListTile(
                            leading: const Icon(Icons.lock_outline),
                            title: const Text('Đổi mật khẩu'),
                            trailing: const Icon(Icons.chevron_right),
                            enabled: !_busy,
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => const ChangePasswordScreen(),
                              ),
                            ),
                          ),
                          const Divider(height: 1, indent: 56),
                          ListTile(
                            leading: const Icon(Icons.logout),
                            title: const Text('Đăng xuất'),
                            enabled: !_busy,
                            onTap: _signOut,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    if (_error != null) ...[
                      ErrorNote(_error!),
                      const SizedBox(height: 16),
                    ],
                    Panel(
                      child: ListTile(
                        leading: Icon(
                          Icons.delete_forever_outlined,
                          color: Theme.of(context).colorScheme.error,
                        ),
                        title: Text(
                          'Xóa tài khoản',
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                        subtitle: const Text(
                          'Xóa vĩnh viễn tài khoản, lịch sử và ảnh thử trên máy chủ.',
                        ),
                        enabled: !_busy,
                        onTap: _delete,
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({super.key});

  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  final _current = TextEditingController();
  final _next = TextEditingController();
  bool _submitting = false;
  bool _showPassword = false;
  String? _currentError;
  String? _nextError;
  String? _formError;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    setState(() {
      _currentError = _current.text.isEmpty ? 'PASSWORD_REQUIRED' : null;
      _nextError = validatePassword(_next.text, register: true);
      _formError = null;
    });
    if (_currentError != null || _nextError != null) return;

    setState(() => _submitting = true);
    try {
      await app.api.changePassword(_current.text, _next.text);
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      Navigator.of(context).pop();
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'Đã đổi mật khẩu. Các thiết bị khác đã được đăng xuất.',
          ),
        ),
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _currentError = e.fields['currentPassword'];
        _nextError = e.fields['newPassword'];
        if (e.fields.isEmpty) _formError = e.code;
      });
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  InputDecoration _decoration(String label, String? error, {String? helper}) =>
      InputDecoration(
        labelText: label,
        helperText: helper,

        errorText: error == null ? null : errorMessage(error),
        errorMaxLines: 3,
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Đổi mật khẩu')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            TextField(
              controller: _current,
              enabled: !_submitting,
              obscureText: !_showPassword,
              autofillHints: const [AutofillHints.password],
              textInputAction: TextInputAction.next,
              decoration: _decoration('Mật khẩu hiện tại', _currentError),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _next,
              enabled: !_submitting,
              obscureText: !_showPassword,
              autofillHints: const [AutofillHints.newPassword],
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _submit(),
              decoration: _decoration(
                'Mật khẩu mới',
                _nextError,
                helper: 'Từ 8 đến 128 ký tự',
              ),
            ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: _showPassword,
              onChanged: (value) => setState(() => _showPassword = value!),
              title: const Text('Hiện mật khẩu'),
            ),
            Text(
              'Sau khi đổi, các thiết bị khác đang đăng nhập sẽ bị đăng xuất.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (_formError != null) ...[
              const SizedBox(height: 16),
              ErrorNote(_formError!),
            ],
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _submitting ? null : _submit,
              child: Text(_submitting ? 'Đang lưu…' : 'Đổi mật khẩu'),
            ),
          ],
        ),
      ),
    );
  }
}
