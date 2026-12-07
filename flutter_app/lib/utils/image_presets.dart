import 'package:image_picker/image_picker.dart';

/// Image upload targets sorted by visual use-case so client compression matches need.
enum ImageUploadUse {
  /// User profile avatars & group icons (~15-35 KB, instant upload).
  avatar(maxWidth: 400, maxHeight: 400, imageQuality: 78),

  /// Study group chat photos & shared media grid (~60-140 KB).
  chat(maxWidth: 1080, maxHeight: 1080, imageQuality: 76),

  /// 24h vertical study stories (~80-160 KB).
  story(maxWidth: 900, maxHeight: 1600, imageQuality: 78);

  final double maxWidth;
  final double maxHeight;
  final int imageQuality;

  const ImageUploadUse({
    required this.maxWidth,
    required this.maxHeight,
    required this.imageQuality,
  });
}

/// Picks and downscales an image on-device according to [use] before upload.
Future<XFile?> pickOptimizedImage(
  ImagePicker picker,
  ImageSource source,
  ImageUploadUse use,
) {
  return picker.pickImage(
    source: source,
    maxWidth: use.maxWidth,
    maxHeight: use.maxHeight,
    imageQuality: use.imageQuality,
  );
}
