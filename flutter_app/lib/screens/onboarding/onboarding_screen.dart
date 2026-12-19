import 'dart:async' show TimeoutException;
import 'package:dio/dio.dart' show DioException;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../services/auth_service.dart';
import '../../services/api_service.dart';
import '../../services/app_update_service.dart';
import '../../app_theme.dart';
import '../../widgets/tg_widgets.dart';
import '../../widgets/chat_widgets.dart';
import 'vibe_check_screen.dart';
import '../home/home_screen.dart';
import '../prep/syllabus_screen.dart';

/// Phone-number OTP login is hidden for now (needs Firebase billing).
/// Flip to true to show it under the Google button again.
const bool kPhoneLoginEnabled = false;

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _pages = PageController();
  int _page = 0;

  final _phone = TextEditingController();
  final _otp = TextEditingController();
  String? _verificationId;
  bool _otpSent = false;
  bool _loading = false;
  bool _usePhone = false;

  final _name = TextEditingController();
  final _city = TextEditingController();
  String _exam = 'GATE';
  int _targetYear = DateTime.now().year + 1;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) AppUpdateService.checkAndPrompt(context);
    });
  }

  void _goTo(int page) {
    FocusScope.of(context).unfocus();
    _pages.animateToPage(page, duration: const Duration(milliseconds: 300), curve: Curves.easeInOut);
    setState(() => _page = page);
  }

  /// New students land on their exam's syllabus first (built by AI for any exam), then go back to Home.
  void _goHomeWithSyllabus() {
    final nav = Navigator.of(context);
    nav.pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const HomeScreen()), (_) => false);
    if (_exam.trim().isNotEmpty && _exam != 'Other') {
      nav.push(MaterialPageRoute(builder: (_) => const SyllabusScreen(welcome: true)));
    }
  }

  void _goHome() {
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const HomeScreen()),
      (_) => false,
    );
  }

  Future<void> _googleLogin() async {
    if (_loading) return;
    setState(() => _loading = true);
    final auth = context.read<AuthService>();
    final api = context.read<ApiService>();
    var firebaseSignedIn = false;
    try {
      debugPrint('[signin] google: start');
      final cred = await auth.signInWithGoogle();
      if (cred == null) {
        debugPrint('[signin] google: cancelled by user');
        if (mounted) setState(() => _loading = false);
        return;
      }
      firebaseSignedIn = true;
      debugPrint('[signin] firebase ok uid=${cred.user?.uid}');
      await ApiService.setDemoSession(null);
      await ApiService.setTestMode(false);
      final idToken = await cred.user?.getIdToken();
      if (idToken == null) throw StateError('Firebase returned no ID token');
      final res = await api
          .post('/auth/verify', {'id_token': idToken})
          .timeout(const Duration(seconds: 30));
      final body = res.data;
      debugPrint('[signin] verify ${res.statusCode}: ${body is Map ? body['message'] : body.runtimeType}');
      if (body is! Map || body['success'] != true || body['data'] is! Map) {
        throw StateError('Unexpected server response: ${body.toString().substring(0, body.toString().length.clamp(0, 200))}');
      }
      final data = body['data'] as Map;
      final savedName = (data['name'] as String?)?.trim() ?? '';
      if (!mounted) return;
      setState(() => _loading = false);
      if (data['is_new'] != true && savedName.isNotEmpty) {
        debugPrint('[signin] returning user -> home');
        _goHome();
        return;
      }
      debugPrint('[signin] new user -> profile');
      if (_name.text.isEmpty) _name.text = cred.user?.displayName ?? '';
      _goTo(1);
    } catch (e, st) {
      debugPrint('[signin] FAILED: $e\n$st');
      // Don't leave a half signed-in state (Firebase yes, backend no): the next launch would skip sign-in.
      if (firebaseSignedIn) await auth.signOut().catchError((_) {});
      if (!mounted) return;
      setState(() => _loading = false);
      showTgSnack(context, _googleError(e));
    }
  }

  String _googleError(Object e) {
    final s = e.toString();
    if (s.contains('clientConfigurationError') || s.contains('serverClientId') || s.contains('DEVELOPER_ERROR')) {
      return 'Google sign-in is not set up for this build yet (Firebase SHA-1 / OAuth client).';
    }
    // Android Credential Manager: the device has no Google account to offer.
    if (s.contains('No credential')) {
      return 'No Google account on this device. Add one in Settings → Passwords & accounts, then try again.';
    }
    if (s.contains('GoogleSignInExceptionCode.canceled')) return 'Sign-in cancelled.';
    if (e is TimeoutException) return 'The server is taking too long. Check your connection and try again.';
    if (e is DioException) return apiErrorMessage(e);
    if (s.contains('network')) return 'No internet connection. Try again.';
    return "Couldn't finish signing in. Try again.";
  }

  Future<void> _demoLogin() async {
    if (_loading) return;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.tg.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
      builder: (_) => const _DemoSignInSheet(),
    );
    if (ok == true && mounted) {
      _goHome();
    }
  }

  Future<void> _sendOtp() async {
    if (_phone.text.trim().length != 10) {
      showTgSnack(context, 'Enter your 10-digit mobile number');
      return;
    }
    setState(() => _loading = true);
    await context.read<AuthService>().sendOTP(
      phoneNumber: '+91${_phone.text.trim()}',
      onCodeSent: (id) => setState(() {
        _verificationId = id;
        _otpSent = true;
        _loading = false;
      }),
      onError: (err) {
        setState(() => _loading = false);
        showTgSnack(context, err);
      },
    );
  }

  Future<void> _verifyOtp() async {
    if (_verificationId == null || _otp.text.trim().length != 6) {
      showTgSnack(context, 'Enter the 6-digit code');
      return;
    }
    setState(() => _loading = true);
    try {
      final auth = context.read<AuthService>();
      final api = context.read<ApiService>();
      await auth.verifyOTP(verificationId: _verificationId!, otp: _otp.text.trim());
      final idToken = await auth.currentUser?.getIdToken();
      if (idToken != null) await api.post('/auth/verify', {'id_token': idToken});
      if (!mounted) return;
      setState(() => _loading = false);
      _goTo(1);
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
      showTgSnack(context, "That code didn't work. Check it and try again.");
    }
  }

  Future<void> _saveProfile() async {
    if (_name.text.trim().isEmpty) {
      showTgSnack(context, 'Enter your name');
      return;
    }
    setState(() => _loading = true);
    try {
      await context.read<ApiService>().post('/users/update', {
        'name': _name.text.trim(),
        'exam': _exam,
        'target_year': _targetYear,
        'city': _city.text.trim(),
      });
      if (!mounted) return;
      setState(() => _loading = false);
      _goTo(2);
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      showTgSnack(context, apiErrorMessage(e));
    }
  }

  VoidCallback? get _fabAction {
    if (_loading) return null;
    if (_page == 0) return _otpSent ? _verifyOtp : _sendOtp;
    if (_page == 1) return _saveProfile;
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: c.isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: c.surface,
        body: PageView(
          controller: _pages,
          physics: const NeverScrollableScrollPhysics(),
          children: [
            if (_usePhone)
              _PhonePage(
                phone: _phone,
                otp: _otp,
                otpSent: _otpSent,
                loading: _loading,
                onResend: _sendOtp,
                onEditNumber: () => setState(() {
                  _otpSent = false;
                  _otp.clear();
                }),
              )
            else
              _SignInPage(
                loading: _loading,
                onGoogle: _googleLogin,
                onDemo: _demoLogin,
                onPhone: kPhoneLoginEnabled ? () => setState(() => _usePhone = true) : null,
              ),
            _ProfilePage(
              name: _name,
              city: _city,
              exam: _exam,
              targetYear: _targetYear,
              onExam: (v) => setState(() => _exam = v),
              onYear: (v) => setState(() => _targetYear = v),
            ),
            VibeCheckScreen(buttonLabel: 'Start studying', onComplete: _goHomeWithSyllabus),
          ],
        ),
        floatingActionButton: (_page == 1 || (_page == 0 && _usePhone))
            ? FloatingActionButton(
                heroTag: 'fab-onboarding',
                onPressed: _fabAction,
                tooltip: 'Next',
                child: _loading
                    ? const SizedBox(width: 22, height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                    : const Icon(Icons.arrow_forward),
              )
            : null,
      ),
    );
  }

  @override
  void dispose() {
    _phone.dispose();
    _otp.dispose();
    _name.dispose();
    _city.dispose();
    _pages.dispose();
    super.dispose();
  }
}

