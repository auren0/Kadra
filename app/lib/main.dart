import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'src/app.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // Composition root: runs the app immediately without blocking the first frame.
  // The engine asynchronously bootstraps via Riverpod (ROADMAP P1-04)
  // with graceful fallback to DegradedEngineGateway if native FFI is unavailable.
  runApp(const ProviderScope(child: KadraApp()));
}
