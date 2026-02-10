import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class TelegramService {
  static const String _baseUrl = 'https://api.telegram.org/bot';
  static const String _pendingMessagesKey = 'pending_telegram_messages';
  static const int _maxRetries = 3;
  static const int _maxQueueSize = 100;

  /// Отправить сообщение через Telegram Bot API.
  /// Возвращает true если успешно, false если ошибка сети/сервера.
  /// Выбрасывает [TelegramAuthException] если токен или chat ID невалидны.
  static Future<bool> sendMessage({
    required String botToken,
    required String chatId,
    required String text,
  }) async {
    final url = Uri.parse('$_baseUrl$botToken/sendMessage');

    for (int attempt = 0; attempt < _maxRetries; attempt++) {
      try {
        final response = await http
            .post(
              url,
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode({
                'chat_id': chatId,
                'text': text,
                'parse_mode': 'HTML',
              }),
            )
            .timeout(const Duration(seconds: 10));

        if (response.statusCode == 200) {
          final body = jsonDecode(response.body);
          if (body['ok'] == true) return true;
        }

        // Ошибка авторизации — не имеет смысла повторять
        if (response.statusCode == 401 || response.statusCode == 403) {
          throw TelegramAuthException(
            'Ошибка авторизации: ${response.body}',
          );
        }

        // Неверный chat_id или другая клиентская ошибка
        if (response.statusCode == 400) {
          throw TelegramAuthException(
            'Неверный запрос: ${response.body}',
          );
        }

        // Серверная ошибка — повторяем
        if (attempt < _maxRetries - 1) {
          await Future.delayed(Duration(seconds: 1 << attempt));
        }
      } on SocketException {
        if (attempt < _maxRetries - 1) {
          await Future.delayed(Duration(seconds: 1 << attempt));
        }
      } on TimeoutException {
        if (attempt < _maxRetries - 1) {
          await Future.delayed(Duration(seconds: 1 << attempt));
        }
      } on TelegramAuthException {
        rethrow;
      }
    }

    return false;
  }

  /// Добавить сообщение в очередь для отправки позже (при оффлайне).
  static Future<void> queueMessage(String text) async {
    final prefs = await SharedPreferences.getInstance();
    final queue = prefs.getStringList(_pendingMessagesKey) ?? [];

    queue.add(text);

    // Ограничиваем размер очереди
    while (queue.length > _maxQueueSize) {
      queue.removeAt(0);
    }

    await prefs.setStringList(_pendingMessagesKey, queue);
  }

  /// Попытаться отправить все сообщения из очереди.
  static Future<void> flushQueue({
    required String botToken,
    required String chatId,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final queue = prefs.getStringList(_pendingMessagesKey) ?? [];

    if (queue.isEmpty) return;

    final remaining = <String>[];
    bool failed = false;

    for (final message in queue) {
      if (failed) {
        remaining.add(message);
        continue;
      }

      try {
        final success = await sendMessage(
          botToken: botToken,
          chatId: chatId,
          text: message,
        );
        if (!success) {
          remaining.add(message);
          failed = true; // Прекращаем попытки, сохраняем порядок
        }
      } on TelegramAuthException {
        // Неверные credentials — нет смысла пытаться дальше
        remaining.add(message);
        break;
      }
    }

    await prefs.setStringList(_pendingMessagesKey, remaining);
  }

  /// Количество сообщений в очереди.
  static Future<int> queueLength() async {
    final prefs = await SharedPreferences.getInstance();
    final queue = prefs.getStringList(_pendingMessagesKey) ?? [];
    return queue.length;
  }
}

class TelegramAuthException implements Exception {
  final String message;
  TelegramAuthException(this.message);

  @override
  String toString() => message;
}
