import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// One badge the student can earn.
class Achievement {
  final String id;
  final String title;
  final String description;
  final IconData icon;
  final Color color;

  /// Counter it watches and the value that unlocks it.
  final String counter;
  final int goal;

  const Achievement(this.id, this.title, this.description, this.icon, this.color, this.counter, this.goal);
}

/// One stop on the learning path.
class PathLevel {
  final int level;
  final String name;
  final int xp;
  final IconData icon;
  const PathLevel(this.level, this.name, this.xp, this.icon);
}

/// What a recorded action earned, so the UI can celebrate it.
class ProgressResult {
  final int xp;
  final List<Achievement> unlocked;
  final PathLevel? levelUp;
  const ProgressResult({this.xp = 0, this.unlocked = const [], this.levelUp});
  bool get isEmpty => xp == 0 && unlocked.isEmpty && levelUp == null;
}

/// Exam-prep features that count toward the Explorer badge (key → label).
const kExplorableFeatures = <String, String>{
  'mock': 'Mock test',
  'daily_quiz': 'Daily quiz',
  'insights': 'Weak topics',
  'study_plan': 'Study plan',
  'notes': 'Notes → cards',
  'achievements': 'Achievements',
};

const kAchievements = <Achievement>[
  Achievement('first_quiz', 'First quiz', 'Finish your first daily quiz', Icons.newspaper_rounded, Color(0xFF10B981), 'quizzes', 1),
  Achievement('quiz_10', 'News hound', 'Finish 10 daily quizzes', Icons.feed_rounded, Color(0xFF059669), 'quizzes', 10),
  Achievement('perfect_quiz', 'Perfect score', 'Get every question right in a daily quiz', Icons.verified_rounded, Color(0xFFF59E0B), 'perfect_quizzes', 1),
  Achievement('first_task', 'First step', 'Complete a study-plan task', Icons.task_alt_rounded, Color(0xFF8B5CF6), 'tasks', 1),
  Achievement('tasks_25', 'Task master', 'Complete 25 study-plan tasks', Icons.checklist_rounded, Color(0xFF7C3AED), 'tasks', 25),
  Achievement('day_done', 'Full day', 'Finish every task planned for a day', Icons.wb_sunny_rounded, Color(0xFFF97316), 'days_done', 1),
  Achievement('first_mock', 'Test taker', 'Finish a mock test', Icons.timer_rounded, Color(0xFF3B82F6), 'mocks', 1),
  Achievement('mocks_10', 'Exam ready', 'Finish 10 mock tests', Icons.workspace_premium_rounded, Color(0xFF2563EB), 'mocks', 10),
  Achievement('streak_3', 'On a roll', 'Study 3 days in a row', Icons.local_fire_department_rounded, Color(0xFFEF4444), 'streak', 3),
  Achievement('streak_7', 'Week warrior', 'Study 7 days in a row', Icons.whatshot_rounded, Color(0xFFDC2626), 'streak', 7),
  Achievement('streak_30', 'Unstoppable', 'Study 30 days in a row', Icons.emoji_events_rounded, Color(0xFFB91C1C), 'streak', 30),
  Achievement('explorer', 'Explorer', 'Try 5 exam-prep features', Icons.explore_rounded, Color(0xFF0EA5E9), 'explored', 5),
];

const kPath = <PathLevel>[
  PathLevel(1, 'Starter', 0, Icons.flag_rounded),
  PathLevel(2, 'Learner', 50, Icons.menu_book_rounded),
  PathLevel(3, 'Focused', 150, Icons.center_focus_strong_rounded),
  PathLevel(4, 'Consistent', 300, Icons.repeat_rounded),
  PathLevel(5, 'Achiever', 500, Icons.military_tech_rounded),
  PathLevel(6, 'Scholar', 800, Icons.school_rounded),
  PathLevel(7, 'Expert', 1200, Icons.psychology_rounded),
  PathLevel(8, 'Master', 1700, Icons.auto_awesome_rounded),
  PathLevel(9, 'Topper', 2300, Icons.workspace_premium_rounded),
  PathLevel(10, 'Legend', 3000, Icons.emoji_events_rounded),
];

/// XP for each action.
abstract final class Xp {
  static const quizAnswer = 2;
  static const quizDone = 10;
  static const perfectBonus = 10;
  static const task = 5;
  static const dayDone = 15;
  static const mock = 20;
  static const explore = 5;
}

/// Local progress: XP, path level, study streak, counters, badges and explored features.
/// Kept on the device (SharedPreferences); every method fails quietly if storage is unavailable.
class ProgressService extends ChangeNotifier {
  ProgressService._();
  static final instance = ProgressService._();

  SharedPreferences? _p;
  bool _loaded = false;

  int xp = 0;
  int streak = 0;
  String _lastActive = '';
  final Map<String, int> _counters = {};
  final Set<String> unlocked = {};
  final Set<String> explored = {};

