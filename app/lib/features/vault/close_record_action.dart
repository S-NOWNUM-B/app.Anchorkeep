// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:anchorkeep/app/l10n.dart';
import 'package:anchorkeep/app/theme.dart';
import 'package:anchorkeep/core/solana/anchoring.dart';
import 'package:anchorkeep/core/solana/chain_failure.dart';
import 'package:anchorkeep/core/solana/vault_keypair.dart';
import 'package:anchorkeep/features/session/vault_session_controller.dart';
import 'package:anchorkeep/features/vault/backup_workspace.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_flutter/lucide_flutter.dart';

enum _CloseResult { closed, noRecord, offline, noSol, limit, error }

/// Удаление записи сейфа из Solana с подтверждением (ADR 0009).
class CloseRecordAction extends ConsumerStatefulWidget {
  const CloseRecordAction({
    required this.enabled,
    required this.onBusy,
    required this.onClosed,
    super.key,
  });

  /// `false`, пока экран занят заверением: операции не должны пересекаться.
  final bool enabled;
  final ValueChanged<bool> onBusy;

  /// Записи в цепочке больше нет: прежний итог заверения показывать нельзя.
  final VoidCallback onClosed;

  @override
  ConsumerState<CloseRecordAction> createState() => _CloseRecordActionState();
}

class _CloseRecordActionState extends ConsumerState<CloseRecordAction> {
  _CloseResult? _result;

  Future<void> _close() async {
    final session = ref.read(vaultSessionProvider);
    if (session == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => const _CloseRecordPrompt(),
    );
    // Пока диалог был открыт, сейф мог заблокироваться
    if (confirmed != true || !mounted || session.isClosed) return;
    setState(() => _result = null);
    widget.onBusy(true);
    _CloseResult result;
    try {
      final signature = await closeVaultRecord(
        vaultId: session.header.vaultId,
        owner: await solanaKeypair(session.payload),
        registry: ref.read(vaultRegistryProvider),
      );
      if (!session.isClosed) clearAnchored(session.payload);
      result = signature == null ? _CloseResult.noRecord : _CloseResult.closed;
    } catch (error) {
      result = switch (error) {
        OfflineFailure() => _CloseResult.offline,
        NoSolFailure() => _CloseResult.noSol,
        RateLimitedFailure() => _CloseResult.limit,
        _ => _CloseResult.error,
      };
    }
    if (!mounted) return;
    setState(() => _result = result);
    widget.onBusy(false);
    if (result == _CloseResult.closed || result == _CloseResult.noRecord) {
      widget.onClosed();
    }
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BackupAction(
          label: tr(
            context,
            'Удалить запись из Solana',
            'Delete Solana record',
          ),
          icon: LucideIcons.trash2,
          outlined: true,
          onPressed: widget.enabled ? _close : null,
        ),
        if (result != null) ...[
          const SizedBox(height: 12),
          BackupNotice(
            message: _message(context, result),
            icon: result == _CloseResult.closed
                ? LucideIcons.circleCheck
                : LucideIcons.triangleAlert,
            tone: switch (result) {
              _CloseResult.closed => BackupNoticeTone.success,
              _CloseResult.error => BackupNoticeTone.error,
              _ => BackupNoticeTone.warning,
            },
          ),
        ],
      ],
    );
  }

  String _message(BuildContext context, _CloseResult result) =>
      switch (result) {
        _CloseResult.closed => tr(
          context,
          'Запись удалена, SOL за хранение вернулись на кошелёк.',
          'Record deleted, the storage SOL was returned to the wallet.',
        ),
        _CloseResult.noRecord => tr(
          context,
          'Записи этого сейфа в Devnet нет.',
          'This vault has no Devnet record.',
        ),
        // Таймаут возможен и после отправки: запись могла удалиться
        _CloseResult.offline => tr(
          context,
          'Нет ответа сети. Проверьте сейф: запись могла удалиться.',
          'No network response. Verify the vault: the record may be deleted.',
        ),
        _CloseResult.noSol => tr(
          context,
          'Не хватает Devnet-SOL на комиссию.',
          'Not enough Devnet SOL for the fee.',
        ),
        _CloseResult.limit => tr(
          context,
          'Devnet ограничивает частоту запросов. Повторите позже.',
          'Devnet limits request frequency. Try again later.',
        ),
        _CloseResult.error => tr(
          context,
          'Не удалось удалить запись.',
          'Could not delete the record.',
        ),
      };
}

class _CloseRecordPrompt extends StatelessWidget {
  const _CloseRecordPrompt();

  @override
  Widget build(BuildContext context) {
    final colors = VaultColors.of(context);
    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 430),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                tr(
                  context,
                  'Удалить запись из Solana?',
                  'Delete Solana record?',
                ),
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: colors.ink,
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 9),
              Text(
                tr(
                  context,
                  'Пароли и заметки останутся на месте. Но до нового заверения приложение не отличит старый бэкап от актуального. SOL за хранение вернутся на кошелёк.',
                  'Passwords and notes stay in place. Until you anchor again, the app cannot tell an old backup from the current one. The storage SOL returns to the wallet.',
                ),
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: colors.muted,
                  fontSize: 12,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 22),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: Text(tr(context, 'Отмена', 'Cancel')),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: colors.danger.withValues(alpha: .12),
                        foregroundColor: colors.danger,
                      ),
                      onPressed: () => Navigator.pop(context, true),
                      child: Text(tr(context, 'Удалить', 'Delete')),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
