import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/tr.dart';
import '../widgets/status_toast.dart';
import 'connection.dart';

/// Текст предупреждения: пользоваться можно, но сервер может не отвечать.
String get vpnNotice => tr(
  'Включён VPN — дуэли, рейтинг и синхронизация могут быть недоступны. Тренировки работают как обычно. Если не грузится — выключи VPN или добавь IronRise в исключения',
);

/// Включён ли VPN (п. 162).
typedef VpnState = ({bool active});

/// VPN на телефоне: сервер IronRise в России, и через зарубежный VPN он часто
/// не отвечает. Узнаём у Android (тип сети), проверяем при запуске, при
/// возврате в приложение (VPN включают вне его) и когда пропала связь с сервером.
/// Результат нигде не хранится и на сервер не уходит.
class VpnNotifier extends Notifier<VpnState> {
  static const _channel = MethodChannel('ironrise/network');

  @override
  VpnState build() {
    final lifecycle = AppLifecycleListener(onResume: check);
    ref.listen(connectionProvider, (_, online) {
      if (!online) check();
    });
    ref.onDispose(lifecycle.dispose);
    scheduleMicrotask(check);
    return (active: false);
  }

  Future<void> check() async {
    bool active;
    try {
      active = await _channel.invokeMethod<bool>('vpnActive') ?? false;
    } catch (_) {
      // Не Android или канал недоступен (тесты) — считаем, что VPN нет.
      active = false;
    }
    if (active == state.active) return;
    state = (active: active);
    // Включили — лёгкая плашка сверху один раз, дальше — значок в углу.
    // Пользоваться приложением VPN не мешает.
    if (active) {
      showStatus(
        vpnNotice,
        kind: StatusKind.vpn,
        duration: const Duration(seconds: 6),
      );
    }
  }
}

final vpnProvider = NotifierProvider<VpnNotifier, VpnState>(VpnNotifier.new);
