import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import '../../services/auth_service.dart';
import '../../services/api_service.dart';
import '../../app_theme.dart';
import 'vibe_check_screen.dart';
import '../home/home_screen.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final PageController _pageController = PageController();
  int _currentPage = 0;

  final _phoneController = TextEditingController();
  final _otpController = TextEditingController();
  String? _verificationId;
  bool _otpSent = false;
  bool _loading = false;

  final _nameController = TextEditingController();
  String _selectedExam = 'GATE';
  int _targetYear = 2027;
  final _cityController = TextEditingController();
  final List<String> _exams = ['JEE', 'GATE', 'UPSC', 'NEET', 'SSC', 'CA', 'Other'];

  void _nextPage() {
    _pageController.nextPage(
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeInOut,
    );
    setState(() => _currentPage++);
  }

  Future<void> _testLogin() async {
    ApiService.testMode = true;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => const HomeScreen()),
    );
  }

  Future<void> _sendOTP() async {
    if (_phoneController.text.length < 10) {
      _showSnack('Enter a valid 10-digit number');
      return;
    }
    setState(() => _loading = true);
    await context.read<AuthService>().sendOTP(
      phoneNumber: '+91${_phoneController.text.trim()}',
      onCodeSent: (id) => setState(() {
        _verificationId = id;
        _otpSent = true;
        _loading = false;
      }),
      onError: (err) {
        setState(() => _loading = false);
        _showSnack(err);
      },
    );
  }

  Future<void> _verifyOTP() async {
    if (_verificationId == null) return;
    setState(() => _loading = true);
    try {
      final auth = context.read<AuthService>();
      await auth.verifyOTP(
          verificationId: _verificationId!, otp: _otpController.text.trim());
      final idToken = await auth.currentUser?.getIdToken();
      if (idToken != null) {
        await context.read<ApiService>().post('/auth/verify', {'id_token': idToken});
      }
      setState(() => _loading = false);
      _nextPage();
    } catch (_) {
      setState(() => _loading = false);
      _showSnack('Invalid OTP. Please try again.');
    }
  }

  Future<void> _saveProfile() async {
    if (_nameController.text.trim().isEmpty) {
      _showSnack('Please enter your name');
      return;
    }
    setState(() => _loading = true);
    try {
      await context.read<ApiService>().post('/users/update', {
        'name': _nameController.text.trim(),
        'exam': _selectedExam,
        'target_year': _targetYear,
        'city': _cityController.text.trim(),
      });
      setState(() => _loading = false);
      _nextPage();
    } catch (_) {
      setState(() => _loading = false);
      _showSnack('Failed to save profile. Try again.');
    }
  }

  void _showSnack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: PageView(
        controller: _pageController,
        physics: const NeverScrollableScrollPhysics(),
        children: [
          _PhonePage(
            phoneController: _phoneController,
            otpController: _otpController,
            otpSent: _otpSent,
            loading: _loading,
            onSendOTP: _sendOTP,
            onVerifyOTP: _verifyOTP,
            onTestLogin: _testLogin,
          ),
          _ProfilePage(
            nameController: _nameController,
            cityController: _cityController,
            selectedExam: _selectedExam,
            targetYear: _targetYear,
            exams: _exams,
            loading: _loading,
            onExamChanged: (v) => setState(() => _selectedExam = v!),
            onYearChanged: (v) => setState(() => _targetYear = v!),
            onSave: _saveProfile,
          ),
          VibeCheckScreen(onComplete: () {
            Navigator.of(context).pushReplacement(
              MaterialPageRoute(builder: (_) => const HomeScreen()),
            );
          }),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _phoneController.dispose();
    _otpController.dispose();
    _nameController.dispose();
    _cityController.dispose();
    _pageController.dispose();
    super.dispose();
  }
}

// ─── Step indicator ──────────────────────────────────────────────────────────
class _StepDots extends StatelessWidget {
  final int current;
  final int total;
  const _StepDots({required this.current, required this.total});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(total, (i) {
        final active = i == current;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          margin: const EdgeInsets.symmetric(horizontal: 3),
          width: active ? 20 : 6,
          height: 6,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(3),
            color: active ? kPrimary : kDivider,
          ),
        );
      }),
    );
  }
}

// ─── Page 1: Phone / OTP ─────────────────────────────────────────────────────
class _PhonePage extends StatelessWidget {
  final TextEditingController phoneController;
  final TextEditingController otpController;
  final bool otpSent;
  final bool loading;
  final VoidCallback onSendOTP;
  final VoidCallback onVerifyOTP;
  final VoidCallback onTestLogin;

