import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:revision_deck/app_theme.dart';
import 'package:revision_deck/models/group_model.dart';
import 'package:revision_deck/screens/groups/group_chat_screen.dart';
import 'package:revision_deck/widgets/chat_selection.dart';
import 'package:revision_deck/services/api_service.dart';

class _NoCache extends ApiService {
  @override
  Future<Response> get(String endpoint, {Map<String, dynamic>? params}) async => throw const CacheMiss();
}

/// A group chat with a few messages, partners and groups to forward to; records every POST.
class _FakeApi extends ApiService {
  final posts = <(String, Map<String, dynamic>)>[];

  @override
  ApiService get cacheOnly => _NoCache();

  Response _ok(String path, Object data, [String message = 'Success']) => Response(
      requestOptions: RequestOptions(path: path),
      statusCode: 200,
      data: {'success': true, 'message': message, 'data': data});

  @override
  Future<Response> get(String endpoint, {Map<String, dynamic>? params}) async {
    final t = DateTime.now().toUtc();
    Map<String, dynamic> msg(int id, String uid, String name, String text, int minAgo, {String? fwd}) => {
          'id': id,
          'group_id': 1,
          'user_id': uid,
          'user_name': name,
          'message': text,
          'msg_type': 'text',
          'forwarded_from': fwd,
          'created_at': t.subtract(Duration(minutes: minAgo)).toIso8601String(),
        };
    return switch (endpoint) {
      '/groups/messages' => _ok(endpoint, {
          'messages': [
            msg(1, 'u_riya', 'Riya Sharma', 'Paging divides memory into fixed-size pages.', 30),
            msg(2, 'u_riya', 'Riya Sharma', 'Segmentation uses variable-size segments.', 29),
            msg(3, 'u_aman', 'Aman Verma', 'PYQ 2019 Q14 is on this', 20, fwd: 'GATE Notes'),
            msg(4, ApiService.testUid, 'Me', 'Thanks, saving these', 10),
          ],
          'polls': [],
          'reactions': {},
          'online_count': 2,
        }),
      '/match/partners' => _ok(endpoint, {
          'incoming': [],
          'contacts': [
            {
              'user': {'id': 'u_neha', 'name': 'Neha Gupta', 'exam': 'GATE CSE', 'city': 'Pune'},
              'match_status': 'accepted',
              'has_dm': true,
            },
            {
              'user': {'id': 'u_pending', 'name': 'Pending Person', 'exam': 'UPSC'},
              'match_status': 'pending',
              'match_direction': 'outgoing',
            },
          ],
        }),
      '/groups/list' => _ok(endpoint, [
          {'id': 1, 'name': 'GATE CS 2027', 'member_count': 3, 'exam': 'GATE'},
          {'id': 7, 'name': 'OS Revision Squad', 'member_count': 12, 'exam': 'GATE'},
        ]),
      _ => _ok(endpoint, <String, dynamic>{}),
    };
  }

  @override
  Future<Response> post(String endpoint, Map<String, dynamic> data) async {
    posts.add((endpoint, data));
    return _ok(endpoint, {'forwarded': 2}, endpoint == '/chat/forward' ? 'Forwarded 2 messages to 2 chats' : 'Done');
  }
}

Future<void> _shot(WidgetTester tester, String name) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('shot')));
  final image = await tester.runAsync(() async {
    final img = await boundary.toImage(pixelRatio: 1.5);
    return img.toByteData(format: ui.ImageByteFormat.png);
  });
  final dir = Platform.environment['RD_SHOTS'];
  if (dir != null && image != null) {
    File('$dir/$name.png').writeAsBytesSync(image.buffer.asUint8List());
  }
}

