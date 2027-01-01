import 'package:flutter/material.dart';

/// Approved Articulation brand mark (forest-green A, open book, and subtle
/// champagne-beige sound waves) rendered from bundled high-resolution artwork.
class LexivoraMark extends StatelessWidget {
  const LexivoraMark({
    super.key,
    this.size = 48,
    this.backgroundColor,
    this.foregroundColor,
  });

  final double size;

  /// Retained for API compatibility with existing callers. When omitted, the
  /// transparent mark sits directly on the surrounding surface.
  final Color? backgroundColor;

  /// Retained for API compatibility with existing callers.
  final Color? foregroundColor;

  static const String assetPath = 'assets/branding/articulation_logo.png';

  @override
  Widget build(BuildContext context) {
    final image = Image.asset(
      assetPath,
      width: backgroundColor == null ? size : size * 0.82,
      height: backgroundColor == null ? size : size * 0.82,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.high,
      excludeFromSemantics: true,
    );

    if (backgroundColor == null) {
      return Semantics(
        label: 'Articulation logo',
        image: true,
        child: SizedBox(
          width: size,
          height: size,
          child: Center(child: image),
        ),
      );
    }

    return Semantics(
      label: 'Articulation logo',
      image: true,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: backgroundColor,
          borderRadius: BorderRadius.circular(size * 0.24),
        ),
        alignment: Alignment.center,
        child: image,
      ),
    );
  }
}
