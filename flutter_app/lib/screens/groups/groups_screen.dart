import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import '../../services/api_service.dart';
import '../../models/group_model.dart';
import '../../app_theme.dart';
import 'group_chat_screen.dart';

class GroupsScreen extends StatefulWidget {
  const GroupsScreen({super.key});

  @override
  State<GroupsScreen> createState() => _GroupsScreenState();
}

class _GroupsScreenState extends State<GroupsScreen> {
  List<GroupModel> _groups = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadGroups();
  }

  Future<void> _loadGroups() async {
    setState(() => _loading = true);
    try {
      final res = await context.read<ApiService>().get('/groups/list');
      setState(() {
        _groups = (res.data['data'] as List).map((j) => GroupModel.fromJson(j)).toList();
        _loading = false;
      });
    } catch (_) {
      setState(() => _loading = false);
    }
  }

  Future<void> _createGroup() async {
    final nameController = TextEditingController();
    String exam = 'GATE';
    final exams = ['JEE', 'GATE', 'UPSC', 'NEET', 'SSC', 'CA', 'Other'];

    final result = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(
            24, 20, 24, MediaQuery.of(ctx).viewInsets.bottom + 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                  width: 36, height: 4,
                  decoration: BoxDecoration(
                      color: kDivider, borderRadius: BorderRadius.circular(2))),
            ),
            const SizedBox(height: 20),
            Text('New Study Group',
                style: GoogleFonts.inter(
                    fontSize: 18, fontWeight: FontWeight.w700, color: kText)),
            const SizedBox(height: 20),
            TextField(
              controller: nameController,
              autofocus: true,
              decoration: const InputDecoration(hintText: 'Group name'),
            ),
            const SizedBox(height: 14),
            StatefulBuilder(
              builder: (_, set) => DropdownButtonFormField<String>(
                value: exam,
                decoration: const InputDecoration(hintText: 'Target exam'),
                items: exams.map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(),
                onChanged: (v) => set(() => exam = v!),
              ),
            ),
            const SizedBox(height: 24),
            Row(children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  style: OutlinedButton.styleFrom(minimumSize: const Size(0, 46)),
                  child: const Text('Cancel'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 46)),
                  child: const Text('Create'),
                ),
              ),
            ]),
          ],
        ),
      ),
    );

    if (result == true && nameController.text.isNotEmpty) {
      await context.read<ApiService>().post('/groups/create', {
        'name': nameController.text.trim(),
        'exam': exam,
      });
      _loadGroups();
    }
  }

  static const _examColors = {
    'JEE': Color(0xFF4FACFE),
    'GATE': Color(0xFF43E97B),
    'UPSC': Color(0xFFF093FB),
    'NEET': Color(0xFFFA709A),
    'SSC': Color(0xFFF6D365),
    'CA': Color(0xFF667EEA),
  };

  Color _examColor(String exam) =>
      _examColors[exam] ?? kPrimary;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(
        title: const Text('Groups'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded, size: 20),
            onPressed: _loadGroups,
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _groups.isEmpty
              ? _EmptyGroups(onCreate: _createGroup)
              : ListView.separated(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  itemCount: _groups.length,
                  separatorBuilder: (_, __) =>
                      const Divider(height: 1, indent: 76),
                  itemBuilder: (_, i) {
                    final g = _groups[i];
                    final color = _examColor(g.exam);
                    return ListTile(
                      contentPadding:
                          const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                      tileColor: kSurface,
                      leading: Container(
                        width: 50,
                        height: 50,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(
                            colors: [color, color.withOpacity(0.6)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          g.name.isNotEmpty ? g.name[0].toUpperCase() : 'G',
                          style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 18),
                        ),
                      ),
                      title: Text(g.name,
                          style: GoogleFonts.inter(
                              fontWeight: FontWeight.w600,
                              fontSize: 15,
                              color: kText)),
                      subtitle: Text(
                        '${g.exam}  •  ${g.memberCount} members  •  🔥 ${g.streak}d',
                        style: GoogleFonts.inter(fontSize: 12, color: kSub),
                      ),
                      trailing: const Icon(Icons.chevron_right, color: kSub, size: 20),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => GroupChatScreen(group: g)),
                      ),
                    );
                  },
                ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _createGroup,
        icon: const Icon(Icons.add),
        label: const Text('New Group'),
        backgroundColor: kPrimary,
      ),
    );
  }
}

class _EmptyGroups extends StatelessWidget {
  final VoidCallback onCreate;
  const _EmptyGroups({required this.onCreate});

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
            child: const Icon(Icons.chat_bubble_outline_rounded,
                size: 36, color: kPrimary),
          ),
          const SizedBox(height: 16),
          Text('No groups yet',
              style: GoogleFonts.inter(
                  fontSize: 16, fontWeight: FontWeight.w600, color: kText)),
          const SizedBox(height: 6),
          Text('Create one to start studying together',
              style: GoogleFonts.inter(fontSize: 13, color: kSub)),
        ],
      ),
    );
  }
}
