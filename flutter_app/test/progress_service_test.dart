import 'package:flutter_test/flutter_test.dart';
import 'package:revision_deck/services/progress_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('XP, levels, streak and badges', () async {
    SharedPreferences.setMockInitialValues({});
    final p = ProgressService.instance;
    await p.load();
    expect(p.xp, 0);
    expect(p.level.level, 1);

    // Perfect 10/10 quiz: 10 + 20 + 10 = 40 XP, two badges, streak starts.
    final q = await p.quizFinished(correct: 10, total: 10);
    expect(q.xp, 40);
    expect(q.unlocked.map((a) => a.id), containsAll(['first_quiz', 'perfect_quiz']));
    expect(p.streak, 1);
    expect(p.studiedToday, isTrue);

    // A task plus a full day: 5 + 15 = 20 XP → 60 XP crosses Level 2 (50).
    final t = await p.taskDone(dayComplete: true);
    expect(t.levelUp?.level, 2);
    expect(t.unlocked.map((a) => a.id), containsAll(['first_task', 'day_done']));
    expect(p.streak, 1, reason: 'same day does not grow the streak');

    // Exploring counts once and does not touch the streak.
    for (final f in ['mock', 'daily_quiz', 'insights', 'study_plan']) {
      expect(await p.explore(f), isNotNull);
    }
    expect(await p.explore('mock'), isNull);
    final e = await p.explore('notes');
    expect(e!.unlocked.single.id, 'explorer');

    // One-time markers.
    expect(await p.markOnce('task:1:a'), isTrue);
    expect(await p.markOnce('task:1:a'), isFalse);

    // Saved for the next launch.
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt('rd_xp'), p.xp);
    expect(prefs.getStringList('rd_ach'), contains('explorer'));
  });
}
