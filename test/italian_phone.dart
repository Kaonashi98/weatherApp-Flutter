import 'dart:ui' show Locale;

import 'package:flutter_test/flutter_test.dart';

/// Existing Italian UI scenarios run with an Italian primary device locale.
void useItalianPhone() {
  final dispatcher =
      TestWidgetsFlutterBinding.ensureInitialized().platformDispatcher;
  setUp(() {
    dispatcher.localesTestValue = const [Locale('it', 'IT')];
    addTearDown(dispatcher.clearLocalesTestValue);
  });
}