  bool get loaded => _loaded;

  Future<void> load() async {
    if (_loaded) return;
    try {
      final p = _p ??= await SharedPreferences.getInstance();
      xp = p.getInt('rd_xp') ?? 0;
      streak = p.getInt('rd_streak') ?? 0;
      _lastActive = p.getString('rd_last_active') ?? '';
      unlocked.addAll(p.getStringList('rd_ach') ?? const []);
      explored.addAll(p.getStringList('rd_explored') ?? const []);
      for (final a in kAchievements) {
        _counters[a.counter] = p.getInt('rd_cnt_${a.counter}') ?? 0;
      }
      // A streak only counts if the last active day was today or yesterday.
      if (_lastActive.isNotEmpty && _lastActive != _day(0) && _lastActive != _day(-1)) streak = 0;
      _loaded = true;
      notifyListeners();
    } catch (_) {
      // Storage unavailable (tests, broken prefs): run with an empty in-memory state.
      _loaded = true;
    }
  }

  static String _day(int offset) {
    final d = DateTime.now().add(Duration(days: offset));
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  static String get today => _day(0);

  int count(String counter) => counter == 'streak' ? streak : counter == 'explored' ? explored.length : (_counters[counter] ?? 0);

  PathLevel get level => kPath.lastWhere((l) => xp >= l.xp);
  PathLevel? get nextLevel => level.level < kPath.length ? kPath[level.level] : null;

  /// 0..1 progress from the current level to the next.
  double get levelProgress {
    final n = nextLevel;
    if (n == null) return 1;
    return ((xp - level.xp) / (n.xp - level.xp)).clamp(0, 1).toDouble();
  }

  bool get studiedToday => _lastActive == today;

  // ---- Generic storage helpers (also used for one-off flags) ----

  Future<String?> getFlag(String key) async {
    try {
      return (_p ??= await SharedPreferences.getInstance()).getString(key);
    } catch (_) {
      return null;
    }
  }

  Future<void> setFlag(String key, String value) async {
    try {
      await (_p ??= await SharedPreferences.getInstance()).setString(key, value);
    } catch (_) {}
  }

  /// Returns true the first time [key] is marked (for "only once" rewards).
  Future<bool> markOnce(String key) async {
    try {
      final p = _p ??= await SharedPreferences.getInstance();
      final set = p.getStringList('rd_once') ?? <String>[];
      if (set.contains(key)) return false;
      set.add(key);
      if (set.length > 600) set.removeRange(0, set.length - 600);
      await p.setStringList('rd_once', set);
      return true;
    } catch (_) {
      return false;
    }
  }

  // ---- Recording ----

  Future<ProgressResult> _apply({int addXp = 0, Map<String, int> bump = const {}, String? explore}) async {
    await load();
    final before = level;
    final p = _p;

    if (explore != null) explored.add(explore);
    bump.forEach((k, v) => _counters[k] = (_counters[k] ?? 0) + v);

    // Any real study action keeps the streak alive.
    if (explore == null && _lastActive != today) {
      streak = _lastActive == _day(-1) ? streak + 1 : 1;
      _lastActive = today;
    }
    xp += addXp;

    final newly = <Achievement>[];
    for (final a in kAchievements) {
      if (!unlocked.contains(a.id) && count(a.counter) >= a.goal) {
        unlocked.add(a.id);
        newly.add(a);
      }
    }
    final after = level;

    try {
      if (p != null) {
        await p.setInt('rd_xp', xp);
        await p.setInt('rd_streak', streak);
        await p.setString('rd_last_active', _lastActive);
        await p.setStringList('rd_ach', unlocked.toList());
        await p.setStringList('rd_explored', explored.toList());
        for (final k in bump.keys) {
          await p.setInt('rd_cnt_$k', _counters[k] ?? 0);
        }
      }
    } catch (_) {}
    notifyListeners();
    return ProgressResult(xp: addXp, unlocked: newly, levelUp: after.level > before.level ? after : null);
  }

  /// First visit to a feature. Returns null if it was already explored.
  Future<ProgressResult?> explore(String feature) async {
    await load();
    if (explored.contains(feature)) return null;
    return _apply(addXp: Xp.explore, explore: feature);
  }

  Future<ProgressResult> quizFinished({required int correct, required int total}) {
    final perfect = total >= 3 && correct == total;
    return _apply(
      addXp: Xp.quizDone + correct * Xp.quizAnswer + (perfect ? Xp.perfectBonus : 0),
      bump: {'quizzes': 1, if (perfect) 'perfect_quizzes': 1},
    );
  }

  Future<ProgressResult> taskDone({bool dayComplete = false}) => _apply(
        addXp: Xp.task + (dayComplete ? Xp.dayDone : 0),
        bump: {'tasks': 1, if (dayComplete) 'days_done': 1},
      );

  Future<ProgressResult> mockFinished() => _apply(addXp: Xp.mock, bump: {'mocks': 1});
}
