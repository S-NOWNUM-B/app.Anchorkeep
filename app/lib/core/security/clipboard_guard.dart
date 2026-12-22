// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:async';

import 'package:flutter/services.dart';

/// Доступ к системному буферу обмена (подменяется в тестах).
abstract interface class ClipboardPort {
  Future<void> write(String text);

  /// `null`, если буфер пуст или недоступен для чтения.
  Future<String?> read();

  /// Попросить систему очистить буфер через [after]; `null` — отменить.
  Future<void> scheduleWipe(Duration? after);
}

class SystemClipboard implements ClipboardPort {
  const SystemClipboard();

  // Optional: обработчик есть только на Android, на Windows вызов ничего
  // не делает — там фоновые процессы не замораживают.
  static const _channel = OptionalMethodChannel('anchorkeep/clipboard');

  @override
  Future<void> write(String text) =>
      Clipboard.setData(ClipboardData(text: text));

  @override
  Future<String?> read() async =>
      (await Clipboard.getData(Clipboard.kTextPlain))?.text;

  @override
  Future<void> scheduleWipe(Duration? after) =>
      _channel.invokeMethod<void>('scheduleWipe', after?.inMilliseconds);
}

/// Копирует секрет в буфер и очищает его через [delay] (30 с по умолчанию).
/// Очищает только если там всё ещё наш секрет: если пользователь успел
/// скопировать что-то другое, его данные не трогаем. Если буфер нельзя
/// прочитать (Android 10+ в фоне), очищаем вслепую: оставить пароль хуже.
///
/// Android замораживает фоновый процесс вместе с таймером, поэтому копирование
/// ещё и назначает системную очистку. Она на [_wipeSlack] позже: пока
/// приложение живо, успевает таймер, который не тронет чужой текст.
class ClipboardGuard {
  ClipboardGuard(
    this._port, {
    this.delay = const Duration(seconds: 30),
    this.schedule = Timer.new,
  });

  static const _wipeSlack = Duration(seconds: 5);

  final ClipboardPort _port;
  final Duration delay;

  /// Как ставить таймер (подменяется в тестах).
  final Timer Function(Duration, void Function()) schedule;

  Timer? _timer;
  String? _copied;

  Future<void> copy(String text) async {
    _timer?.cancel();
    await _port.write(text);
    _copied = text;
    _timer = schedule(delay, () => unawaited(clear()));
    await _port.scheduleWipe(delay + _wipeSlack);
  }

  /// Очистить сейчас (по таймеру или при блокировке сейфа).
  Future<void> clear() async {
    _timer?.cancel();
    _timer = null;
    final mine = _copied;
    _copied = null; // не держим секрет в памяти дольше нужного
    if (mine == null) return;
    final current = await _port.read();
    if (current == null || current == mine) await _port.write('');
    await _port.scheduleWipe(null);
  }
}
