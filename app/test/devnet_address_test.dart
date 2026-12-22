import 'package:anchorkeep/core/crypto/aead.dart';
import 'package:anchorkeep/core/crypto/kdf.dart';
import 'package:anchorkeep/core/solana/vault_keypair.dart';
import 'package:anchorkeep/core/vault/vault.dart';
import 'package:anchorkeep/features/session/vault_session_controller.dart';
import 'package:anchorkeep/features/vault/settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'адрес кошелька копируется целиком, чтобы пополнить его на сайте',
    (tester) async {
      String? clipboard;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            clipboard = (call.arguments as Map)['text'] as String?;
          }
          return null;
        },
      );
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final session = (await tester.runAsync(
        () => createVault(
          'master',
          kdf: KdfParams(
            memoryKiB: 64,
            iterations: 1,
            parallelism: 1,
            salt: randomBytes(16),
          ),
        ),
      ))!;
      final address = solanaOwner(session.payload).toBase58();
      container.read(vaultSessionProvider.notifier).useRestoredSession(session);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: Scaffold(body: SettingsScreen())),
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Solana Devnet'));
      await tester.tap(find.text('Solana Devnet'));
      await tester.pumpAndSettle();
      expect(find.textContaining('faucet.solana.com'), findsOneWidget);
      await tester.ensureVisible(find.text('Copy address'));
      await tester.tap(find.text('Copy address'));
      await tester.pump();

      expect(clipboard, address);
      expect(find.text('Address copied'), findsOneWidget);
    },
  );
}
