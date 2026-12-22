import 'dart:io';

import 'package:anchorkeep/core/crypto/aead.dart';
import 'package:anchorkeep/core/crypto/kdf.dart';
import 'package:anchorkeep/core/vault/vault.dart';
import 'package:anchorkeep/features/session/vault_session_controller.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

KdfParams _fast() => KdfParams(
  memoryKiB: 1024,
  iterations: 1,
  parallelism: 1,
  salt: randomBytes(16),
);

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late ProviderContainer container;
  late VaultSessionController controller;

  void hide() {
    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
  }

  void show() {
    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  }

  setUp(() async {
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    dir = await Directory.systemTemp.createTemp('session_test');
    final path = p.join(dir.path, 'vault.akv');
    final vault = await createVault('pw', kdf: _fast());
    await File(path).writeAsBytes(await saveVault(vault));
    vault.close();
    container = ProviderContainer(
      overrides: [vaultPathProvider.overrideWith((ref) => path)],
    );
    controller = container.read(vaultSessionProvider.notifier);
  });

  tearDown(() async {
    container.dispose();
    await dir.delete(recursive: true);
  });

  test('обычная разблокировка открывает сейф', () async {
    await controller.unlock('pw');
    expect(container.read(vaultSessionProvider), isNotNull);
  });

  test('свернули во время разблокировки → сейф остаётся закрытым', () async {
    final job = controller.unlock('pw');
    hide();
    await job;
    expect(container.read(vaultSessionProvider), isNull);
    show();
    expect(container.read(vaultSessionProvider), isNull);

    await controller.unlock('pw');
    expect(container.read(vaultSessionProvider), isNotNull);
  });

  test('свернули и вернулись до конца разблокировки → закрыт', () async {
    final job = controller.unlock('pw');
    hide();
    show();
    await job;
    expect(container.read(vaultSessionProvider), isNull);
  });

  test('восстановление завершилось в фоне → сейф закрыт', () async {
    final restored = await createVault('pw', kdf: _fast());
    hide();
    controller.useRestoredSession(restored);
    expect(container.read(vaultSessionProvider), isNull);
    expect(restored.isClosed, isTrue);
    show();
  });
}
