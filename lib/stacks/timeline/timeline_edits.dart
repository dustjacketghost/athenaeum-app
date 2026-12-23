import 'package:flutter/foundation.dart';

/// Counts the sessions changed in the app, so Stats reads its numbers again.
final timelineEdits = ValueNotifier<int>(0);
