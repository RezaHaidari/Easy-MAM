import 'dart:ui' as ui;

import 'package:easy_mam/app/theme.dart';
import 'package:easy_mam/shared/ui/lucide_icons.dart';
import 'package:easy_mam/shared/ui/mam_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('primary action labels paint above the button fill, including when disabled', (tester) async {
    final boundary = GlobalKey();
    for (final theme in [AppTheme.light(), AppTheme.dark()]) {
      for (final enabled in [true, false]) {
        final label = enabled ? 'Create link' : 'Start upload';
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: Center(
              child: RepaintBoundary(
                key: boundary,
                child: ColoredBox(
                  color: theme.scaffoldBackgroundColor,
                  child: MamButton.primary(
                    label: label,
                    icon: enabled ? LucideIcons.link2 : LucideIcons.uploadCloud,
                    onPressed: enabled ? () {} : null,
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final buttonRect = tester.getRect(find.byKey(boundary));
        final textRect = tester.getRect(find.text(label)).shift(-buttonRect.topLeft);
        final painted = boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final inkPixels = await tester.runAsync(() async {
          final image = await painted.toImage();
          try {
            final pixels = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
            // Compare the label with the blue fill on the same scanline of the gradient.
            final row = textRect.center.dy.floor() * image.width * 4;
            final fillRed = pixels.getUint8(row + (image.width - 6) * 4);
            var count = 0;
            for (var x = textRect.left.ceil(); x < textRect.right.floor(); x++) {
              if ((pixels.getUint8(row + x * 4) - fillRed).abs() > 40) count++;
            }
            return count;
          } finally {
            image.dispose();
          }
        });
        expect(inkPixels, greaterThan(5), reason: '$label in ${theme.brightness}');
      }
    }
  });
}
