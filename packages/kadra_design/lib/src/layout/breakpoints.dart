import 'package:flutter/widgets.dart';

/// Window size classes driving adaptive layouts.
enum WindowClass {
  /// Phones in portrait (< 600).
  compact,

  /// Large phones landscape, small tablets (600–1023).
  medium,

  /// Tablets landscape, small laptops (1024–1439).
  expanded,

  /// Desktop (≥ 1440).
  large;

  bool get isCompact => this == WindowClass.compact;
  bool atLeast(WindowClass other) => index >= other.index;
}

abstract final class AppBreakpoints {
  static const double medium = 600;
  static const double expanded = 1024;
  static const double large = 1440;

  static WindowClass classify(double width) {
    if (width >= large) return WindowClass.large;
    if (width >= expanded) return WindowClass.expanded;
    if (width >= medium) return WindowClass.medium;
    return WindowClass.compact;
  }

  /// Size class of the whole window.
  static WindowClass of(BuildContext context) =>
      classify(MediaQuery.sizeOf(context).width);
}

/// Builds different layouts for the space actually available to it
/// (uses the parent constraints, not the window size).
class AdaptiveLayout extends StatelessWidget {
  const AdaptiveLayout({super.key, required this.builder});

  final Widget Function(BuildContext context, WindowClass windowClass) builder;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double width = constraints.hasBoundedWidth
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width;
        return builder(context, AppBreakpoints.classify(width));
      },
    );
  }
}
