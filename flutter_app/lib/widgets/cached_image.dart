import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/widgets.dart';

/// Drop-in for `Image.network` that keeps downloaded pictures on the phone, so avatars, post photos
/// and chat images show instantly next time and still show without internet.
Image cachedImage(
  String url, {
  Key? key,
  BoxFit? fit,
  double? width,
  double? height,
  int? cacheWidth,
  int? cacheHeight,
  bool gaplessPlayback = false,
  ImageLoadingBuilder? loadingBuilder,
  ImageErrorWidgetBuilder? errorBuilder,
  Alignment alignment = Alignment.center,
}) {
  return Image(
    key: key,
    image: ResizeImage.resizeIfNeeded(cacheWidth, cacheHeight, CachedNetworkImageProvider(url)),
    fit: fit,
    width: width,
    height: height,
    gaplessPlayback: gaplessPlayback,
    loadingBuilder: loadingBuilder,
    errorBuilder: errorBuilder,
    alignment: alignment,
  );
}
