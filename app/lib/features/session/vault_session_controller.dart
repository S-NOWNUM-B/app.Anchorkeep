// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:async';
import 'dart:io';

import 'package:anchorkeep/core/security/auto_lock.dart';
import 'package:anchorkeep/core/security/clipboard_guard.dart';
import 'package:anchorkeep/core/solana/devnet_wallet.dart';
import 'package:anchorkeep/core/solana/solana_config.dart';
import 'package:anchorkeep/core/solana/vault_registry.dart';
import 'package:anchorkeep/core/vault/atomic_write.dart';
import 'package:anchorkeep/core/vault/vault.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:solana/solana.dart';

/// Путь можно заменить в тестах, не поднимая платформенный плагин.
final vaultPathProvider = FutureProvider<String>((ref) async {
  final directory = await getApplicationSupportDirectory();
  await directory.create(recursive: true);
  return p.join(directory.path, 'vault.akv');
});

final hasVaultProvider = FutureProvider<bool>((ref) async {
  final path = await ref.watch(vaultPathProvider.future);
  return File(path).exists();
});

final vaultClipboard = ClipboardGuard(const SystemClipboard());

final devnetWalletProvider = Provider<DevnetWallet>(
  (_) => DevnetWallet.fromClient(
    SolanaClient(
      rpcUrl: SolanaConfig.rpcUrl,
      websocketUrl: SolanaConfig.websocketUrl,
    ),
  ),
);

final vaultRegistryProvider = Provider<VaultRegistry>(
  (_) => VaultRegistry(
    SolanaClient(
      rpcUrl: SolanaConfig.rpcUrl,
      websocketUrl: SolanaConfig.websocketUrl,
    ),
  ),
);

class VaultSessionController extends Notifier<VaultSession?> {
  VaultSession? _current;

  /// Растёт при каждом сворачивании и блокировке. Пока считается Argon2,
  /// AutoLockScope ещё не на экране, и сворачивание ловим здесь.
  int _lockEpoch = 0;

  @override
  VaultSession? build() {
    final lifecycle = AppLifecycleListener(
      onHide: () => _lockEpoch++,
      onPause: () => _lockEpoch++,
    );
    ref.onDispose(() {
      lifecycle.dispose();
      _current?.close();
      unawaited(vaultClipboard.clear().catchError((Object _) {}));
    });
    return null;
  }

  /// Если приложение свернули до конца операции, файл создан, но сейф
  /// остаётся закрытым: пароль спросит экран входа.
  Future<void> create(String password) async {
    final epoch = _lockEpoch;
    final path = await ref.read(vaultPathProvider.future);
    if (await File(path).exists()) {
      throw StateError('vault already exists');
    }
    final session = await createVault(password);
    try {
      await writeFileAtomic(path, await saveVault(session));
      _open(session, epoch);
      ref.invalidate(hasVaultProvider);
    } catch (_) {
      session.close();
      rethrow;
    }
  }

  /// Как и [create], не открывает сейф, если приложение успели свернуть.
  Future<void> unlock(String password) async {
    final epoch = _lockEpoch;
    final path = await ref.read(vaultPathProvider.future);
    final session = await unlockVault(await File(path).readAsBytes(), password);
    _open(session, epoch);
  }

  void _open(VaultSession session, int epoch) {
    if (epoch != _lockEpoch || _inBackground) {
      session.close();
      return;
    }
    _current?.close();
    state = session;
    _current = session;
  }

  bool get _inBackground {
    if (AutoLockPause.isActive) return false;
    return switch (WidgetsBinding.instance.lifecycleState) {
      AppLifecycleState.hidden ||
      AppLifecycleState.paused ||
      AppLifecycleState.detached => true,
      _ => false,
    };
  }

  /// [keepClipboard] — при сворачивании: человек скопировал пароль и ушёл
  /// вставлять его в другое приложение, буфер очистит таймер [vaultClipboard].
  void lock({bool keepClipboard = false}) {
    _lockEpoch++;
    final session = _current;
    state = null;
    _current = null;
    session?.close();
    if (keepClipboard) return;
    unawaited(vaultClipboard.clear().catchError((Object _) {}));
  }

  void useRestoredSession(VaultSession session) {
    unawaited(vaultClipboard.clear().catchError((Object _) {}));
    if (_inBackground) {
      // Файл на диске уже восстановлен: прежняя сессия ему не соответствует
      _current?.close();
      _current = null;
      state = null;
    }
    _open(session, _lockEpoch);
    ref.invalidate(hasVaultProvider);
  }
}

final vaultSessionProvider =
    NotifierProvider<VaultSessionController, VaultSession?>(
      VaultSessionController.new,
    );

final autoLockMinutesProvider = Provider<int>((ref) {
  final session = ref.watch(vaultSessionProvider);
  final settings = session?.payload['settings'];
  final value = settings is Map ? settings['autoLockMinutes'] : null;
  return value is int && value > 0 ? value : 5;
});
