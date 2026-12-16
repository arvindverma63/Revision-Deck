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
import 'package:revision_deck/screens/matching/match_screen.dart';
import 'package:revision_deck/services/api_service.dart';

/// Answers the Partners page's requests with sample data instead of the network.
class _FakeApi extends ApiService {
  @override
  Future<Response> get(String endpoint, {Map<String, dynamic>? params}) async {
    final now = DateTime.now().toUtc();
    String ago(Duration d) => now.subtract(d).toIso8601String();
    Map<String, dynamic> user(String id, String name, String exam, String city, {bool pro = false}) =>
        {'id': id, 'name': name, 'exam': exam, 'city': city, 'target_year': 2027, 'is_pro': pro, 'level': 'intermediate'};
    final data = switch (endpoint) {
      '/match/partners' => {
          'incoming': [
            {'user': user('r1', 'Aditya Kulkarni', 'GATE CS', 'Pune'), 'match_status': 'pending',
             'match_direction': 'incoming', 'last_at': ago(const Duration(hours: 2)), 'has_dm': false},
          ],
          'contacts': [
            {'user': user('c1', 'Riya Sharma', 'GATE CS', 'Delhi', pro: true), 'has_dm': true, 'has_story': true,
             'match_status': 'accepted', 'last_message': 'Did you finish the OS chapter? Let us do a mock tonight',
             'last_at': ago(const Duration(minutes: 5)), 'last_from_me': false, 'unread': 3,
             'presence': {'online': true, 'hidden': false}},
            {'user': user('c2', 'Aman Verma', 'GATE CS', 'Lucknow'), 'has_dm': true, 'match_status': 'accepted',
             'last_message': 'Sure, sharing my notes now', 'last_at': ago(const Duration(hours: 26)),
             'last_from_me': true, 'last_status': 'read', 'unread': 0, 'is_muted': true},
            {'user': user('c3', 'Sneha Raghunathan Iyer', 'UPSC CSE', 'Chennai'), 'has_dm': false,
             'match_status': 'accepted', 'last_at': ago(const Duration(days: 3))},
            {'user': user('c4', 'Kabir', 'JEE Main', ''), 'has_dm': false, 'match_status': 'pending',
             'match_direction': 'outgoing', 'last_at': ago(const Duration(days: 9))},
          ],
        },
      _ => {'name': 'Me'},
    };
    return Response(requestOptions: RequestOptions(path: endpoint), statusCode: 200, data: {'success': true, 'data': data});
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
    final manifest = {for (final w in weights) 'google_fonts/Inter-$w.ttf': [<String, Object>{'asset': 'google_fonts/Inter-$w.ttf'}]};
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMessageHandler('flutter/assets',
        (message) async {
      final key = utf8.decode(message!.buffer.asUint8List(message.offsetInBytes, message.lengthInBytes));
      if (key == 'AssetManifest.bin') return const StandardMessageCodec().encodeMessage(manifest);
      if (key.startsWith('google_fonts/')) return ByteData.sublistView(fontBytes);
      return null;
    });
  });

  for (final dark in [false, true]) {
    for (final width in [320.0, 412.0]) {
      testWidgets('partners page lays out (${dark ? 'dark' : 'light'}, ${width.toInt()}px)', (tester) async {
        tester.view.physicalSize = Size(width * 2, 1500);
        tester.view.devicePixelRatio = 2;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(Provider<ApiService>.value(
          value: _FakeApi(),
          child: RepaintBoundary(
            key: const ValueKey('shot'),
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: buildAppTheme(UiDensity.compact),
              darkTheme: buildDarkTheme(UiDensity.compact),
              themeMode: dark ? ThemeMode.dark : ThemeMode.light,
              home: const MatchScreen(),
            ),
          ),
        ));
        for (var i = 0; i < 12; i++) {
          await tester.pump(const Duration(milliseconds: 100)); // data, then the rows' fade-in
        }
        expect(find.text('Riya Sharma'), findsOneWidget);
        expect(find.text('3'), findsWidgets); // unread badge
        expect(find.text('Accept'), findsOneWidget);
        await _shot(tester, 'partners_${dark ? 'dark' : 'light'}_${width.toInt()}');
        await tester.tap(find.text('Unread  1'));
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('Aman Verma'), findsNothing);
        expect(find.text('Riya Sharma'), findsOneWidget);
        expect(find.text("You're all caught up"), findsNothing);
        await tester.tap(find.text('Sent  1'));
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('Kabir'), findsOneWidget);
        expect(find.text('Request sent · waiting for reply'), findsOneWidget);
        for (var i = 0; i < 10; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
      });
    }
  }
}
