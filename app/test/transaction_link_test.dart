import 'package:anchorkeep/features/vault/backup_workspace.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('кнопка копирует ссылку на транзакцию в Explorer devnet', (
    tester,
  ) async {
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
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: CopyTransactionLink(signature: 'abc123')),
      ),
    );

    await tester.tap(find.text('Copy transaction link'));
    await tester.pump();

    expect(clipboard, 'https://explorer.solana.com/tx/abc123?cluster=devnet');
    expect(find.text('Link copied'), findsOneWidget);
  });
}
