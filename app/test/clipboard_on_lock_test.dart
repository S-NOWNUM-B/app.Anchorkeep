import 'package:anchorkeep/core/crypto/aead.dart';
import 'package:anchorkeep/core/crypto/kdf.dart';
import 'package:anchorkeep/core/vault/vault.dart';
import 'package:anchorkeep/features/session/vault_session_controller.dart';
import 'package:anchorkeep/shared/vault_shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

final _lightKdf = KdfParams(
  memoryKiB: 64,
  iterations: 1,
  parallelism: 1,
  salt: randomBytes(16),
);

void main() {
  testWidgets(
    'сворачивание блокирует сейф, но пароль можно вставить ещё 30 с',
    (tester) async {
      String? clipboard;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            clipboard = (call.arguments as Map)['text'] as String?;
          }
          if (call.method == 'Clipboard.getData') return {'text': clipboard};
          return null;
        },
      );
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('anchorkeep/clipboard'),
        (_) async => null,
      );
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final session = (await tester.runAsync(
        () => createVault('master', kdf: _lightKdf),
      ))!;
      container.read(vaultSessionProvider.notifier).useRestoredSession(session);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: VaultShell(
              section: VaultSection.passwords,
              child: SizedBox(),
            ),
          ),
        ),
      );

      await vaultClipboard.copy('hunter2');
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      await tester.pump();

      expect(container.read(vaultSessionProvider), isNull);
      expect(clipboard, 'hunter2');

      await tester.pump(const Duration(seconds: 30));
      expect(clipboard, '');
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    },
  );
}
