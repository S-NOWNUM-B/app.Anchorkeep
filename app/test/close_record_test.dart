import 'dart:typed_data';

import 'package:anchorkeep/core/crypto/aead.dart';
import 'package:anchorkeep/core/crypto/kdf.dart';
import 'package:anchorkeep/core/solana/vault_keypair.dart';
import 'package:anchorkeep/core/solana/vault_registry.dart';
import 'package:anchorkeep/core/vault/vault.dart';
import 'package:anchorkeep/features/session/vault_session_controller.dart';
import 'package:anchorkeep/features/vault/backup_workspace.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:solana/solana.dart';

/// Реестр без сети с одной записью.
class _FakeRegistry extends VaultRegistry {
  _FakeRegistry(this.record, {this.error})
    : super(
        SolanaClient(
          rpcUrl: Uri.parse('http://127.0.0.1:1'),
          websocketUrl: Uri.parse('ws://127.0.0.1:2'),
        ),
      );

  VaultRecord? record;
  final Object? error;
  int closed = 0;

  @override
  Future<VaultRecord?> fetchRecord(
    Ed25519HDPublicKey owner,
    List<int> vaultId,
  ) async => record;

  @override
  Future<String> closeVault({
    required Ed25519HDKeyPair owner,
    required List<int> vaultId,
  }) async {
    if (error != null) throw error!;
    closed++;
    record = null;
    return 'sig';
  }
}

void main() {
  Future<(VaultSession, _FakeRegistry)> open(
    WidgetTester tester, {
    bool hasRecord = true,
    Object? error,
  }) async {
    // Узкий телефон: кнопка и диалог не должны ломать вёрстку
    tester.view.physicalSize = const Size(320, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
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
    markAnchored(session.payload, 3);
    final registry = _FakeRegistry(
      hasRecord
          ? VaultRecord(
              owner: solanaOwner(session.payload),
              vaultId: session.header.vaultId,
              version: 3,
              hash: Uint8List(32),
              updatedAt: DateTime.utc(2026, 12, 22),
              bump: 255,
            )
          : null,
      error: error,
    );
    final container = ProviderContainer(
      overrides: [vaultRegistryProvider.overrideWithValue(registry)],
    );
    addTearDown(container.dispose);
    container.read(vaultSessionProvider.notifier).useRestoredSession(session);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Scaffold(body: BackupChainView(anchor: true, onBack: () {})),
        ),
      ),
    );
    await tester.pump();
    await tester.ensureVisible(find.text('Delete Solana record'));
    await tester.tap(find.text('Delete Solana record'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    return (session, registry);
  }

  Future<void> confirm(WidgetTester tester) async {
    await tester.tap(find.text('Delete'));
    // Подпись ключом сейфа идёт в настоящем времени, а не в фейковом
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('отмена ничего не отправляет', (tester) async {
    final (session, registry) = await open(tester);
    expect(find.text('Delete Solana record?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(registry.closed, 0);
    expect(lastAnchoredRevision(session.payload), 3);
  });

  testWidgets('подтверждение удаляет запись и снимает отметку', (tester) async {
    final (session, registry) = await open(tester);
    await confirm(tester);
    expect(registry.closed, 1);
    expect(lastAnchoredRevision(session.payload), isNull);
    expect(find.textContaining('Record deleted'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('записи нет → сообщение без транзакции', (tester) async {
    final (_, registry) = await open(tester, hasRecord: false);
    await confirm(tester);
    expect(registry.closed, 0);
    expect(find.textContaining('no Devnet record'), findsOneWidget);
  });

  testWidgets('ошибка программы → отметка остаётся', (tester) async {
    final (session, _) = await open(tester, error: StateError('rpc'));
    await confirm(tester);
    expect(lastAnchoredRevision(session.payload), 3);
    expect(find.text('Could not delete the record.'), findsOneWidget);
  });
}
