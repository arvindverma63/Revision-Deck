import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:revision_deck/app_theme.dart';
import 'package:revision_deck/models/group_message_model.dart';
import 'package:revision_deck/widgets/chat_photo_viewer.dart';

/// A 2-colour test picture (left half teal, right half orange) written as a PNG file.
Future<String> _png(WidgetTester tester, String name, Color a, Color b) async {
  final path = '${Directory.systemTemp.path}/rd_$name.png';
  await tester.runAsync(() async {
    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    c.drawRect(const Rect.fromLTWH(0, 0, 400, 300), Paint()..color = a);
    c.drawRect(const Rect.fromLTWH(200, 0, 200, 300), Paint()..color = b);
    final img = await rec.endRecording().toImage(400, 300);
    final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
    File(path).writeAsBytesSync(bytes!.buffer.asUint8List());
  });
  return path;
}

GroupMessage _photo(int id, String uid, String name, String path, String caption) => GroupMessage(
      id: id,
      groupId: 1,
      userId: uid,
      userName: name,
      message: caption,
      msgType: 'image',
      localImagePath: path,
      createdAt: DateTime(2026, 12, 17, 10, 42 + id),
    );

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

  testWidgets('photo viewer: sender, options, double-tap zoom and swipe', (tester) async {
    tester.view.physicalSize = const Size(824, 1600);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final a = await _png(tester, 'a', const Color(0xFF26A69A), const Color(0xFFFF7043));
    final b = await _png(tester, 'b', const Color(0xFF5C6BC0), const Color(0xFFFFCA28));
    final photos = [
      _photo(1, 'u_riya', 'Riya Sharma', a, 'Page 42, question 7 - how is this solved?'),
      _photo(2, 'me', 'Me', b, ''),
    ];
    GroupMessage? replied;
    await tester.pumpWidget(RepaintBoundary(
      key: const ValueKey('shot'),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(UiDensity.compact),
        home: ChatPhotoScope(
          photos: photos,
          myUid: 'me',
          senderName: (m) => m.userName,
          onReply: (m) => replied = m,
          onDelete: (_) {},
          onShowInChat: (_) {},
          child: Builder(
            builder: (ctx) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () => openChatPhoto(ctx, message: photos.first),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      ),
    ));
    // Decode the pictures for real first (file images load outside the fake test clock).
    final ctx = tester.element(find.text('open'));
    await tester.runAsync(() async {
      for (final path in [a, b]) {
        await precacheImage(FileImage(File(path)), ctx).timeout(const Duration(seconds: 5), onTimeout: () {});
      }
    });
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('Riya Sharma'), findsOneWidget);
    expect(find.textContaining('1 of 2'), findsOneWidget);
    expect(find.text('Page 42, question 7 - how is this solved?'), findsOneWidget);
    for (final label in ['Save', 'Share', 'Reply', 'Delete']) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    await _shot(tester, 'photo_viewer');

    // Double-tap zooms in where tapped, and the pages stop sliding while zoomed.
    final viewer = find.byType(InteractiveViewer).first;
    final centre = tester.getCenter(viewer);
    await tester.tapAt(centre + const Offset(80, 0));
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tapAt(centre + const Offset(80, 0));
    await tester.pumpAndSettle();
    final iv = tester.widget<InteractiveViewer>(viewer);
    expect(iv.transformationController!.value.getMaxScaleOnAxis(), greaterThan(2));
    expect(iv.panEnabled, isTrue);
    await _shot(tester, 'photo_viewer_zoomed');
    await tester.drag(viewer, const Offset(-300, 0));
    await tester.pumpAndSettle();
    expect(find.textContaining('1 of 2'), findsOneWidget); // still the same photo, just panned

    // Double-tap again zooms back out; then a swipe goes to the next photo.
    await tester.tapAt(centre);
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tapAt(centre);
    await tester.pumpAndSettle();
    expect(
        tester.widget<InteractiveViewer>(viewer).transformationController!.value.getMaxScaleOnAxis(), closeTo(1, 0.01));
    await tester.fling(find.byType(PageView), const Offset(-400, 0), 1500);
    await tester.pumpAndSettle();
    expect(find.text('You'), findsOneWidget);
    expect(find.textContaining('2 of 2'), findsOneWidget);
    expect(find.text('Delete'), findsOneWidget); // my own photo

    // Reply closes the viewer and hands the photo back to the chat.
    await tester.tap(find.text('Reply'));
    await tester.pumpAndSettle();
    expect(replied?.id, 2);
    expect(find.byType(ChatPhotoViewer), findsNothing);
  });
}
