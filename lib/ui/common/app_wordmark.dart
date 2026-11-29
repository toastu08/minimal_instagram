// The app-bar wordmark.
//
// Kept as its own widget so the header image, its accessibility label and the
// debug long-press can be tested without a WebView. The art is a raster asset,
// so a load failure degrades to plain text instead of an empty bar.

import 'package:flutter/material.dart';

/// The app's wordmark, sized for the app bar.
class AppWordmark extends StatelessWidget {
  /// Creates the wordmark.
  ///
  /// [onLongPress] is wired only in debug builds, where the header doubles as
  /// the entry point to the debug screen.
  const AppWordmark({super.key, this.onLongPress});

  /// The shipped asset, declared in `pubspec.yaml`.
  static const String assetPath = 'assets/images/wordmark.png';

  /// Rendered height in logical pixels.
  ///
  /// The standard app bar is 56dp, so this leaves 8dp above and below.
  static const double height = 40;

  /// Aspect ratio of the shipped asset.
  ///
  /// Setting both dimensions keeps the title's layout (and hit area) stable
  /// while the image decodes, instead of starting at zero width.
  static const double aspectRatio = 385 / 135;

  /// Optional long-press handler for the debug entry point.
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final Widget image = Image.asset(
      assetPath,
      width: height * aspectRatio,
      height: height,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.high,
      // The wordmark is decorative lettering; screen readers still get the name.
      semanticLabel: 'Minimal Instagram',
      errorBuilder: (BuildContext context, Object error, StackTrace? stack) =>
          const Text('Minimal Instagram'),
    );

    if (onLongPress == null) return image;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onLongPress: onLongPress,
      child: image,
    );
  }
}
