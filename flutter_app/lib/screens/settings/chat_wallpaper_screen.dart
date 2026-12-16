import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../app_theme.dart';
import '../../widgets/chat_wallpaper.dart';
import '../../widgets/chat_widgets.dart';
import '../../widgets/tg_widgets.dart';

/// Settings → Chat wallpaper: pick a colour (with or without doodles) or a photo, with a live preview.
class ChatWallpaperScreen extends StatefulWidget {
  const ChatWallpaperScreen({super.key});

  @override
  State<ChatWallpaperScreen> createState() => _ChatWallpaperScreenState();
}

class _ChatWallpaperScreenState extends State<ChatWallpaperScreen> {
  bool _picking = false;

  Future<void> _pickPhoto() async {
    if (_picking) return;
    setState(() => _picking = true);
    try {
      final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1600, imageQuality: 85);
      if (x != null) await ChatWallpaperController.usePhoto(x.path);
    } catch (_) {
      if (mounted) showTgSnack(context, "Couldn't use that photo. Try another one.");
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    final now = DateTime.now();
    return Scaffold(
      backgroundColor: c.bg,
      appBar: AppBar(title: const Text('Chat wallpaper')),
      body: ListenableBuilder(
        listenable: ChatWallpaperController.all,
        builder: (context, _) {
          final selected = ChatWallpaperController.selected.value;
          final photo = ChatWallpaperController.photoPath.value;
          final isPhoto = selected == ChatWallpaper.photoId;
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              // Live preview.
              ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: SizedBox(
                  height: 230,
                  child: ChatWallpaperView(
                    child: ListView(
                      physics: const NeverScrollableScrollPhysics(),
                      padding: const EdgeInsets.all(10),
                      children: [
                        const TgDatePill('Today'),
                        TgBubble(
                          text: 'Did you finish the OS chapter? 📚',
                          isMe: false,
                          time: now.subtract(const Duration(minutes: 3)),
                        ),
                        TgBubble(
                          text: 'Yes! Starting the mock test now',
                          isMe: true,
                          time: now,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Text('Colours', style: tgStyle(13, w: FontWeight.w600, color: c.sub)),
              const SizedBox(height: 10),
              GridView.count(
                crossAxisCount: 4,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 0.72,
                children: [
                  for (final w in ChatWallpaper.presets)
                    _Swatch(
                      label: w.label,
                      selected: selected == w.id,
                      onTap: () => ChatWallpaperController.select(w.id),
                      child: ChatWallpaperView(overrideId: w.id, child: const SizedBox.expand()),
                    ),
                  _Swatch(
                    label: 'My photo',
                    selected: isPhoto,
                    onTap: photo != null ? () => ChatWallpaperController.select(ChatWallpaper.photoId) : _pickPhoto,
                    child: photo != null
                        ? Image.file(File(photo), fit: BoxFit.cover)
                        : ColoredBox(
                            color: c.surface,
                            child: Icon(Icons.add_photo_alternate_outlined, color: c.sub),
                          ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              TgSection(
                children: [
                  TgSettingsRow(
                    icon: Icons.photo_library_outlined,
                    title: photo == null ? 'Choose from gallery' : 'Choose another photo',
                    onTap: _pickPhoto,
                    trailing: _picking
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                        : null,
                  ),
                  TgSettingsRow(
                    icon: Icons.auto_awesome_outlined,
                    title: 'Doodle pattern',
                    subtitle: isPhoto ? 'For colour wallpapers' : 'Small study doodles over the colour',
                    showDivider: false,
                    chevron: false,
                    trailing: Switch.adaptive(
                      value: ChatWallpaperController.showPattern.value,
                      onChanged: ChatWallpaperController.setPattern,
                    ),
                  ),
                ],
              ),
              const TgFootnote('The wallpaper is only on this phone. It follows light and dark mode.'),
            ],
          );
        },
      ),
    );
  }
}

class _Swatch extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Widget child;
  const _Swatch({required this.label, required this.selected, required this.onTap, required this.child});

  @override
  Widget build(BuildContext context) {
    final c = context.tg;
    return GestureDetector(
      onTap: onTap,
      child: Column(
        children: [
          Expanded(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.all(2.5),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: selected ? kPrimary : c.divider, width: selected ? 2.5 : 1),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    child,
                    if (selected)
                      const Center(
                        child: CircleAvatar(
                          radius: 12,
                          backgroundColor: kPrimary,
                          child: Icon(Icons.check_rounded, size: 16, color: Colors.white),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 5),
          Text(label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: tgStyle(12, w: selected ? FontWeight.w600 : FontWeight.w400, color: selected ? kPrimary : c.sub)),
        ],
      ),
    );
  }
}