class _Header extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  const _Header({required this.icon, required this.title, required this.subtitle});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        TgAvatar(name: title, size: 96, icon: icon, colors: const [Color(0xFF72D5FD), Color(0xFF2A9EF1)]),
        const SizedBox(height: 22),
        Text(title, textAlign: TextAlign.center, style: tgStyle(22, w: FontWeight.w500)),
        const SizedBox(height: 8),
        Text(subtitle, textAlign: TextAlign.center, style: tgStyle(15, color: context.tg.sub, height: 1.4)),
      ],
    );
  }
}

class _SignInPage extends StatelessWidget {
  final bool loading;
  final VoidCallback onGoogle;
  final VoidCallback onDemo;
  final VoidCallback? onPhone;

  const _SignInPage({
    required this.loading,
    required this.onGoogle,
    required this.onDemo,
    this.onPhone,
  });

  static const _points = [
    (Icons.auto_awesome, 'AI flashcards in seconds', 'From any topic or your own notes'),
    (Icons.forum_outlined, 'An AI tutor that speaks your language', 'English, Hinglish or हिंदी'),
    (Icons.groups_outlined, 'Study groups & partners', 'Stay consistent with people on your path'),
  ];

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    Widget link(String label, String path) => GestureDetector(
          onTap: () => openWebsitePage(context, path),
          child: Text(label, style: tgStyle(12.5, w: FontWeight.w500, color: kPrimary)),
        );

