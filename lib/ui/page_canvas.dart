import 'dart:io';
import 'package:flutter/material.dart';
import '../models/scan_doc.dart';

/// Hiển thị 1 trang, kèm chữ ký (nếu trang có đặt chữ ký).
class PageCanvas extends StatelessWidget {
  const PageCanvas({
    super.key,
    required this.file,
    this.signature,
    this.placement,
    this.overlays = const [],
    this.cacheWidth = 1600,
  });

  final File file;
  final Signature? signature;
  final SigPlacement? placement;
  final List<OverlayItem> overlays;
  final int cacheWidth;

  @override
  Widget build(BuildContext context) {
    final sig = signature;
    final pl = placement;
    return Stack(
      children: [
        Image.file(
          file,
          width: double.infinity,
          fit: BoxFit.fitWidth,
          cacheWidth: cacheWidth,
          gaplessPlayback: true,
          errorBuilder: (_, __, ___) => const Padding(
            padding: EdgeInsets.all(24),
            child: Text('Không đọc được ảnh'),
          ),
        ),
        if (overlays.isNotEmpty)
          Positioned.fill(
            child: LayoutBuilder(
              builder: (_, c) => Stack(
                children: [
                  for (final o in overlays)
                    Positioned(
                      left: o.x * c.maxWidth,
                      top: o.y * c.maxHeight,
                      width: o.w * c.maxWidth,
                      height: o.w * c.maxWidth / o.aspect,
                      child: Image.file(o.file,
                          fit: BoxFit.fill, gaplessPlayback: true),
                    ),
                ],
              ),
            ),
          ),
        if (sig != null && pl != null)
          Positioned.fill(
            child: LayoutBuilder(
              builder: (_, c) {
                final w = pl.w * c.maxWidth;
                return Stack(
                  children: [
                    Positioned(
                      left: pl.x * c.maxWidth,
                      top: pl.y * c.maxHeight,
                      width: w,
                      height: w / sig.aspect,
                      child: Image.file(sig.file, fit: BoxFit.fill),
                    ),
                  ],
                );
              },
            ),
          ),
      ],
    );
  }
}
