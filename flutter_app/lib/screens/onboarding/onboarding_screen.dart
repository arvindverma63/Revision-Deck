import 'package:dio/dio.dart' show DioException;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../services/auth_service.dart';
import '../../services/api_service.dart';
import '../../app_theme.dart';
import '../../widgets/tg_widgets.dart';
import '../../widgets/chat_widgets.dart';
import 'vibe_check_screen.dart';
import '../home/home_screen.dart';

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

  void _goTo(int page) {
    FocusScope.of(context).unfocus();
    _pages.animateToPage(page, duration: const Duration(milliseconds: 300), curve: Curves.easeInOut);
    setState(() => _page = page);
  }

  void _goHome() {
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const HomeScreen()),
      (_) => false,
    );
  }

  Future<void> _testLogin() async {
    await ApiService.setTestMode(true);
    if (mounted) _goHome();
  }

  Future<void> _googleLogin() async {
    setState(() => _loading = true);
    try {
      final auth = context.read<AuthService>();
      final api = context.read<ApiService>();
      final cred = await auth.signInWithGoogle();
      if (cred == null) {
        if (mounted) setState(() => _loading = false);
        return;
      }
      await ApiService.setTestMode(false);
      final idToken = await cred.user?.getIdToken();
      final res = await api.post('/auth/verify', {'id_token': idToken});
      final body = res.data;
      final data = (body is Map && body['data'] is Map) ? body['data'] as Map : const {};
      final savedName = (data['name'] as String?)?.trim() ?? '';
      if (!mounted) return;
      setState(() => _loading = false);
      if (data['is_new'] != true && savedName.isNotEmpty) {
        _goHome();
        return;
      }
      if (_name.text.isEmpty) _name.text = cred.user?.displayName ?? '';
      _goTo(1);
    } catch (e) {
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
    if (s.contains('network')) return 'No internet connection. Try again.';
    if (e is DioException) return apiErrorMessage(e);
    return "Couldn't sign in with Google. Try again.";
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
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: kSurface,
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
                onTestLogin: _testLogin,
              )
            else
              _SignInPage(
                loading: _loading,
                onGoogle: _googleLogin,
                onTestLogin: _testLogin,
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
            VibeCheckScreen(buttonLabel: 'Start studying', onComplete: _goHome),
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
        Text(subtitle, textAlign: TextAlign.center, style: tgStyle(15, color: kSub, height: 1.4)),
      ],
    );
  }
}

class _SignInPage extends StatelessWidget {
  final bool loading;
  final VoidCallback onGoogle;
  final VoidCallback onTestLogin;
  final VoidCallback? onPhone;

  const _SignInPage({required this.loading, required this.onGoogle, required this.onTestLogin, this.onPhone});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(32, 64, 32, 32),
        children: [
          const _Header(
            icon: Icons.style_rounded,
            title: 'Welcome to RevisionDeck',
            subtitle: 'Flashcards, study groups and an AI tutor for your exam.\nSign in to save your progress.',
          ),
          const SizedBox(height: 40),
          SizedBox(
            height: 50,
            child: OutlinedButton(
              onPressed: loading ? null : onGoogle,
              style: OutlinedButton.styleFrom(
                foregroundColor: kText,
                side: const BorderSide(color: kDivider, width: 1.2),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                textStyle: tgStyle(16, w: FontWeight.w500),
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
            const SizedBox(height: 12),
            TextButton.icon(
              onPressed: loading ? null : onPhone,
              icon: const Icon(Icons.smartphone, size: 18),
              label: const Text('Use phone number instead'),
            ),
          ],
          const SizedBox(height: 16),
          Text(
            'We only use your name and email to set up your account.',
            textAlign: TextAlign.center,
            style: tgStyle(13, color: kSub),
          ),
          const SizedBox(height: 40),
          Center(
            child: TextButton.icon(
              onPressed: loading ? null : onTestLogin,
              icon: const Icon(Icons.science_outlined, size: 18),
              label: const Text('Use test account (dev)'),
              style: TextButton.styleFrom(foregroundColor: kSub, textStyle: tgStyle(14, w: FontWeight.w500)),
            ),
          ),
        ],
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
  final VoidCallback onTestLogin;

  const _PhonePage({
    required this.phone,
    required this.otp,
    required this.otpSent,
    required this.loading,
    required this.onResend,
    required this.onEditNumber,
    required this.onTestLogin,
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
          const SizedBox(height: 40),
          Center(
            child: TextButton.icon(
              onPressed: loading ? null : onTestLogin,
              icon: const Icon(Icons.science_outlined, size: 18),
              label: const Text('Use test account (dev)'),
              style: TextButton.styleFrom(foregroundColor: kSub, textStyle: tgStyle(14, w: FontWeight.w500)),
            ),
          ),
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