    return SafeArea(
      child: LayoutBuilder(
        builder: (context, box) => SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(28, 0, 28, 20),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: box.maxHeight - 20),
            child: IntrinsicHeight(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Spacer(flex: 2),
                  const Center(child: TgBrandLogo(size: 96)),
                  const SizedBox(height: 24),
                  Text('Revise smarter.\nRemember more.',
                      textAlign: TextAlign.center,
                      style: tgStyle(28, w: FontWeight.w700, color: c.text, height: 1.15, letterSpacing: -0.4)),
                  const SizedBox(height: 10),
                  Text('The study app for JEE, NEET, GATE, UPSC, SSC and CA aspirants.',
                      textAlign: TextAlign.center, style: tgStyle(15, color: c.sub, height: 1.4)),
                  const SizedBox(height: 28),
                  for (final (icon, title, sub) in _points)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: Row(
                        children: [
                          Container(
                            width: 42,
                            height: 42,
                            decoration: BoxDecoration(
                              color: kPrimary.withValues(alpha: c.isDark ? 0.18 : 0.1),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(icon, color: kPrimary, size: 22),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(title, style: tgStyle(15, w: FontWeight.w600, color: c.text)),
                                const SizedBox(height: 1),
                                Text(sub, style: tgStyle(13.5, color: c.sub)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  const Spacer(flex: 3),
                  SizedBox(
                    height: 52,
                    child: OutlinedButton(
                      onPressed: loading ? null : onGoogle,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: c.text,
                        backgroundColor: c.surface,
                        side: BorderSide(color: c.isDark ? c.divider : const Color(0xFFDADCE0), width: 1.2),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        textStyle: tgStyle(16, w: FontWeight.w600),
                      ),
                      child: loading
                          ? const SizedBox(width: 22, height: 22,
                              child: CircularProgressIndicator(strokeWidth: 2.5, color: kPrimary))
                          : const Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                _GoogleLogo(),
                                SizedBox(width: 12),
                                Text('Continue with Google'),
                              ],
                            ),
                    ),
                  ),
                  if (onPhone != null) ...[
                    const SizedBox(height: 8),
                    TextButton.icon(
                      onPressed: loading ? null : onPhone,
                      icon: const Icon(Icons.smartphone, size: 18),
                      label: const Text('Use phone number instead'),
                    ),
                  ],
                  const SizedBox(height: 6),
                  TextButton(
                    onPressed: loading ? null : onDemo,
                    child: Text('Reviewer / Demo sign in', style: tgStyle(13.5, color: c.sub)),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    alignment: WrapAlignment.center,
                    children: [
                      Text('By continuing you agree to our ', style: tgStyle(12.5, color: c.sub)),
                      link('Terms', '/terms'),
                      Text(' and ', style: tgStyle(12.5, color: c.sub)),
                      link('Privacy Policy', '/privacy'),
                      Text('.', style: tgStyle(12.5, color: c.sub)),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Multi-colour "G" mark drawn with text so no image asset is needed.
class _GoogleLogo extends StatelessWidget {
  const _GoogleLogo();

  @override
  Widget build(BuildContext context) {
    return ShaderMask(
      shaderCallback: (r) => const SweepGradient(
        colors: [Color(0xFFEA4335), Color(0xFFFBBC05), Color(0xFF34A853), Color(0xFF4285F4), Color(0xFFEA4335)],
        stops: [0.0, 0.3, 0.55, 0.8, 1.0],
      ).createShader(r),
      child: Text('G', style: tgStyle(22, w: FontWeight.w700, color: Colors.white, height: 1)),
    );
  }
}

class _PhonePage extends StatelessWidget {
  final TextEditingController phone;
  final TextEditingController otp;
  final bool otpSent;
  final bool loading;
  final VoidCallback onResend;
  final VoidCallback onEditNumber;
  const _PhonePage({
    required this.phone,
    required this.otp,
    required this.otpSent,
    required this.loading,
    required this.onResend,
    required this.onEditNumber,
  });

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(32, 48, 32, 96),
        children: [
          _Header(
            icon: otpSent ? Icons.sms_outlined : Icons.smartphone,
            title: otpSent ? 'Enter code' : 'Your phone number',
            subtitle: otpSent
                ? "We've sent an SMS with a 6-digit code to\n+91 ${phone.text}"
                : 'Please confirm your country code and enter your phone number.',
          ),
          const SizedBox(height: 32),
          if (!otpSent) ...[
            InputDecorator(
              decoration: const InputDecoration(labelText: 'Country'),
              child: Text('🇮🇳  India', style: tgStyle(16)),
            ),
            const SizedBox(height: 16),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                SizedBox(
                  width: 56,
                  child: InputDecorator(
                    decoration: const InputDecoration(),
                    child: Text('+91', style: tgStyle(16)),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: phone,
                    keyboardType: TextInputType.phone,
                    maxLength: 10,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    style: tgStyle(16),
                    decoration: const InputDecoration(counterText: '', hintText: 'Phone number'),
                  ),
                ),
              ],
            ),
          ] else ...[
            TextField(
              controller: otp,
              autofocus: true,
              keyboardType: TextInputType.number,
              maxLength: 6,
              textAlign: TextAlign.center,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              style: tgStyle(24, w: FontWeight.w500, letterSpacing: 10),
              decoration: const InputDecoration(counterText: '', hintText: '––––––'),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                TextButton(onPressed: loading ? null : onResend, child: const Text('Resend code')),
                TextButton(onPressed: loading ? null : onEditNumber, child: const Text('Wrong number?')),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _ProfilePage extends StatelessWidget {
  final TextEditingController name;
  final TextEditingController city;
  final String exam;
  final int targetYear;
  final ValueChanged<String> onExam;
  final ValueChanged<int> onYear;

  const _ProfilePage({
    required this.name,
    required this.city,
    required this.exam,
    required this.targetYear,
    required this.onExam,
    required this.onYear,
  });

  @override
  Widget build(BuildContext context) {
    final years = List.generate(4, (i) => DateTime.now().year + i);
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(32, 48, 32, 96),
        children: [
          const _Header(
            icon: Icons.person_outline,
            title: 'Your info',
            subtitle: 'Tell us your name and what you are preparing for.',
          ),
          const SizedBox(height: 28),
          TextField(
            controller: name,
            textCapitalization: TextCapitalization.words,
            style: tgStyle(16),
            decoration: const InputDecoration(labelText: 'Full name'),
          ),
          const SizedBox(height: 16),
          TgPickerField(
            label: 'Target exam',
            value: exam,
            onTap: () async {
              final v = await pickExam(context, exam);
              if (v != null) onExam(v);
            },
          ),
          const SizedBox(height: 16),
          TgPickerField(
            label: 'Target year',
            value: '$targetYear',
            onTap: () async {
              final v = await showTgPicker<int>(context, title: 'Target year', options: years, selected: targetYear);
              if (v != null) onYear(v);
            },
          ),
          const SizedBox(height: 16),
          TextField(
            controller: city,
            textCapitalization: TextCapitalization.words,
            style: tgStyle(16),
            decoration: const InputDecoration(labelText: 'City (optional)'),
          ),
        ],
      ),
    );
  }
}

class _DemoSignInSheet extends StatefulWidget {
  const _DemoSignInSheet();

  @override
  State<_DemoSignInSheet> createState() => _DemoSignInSheetState();
}

class _DemoSignInSheetState extends State<_DemoSignInSheet> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  bool _obscure = true;
  String? _error;

  Future<void> _submit() async {
    final email = _email.text.trim();
    final pass = _password.text;
    if (email.isEmpty || pass.isEmpty) {
      setState(() => _error = 'Enter both email and password');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await context.read<ApiService>().demoLogin(email: email, password: pass);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = apiErrorMessage(e, 'Invalid email or password');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Center(child: TgSheetHandle()),
              const SizedBox(height: 6),
              Text('Reviewer / Demo sign in', style: tgStyle(19, w: FontWeight.w600)),
              const SizedBox(height: 4),
              Text(
                'For Play review or pre-provisioned demo accounts.',
                style: tgStyle(13.5, color: c.sub),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _email,
                autofocus: true,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                style: tgStyle(15.5),
                decoration: const InputDecoration(
                  labelText: 'Email',
                  hintText: 'reviewer@revisiondeck.app',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _password,
                obscureText: _obscure,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _busy ? null : _submit(),
                style: tgStyle(15.5),
                decoration: InputDecoration(
                  labelText: 'Password',
                  errorText: _error,
                  suffixIcon: IconButton(
                    icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                    onPressed: () => setState(() => _obscure = !_obscure),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              SizedBox(
                height: 48,
                child: FilledButton(
                  onPressed: _busy ? null : _submit,
                  child: _busy
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white),
                        )
                      : const Text('Sign in'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }
}
