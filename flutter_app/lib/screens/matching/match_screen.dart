import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../services/api_service.dart';
import '../../models/user_model.dart';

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
    } catch (e) {
      setState(() {
        _error = 'Could not load matches. Make sure your profile is complete.';
        _loading = false;
      });
    }
  }

  Future<void> _sendRequest(String matchedUserId) async {
    try {
      await context.read<ApiService>().post('/match/request', {
        'matched_user_id': matchedUserId,
      });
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
      appBar: AppBar(
        title: const Text('Find Study Partners'),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _loadMatches),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(_error!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.grey)),
                  ),
                )
              : _matches.isEmpty
                  ? const Center(
                      child: Text('No matches found yet.\nCheck back later!',
                          textAlign: TextAlign.center))
                  : ListView.builder(
                      padding: const EdgeInsets.all(16),
                      itemCount: _matches.length,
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
    final color = score >= 70
        ? Colors.green
        : score >= 50
            ? Colors.orange
            : Colors.grey;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            CircleAvatar(
              radius: 28,
              backgroundColor: const Color(0xFF6C63FF),
              child: Text(
                user.name.isNotEmpty ? user.name[0].toUpperCase() : '?',
                style:
                    const TextStyle(color: Colors.white, fontSize: 20),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(user.name.isNotEmpty ? user.name : 'Anonymous',
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                  Text(
                    '${user.exam} • ${user.city ?? 'Unknown city'} • ${user.level}',
                    style: const TextStyle(color: Colors.grey, fontSize: 12),
                  ),
                ],
              ),
            ),
            Column(
              children: [
                Text('$score%',
                    style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: color,
                        fontSize: 16)),
                const Text('match', style: TextStyle(fontSize: 10, color: Colors.grey)),
                const SizedBox(height: 4),
                TextButton(
                  onPressed: onConnect,
                  style: TextButton.styleFrom(
                      padding: EdgeInsets.zero,
                      minimumSize: const Size(60, 28)),
                  child: const Text('Connect'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
