// lib/src/shared/widgets/adaptive_layout.dart

import 'dart:math' as math;
import 'package:flutter/material.dart';

abstract final class AppBreakpoints {
  static const double tablet = 600;

  static const double twoColumn = 840;

  static const double desktop = 1024;

  static const double maxReadingWidth = 760;

  static const double maxTwoColumnWidth = 1120;

  static bool isTablet(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= tablet;

  static bool isTwoColumn(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= twoColumn;

  static bool isDesktop(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= desktop;
}

class AdaptiveContent extends StatelessWidget {
  const AdaptiveContent({
    super.key,
    required this.child,
    this.maxWidth = AppBreakpoints.maxReadingWidth,
  });

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: child,
      ),
    );
  }
}

class AdaptiveTextScale extends StatelessWidget {
  const AdaptiveTextScale({
    super.key,
    required this.child,
    this.tabletMinScale = 1.25,
  });

  final Widget child;
  final double tabletMinScale;

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    if (mq.size.width < AppBreakpoints.tablet) return child;

    final currentScale = mq.textScaler.scale(14) / 14;
    final effectiveScale = math.max(currentScale, tabletMinScale);

    return MediaQuery(
      data: mq.copyWith(textScaler: TextScaler.linear(effectiveScale)),
      child: child,
    );
  }
}
