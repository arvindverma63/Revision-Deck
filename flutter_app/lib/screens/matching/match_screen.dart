import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import '../../services/api_service.dart';
import '../../models/user_model.dart';
import '../../app_theme.dart';

class MatchScreen extends StatefulWidget {
  const MatchScreen({super.key});

  @override
  State<MatchScreen> createState() => _MatchScreenState();
}

class _MatchScreenState extends State<MatchScreen> {
  List<Map<String, dynamic>> _matches = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadMatches();
  }

  Future<void> _loadMatches() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await context.read<ApiService>().get('/match/suggest');
      setState(() {
        _matches = List<Map<String, dynamic>>.from(res.data['data']);
        _loading = false;
      });
    } catch (_) {
      setState(() {
        _error = 'Complete your profile to see study partner suggestions.';
        _loading = false;
      });
    }
  }

  Future<void> _sendRequest(String userId) async {
    try {
      await context.read<ApiService>().post('/match/request', {'matched_user_id': userId});
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Connection request sent!')),
      );
    } catch (_) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Failed to send request')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(
        title: const Text('Study Partners'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded, size: 20),
            onPressed: _loadMatches,
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? _ErrorState(message: _error!)
              : _matches.isEmpty
                  ? _EmptyState()
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                      itemCount: _matches.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (_, i) {
                        final item = _matches[i];
                        final user = UserModel.fromJson(
                            item['user'] as Map<String, dynamic>);
                        final score = item['score'] as int;
                        return _MatchCard(
                          user: user,
                          score: score,
                          onConnect: () => _sendRequest(user.id),
                        );
                      },
                    ),
    );
  }
}

class _MatchCard extends StatelessWidget {
  final UserModel user;
  final int score;
  final VoidCallback onConnect;

  const _MatchCard(
      {required this.user, required this.score, required this.onConnect});

  @override
  Widget build(BuildContext context) {
    final Color scoreColor = score >= 70
        ? kSuccess
        : score >= 50
            ? kWarning
            : kSub;

    return Container(
      decoration: BoxDecoration(
        color: kSurface,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withOpacity(0.05),
              blurRadius: 8,
              offset: const Offset(0, 2)),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            AvatarCircle(name: user.name, radius: 26, fontSize: 18),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    user.name.isNotEmpty ? user.name : 'Anonymous',
                    style: GoogleFonts.inter(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                        color: kText),
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 6,
                    children: [
                      _Pill(user.exam),
                      if ((user.city ?? '').isNotEmpty) _Pill(user.city!),
                      _Pill(user.level ?? 'beginner', capitalize: true),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Column(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: scoreColor.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '$score%',
                    style: GoogleFonts.inter(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                        color: scoreColor),
                  ),
                ),
                const SizedBox(height: 2),
                Text('match',
                    style: GoogleFonts.inter(fontSize: 10, color: kSub)),
                const SizedBox(height: 8),
                SizedBox(
                  height: 32,
                  child: FilledButton(
                    onPressed: onConnect,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(60, 32),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      textStyle: GoogleFonts.inter(
                          fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                    child: const Text('Connect'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  final String text;
  final bool capitalize;
  const _Pill(this.text, {this.capitalize = false});

  @override
  Widget build(BuildContext context) {
    final label = capitalize && text.isNotEmpty
        ? '${text[0].toUpperCase()}${text.substring(1)}'
        : text;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: kBg,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: kDivider),
      ),
      child: Text(label,
          style: GoogleFonts.inter(fontSize: 11, color: kSub)),
    );
  }
}

class _EmptyState extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 72, height: 72,
            decoration: BoxDecoration(
              color: kPrimary.withOpacity(0.08),
              borderRadius: BorderRadius.circular(20),
            ),
            child: const Icon(Icons.people_outline_rounded,
                size: 36, color: kPrimary),
          ),
          const SizedBox(height: 14),
          Text('No matches yet',
              style: GoogleFonts.inter(
                  fontSize: 16, fontWeight: FontWeight.w600, color: kText)),
          const SizedBox(height: 6),
          Text('Check back after completing your profile',
              style: GoogleFonts.inter(fontSize: 13, color: kSub)),
        ],
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  final String message;
  const _ErrorState({required this.message});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.info_outline_rounded, size: 36, color: kSub),
            const SizedBox(height: 12),
            Text(message,
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(fontSize: 14, color: kSub, height: 1.5)),
          ],
        ),
      ),
    );
  }
}
