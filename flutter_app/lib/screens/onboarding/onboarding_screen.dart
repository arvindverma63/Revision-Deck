import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../services/auth_service.dart';
import '../../services/api_service.dart';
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

  // Step 1: Phone
  final _phoneController = TextEditingController();
  final _otpController = TextEditingController();
  String? _verificationId;
  bool _otpSent = false;
  bool _loading = false;

  // Step 2: Profile
  final _nameController = TextEditingController();
  String _selectedExam = 'GATE';
  int _targetYear = 2027;
  final _cityController = TextEditingController();

  final List<String> _exams = ['JEE', 'GATE', 'UPSC', 'NEET', 'SSC', 'CA', 'Other'];

  void _nextPage() {
    _pageController.nextPage(
      duration: const Duration(milliseconds: 300),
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
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a valid 10-digit number')),
      );
      return;
    }
    setState(() => _loading = true);
    final auth = context.read<AuthService>();
    await auth.sendOTP(
      phoneNumber: '+91${_phoneController.text.trim()}',
      onCodeSent: (id) {
        setState(() {
          _verificationId = id;
          _otpSent = true;
          _loading = false;
        });
      },
      onError: (err) {
        setState(() => _loading = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
      },
    );
  }

  Future<void> _verifyOTP() async {
    if (_verificationId == null) return;
    setState(() => _loading = true);
    try {
      final auth = context.read<AuthService>();
      await auth.verifyOTP(
        verificationId: _verificationId!,
        otp: _otpController.text.trim(),
      );
      // Sync with PHP backend
      final idToken = await auth.currentUser?.getIdToken();
      if (idToken != null) {
        await context.read<ApiService>().post('/auth/verify', {'id_token': idToken});
      }
      setState(() => _loading = false);
      _nextPage();
    } catch (e) {
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Invalid OTP. Please try again.')),
      );
    }
  }

  Future<void> _saveProfile() async {
    if (_nameController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter your name')),
      );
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
    } catch (e) {
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Failed to save profile. Try again.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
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
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 48),
            const Icon(Icons.style_rounded, size: 48, color: Color(0xFF6C63FF)),
            const SizedBox(height: 24),
            Text('Welcome to RevisionDeck',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    )),
            const SizedBox(height: 8),
            const Text('Enter your phone number to get started'),
            const SizedBox(height: 32),
            TextField(
              controller: phoneController,
              keyboardType: TextInputType.phone,
              maxLength: 10,
              decoration: const InputDecoration(
                labelText: 'Phone Number',
                prefixText: '+91 ',
                border: OutlineInputBorder(),
              ),
            ),
            if (otpSent) ...[
              const SizedBox(height: 16),
              TextField(
                controller: otpController,
                keyboardType: TextInputType.number,
                maxLength: 6,
                decoration: const InputDecoration(
                  labelText: 'OTP',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: loading ? null : (otpSent ? onVerifyOTP : onSendOTP),
                child: loading
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(
                            color: Colors.white, strokeWidth: 2),
                      )
                    : Text(otpSent ? 'Verify OTP' : 'Send OTP'),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: loading ? null : onTestLogin,
                child: const Text('Test Login (Dev)'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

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
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 24),
            Text('Your Profile',
                style: Theme.of(context)
                    .textTheme
                    .headlineSmall
                    ?.copyWith(fontWeight: FontWeight.bold)),
            const SizedBox(height: 24),
            TextField(
              controller: nameController,
              decoration: const InputDecoration(
                  labelText: 'Full Name', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              value: selectedExam,
              decoration: const InputDecoration(
                  labelText: 'Target Exam', border: OutlineInputBorder()),
              items: exams
                  .map((e) => DropdownMenuItem(value: e, child: Text(e)))
                  .toList(),
              onChanged: onExamChanged,
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<int>(
              value: targetYear,
              decoration: const InputDecoration(
                  labelText: 'Target Year', border: OutlineInputBorder()),
              items: [2026, 2027, 2028]
                  .map((y) =>
                      DropdownMenuItem(value: y, child: Text(y.toString())))
                  .toList(),
              onChanged: onYearChanged,
            ),
            const SizedBox(height: 16),
            TextField(
              controller: cityController,
              decoration: const InputDecoration(
                  labelText: 'City', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 32),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: loading ? null : onSave,
                child: loading
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(
                            color: Colors.white, strokeWidth: 2))
                    : const Text('Continue'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