void main() {
  setUpAll(() {
    // The app's Inter font can't be downloaded in tests: serve a system font (or nothing) in its
    // place through the asset bundle, where google_fonts looks first.
    GoogleFonts.config.allowRuntimeFetching = false;
    final font = File(r'C:\Windows\Fonts\segoeui.ttf');
    final fontBytes = font.existsSync() ? font.readAsBytesSync() : Uint8List(0);
    const weights = ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold', 'Light', 'Black', 'Thin', 'ExtraLight'];
    final manifest = {
      for (final w in weights)
        'google_fonts/Inter-$w.ttf': [
          <String, Object>{'asset': 'google_fonts/Inter-$w.ttf'}
        ]
    };
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMessageHandler('flutter/assets',
        (message) async {
      final key = utf8.decode(message!.buffer.asUint8List(message.offsetInBytes, message.lengthInBytes));
      if (key == 'AssetManifest.bin') return const StandardMessageCodec().encodeMessage(manifest);
      if (key.startsWith('google_fonts/')) return ByteData.sublistView(fontBytes);
      return null;
    });
  });

  testWidgets('select messages, copy, forward to a partner and a group, then delete', (tester) async {
    ApiService.testMode = true;
    addTearDown(() => ApiService.testMode = false);
    tester.view.physicalSize = const Size(824, 1600);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    String? clipboard;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') clipboard = (call.arguments as Map)['text'] as String?;
      return null;
    });
    final api = _FakeApi();
    await tester.pumpWidget(Provider<ApiService>.value(
      value: api,
      child: RepaintBoundary(
        key: const ValueKey('shot'),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildAppTheme(UiDensity.compact),
          home: GroupChatScreen(group: GroupModel.fromJson({'id': 1, 'name': 'GATE CS 2027', 'member_count': 3})),
        ),
      ),
    ));
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    // Forwarded messages say who wrote them.
    expect(find.textContaining('Forwarded from', findRichText: true), findsOneWidget);

    // Long-press starts selecting; taps add more.
    await tester.longPress(find.textContaining('Paging divides memory into fixed-size pages.', findRichText: true));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(ChatSelectionBar), findsOneWidget);
    expect(find.text('1'), findsOneWidget);
    await tester.tap(find.textContaining('PYQ 2019 Q14 is on this', findRichText: true));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('2'), findsOneWidget);
    expect(find.text('Forward'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    await _shot(tester, 'chat_selecting');

    // Copy puts both, with names, on the clipboard.
    await tester.tap(find.byTooltip('Copy'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(clipboard, contains('Riya Sharma, ['));
    expect(clipboard, contains('Aman Verma, ['));
    expect(clipboard, contains('PYQ 2019 Q14 is on this'));

    // Forward: the picker lists connected partners and groups (not pending requests).
    await tester.tap(find.text('Forward'));
    await tester.pumpAndSettle();
    expect(find.text('Forward to…'), findsOneWidget);
    expect(find.text('2 messages'), findsOneWidget);
    expect(find.text('Neha Gupta'), findsOneWidget);
    expect(find.text('OS Revision Squad'), findsOneWidget);
    expect(find.text('Pending Person'), findsNothing);
    await tester.tap(find.text('Neha Gupta'));
    await tester.tap(find.text('OS Revision Squad'));
    await tester.pumpAndSettle();
    expect(find.text('Send to 2'), findsOneWidget);
    await _shot(tester, 'forward_picker');
    await tester.tap(find.text('Send to 2'));
    await tester.pumpAndSettle();
    final fwd = api.posts.singleWhere((p) => p.$1 == '/chat/forward').$2;
    expect(fwd['items'], [
      {'source': 'group', 'id': 1},
      {'source': 'group', 'id': 3},
    ]);
    expect(
        fwd['targets'],
        containsAll([
          {'type': 'group', 'id': 7},
          {'type': 'dm', 'id': 'u_neha'},
        ]));
    expect(find.byType(ChatSelectionBar), findsNothing); // selection ends after forwarding

    // Select two (one mine, one Riya's): only "Delete for me" is offered.
    await tester.longPress(find.textContaining('Thanks, saving these', findRichText: true));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.textContaining('Segmentation uses variable-size segments.', findRichText: true));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byTooltip('Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Delete 2 messages'), findsOneWidget);
    expect(find.text('Delete for everyone'), findsNothing);
    await tester.tap(find.text('Delete for me'));
    await tester.pumpAndSettle();
    final del = api.posts.singleWhere((p) => p.$1 == '/groups/delete').$2;
    expect(del['message_ids'], unorderedEquals([2, 4]));
    expect(del['for_everyone'], false);
    expect(find.textContaining('Thanks, saving these', findRichText: true), findsNothing);
    expect(find.textContaining('Segmentation uses variable-size segments.', findRichText: true), findsNothing);
    expect(find.textContaining('Paging divides memory into fixed-size pages.', findRichText: true), findsOneWidget);

    // Back while selecting clears the selection instead of leaving the chat.
    await tester.longPress(find.textContaining('Paging divides memory into fixed-size pages.', findRichText: true));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(ChatSelectionBar), findsOneWidget);
    await tester.tap(find.byTooltip('Cancel selection'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(ChatSelectionBar), findsNothing);
  });
}
