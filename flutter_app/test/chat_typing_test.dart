import 'package:flutter_test/flutter_test.dart';
import 'package:revision_deck/widgets/chat_typing.dart';

void main() {
  test('typing labels and server sync', () {
    final w = TypingWatcher();
    expect(w.label(group: true), '');

    w.set('u1', 'Ravi Kumar', true);
    expect(w.label(group: false), 'typing');
    expect(w.label(group: true), 'Ravi is typing');

    w.set('u2', 'Asha', true);
    expect(w.label(group: true), 'Ravi and Asha are typing');

    w.fromServer([(id: 'u1', name: 'Ravi Kumar'), (id: 'u2', name: 'Asha'), (id: 'u3', name: 'Neha')]);
    expect(w.label(group: true), '3 people are typing');

    w.clear('u3');
    w.fromServer([(id: 'u2', name: 'Asha')]);
    expect(w.names, ['Asha']);

    w.set('u2', '', false);
    expect(w.isEmpty, isTrue);
    w.dispose();
  });

  test('parses the server typing list', () {
    expect(parseTyping([
      {'id': 'a', 'name': 'A'},
      'junk',
    ]), [(id: 'a', name: 'A')]);
    expect(parseTyping(null), isEmpty);
  });
}
