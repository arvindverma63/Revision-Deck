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

  test('richMessage strips markdown headings and bold markers', () {
    final span = richMessage('## Title\nA **key** idea', const TextStyle());
    expect(span.toPlainText(), 'Title\nA key idea');
  });
}
