import 'dart:async';
import 'package:battery_plus/battery_plus.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'telegram_service.dart';
import 'preferences_service.dart';

@pragma('vm:entry-point')
void startCallback() {
  FlutterForegroundTask.setTaskHandler(PowerMonitorTaskHandler());
}

class PowerMonitorTaskHandler extends TaskHandler {
  final Battery _battery = Battery();
  StreamSubscription<BatteryState>? _batterySubscription;
  BatteryState? _lastKnownState;

  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {
    // Устанавливаем текущее состояние как baseline,
    // чтобы не отправлять ложное уведомление при запуске сервиса
    _lastKnownState = await _battery.batteryState;

    _batterySubscription = _battery.onBatteryStateChanged.listen(
      _onBatteryStateChanged,
    );
  }

  Future<void> _onBatteryStateChanged(BatteryState state) async {
    // Фильтруем дубликаты
    if (state == _lastKnownState) return;

    final previousState = _lastKnownState;
    _lastKnownState = state;

    // Определяем тип события
    String? message;
    String? eventType;
    final now = DateTime.now();
    final timeStr = _formatTime(now);

    final isCharging =
        state == BatteryState.charging || state == BatteryState.full;
    final wasCharging = previousState == BatteryState.charging ||
        previousState == BatteryState.full;

    if (isCharging && !wasCharging) {
      // Свет включился (зарядка подключена)
      eventType = 'charging';
      final duration = await _getDurationSinceLastEvent();
      final durationStr =
          duration != null ? _formatDuration(duration) : 'неизвестно';
      message = '✅ <b>Свет включён</b>\n'
          '🕐 $timeStr\n'
          '🔌 Света не было: $durationStr';
    } else if (!isCharging && wasCharging) {
      // Свет отключился (зарядка отключена)
      eventType = 'discharging';
      final duration = await _getDurationSinceLastEvent();
      final durationStr =
          duration != null ? _formatDuration(duration) : 'неизвестно';
      message = '⚡ <b>Свет отключён</b>\n'
          '🕐 $timeStr\n'
          '💡 Свет был: $durationStr';
    }

    if (message == null || eventType == null) return;

    // Сохраняем время и тип текущего события
    await PreferencesService.setLastEventTime(now);
    await PreferencesService.setLastEventType(eventType);

    // Отправляем в Telegram
    final botToken = await PreferencesService.getBotToken();
    final chatId = await PreferencesService.getChatId();

    if (botToken.isEmpty || chatId.isEmpty) return;

    bool sent = false;
    try {
      sent = await TelegramService.sendMessage(
        botToken: botToken,
        chatId: chatId,
        text: message,
      );
    } on TelegramAuthException {
      sent = false;
    }

    if (!sent) {
      await TelegramService.queueMessage(message);
    }

    // Обновляем notification
    final notificationText = eventType == 'charging'
        ? 'Свет включён в $timeStr'
        : 'Свет отключён в $timeStr';
    FlutterForegroundTask.updateService(
      notificationTitle: 'Power Monitor',
      notificationText: notificationText,
    );

    // Отправляем данные в UI
    FlutterForegroundTask.sendDataToMain({
      'event': eventType,
      'timestamp': timeStr,
      'sent': sent,
    });
  }

  @override
  void onRepeatEvent(DateTime timestamp) async {
    // Периодически пытаемся отправить сообщения из очереди
    final botToken = await PreferencesService.getBotToken();
    final chatId = await PreferencesService.getChatId();

    if (botToken.isNotEmpty && chatId.isNotEmpty) {
      await TelegramService.flushQueue(botToken: botToken, chatId: chatId);
    }
  }

  @override
  Future<void> onDestroy(DateTime timestamp) async {
    await _batterySubscription?.cancel();
  }

  @override
  void onReceiveData(Object data) {
    if (data is Map) {
      if (data['action'] == 'test') {
        _sendTestMessage();
      }
    }
  }

  Future<void> _sendTestMessage() async {
    final botToken = await PreferencesService.getBotToken();
    final chatId = await PreferencesService.getChatId();
    if (botToken.isEmpty || chatId.isEmpty) return;

    final now = DateTime.now();
    final timeStr = _formatTime(now);
    final batteryLevel = await _battery.batteryLevel;

    try {
      final sent = await TelegramService.sendMessage(
        botToken: botToken,
        chatId: chatId,
        text: '✅ <b>Power Monitor — Тест</b>\n'
            '🕐 $timeStr\n'
            '🔋 Уровень батареи: $batteryLevel%\n'
            'Сервис работает корректно.',
      );

      FlutterForegroundTask.sendDataToMain({
        'event': 'test',
        'timestamp': timeStr,
        'sent': sent,
      });
    } on TelegramAuthException catch (e) {
      FlutterForegroundTask.sendDataToMain({
        'event': 'test_error',
        'timestamp': timeStr,
        'sent': false,
        'error': e.message,
      });
    }
  }

  Future<Duration?> _getDurationSinceLastEvent() async {
    final lastTime = await PreferencesService.getLastEventTime();
    if (lastTime == null) return null;
    return DateTime.now().difference(lastTime);
  }

  String _formatTime(DateTime time) {
    final d = time.day.toString().padLeft(2, '0');
    final m = time.month.toString().padLeft(2, '0');
    final y = time.year;
    final h = time.hour.toString().padLeft(2, '0');
    final min = time.minute.toString().padLeft(2, '0');
    final s = time.second.toString().padLeft(2, '0');
    return '$h:$min:$s ($d.$m.$y)';
  }

  String _formatDuration(Duration duration) {
    final days = duration.inDays;
    final hours = duration.inHours % 24;
    final minutes = duration.inMinutes % 60;

    final parts = <String>[];
    if (days > 0) parts.add('$days д');
    if (hours > 0) parts.add('$hours ч');
    parts.add('$minutes мин');

    return parts.join(' ');
  }
}