  const _PhonePage({
    required this.phoneController,
    required this.otpController,
    required this.otpSent,
    required this.loading,
    required this.onSendOTP,
    required this.onVerifyOTP,
    required this.onTestLogin,
  });

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 48),
            _StepDots(current: 0, total: 3),
            const SizedBox(height: 32),
            Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF2F80ED), Color(0xFF56A0F5)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Icon(Icons.phone_android_rounded,
                  color: Colors.white, size: 28),
            ),
            const SizedBox(height: 20),
            Text('Enter your\nphone number',
                style: GoogleFonts.inter(
                    fontSize: 26, fontWeight: FontWeight.w800, color: kText,
                    height: 1.2)),
            const SizedBox(height: 8),
            Text(
              otpSent
                  ? 'We sent a 6-digit OTP to +91 ${phoneController.text}'
                  : 'We\'ll send a one-time password to verify you.',
              style: GoogleFonts.inter(fontSize: 14, color: kSub),
            ),
            const SizedBox(height: 32),
            if (!otpSent) ...[
              TextField(
                controller: phoneController,
                keyboardType: TextInputType.phone,
                maxLength: 10,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                style: GoogleFonts.inter(fontSize: 16, fontWeight: FontWeight.w500),
                decoration: InputDecoration(
                  counterText: '',
                  hintText: '98765 43210',
                  prefixIcon: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text('🇮🇳', style: TextStyle(fontSize: 18)),
                        const SizedBox(width: 6),
                        Text('+91',
                            style: GoogleFonts.inter(
                                fontSize: 15, fontWeight: FontWeight.w600, color: kText)),
                        Container(
                            margin: const EdgeInsets.only(left: 10),
                            width: 1,
                            height: 20,
                            color: kDivider),
                        const SizedBox(width: 4),
                      ],
                    ),
                  ),
                ),
              ),
            ] else ...[
              TextField(
                controller: otpController,
                keyboardType: TextInputType.number,
                maxLength: 6,
                autofocus: true,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(
                    fontSize: 28, fontWeight: FontWeight.w700,
                    letterSpacing: 12, color: kText),
                decoration: const InputDecoration(counterText: '', hintText: '• • • • • •'),
              ),
            ],
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: FilledButton(
                onPressed: loading ? null : (otpSent ? onVerifyOTP : onSendOTP),
                child: loading
                    ? const SizedBox(
                        width: 20, height: 20,
                        child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                    : Text(otpSent ? 'Verify OTP' : 'Send OTP'),
              ),
            ),
            if (otpSent) ...[
              const SizedBox(height: 12),
              Center(
                child: TextButton(
                  onPressed: loading ? null : onSendOTP,
                  child: const Text('Resend OTP'),
                ),
              ),
            ],
            const SizedBox(height: 40),
            const Row(children: [
              Expanded(child: Divider()),
              Padding(padding: EdgeInsets.symmetric(horizontal: 12),
                  child: Text('or', style: TextStyle(color: kSub, fontSize: 13))),
              Expanded(child: Divider()),
            ]),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              height: 46,
              child: OutlinedButton.icon(
                onPressed: loading ? null : onTestLogin,
                icon: const Icon(Icons.developer_mode_rounded, size: 18),
                label: const Text('Test Login (Dev mode)'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: kSub,
                  side: const BorderSide(color: kDivider),
                  textStyle: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w500),
                ),
              ),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}

// ─── Page 2: Profile ─────────────────────────────────────────────────────────
class _ProfilePage extends StatelessWidget {
  final TextEditingController nameController;
  final TextEditingController cityController;
  final String selectedExam;
  final int targetYear;
  final List<String> exams;
  final bool loading;
  final ValueChanged<String?> onExamChanged;
  final ValueChanged<int?> onYearChanged;
  final VoidCallback onSave;

  const _ProfilePage({
    required this.nameController,
    required this.cityController,
    required this.selectedExam,
    required this.targetYear,
    required this.exams,
    required this.loading,
    required this.onExamChanged,
    required this.onYearChanged,
    required this.onSave,
  });

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 48),
            _StepDots(current: 1, total: 3),
            const SizedBox(height: 32),
            Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF43E97B), Color(0xFF38F9D7)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Icon(Icons.person_outline_rounded,
                  color: Colors.white, size: 28),
            ),
            const SizedBox(height: 20),
            Text('Your profile',
                style: GoogleFonts.inter(
                    fontSize: 26, fontWeight: FontWeight.w800, color: kText)),
            const SizedBox(height: 8),
            Text('Help us personalise your experience',
                style: GoogleFonts.inter(fontSize: 14, color: kSub)),
            const SizedBox(height: 28),
            TextField(
              controller: nameController,
              textCapitalization: TextCapitalization.words,
              style: GoogleFonts.inter(fontSize: 15, fontWeight: FontWeight.w500),
              decoration: const InputDecoration(
                hintText: 'Full Name',
                prefixIcon: Icon(Icons.badge_outlined, size: 20, color: kSub),
              ),
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              value: selectedExam,
              style: GoogleFonts.inter(fontSize: 15, color: kText),
              decoration: const InputDecoration(
                hintText: 'Target Exam',
                prefixIcon: Icon(Icons.school_outlined, size: 20, color: kSub),
              ),
              items: exams.map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(),
              onChanged: onExamChanged,
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<int>(
              value: targetYear,
              style: GoogleFonts.inter(fontSize: 15, color: kText),
              decoration: const InputDecoration(
                hintText: 'Target Year',
                prefixIcon: Icon(Icons.calendar_today_outlined, size: 20, color: kSub),
              ),
              items: [2026, 2027, 2028]
                  .map((y) => DropdownMenuItem(value: y, child: Text(y.toString())))
                  .toList(),
              onChanged: onYearChanged,
            ),
            const SizedBox(height: 14),
            TextField(
              controller: cityController,
              textCapitalization: TextCapitalization.words,
              style: GoogleFonts.inter(fontSize: 15, fontWeight: FontWeight.w500),
              decoration: const InputDecoration(
                hintText: 'City',
                prefixIcon: Icon(Icons.location_city_outlined, size: 20, color: kSub),
              ),
            ),
            const SizedBox(height: 28),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: FilledButton(
                onPressed: loading ? null : onSave,
                child: loading
                    ? const SizedBox(
                        width: 20, height: 20,
                        child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                    : const Text('Continue'),
              ),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}
