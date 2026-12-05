import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:revision_deck/app_theme.dart';
import 'package:revision_deck/widgets/chat_widgets.dart';

void main() {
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

  test('richMessage strips markdown headings and bold markers', () {
    final span = richMessage('## Title\nA **key** idea', const TextStyle());
    expect(span.toPlainText(), 'Title\nA key idea');
  });
}
