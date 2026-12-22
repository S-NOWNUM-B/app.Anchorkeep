import 'package:anchorkeep/core/crypto/aead.dart';
import 'package:anchorkeep/core/crypto/kdf.dart';
import 'package:anchorkeep/core/solana/devnet_wallet.dart';
import 'package:anchorkeep/core/solana/vault_keypair.dart';
import 'package:anchorkeep/core/vault/vault.dart';
import 'package:anchorkeep/features/session/vault_session_controller.dart';
import 'package:anchorkeep/features/vault/settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  /// Открывает «Solana Devnet» для нового сейфа, возвращает адрес кошелька.
  Future<String> openDevnet(
    WidgetTester tester, {
    required int lamports,
  }) async {
    // Узкий телефон: полный адрес не должен ломать вёрстку
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final container = ProviderContainer(
      overrides: [
        devnetWalletProvider.overrideWithValue(
          DevnetWallet((_) async => lamports, (_, _) async => ''),
        ),
      ],
    );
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
    return solanaOwner(session.payload).toBase58();
  }

  testWidgets('баланс загружается сам при открытии, комиссия видна', (
    tester,
  ) async {
    await openDevnet(tester, lamports: 4999395025);
    expect(find.text('4.9994 SOL'), findsOneWidget);
    expect(find.textContaining('faucet.solana.com'), findsNothing);
  });

  testWidgets(
    'пустой кошелёк: полный адрес, копирование и подсказка о faucet',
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
      final address = await openDevnet(tester, lamports: 0);
      final half = address.length ~/ 2;
      expect(
        find.text('${address.substring(0, half)}\n${address.substring(half)}'),
        findsOneWidget,
        reason: 'две ровные строки, а не хвост из пары букв',
      );
      expect(find.textContaining('faucet.solana.com'), findsOneWidget);
      await tester.ensureVisible(find.text('Copy address'));
      await tester.tap(find.text('Copy address'));
      await tester.pump();

      expect(clipboard, address);
      expect(find.text('Address copied'), findsOneWidget);
    },
  );
}
