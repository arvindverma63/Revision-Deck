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
import 'package:revision_deck/services/api_service.dart';

class _NoCache extends ApiService {
  @override
  Future<Response> get(String endpoint, {Map<String, dynamic>? params}) async => throw const CacheMiss();
}

class _FakeGroupApi extends ApiService {
  @override
  ApiService get cacheOnly => _NoCache();

  @override
  Future<Response> get(String endpoint, {Map<String, dynamic>? params}) async {
    final t = DateTime.now().toUtc();
    Map<String, dynamic> msg(int id, String uid, String name, String text, int minAgo) => {
          'id': id,
          'group_id': 1,
          'user_id': uid,
          'user_name': name,
          'message': text,
          'msg_type': 'text',
          'created_at': t.subtract(Duration(minutes: minAgo)).toIso8601String(),
        };
    final data = switch (endpoint) {
      '/groups/messages' => {
          'messages': [
            msg(1, 'u_riya', 'Riya Sharma', 'Has anyone finished the OS chapter?', 30),
            msg(2, 'u_riya', 'Riya Sharma', 'I am stuck on paging', 29),
            msg(3, 'u_aman', 'Aman Verma', 'Yes, done yesterday', 20),
            msg(4, ApiService.testUid, 'Me', 'Me too, let us do a quiz', 10),
            msg(5, 'u_riya', 'Riya Sharma', 'Great, 7 pm?', 5),
          ],
          'polls': [],
          'reactions': {},
          'online_count': 2,
        },
      _ => <String, dynamic>{},
    };
    return Response(
        requestOptions: RequestOptions(path: endpoint), statusCode: 200, data: {'success': true, 'data': data});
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

  testWidgets('group chat shows who sent each run of messages', (tester) async {
    ApiService.testMode = true;
    addTearDown(() => ApiService.testMode = false);
    tester.view.physicalSize = const Size(824, 1600);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(Provider<ApiService>.value(
      value: _FakeGroupApi(),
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
    await _shot(tester, 'group_chat');
    expect(find.text('Riya Sharma'), findsNWidgets(2)); // first of each of her two runs
    expect(find.text('Aman Verma'), findsOneWidget);
    expect(find.text('Me'), findsNothing); // never on my own messages
  });
}
