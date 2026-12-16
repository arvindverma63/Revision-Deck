import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:revision_deck/services/api_cache.dart';
import 'package:revision_deck/widgets/chat_wallpaper.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:revision_deck/services/api_service.dart';
import 'package:revision_deck/services/app_update_service.dart';
import 'package:revision_deck/app_theme.dart';
import 'package:revision_deck/widgets/chat_widgets.dart';
import 'package:revision_deck/models/ai_quota.dart';
import 'package:revision_deck/models/deck_model.dart';
import 'package:revision_deck/models/aspirant_profile.dart';
import 'package:revision_deck/models/schedule_model.dart';
import 'package:revision_deck/models/history_model.dart';
import 'package:revision_deck/models/post_model.dart';
import 'package:revision_deck/models/group_message_model.dart';
import 'package:revision_deck/models/social_models.dart';
import 'package:revision_deck/models/user_model.dart';
import 'package:revision_deck/services/chat_service.dart';
import 'package:revision_deck/utils/image_presets.dart';
import 'package:revision_deck/widgets/story_widgets.dart';
import 'package:revision_deck/widgets/tg_bottom_nav.dart';
import 'package:revision_deck/widgets/tg_widgets.dart';

void main() {
  group('Threads posts', () {
    test('PostModel parses the API shape and copies like state', () {
      final p = PostModel.fromJson({
        'id': '12',
        'user_id': 'u1',
        'user_name': '',
        'user_avatar': ' ',
        'exam': 'GATE',
        'category': 'result',
        'body': 'Cleared GATE!',
        'image_url': null,
        'like_count': '3',
        'comment_count': 2,
        'liked': 1,
        'is_mine': true,
        'created_at': '2026-12-09T10:00:00Z',
      });
      expect(p.id, 12);
      expect(p.userName, 'Student');
      expect(p.userAvatar, isNull);
      expect(p.imageUrl, isNull);
      expect(p.likeCount, 3);
      expect(p.liked, isTrue);
      expect(p.isMine, isTrue);
      final un = p.copyWith(liked: false, likeCount: 2);
      expect(un.liked, isFalse);
      expect(un.likeCount, 2);
      expect(un.body, p.body);
      expect(postCategory('result').label, 'Results');
      expect(postCategory('nope').id, 'general');
    });

    test('PostComment parses author and delete flags', () {
      final c = PostComment.fromJson({
        'id': 5,
        'post_id': 12,
        'user_id': 'u2',
        'user_name': 'Asha',
        'body': 'Congrats!',
        'is_mine': false,
        'is_author': true,
        'can_delete': true,
        'created_at': '2026-12-09T10:05:00Z',
      });
      expect(c.postId, 12);
      expect(c.isAuthor, isTrue);
      expect(c.canDelete, isTrue);
      expect(c.pending, isFalse);
      expect(c.parentId, isNull);
      expect(c.likeCount, 0);
    });

    test('PostComment parses reply, photo and like fields', () {
      final c = PostComment.fromJson({
        'id': 9,
        'post_id': 12,
        'parent_id': 5,
        'user_id': 'u3',
        'user_name': 'Ravi',
        'body': '',
        'image_url': 'https://i.ibb.co/x/a.png',
        'like_count': '4',
        'liked': true,
        'created_at': '2026-12-09T10:06:00Z',
      });
      expect(c.parentId, 5);
      expect(c.imageUrl, 'https://i.ibb.co/x/a.png');
      expect(c.likeCount, 4);
      expect(c.liked, isTrue);
      final un = c.copyWith(liked: false, likeCount: 3);
      expect(un.liked, isFalse);
      expect(un.likeCount, 3);
      expect(un.parentId, 5);
    });

    test('threadComments puts replies under their comment; orphans go top-level', () {
      PostComment cm(int id, [int? parent]) => PostComment(
            id: id, postId: 1, parentId: parent, userId: 'u', userName: 'U', body: '$id', createdAt: DateTime(2026));
      final ordered = threadComments([cm(1), cm(2), cm(3, 1), cm(4, 2), cm(5, 1), cm(6, 99)]);
      expect(ordered.map((c) => c.id), [1, 3, 5, 2, 4, 6]);
    });

    test('extractHashtags matches the backend rules', () {
      expect(extractHashtags('Results out! #GATE2027 #gate2027 and #NEET, #परीक्षा a#b #x'),
          ['gate2027', 'neet', 'परीक्षा']);
      expect(extractHashtags('no tags here'), isEmpty);
    });
  });

  group('practice history helpers', () {
    final now = DateTime(2026, 12, 5, 20);
    test('dayStreak counts consecutive days ending today or yesterday', () {
      expect(dayStreak([now, now.subtract(const Duration(days: 1)), now.subtract(const Duration(days: 2))], now: now), 3);
      expect(dayStreak([now.subtract(const Duration(days: 1))], now: now), 1);
      expect(dayStreak([now.subtract(const Duration(days: 3))], now: now), 0);
    });
    test('cardsPerDay buckets the last 7 days', () {
      PracticeSession s(DateTime t, int total) =>
          PracticeSession(id: 0, known: 0, total: total, durationSec: 0, reviewRound: false, createdAt: t);
      final counts = cardsPerDay([s(now, 10), s(now, 5), s(now.subtract(const Duration(days: 6)), 3)], now: now);
      expect(counts, [3, 0, 0, 0, 0, 0, 15]);
    });
    test('formatDuration and summary accuracy', () {
      expect(formatDuration(45), '45s');
      expect(formatDuration(95), '1m 35s');
      expect(formatDuration(3720), '1h 2m');
      expect(PracticeSummary.fromJson({'sessions': 2, 'cards': 18, 'known': 15, 'seconds': 115}).accuracy, 83);
    });
  });

  group('nextOccurrence', () {
    final from = DateTime(2026, 12, 5, 18, 30); // Saturday 18:30

    test('daily later today stays today', () {
      expect(nextOccurrence(hour: 19, minute: 0, from: from), DateTime(2026, 12, 5, 19, 0));
    });
    test('daily earlier today moves to tomorrow', () {
      expect(nextOccurrence(hour: 8, minute: 0, from: from), DateTime(2026, 12, 6, 8, 0));
    });
    test('weekly picks the next matching weekday', () {
      expect(nextOccurrence(hour: 7, minute: 0, weekday: DateTime.monday, from: from), DateTime(2026, 12, 7, 7, 0));
      expect(nextOccurrence(hour: 18, minute: 0, weekday: DateTime.saturday, from: from),
          DateTime(2026, 12, 12, 18, 0));
    });
  });

  test('DeckSchedule summary and clock formatting', () {
    final s = DeckSchedule.fromJson({
      'id': 1, 'topic': 'Paging', 'exam': 'GATE', 'quantity': 15, 'level': 'hard',
      'frequency': 'weekly', 'local_time': '07:05', 'weekday': 1, 'active': true,
      'next_run_at': '2026-12-07T01:35:00Z',
    });
    expect(s.summary, 'Every Mon · 7:05 AM · 15 hard cards');
    final hindi = DeckSchedule.fromJson({
      'id': 2, 'topic': 'Polity', 'exam': 'UPSC', 'quantity': 10, 'level': 'easy', 'language': 'hindi',
      'frequency': 'daily', 'local_time': '19:00', 'active': true,
    });
    expect(hindi.language, 'hindi');
    expect(hindi.summary, 'Daily · 7:00 PM · 10 easy cards · Hindi');
    expect(hindi.copyWith(active: false).language, 'hindi');
    expect(formatClock(0, 0), '12:00 AM');
    expect(formatClock(13, 30), '1:30 PM');
  });

  test('timeAgo buckets', () {
    final now = DateTime(2026, 12, 5, 12);
    expect(timeAgo(now.subtract(const Duration(seconds: 20)), now: now), 'now');
    expect(timeAgo(now.subtract(const Duration(minutes: 5)), now: now), '5m');
    expect(timeAgo(now.subtract(const Duration(hours: 3)), now: now), '3h');
    expect(timeAgo(now.subtract(const Duration(days: 2)), now: now), '2d');
  });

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

  group('GroupMessage', () {
    test('parses API JSON and FCM payloads', () {
      final apiMsg = GroupMessage.fromJson({
        'id': 12,
        'group_id': 3,
        'user_id': 'u1',
        'user_name': 'Aarav',
        'message': 'Hello!',
        'image_url': 'https://i.ibb.co/demo/notes.jpg',
        'created_at': '2026-12-07T05:30:00Z',
      });
      expect(apiMsg.id, 12);
      expect(apiMsg.groupId, 3);
      expect(apiMsg.userName, 'Aarav');
      expect(apiMsg.imageUrl, 'https://i.ibb.co/demo/notes.jpg');
      expect(apiMsg.pending, isFalse);

      final fcmMsg = GroupMessage.fromFcmData({
        'type': 'group_chat',
        'message_id': '13',
        'group_id': '3',
        'user_id': 'u2',
        'user_name': '',
        'message': '',
        'image_url': 'https://i.ibb.co/demo/photo.jpg',
        'created_at': '2026-12-07T05:31:00Z',
      });
      expect(fcmMsg, isNotNull);
      expect(fcmMsg!.id, 13);
      expect(fcmMsg.userName, 'Student');
      expect(fcmMsg.imageUrl, 'https://i.ibb.co/demo/photo.jpg');
      expect(GroupMessage.fromFcmData({'type': 'other'}), isNull);

      final dmMsg = GroupMessage.fromJson({
        'id': 42,
        'sender_id': 'u_peer',
        'user_name': 'Suraj',
        'message': 'Let us revise DBMS today',
        'created_at': '2026-12-07T08:00:00Z',
      });
      expect(dmMsg.userId, 'u_peer');
      expect(dmMsg.groupId, 0);

      final dmPush = GroupMessage.fromDmFcmData({
        'type': 'direct_chat',
        'message_id': '43',
        'sender_id': 'u_peer',
        'user_name': 'Suraj',
        'message': 'Ping!',
        'created_at': '2026-12-07T08:01:00Z',
      });
      expect(dmPush, isNotNull);
      expect(dmPush!.id, 43);
      expect(dmPush.userId, 'u_peer');
      expect(ChatService.topicForDm('u_b', 'u_a'), ChatService.topicForDm('u_a', 'u_b'));
    });

    test('mergeMessages deduplicates, sorts by id, and keeps pending messages last', () {
      final t = DateTime(2026, 12, 7, 11, 0);
      final pending = GroupMessage(
        id: -1, groupId: 3, userId: 'u1', userName: 'Me', message: 'Sending', createdAt: t, pending: true,
      );
      final m2 = GroupMessage(id: 2, groupId: 3, userId: 'u2', userName: 'B', message: 'Two', createdAt: t);
      final m1 = GroupMessage(id: 1, groupId: 3, userId: 'u1', userName: 'A', message: 'One', createdAt: t);
      final m2Dup = GroupMessage(id: 2, groupId: 3, userId: 'u2', userName: 'B', message: 'Two', createdAt: t);

      final merged = GroupMessage.mergeMessages([m2, pending], [m1, m2Dup]);
      expect(merged.map((m) => m.id).toList(), [1, 2, -1]);
      expect(merged.last.pending, isTrue);
    });

    test('parses GroupPoll quiz JSON, computes percentages, and updates polls in place', () {
      final msg = GroupMessage.fromJson({
        'id': 20,
        'group_id': 3,
        'user_id': 'u1',
        'user_name': 'Aarav',
        'message': 'Time complexity of binary search?',
        'msg_type': 'quiz',
        'created_at': '2026-12-07T06:00:00Z',
        'poll': {
          'id': 5,
          'group_id': 3,
          'created_by': 'u1',
          'question': 'Time complexity of binary search?',
          'poll_type': 'quiz',
          'allows_multiple': false,
          'total_voters': 4,
          'my_votes': [1],
          'correct_option': 1,
          'explanation': 'Halving the search space each step takes O(log n).',
          'options': [
            {'index': 0, 'text': 'O(n)', 'votes': 1},
            {'index': 1, 'text': 'O(log n)', 'votes': 3},
          ],
        },
      });
      expect(msg.poll, isNotNull);
      expect(msg.poll!.isQuiz, isTrue);
      expect(msg.poll!.hasVoted, isTrue);
      expect(msg.poll!.optionPercent(3), 75);
      expect(msg.poll!.correctOption, 1);

      final updatedPoll = GroupPoll.fromJson({
        'id': 5,
        'group_id': 3,
        'created_by': 'u1',
        'question': 'Time complexity of binary search?',
        'poll_type': 'quiz',
        'total_voters': 5,
        'my_votes': [1],
        'correct_option': 1,
        'options': [
          {'index': 0, 'text': 'O(n)', 'votes': 1},
          {'index': 1, 'text': 'O(log n)', 'votes': 4},
        ],
      });
      final refreshed = GroupMessage.applyUpdatedPolls([msg], [updatedPoll]);
      expect(refreshed.first.poll!.totalVoters, 5);
      expect(refreshed.first.poll!.optionPercent(4), 80);
    });
  });

  group('ThemeController & dark theme', () {
    test('parses and serializes ThemeMode safely', () {
      expect(ThemeController.parse('dark'), ThemeMode.dark);
      expect(ThemeController.parse('light'), ThemeMode.light);
      expect(ThemeController.parse('system'), ThemeMode.system);
      expect(ThemeController.parse(null), ThemeMode.light);
      expect(ThemeController.serialize(ThemeMode.dark), 'dark');
      expect(ThemeController.labelFor(ThemeMode.system), 'System default');
    });

    test('provides distinct light and dark TgColors palettes and lerps smoothly', () {
      expect(TgColors.light.isDark, isFalse);
      expect(TgColors.dark.isDark, isTrue);
      expect(TgColors.dark.surface, isNot(equals(TgColors.light.surface)));
      expect(TgColors.dark.bg, isNot(equals(TgColors.light.bg)));
      expect(TgColors.dark.text, isNot(equals(TgColors.light.text)));
      expect(TgColors.dark.bubbleOut, isNot(equals(TgColors.light.bubbleOut)));
      expect(TgColors.light.lerp(TgColors.dark, 0.0).isDark, isFalse);
      expect(TgColors.light.lerp(TgColors.dark, 1.0).isDark, isTrue);
    });
  });

  group('Social models & link extraction', () {
    test('extractUrls finds and normalizes links from chat text', () {
      final urls = extractUrls('Check https://gate.iitk.ac.in/notes and www.geeksforgeeks.org/os.');
      expect(urls, ['https://gate.iitk.ac.in/notes', 'https://www.geeksforgeeks.org/os']);
      expect(extractUrls('No links here'), isEmpty);
    });

    test('GroupInfoData parses members, media, links, and polls', () {
      final info = GroupInfoData.fromJson({
        'group': {
          'id': 1,
          'name': 'GATE Squad',
          'exam': 'GATE',
          'creator_id': 'u1',
          'is_creator': true,
          'avatar_url': 'https://i.ibb.co/g/grp.jpg',
          'invite_code': 'abc123def0',
          'invite_link': 'https://revision.fakepicker.com/join/abc123def0',
          'member_count': 1,
        },
        'members': [
          {'id': 'u1', 'name': 'Aarav', 'avatar_url': 'https://i.ibb.co/a/av.jpg', 'has_story': true, 'is_creator': true},
        ],
        'media': [
          {'message_id': 10, 'user_name': 'Aarav', 'caption': 'Notes', 'image_url': 'https://i.ibb.co/a/1.jpg', 'thumb_url': 'https://i.ibb.co/a/1_t.jpg', 'created_at': '2026-12-07T06:00:00Z'},
        ],
        'links': [
          {'message_id': 11, 'user_name': 'Aarav', 'message': 'See https://example.com', 'urls': ['https://example.com'], 'created_at': '2026-12-07T06:01:00Z'},
        ],
        'polls': [],
      });
      expect(info.isCreator, isTrue);
      expect(info.inviteCode, 'abc123def0');
      expect(info.group?.avatarUrl, 'https://i.ibb.co/g/grp.jpg');
      expect(info.group?.copyWith(memberCount: 2).memberCount, 2);
      expect(info.members.single.hasStory, isTrue);
      expect(info.members.single.avatarUrl, 'https://i.ibb.co/a/av.jpg');
      expect(info.media.single.imageUrl, 'https://i.ibb.co/a/1.jpg');
      expect(info.media.single.thumbUrl, 'https://i.ibb.co/a/1_t.jpg');
      expect(info.links.single.urls, ['https://example.com']);
    });

    test('ImageUploadUse sorts dimensions compactly by use-case', () {
      expect(ImageUploadUse.avatar.maxWidth, lessThan(ImageUploadUse.chat.maxWidth));
      expect(ImageUploadUse.avatar.maxHeight, lessThan(ImageUploadUse.story.maxHeight));
      expect(ImageUploadUse.avatar.imageQuality, inInclusiveRange(70, 85));
      final fallbackThumb = GroupMediaItem.fromJson({
        'message_id': 12,
        'image_url': 'https://revision.fakepicker.com/backend/uploads/chat/a.jpg',
        'created_at': '2026-12-07T06:00:00Z',
      });
      expect(fallbackThumb.thumbUrl, fallbackThumb.imageUrl);
    });

    testWidgets('StoriesStrip renders without RenderFlex overflow', (tester) async {
      final story = UserStory(
        id: 1,
        imageUrl: '',
        caption: 'Notes',
        createdAt: DateTime(2026, 12, 7, 10),
        expiresAt: DateTime(2026, 12, 8, 10),
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(extensions: const [TgColors.light]),
          home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.2)),
            child: Scaffold(
              body: Column(
                children: [
                  StoriesStrip(
                    groups: const [],
                    myName: 'Arvind Verma',
                    onAddStory: () {},
                    onOpenStory: (_) {},
                  ),
                  StoriesStrip(
                    groups: [
                      StoryGroup(
                        userId: 'u1',
                        userName: 'Arvind Verma',
                        isMe: true,
                        hasUnseen: true,
                        stories: [story],
                      ),
                      StoryGroup(
                        userId: 'u2',
                        userName: 'Suraj Maurya',
                        isMe: false,
                        hasUnseen: true,
                        stories: [story],
                      ),
                    ],
                    myName: 'Arvind Verma',
                    onAddStory: () {},
                    onOpenStory: (_) {},
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
    });

    test('UserModel parses isPublic safely', () {
      final def = UserModel.fromJson({'id': 'u1', 'name': 'A', 'exam': 'GATE'});
      expect(def.isPublic, isTrue);
      final priv = UserModel.fromJson({'id': 'u2', 'name': 'B', 'exam': 'GATE', 'is_public': 0});
      expect(priv.isPublic, isFalse);
      expect(priv.copyWith(isPublic: true).isPublic, isTrue);
    });

    testWidgets('Glassy water UI components render cleanly without overflow', (tester) async {
      final ctrl = TextEditingController();
      addTearDown(ctrl.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(extensions: const [TgColors.light]),
          home: Scaffold(
            body: TgChatBackground(
              child: Stack(
                children: [
                  const Positioned(
                    top: 16,
                    left: 0,
                    right: 0,
                    child: Column(
                      children: [
                        TgDatePill('Today'),
                        TgServicePill(title: 'Study chat', message: 'Glassy pill'),
                        TgGlass(padding: EdgeInsets.all(8), child: Text('Water')),
                      ],
                    ),
                  ),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: TgChatInput(controller: ctrl, onSend: () {}),
                  ),
                ],
              ),
            ),
            bottomNavigationBar: TgBottomNav(
              currentIndex: 0,
              onTap: (_) {},
              items: const [
                TgNavItem(icon: Icons.style_outlined, activeIcon: Icons.style, label: 'Decks'),
                TgNavItem(icon: Icons.forum_outlined, activeIcon: Icons.forum, label: 'Groups'),
                TgNavItem(icon: Icons.people_alt_outlined, activeIcon: Icons.people_alt, label: 'Partners'),
                TgNavItem(icon: Icons.auto_awesome_outlined, activeIcon: Icons.auto_awesome, label: 'AI Tutor'),
                TgNavItem(icon: Icons.settings_outlined, activeIcon: Icons.settings, label: 'Settings'),
              ],
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('pickExam lets user choose Other and enter a custom field', (tester) async {
      String? chosen;
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(extensions: const [TgColors.light]),
          home: Scaffold(
            body: Builder(
              builder: (ctx) => Center(
                child: ElevatedButton(
                  onPressed: () async => chosen = await pickExam(ctx, 'GATE'),
                  child: const Text('Pick'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Pick'));
      await tester.pumpAndSettle();
      final otherFinder = find.text('Other (type own or AI suggest)');
      await tester.scrollUntilVisible(otherFinder, 80, scrollable: find.byType(Scrollable).last);
      await tester.ensureVisible(otherFinder);
      await tester.pumpAndSettle();
      await tester.tap(otherFinder);
      await tester.pumpAndSettle();

      expect(find.text('Custom exam or field'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'B.Tech CSE');
      await tester.tap(find.text('Use field'));
      await tester.pumpAndSettle();

      expect(chosen, 'B.Tech CSE');
      expect(tester.takeException(), isNull);
    });

    test('AiQuota parses free and monthly standard tiers and per-feature limits', () {
      final free = AiQuota.fromJson({
        'is_pro': false,
        'plan': 'free',
        'plan_name': 'Free',
        'chat_used': 9,
        'chat_limit': 10,
        'chat_remaining': 1,
        'deck_used': 5,
        'deck_limit': 5,
        'deck_remaining': 0,
        'quiz_used': 2,
        'quiz_limit': 5,
        'quiz_remaining': 3,
      });
      expect(free.isPro, isFalse);
      expect(free.isLowFor('chat'), isTrue);
      expect(free.isExhaustedFor('deck'), isTrue);
      expect(free.isExhaustedFor('quiz'), isFalse);
      expect(free.labelFor('quiz'), '3/5 quizzes left');
      expect(free.labelFor('deck'), '0/5 cards left');
      expect(free.labelFor('chat'), '1/10 chats left');

      final standard = AiQuota.fromJson({
        'is_pro': 1,
        'plan': 'standard',
        'plan_name': 'Monthly Standard',
        'chat_used': 10,
        'chat_limit': 50,
        'deck_used': 5,
        'deck_limit': 30,
        'quiz_used': 4,
        'quiz_limit': 30,
      });
      expect(standard.isPro, isTrue);
      expect(standard.chatRemaining, 40);
      expect(standard.deckRemaining, 25);
      expect(standard.quizRemaining, 26);
      expect(standard.labelFor('quiz'), '26/30 quizzes left');
      expect(standard.labelFor('chat'), '40/50 chats left');
    });

    test('DeckBoxModel and DeckModel parse box fields and enforce 100-card cap helpers', () {
      expect(kMaxCardsPerDeck, 100);
      final box = DeckBoxModel.fromJson({
        'id': 12,
        'user_id': 'u1',
        'name': 'Polity Master Box',
        'subject': 'Polity',
        'exam': 'UPSC',
        'description': 'Core Laxmikanth notes',
        'is_public': 1,
        'share_code': 'a1b2c3d4e5',
        'share_link': 'https://revision.fakepicker.com/box/a1b2c3d4e5',
        'deck_count': 3,
        'total_cards': 45,
        'creator_name': 'Aarav',
        'is_owner': true,
      });
      expect(box.id, 12);
      expect(box.name, 'Polity Master Box');
      expect(box.subject, 'Polity');
      expect(box.isPublic, isTrue);
      expect(box.shareCode, 'a1b2c3d4e5');
      expect(box.deckCount, 3);
      expect(box.totalCards, 45);
      expect(box.isOwner, isTrue);

      final deck = DeckModel.fromJson({
        'id': 77,
        'user_id': 'u1',
        'title': 'Fundamental Rights',
        'exam': 'UPSC',
        'subject': 'Polity',
        'is_public': 0,
        'card_count': 28,
        'box_id': 12,
        'box_name': 'Polity Master Box',
      });
      expect(deck.boxId, 12);
      expect(deck.boxName, 'Polity Master Box');
      expect(deck.remainingCardSlots, 72);
      expect(deck.isAtCardLimit, isFalse);

      final fullDeck = DeckModel.fromJson({
        'id': 78,
        'user_id': 'u1',
        'title': 'Full Deck',
        'card_count': 100,
      });
      expect(fullDeck.remainingCardSlots, 0);
      expect(fullDeck.isAtCardLimit, isTrue);
    });

    test('GroupMessage parses edited state from DM JSON and FCM edit payloads', () {
      final editedJson = GroupMessage.fromJson({
        'id': 91,
        'sender_id': 'u1',
        'user_name': 'Aarav',
        'message': 'Updated answer',
        'edited': true,
        'created_at': '2026-12-07T10:00:00Z',
      });
      expect(editedJson.edited, isTrue);
      expect(editedJson.message, 'Updated answer');

      final fcmEdit = GroupMessage.fromDmFcmData({
        'type': 'direct_chat_edit',
        'message_id': '91',
        'sender_id': 'u1',
        'user_name': 'Aarav',
        'message': 'Edited via push',
        'edited': '1',
      });
      expect(fcmEdit, isNotNull);
      expect(fcmEdit!.edited, isTrue);
      expect(fcmEdit.message, 'Edited via push');
    });

    test('Message replies parse from API maps and FCM JSON strings, and survive merges', () {
      final api = GroupMessage.fromJson({
        'id': 12,
        'group_id': 3,
        'user_id': 'u2',
        'user_name': 'Riya',
        'message': 'Yes, revise PYQs first',
        'reply_to': {'id': 10, 'user_id': 'u1', 'user_name': 'Aarav', 'message': 'What to study first?'},
        'created_at': '2026-12-09T10:00:00Z',
      });
      expect(api.replyTo?.id, 10);
      expect(api.replyTo?.userName, 'Aarav');
      expect(api.replyTo?.snippet, 'What to study first?');

      final push = GroupMessage.fromFcmData({
        'type': 'group_chat',
        'group_id': '3',
        'message_id': '13',
        'user_id': 'u1',
        'user_name': 'Aarav',
        'message': 'Nice',
        'reply_to': '{"id":11,"user_id":"u2","user_name":"Riya","message":"","image_url":"https://x/y.jpg"}',
      });
      expect(push?.replyTo?.id, 11);
      expect(push?.replyTo?.snippet, '📷 Photo');
      expect(GroupMessage.fromFcmData({...{'type': 'group_chat', 'group_id': '3', 'message_id': '14', 'message': 'hi'}, 'reply_to': ''})?.replyTo, isNull);

      // An edit arriving without reply_to keeps the known quote.
      final merged = GroupMessage.mergeMessages([api], [api.copyWith(message: 'edited').copyWithoutReplyForTest()]);
      expect(merged.single.message, 'edited');
      expect(merged.single.replyTo?.id, 10);
    });

    test('ApiService demo reviewer session persists and clears cleanly', () async {
      SharedPreferences.setMockInitialValues({});
      await ApiService.setDemoSession('rd_demo.payload.sig', 'reviewer_play_2026');
      expect(ApiService.isSignedIn, isTrue);
      expect(ApiService.currentUid, 'reviewer_play_2026');

      await ApiService.loadTestMode();
      expect(ApiService.isSignedIn, isTrue);
      expect(ApiService.currentUid, 'reviewer_play_2026');

      await ApiService.setDemoSession(null);
      expect(ApiService.currentUid, isNull);
    });

    test('AppUpdateService safely no-ops when Play Store channel is unavailable', () async {
      AppUpdateService.resetForTest();
      final status = await AppUpdateService.checkForPlayUpdate();
      expect(['unsupported', 'unavailable'].contains(status), isTrue);
      expect(await AppUpdateService.completeUpdate(), isFalse);
    });
  });

  group('Chat list rows', () {
    GroupMessage msg(int id) => GroupMessage(
          id: id,
          groupId: 1,
          userId: 'u${id % 2}',
          userName: 'User',
          message: 'Message $id',
          createdAt: DateTime(2026, 12, 16, 10, id % 60),
        );

    testWidgets('rows survive new messages while scrolled, and anchors find them', (tester) async {
      final anchors = ChatAnchors();
      final scroll = ScrollController();
      var rows = [for (var i = 1; i <= 60; i++) msg(i)];
      late StateSetter setOuter;
      await tester.pumpWidget(MaterialApp(
        home: StatefulBuilder(builder: (context, setState) {
          setOuter = setState;
          final reversed = rows.reversed.toList();
          return ListView.builder(
            controller: scroll,
            reverse: true,
            itemCount: reversed.length,
            findChildIndexCallback: chatRowIndexFinder(reversed),
            itemBuilder: (_, i) {
              final m = reversed[i];
              return ChatAnchor(
                key: ValueKey<int>(m.id),
                anchors: anchors,
                id: m.id,
                child: SizedBox(height: 60, child: Text(m.message)),
              );
            },
          );
        }),
      ));
      // Scroll up, then messages arrive at the bottom while the list moves (the old crash).
      for (var n = 61; n <= 70; n++) {
        await tester.drag(find.byType(ListView), const Offset(0, 120));
        setOuter(() => rows = [...rows, msg(n)]);
        await tester.pump(const Duration(milliseconds: 16));
      }
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      final target = anchors.contextOf(rows[40].id) ?? anchors.contextOf(rows[30].id);
      expect(target, isNotNull);
      expect(anchors.contextOf(9999), isNull);
      expect(chatRowIndexFinder(rows.reversed.toList())(const ValueKey<int>(70)), 0);
    });
  });

  group('Offline cache', () {
    late Directory dir;
    setUp(() {
      dir = Directory.systemTemp.createTempSync('rd_cache_test');
      ApiCache.useDirectory(dir);
    });
    tearDown(() {
      ApiCache.useDirectory(null);
      ApiService.offline.value = false;
      dir.deleteSync(recursive: true);
    });

    test('keys are per user and per request; polling "what is new" requests are skipped', () {
      final a = ApiCache.keyFor('u1', '/decks/list', {'type': 'mine', 'page': 1});
      expect(a, ApiCache.keyFor('u1', '/decks/list', {'page': 1, 'type': 'mine'}));
      expect(a, isNot(ApiCache.keyFor('u2', '/decks/list', {'type': 'mine', 'page': 1})));
      expect(ApiCache.keyFor('u1', '/dm/messages', {'peer_id': 'x', 'after_id': 9}), isNull);
      expect(ApiCache.keyFor(null, '/decks/list', null), isNull);
    });

    test('saves answers to disk and reads them back after a restart', () async {
      const key = 'u1|/groups/list?';
      ApiCache.write(key, {'success': true, 'data': [{'id': 1, 'name': 'GATE CS'}]});
      ApiCache.write('u1|/bad?', {'success': false, 'error': 'x'});
      await Future<void>.delayed(const Duration(milliseconds: 200));
      ApiCache.useDirectory(dir); // drops the memory copy, like a fresh app start
      final hit = await ApiCache.read(key);
      expect((hit!.data as Map)['data'][0]['name'], 'GATE CS');
      expect(await ApiCache.read('u1|/bad?'), isNull);
      await ApiCache.clear();
      expect(await ApiCache.read(key), isNull);
    });

    test('loadWithCache shows saved data first, then the server answer', () async {
      final seen = <String>[];
      await loadWithCache<String>(
        ApiService(),
        load: (a) async => a.runtimeType.toString() == 'ApiService' ? 'fresh' : 'saved',
        apply: (v, fromCache) => seen.add('$v:$fromCache'),
      );
      expect(seen, ['saved:true', 'fresh:false']);
    });

    test('offline with saved data on screen: the error is swallowed, saved data stays', () async {
      final seen = <String>[];
      await loadWithCache<String>(
        ApiService(),
        load: (a) async {
          if (a.runtimeType.toString() != 'ApiService') return 'saved';
          throw DioException(requestOptions: RequestOptions(), type: DioExceptionType.connectionError);
        },
        apply: (v, fromCache) => seen.add(v),
      );
      expect(seen, ['saved']);
    });

    test('nothing saved and offline: the error reaches the screen', () async {
      await expectLater(
        loadWithCache<String>(
          ApiService(),
          load: (a) async {
            if (a.runtimeType.toString() != 'ApiService') throw const CacheMiss();
            throw DioException(requestOptions: RequestOptions(), type: DioExceptionType.connectionError);
          },
          apply: (_, __) {},
        ),
        throwsA(isA<DioException>()),
      );
    });
  });

  group('Chat wallpaper', () {
    tearDown(() => ChatWallpaperController.selected.value = ChatWallpaper.presets.first.id);

    test('unknown ids fall back to the default wallpaper', () {
      expect(ChatWallpaper.byId('nope').id, ChatWallpaper.presets.first.id);
      expect(ChatWallpaper.byId('sky').label, 'Sky');
    });

    testWidgets('every wallpaper draws behind a chat in light and dark mode', (tester) async {
      for (final brightness in Brightness.values) {
        for (final w in ChatWallpaper.presets) {
          ChatWallpaperController.selected.value = w.id;
          await tester.pumpWidget(MaterialApp(
            theme: ThemeData(brightness: brightness),
            home: const Scaffold(body: ChatWallpaperView(child: Text('hello'))),
          ));
          expect(find.text('hello'), findsOneWidget);
          expect(find.byType(CustomPaint), w.pattern ? findsWidgets : findsAny);
        }
      }
      expect(tester.takeException(), isNull);
    });
  });

  group('Swipe to reply', () {
    testWidgets('rows that were never swiped can be removed without errors', (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(body: TgSwipeToReply(onReply: () {}, child: const Text('row'))),
      ));
      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: SizedBox())));
      expect(tester.takeException(), isNull);
    });
  });

  group('Blocked accounts', () {
    tearDown(() => ApiService.blocked.value = null);

    test('only the account_blocked 403 switches the app to the blocked screen', () {
      ApiService.noteBlocked(403, {'success': false, 'error': 'Not a member of this group'});
      expect(ApiService.blocked.value, isNull);
      ApiService.noteBlocked(401, {'code': 'account_blocked', 'error': 'x'});
      expect(ApiService.blocked.value, isNull);
      ApiService.noteBlocked(403, {'code': 'account_blocked', 'error': 'Your account has been blocked: spam.'});
      expect(ApiService.blocked.value, 'Your account has been blocked: spam.');
    });

    test('signing out clears it', () {
      ApiService.noteBlocked(403, {'code': 'account_blocked', 'error': ''});
      expect(ApiService.blocked.value, 'Your account has been blocked.');
      ApiService.clearSession();
      expect(ApiService.blocked.value, isNull);
    });
  });

  group('Chat videos and files', () {
    Map<String, dynamic> mediaJson({bool expired = false}) => {
          'id': 7,
          'kind': 'video',
          'name': 'lecture.mp4',
          'mime': 'video/mp4',
          'size': 3456789,
          'duration_ms': 65000,
          'width': 1280,
          'height': 720,
          'thumb': null,
          'url': expired ? null : 'https://example.test/backend/uploads/media/20261216/abc.bin',
          'expires_at': '2099-01-01T00:00:00Z',
          'expired': expired,
        };

    test('parses media and marks the message type', () {
      final m = GroupMessage.fromJson({
        'id': 10,
        'sender_id': 'u1',
        'user_name': 'Riya',
        'message': 'Chapter 3',
        'media': mediaJson(),
        'created_at': '2026-12-16T08:00:00Z',
      });
      expect(m.media, isNotNull);
      expect(m.msgType, 'video');
      expect(m.media!.isVideo, isTrue);
      expect(m.media!.available, isTrue);
      expect(m.media!.aspectRatio, closeTo(16 / 9, 0.001));
      expect(m.media!.extension, 'mp4');
      expect(MessageReply.of(m).snippet, '🎬 Chapter 3');
    });

    test('expired media is not downloadable', () {
      final media = ChatMedia.tryParse(mediaJson(expired: true))!;
      expect(media.available, isFalse);
      expect(ChatMedia.tryParse({'id': 0}), isNull);
      expect(ChatMedia.tryParse('nope'), isNull);
    });

    test('file reply quote uses the file name when there is no caption', () {
      final m = GroupMessage.fromJson({
        'id': 11,
        'user_id': 'u1',
        'message': '',
        'media': {...mediaJson(), 'kind': 'file', 'name': 'notes.pdf'},
        'created_at': '2026-12-16T08:00:00Z',
      });
      expect(m.msgType, 'file');
      expect(MessageReply.of(m).snippet, '📎 notes.pdf');
    });

    test('an edit without media keeps the attachment', () {
      final withMedia = GroupMessage.fromJson({
        'id': 12,
        'user_id': 'u1',
        'message': 'old',
        'media': mediaJson(),
        'created_at': '2026-12-16T08:00:00Z',
      });
      final edited = GroupMessage.fromJson({
        'id': 12,
        'user_id': 'u1',
        'message': 'new caption',
        'edited': true,
        'created_at': '2026-12-16T08:00:00Z',
      });
      final merged = GroupMessage.mergeMessages([withMedia], [edited]);
      expect(merged.single.message, 'new caption');
      expect(merged.single.media?.id, 7);
    });

    test('video pushes are fetched instead of shown without the attachment', () {
      expect(
        GroupMessage.fromFcmData({
          'type': 'group_chat',
          'msg_type': 'video',
          'message_id': '5',
          'group_id': '1',
          'message': 'caption',
        }),
        isNull,
      );
      expect(
        GroupMessage.fromDmFcmData({
          'type': 'direct_chat',
          'msg_type': 'file',
          'message_id': '5',
          'sender_id': 'u2',
          'message': 'caption',
        }),
        isNull,
      );
    });

    test('formats sizes and durations', () {
      expect(formatBytes(900), '900 B');
      expect(formatBytes(2048), '2 KB');
      expect(formatBytes(3456789), '3.3 MB');
      expect(formatBytes(25 * 1024 * 1024), '25 MB');
      expect(formatMediaDuration(const Duration(seconds: 7)), '0:07');
      expect(formatMediaDuration(const Duration(minutes: 12, seconds: 30)), '12:30');
      expect(formatMediaDuration(const Duration(hours: 1, minutes: 2, seconds: 3)), '1:02:03');
    });
  });

  group('Chat reactions, ticks and last seen', () {
    GroupMessage msg(int id, {List<MessageReaction> reactions = const []}) => GroupMessage(
          id: id,
          groupId: 1,
          userId: 'me',
          userName: 'Me',
          message: 'm$id',
          createdAt: DateTime(2026, 12, 16, 10),
          reactions: reactions,
        );

    test('toggled adds, replaces and removes my reaction', () {
      const other = MessageReaction(emoji: '👍', count: 1, users: [(id: 'u2', name: 'Riya')]);
      var list = MessageReaction.toggled([other], '👍', myId: 'me', myName: 'Me');
      expect(list.single.count, 2);
      expect(list.single.mine, isTrue);

      list = MessageReaction.toggled(list, '❤️', myId: 'me', myName: 'Me');
      expect(list.map((r) => '${r.emoji}${r.count}${r.mine}'), ['👍1false', '❤️1true']);

      list = MessageReaction.toggled(list, '❤️', myId: 'me', myName: 'Me');
      expect(list.map((r) => r.emoji), ['👍']);
      expect(list.single.mine, isFalse);
    });

    test('reactions map parses and applies only to the synced window', () {
      final map = MessageReaction.mapFrom({
        '5': [
          {'emoji': '😂', 'count': 2, 'mine': true, 'users': [{'id': 'me', 'name': 'Me'}, {'id': 'u2', 'name': 'Riya'}]},
        ],
      });
      expect(MessageReaction.mapFrom(const []), isEmpty);
      final old = msg(3, reactions: [const MessageReaction(emoji: '👍', count: 1)]);
      final stale = msg(4, reactions: [const MessageReaction(emoji: '🔥', count: 1)]);
      final applied = GroupMessage.applyReactions([old, stale, msg(5)], map, fromId: 4);
      expect(applied[0].reactions.single.emoji, '👍'); // before the window: untouched
      expect(applied[1].reactions, isEmpty); // in the window, no longer reacted
      expect(applied[2].reactions.single.count, 2);
      expect(applied[2].reactions.single.users.length, 2);
    });

    test('merging a message update keeps its reactions', () {
      final reacted = msg(7, reactions: [const MessageReaction(emoji: '🙏', count: 1)]);
      final merged = GroupMessage.mergeMessages([reacted], [msg(7).copyWith(message: 'edited', edited: true)]);
      expect(merged.single.message, 'edited');
      expect(merged.single.reactions.single.emoji, '🙏');
    });

    test('receipts give one tick, two grey ticks or blue ticks', () {
      final r = ChatReceipts.tryParse({'delivered_up_to': 10, 'read_up_to': 8})!;
      expect(r.statusOf(msg(8)), MessageStatus.read);
      expect(r.statusOf(msg(9)), MessageStatus.delivered);
      expect(r.statusOf(msg(11)), MessageStatus.sent);
      expect(r.statusOf(msg(-1)), MessageStatus.pending);
      expect(ChatReceipts.tryParse(null), isNull);
    });

    test('last seen reads like WhatsApp', () {
      final now = DateTime(2026, 12, 16, 18, 0);
      expect(formatLastSeen(const ChatPresence(online: true, hidden: false), now: now), 'online');
      expect(
        formatLastSeen(ChatPresence(lastSeen: DateTime(2026, 12, 16, 9, 5), hidden: false), now: now),
        startsWith('last seen today at '),
      );
      expect(
        formatLastSeen(ChatPresence(lastSeen: DateTime(2026, 12, 15, 21, 0), hidden: false), now: now),
        startsWith('last seen yesterday at '),
      );
      expect(
        formatLastSeen(ChatPresence(lastSeen: DateTime(2026, 12, 2, 8, 0), hidden: false), now: now),
        startsWith('last seen 2 Dec at '),
      );
      final p = ChatPresence.tryParse({'online': false, 'last_seen': null, 'hidden': true})!;
      expect(p.hidden, isTrue);
      expect(formatLastSeen(p, now: now), '');
    });
  });
}

extension on GroupMessage {
  GroupMessage copyWithoutReplyForTest() => GroupMessage(
        id: id,
        groupId: groupId,
        userId: userId,
        userName: userName,
        message: message,
        createdAt: createdAt,
      );
}
