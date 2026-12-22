import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Страж: Flutter кладёт INTERNET только в debug- и profile-манифесты.
/// Без него в main релизный APK не выходит в сеть, а отладочный работает,
/// поэтому ошибка видна только на готовой сборке.
void main() {
  test('главный манифест запрашивает INTERNET', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();
    expect(manifest, contains('"android.permission.INTERNET"'));
  });
}
