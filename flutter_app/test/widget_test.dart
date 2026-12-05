import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:revision_deck/app_theme.dart';
import 'package:revision_deck/widgets/chat_widgets.dart';
import 'package:revision_deck/models/aspirant_profile.dart';

void main() {
  test('AspirantProfile round-trips JSON and reports completeness', () {
    final p = AspirantProfile.fromJson({
      'branch': 'Computer Science',
      'attempt': 2,
      'daily_hours': '5.5',
      'prep_stage': 'revising',
      'strong_subjects': ['DBMS'],
      'weak_subjects': ['Operating Systems'],
      'goal': 'AIR under 500',
      'language': 'hinglish',
    });
    expect(p.dailyHours, 5.5);
    expect(p.isPersonalised, isTrue);
    expect(p.completeness, 1.0);
    final copy = p.copy()..weakSubjects.add('COA');
    expect(p.weakSubjects, ['Operating Systems']);
    expect(copy.toJson()['weak_subjects'], ['Operating Systems', 'COA']);
    expect(AspirantProfile().isPersonalised, isFalse);
  });

  test('initials uses up to two words', () {
    expect(initials('Test User Dev'), 'TU');
    expect(initials('gate'), 'G');
    expect(initials('   '), '?');
  });

  test('avatar colours are stable for the same name', () {
    expect(avatarColors('Physics Squad'), avatarColors('Physics Squad'));
  });

  test('formatDay labels today and yesterday', () {
    final now = DateTime.now();
    expect(formatDay(now), 'Today');
    expect(formatDay(now.subtract(const Duration(days: 1))), 'Yesterday');
  });

  test('normalizeAiText flattens markdown tables and <br> tags', () {
    const reply = 'GATE syllabus\n\n'
        '| Section | Topics | Marks |\n'
        '|---------|--------|-------|\n'
        '| **Core** | Maths<br>• Calculus<br>• Algebra | 15 |\n'
        '| Optional | OS, DBMS | 85 |\n'
        'Good luck!';
    final out = normalizeAiText(reply);
    expect(out, isNot(contains('|')));
    expect(out, isNot(contains('<br>')));
    expect(out, contains('**Core**'));
    expect(out, contains('Topics: Maths\n• Calculus\n• Algebra'));
    expect(out, contains('Marks: 85'));
    expect(out, endsWith('Good luck!'));
  });

  test('normalizeAiText turns headings into bold lines and cleans LaTeX', () {
    expect(normalizeAiText('### **Deadlock**\nCost is \\(O(n^2)\\)'), '**Deadlock**\nCost is O(n^2)');
  });

  test('normalizeAiText converts inline LaTeX to readable text', () {
    expect(normalizeAiText(r'P(A|B) = \frac{P(A\cap B)}{P(B)}'), 'P(A|B) = (P(A∩ B))/(P(B))');
    expect(normalizeAiText(r'\det(A-\lambda I)=0 and x^{2}'), 'det(A-λ I)=0 and x^2');
  });

  test('richMessage strips markdown headings and bold markers', () {
    final span = richMessage('## Title\nA **key** idea', const TextStyle());
    expect(span.toPlainText(), 'Title\nA key idea');
  });
}
