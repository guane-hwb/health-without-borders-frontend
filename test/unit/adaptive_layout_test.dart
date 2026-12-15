// test/unit/adaptive_layout_test.dart

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:health_without_borders_frontend/src/shared/widgets/adaptive_layout.dart';

void main() {
  Widget harness({
    required double width,
    double textScale = 1.0,
    required Widget Function(BuildContext) builder,
  }) {
    return MediaQuery(
      data: MediaQueryData(
        size: Size(width, 800),
        textScaler: TextScaler.linear(textScale),
      ),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Builder(builder: builder),
      ),
    );
  }

  group('AppBreakpoints', () {
    testWidgets('evalúa isTablet, isTwoColumn e isDesktop según el ancho', (
      tester,
    ) async {
      late bool tablet;
      late bool twoColumn;
      late bool desktop;

      await tester.pumpWidget(
        harness(
          width: 500,
          builder: (ctx) {
            tablet = AppBreakpoints.isTablet(ctx);
            twoColumn = AppBreakpoints.isTwoColumn(ctx);
            desktop = AppBreakpoints.isDesktop(ctx);
            return const SizedBox.shrink();
          },
        ),
      );
      expect(tablet, isFalse);
      expect(twoColumn, isFalse);
      expect(desktop, isFalse);

      await tester.pumpWidget(
        harness(
          width: 900,
          builder: (ctx) {
            tablet = AppBreakpoints.isTablet(ctx);
            twoColumn = AppBreakpoints.isTwoColumn(ctx);
            desktop = AppBreakpoints.isDesktop(ctx);
            return const SizedBox.shrink();
          },
        ),
      );
      expect(tablet, isTrue);
      expect(twoColumn, isTrue);
      expect(desktop, isFalse);

      await tester.pumpWidget(
        harness(
          width: 1200,
          builder: (ctx) {
            desktop = AppBreakpoints.isDesktop(ctx);
            return const SizedBox.shrink();
          },
        ),
      );
      expect(desktop, isTrue);
    });
  });

  group('AdaptiveContent y AdaptiveTextScale', () {
    testWidgets('limita el ancho máximo y escala texto en tablet', (
      tester,
    ) async {
      late double appliedScale;

      await tester.pumpWidget(
        harness(
          width: 700,
          textScale: 1.0,
          builder: (_) => AdaptiveContent(
            child: AdaptiveTextScale(
              child: Builder(
                builder: (ctx) {
                  appliedScale = MediaQuery.of(ctx).textScaler.scale(14) / 14;
                  return const Text('Hola');
                },
              ),
            ),
          ),
        ),
      );

      expect(appliedScale, 1.25);

      await tester.pumpWidget(
        harness(
          width: 400,
          textScale: 1.0,
          builder: (_) => AdaptiveTextScale(
            child: Builder(
              builder: (ctx) {
                appliedScale = MediaQuery.of(ctx).textScaler.scale(14) / 14;
                return const Text('Hola');
              },
            ),
          ),
        ),
      );

      expect(appliedScale, 1.0);
    });
  });
}
