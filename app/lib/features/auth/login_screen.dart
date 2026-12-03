/// Màn đăng nhập bắt buộc: không có phiên đăng nhập thì chưa vào app được
/// (không có nút bỏ qua). Bên trái là biểu ngữ xanh có biểu tượng app, bên
/// phải là form email + mật khẩu với hai tab "Đăng nhập" | "Đăng ký".
/// Mở lần đầu hoặc sau khi đăng xuất thì đi tiếp sang [LoginScreen.next];
/// mở từ Cài đặt (đăng nhập lại khi phiên hết hạn) thì quay lại màn trước.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/sync/neon_client.dart';
import '../../core/sync/restore_service.dart';
import '../../core/database/database_provider.dart';
import '../onboarding/onboarding_screen.dart';
import '../onboarding/onboarding_service.dart';
import '../room/room_screen.dart';
import '../town/town_screen.dart';
import 'town_loading.dart';
import '../../core/sync/sync_providers.dart';
import '../../core/theme/app_theme.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key, this.next, this.takenOver = false});

  static const String route = '/login';

  /// Màn đi tiếp sau khi đăng nhập thành công.
  /// Null = mở từ Cài đặt: quay lại màn trước.
  final String? next;

  /// Vừa bị đăng xuất vì tài khoản đăng nhập trên máy khác.
  final bool takenOver;

  /// Xanh của biểu ngữ bên trái.
  static const Color bannerBlue = Color(0xFF4FA3E0);
  static const Color _track = Color(0xFFF1E4D0);
  static const Color _fieldBorder = Color(0xFFE3D3BC);
  static const Color _coralText = Color(0xFF3A1410);

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _signUp = false;
  bool _busy = false;
  bool _restoring = false;
  String? _error;
  String? _restoreError;

  @override
  void initState() {
    super.initState();
    // Đăng nhập lại khi phiên hết hạn: điền sẵn email đang dùng.
    _email.text = ref.read(authProvider).email ?? '';
    if (widget.takenOver) _error = takenOverMessage;
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  static final _emailRe = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  /// Độ dài mật khẩu tối thiểu của Neon Auth.
  static const int minPassword = 8;

  /// Thông báo khi máy khác đã đăng nhập tài khoản.
  static const String takenOverMessage =
      'Tài khoản đã đăng nhập trên máy khác.';

  /// Kiểm tra trước khi gọi mạng; trả thông báo lỗi hoặc null nếu hợp lệ.
  String? _validate(String email, String password) {
    if (email.isEmpty || password.isEmpty) {
      return 'Hãy nhập email và mật khẩu.';
    }
    if (!_emailRe.hasMatch(email)) {
      return 'Email chưa đúng dạng (vd: ten@gmail.com).';
    }
    if (_signUp) {
      if (password.length < minPassword) {
        return 'Mật khẩu cần ít nhất $minPassword ký tự.';
      }
      if (password != _confirm.text) return 'Hai mật khẩu chưa giống nhau.';
    }
    return null;
  }

  static String errorText(NeonException e) => switch (e.kind) {
    NeonErrorKind.network => 'Không có mạng. Kiểm tra kết nối rồi thử lại.',
    NeonErrorKind.server =>
      'Máy chủ đang bận hoặc vừa thức dậy. Thử lại sau ít giây nhé.',
    _ => e.message,
  };

  Future<void> _forgot() async {
    final sent = await showDialog<bool>(
      context: context,
      builder: (_) => ForgotPasswordDialog(initialEmail: _email.text.trim()),
    );
    if (sent == true && mounted) {
      setState(() => _error = null);
    }
  }

  void _leave() {
    final next = widget.next;
    if (next != null) {
      context.go(next);
    } else if (context.canPop()) {
      context.pop();
    }
  }

  Future<void> _submit() async {
    final email = _email.text.trim();
    final password = _password.text;
    final invalid = _validate(email, password);
    if (invalid != null) {
      setState(() => _error = invalid);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(authProvider.notifier)
          .signIn(email, password, signUp: _signUp, syncAfter: false);
      if (mounted) await _restore();
    } on NeonException catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = errorText(e);
        });
      }
    }
  }

  /// Sau đăng nhập: khôi phục dữ liệu bé chính từ server nếu máy chưa có
  /// (cài lại app), rồi vào thẳng Phòng; không có gì để khôi phục thì đi
  /// tiếp như trước (mở đầu cho máy mới). Lỗi thì hiện thông báo + Thử lại,
  /// không tự chuyển sang mở đầu.
  Future<void> _restore() async {
    setState(() {
      _restoring = true;
      _restoreError = null;
    });
    try {
      final out = await ref.read(authProvider.notifier).restoreAfterLogin();
      if (!mounted) return;
      if (out == RestoreOutcome.restored ||
          (out == RestoreOutcome.sameChild && widget.next != null)) {
        // Có dữ liệu của tài khoản trên máy: vào thẳng Thị trấn.
        context.go(TownScreen.route);
      } else if (widget.next == RoomScreen.route &&
          !await OnboardingService(db: ref.read(databaseProvider))
              .isCompleted()) {
        // Vừa đăng xuất (máy về trạng thái mới) và tài khoản chưa có bé.
        if (mounted) context.go(OnboardingScreen.route);
      } else {
        _leave();
      }
    } on RestoreException catch (e) {
      if (mounted) setState(() => _restoreError = e.message);
    }
  }

  void _setMode({required bool signUp}) {
    if (_busy || _signUp == signUp) return;
    setState(() {
      _signUp = signUp;
      _error = null;
    });
  }

  // ---------------------------------------------------------- biểu ngữ

  Widget _banner() => ColoredBox(
    key: const Key('login-banner'),
    color: LoginScreen.bannerBlue,
    child: LayoutBuilder(
      builder: (context, c) {
        // Màn thấp (360dp, 248dp): thu nhỏ biểu tượng cho vừa, không cuộn.
        final icon = (c.maxHeight - 110).clamp(72.0, 200.0);
        return Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(40 * icon / 200),
                  child: Image.asset(
                    'assets/images/ui/ui_app_icon.webp',
                    key: const Key('login-app-icon'),
                    width: icon,
                    height: icon,
                    fit: BoxFit.cover,
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Luyện Toán TIMO mỗi ngày\ncùng thú cưng của bạn',
                  key: Key('login-tagline'),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    height: 1.3,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );

  // ---------------------------------------------------------- form

  Widget _tab(Key key, String label, bool selected, VoidCallback onTap) =>
      Expanded(
        child: GestureDetector(
          key: key,
          behavior: HitTestBehavior.opaque,
          onTap: _busy ? null : onTap,
          child: Container(
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selected ? AppTheme.plum : Colors.transparent,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: selected ? Colors.white : AppTheme.plum,
              ),
            ),
          ),
        ),
      );

  Widget _tabs() => Container(
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(
      color: LoginScreen._track,
      borderRadius: BorderRadius.circular(24),
    ),
    child: Row(
      children: [
        _tab(
          const Key('login-tab-login'),
          'Đăng nhập',
          !_signUp,
          () => _setMode(signUp: false),
        ),
        _tab(
          const Key('login-tab-signup'),
          'Đăng ký',
          _signUp,
          () => _setMode(signUp: true),
        ),
      ],
    ),
  );

  Widget _field({
    required Key key,
    required String label,
    required String hint,
    required TextEditingController controller,
    bool obscure = false,
    TextInputType? keyboardType,
    ValueChanged<String>? onSubmitted,
  }) {
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: LoginScreen._fieldBorder, width: 2),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w800,
            color: AppTheme.plum,
          ),
        ),
        const SizedBox(height: 4),
        TextField(
          key: key,
          controller: controller,
          obscureText: obscure,
          keyboardType: keyboardType,
          autocorrect: false,
          onSubmitted: onSubmitted,
          decoration: InputDecoration(
            hintText: hint,
            isDense: true,
            filled: true,
            fillColor: Colors.white,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 12,
            ),
            border: border,
            enabledBorder: border,
            focusedBorder: border.copyWith(
              borderSide: const BorderSide(color: AppTheme.plum, width: 2),
            ),
          ),
        ),
      ],
    );
  }

  Widget _form() => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _tabs(),
      const SizedBox(height: 12),
      _field(
        key: const Key('login-email'),
        label: 'Email',
        hint: 'ten@gmail.com',
        controller: _email,
        keyboardType: TextInputType.emailAddress,
      ),
      const SizedBox(height: 8),
      _field(
        key: const Key('login-password'),
        label: 'Mật khẩu',
        hint: 'Ít nhất $minPassword ký tự',
        controller: _password,
        obscure: true,
        onSubmitted: (_) => _signUp ? null : _submit(),
      ),
      if (_signUp) ...[
        const SizedBox(height: 8),
        _field(
          key: const Key('login-confirm'),
          label: 'Nhập lại mật khẩu',
          hint: 'Nhập lại mật khẩu',
          controller: _confirm,
          obscure: true,
          onSubmitted: (_) => _submit(),
        ),
      ],
      if (_error != null)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            _error!,
            key: const Key('login-error'),
            style: const TextStyle(
              color: Color(0xFFC62828),
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      const SizedBox(height: 12),
      SizedBox(
        height: 48,
        child: ElevatedButton(
          key: const Key('login-submit'),
          onPressed: _busy ? null : _submit,
          style: ElevatedButton.styleFrom(
            backgroundColor: AppTheme.coral,
            foregroundColor: LoginScreen._coralText,
            disabledBackgroundColor: AppTheme.coral.withValues(alpha: 0.5),
            disabledForegroundColor: LoginScreen._coralText,
            minimumSize: const Size.fromHeight(48),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
            ),
          ),
          child: Text(
            _busy ? 'Đang xử lý...' : (_signUp ? 'Tạo tài khoản' : 'Đăng nhập'),
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
        ),
      ),
      if (!_signUp)
        TextButton(
          key: const Key('login-forgot'),
          onPressed: _busy ? null : _forgot,
          child: const Text('Quên mật khẩu?'),
        ),
    ],
  );

  Widget _restoringPanel() => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ...[
            Text(
              _restoreError!,
              key: const Key('login-restore-error'),
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Color(0xFFC62828),
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 12),
            ElevatedButton(
              key: const Key('login-restore-retry'),
              onPressed: _restore,
              child: const Text('Thử lại'),
            ),
            if (widget.next == null)
              TextButton(
                key: const Key('login-restore-skip'),
                onPressed: _leave,
                child: const Text('Bỏ qua'),
              ),
          ],
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    if (_restoring) {
      return Scaffold(
        key: const Key('login-screen'),
        backgroundColor: AppTheme.cream,
        body: _restoreError == null
            ? const TownLoading()
            : SafeArea(child: _restoringPanel()),
      );
    }
    return Scaffold(
      key: const Key('login-screen'),
      backgroundColor: AppTheme.cream,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 560;
            final panel = SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: _form(),
                    ),
                  ),
                ),
              ),
            );
            if (!wide) return panel;
            return Row(
              children: [
                Expanded(flex: 2, child: _banner()),
                Expanded(flex: 3, child: panel),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Hộp "Quên mật khẩu?": nhập email, app xin Neon Auth gửi email đặt lại
/// mật khẩu; người dùng bấm liên kết trong email để đặt mật khẩu mới trên
/// trang web của TimoKid (trình duyệt), rồi quay lại app đăng nhập.
class ForgotPasswordDialog extends ConsumerStatefulWidget {
  const ForgotPasswordDialog({super.key, this.initialEmail = ''});

  final String initialEmail;

  @override
  ConsumerState<ForgotPasswordDialog> createState() =>
      _ForgotPasswordDialogState();
}

class _ForgotPasswordDialogState extends ConsumerState<ForgotPasswordDialog> {
  late final _email = TextEditingController(text: widget.initialEmail);
  bool _busy = false;
  bool _sent = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final email = _email.text.trim();
    if (!_LoginScreenState._emailRe.hasMatch(email)) {
      setState(() => _error = 'Email chưa đúng dạng (vd: ten@gmail.com).');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(authProvider.notifier).requestPasswordReset(email);
      if (mounted) {
        setState(() {
          _busy = false;
          _sent = true;
        });
      }
    } on NeonException catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = _LoginScreenState.errorText(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      key: const Key('forgot-dialog'),
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Quên mật khẩu?',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 6),
              if (_sent)
                const Text(
                  'Nếu email này đã có tài khoản, TimoKid vừa gửi một thư kèm '
                  'liên kết đặt lại mật khẩu (xem cả mục Thư rác). Bấm liên kết '
                  'trong thư, đặt mật khẩu mới trên trang web rồi quay lại app '
                  'đăng nhập.',
                  key: Key('forgot-sent'),
                )
              else ...[
                const Text(
                  'Nhập email đã đăng ký. TimoKid sẽ gửi thư có liên kết để '
                  'đặt mật khẩu mới.',
                ),
                TextField(
                  key: const Key('forgot-email'),
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  autocorrect: false,
                  onSubmitted: (_) => _send(),
                  decoration: InputDecoration(
                    labelText: 'Email',
                    isDense: true,
                    errorText: _error,
                    errorMaxLines: 3,
                  ),
                ),
              ],
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    key: const Key('forgot-close'),
                    onPressed: () => Navigator.of(context).pop(_sent),
                    child: Text(_sent ? 'Đóng' : 'Hủy'),
                  ),
                  if (!_sent)
                    ElevatedButton(
                      key: const Key('forgot-send'),
                      onPressed: _busy ? null : _send,
                      child: Text(_busy ? 'Đang gửi...' : 'Gửi thư'),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
