import 'package:flutter/material.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'services/power_monitor_task.dart';
import 'services/preferences_service.dart';

void main() {
  FlutterForegroundTask.initCommunicationPort();
  runApp(const PowerMonitorApp());
}

class PowerMonitorApp extends StatelessWidget {
  const PowerMonitorApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Power Monitor',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue),
        useMaterial3: true,
      ),
      home: const SettingsScreen(),
    );
  }
}

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _botTokenController = TextEditingController();
  final _chatIdController = TextEditingController();
  bool _serviceRunning = false;
  bool _isLoading = true;
  bool _obscureToken = true;
  final List<Map<String, dynamic>> _eventLog = [];

  @override
  void initState() {
    super.initState();
    _loadSettings();
    FlutterForegroundTask.addTaskDataCallback(_onReceiveTaskData);
  }

  @override
  void dispose() {
    FlutterForegroundTask.removeTaskDataCallback(_onReceiveTaskData);
    _botTokenController.dispose();
    _chatIdController.dispose();
    super.dispose();
  }

  void _onReceiveTaskData(Object data) {
    if (data is Map) {
      setState(() {
        _eventLog.insert(0, Map<String, dynamic>.from(data));
        if (_eventLog.length > 50) _eventLog.removeLast();
      });
    }
  }

  Future<void> _loadSettings() async {
    final token = await PreferencesService.getBotToken();
    final chatId = await PreferencesService.getChatId();
    final running = await FlutterForegroundTask.isRunningService;

    setState(() {
      _botTokenController.text = token;
      _chatIdController.text = chatId;
      _serviceRunning = running;
      _isLoading = false;
    });
  }

  Future<void> _saveSettings() async {
    final token = _botTokenController.text.trim();
    final chatId = _chatIdController.text.trim();

    if (token.isEmpty || chatId.isEmpty) {
      _showSnackBar('Заполните токен бота и Chat ID');
      return;
    }

    await PreferencesService.setBotToken(token);
    await PreferencesService.setChatId(chatId);

    _showSnackBar('Настройки сохранены');
  }

  Future<void> _toggleService(bool enable) async {
    if (enable) {
      final token = _botTokenController.text.trim();
      final chatId = _chatIdController.text.trim();
      if (token.isEmpty || chatId.isEmpty) {
        _showSnackBar('Сначала заполните и сохраните настройки Telegram');
        return;
      }
      await _startService();
    } else {
      await _stopService();
    }
  }

  Future<void> _startService() async {
    // Запрашиваем разрешение на уведомления (Android 13+)
    final notifPerm =
        await FlutterForegroundTask.checkNotificationPermission();
    if (notifPerm != NotificationPermission.granted) {
      await FlutterForegroundTask.requestNotificationPermission();
      final afterRequest =
          await FlutterForegroundTask.checkNotificationPermission();
      if (afterRequest != NotificationPermission.granted) {
        _showSnackBar('Необходимо разрешение на уведомления');
        return;
      }
    }

    // Запрашиваем отключение оптимизации батареи
    if (!await FlutterForegroundTask.isIgnoringBatteryOptimizations) {
      await FlutterForegroundTask.requestIgnoreBatteryOptimization();
    }

    FlutterForegroundTask.init(
      androidNotificationOptions: AndroidNotificationOptions(
        channelId: 'power_monitor_channel',
        channelName: 'Power Monitor',
        channelDescription: 'Мониторинг электроснабжения',
        channelImportance: NotificationChannelImportance.LOW,
        priority: NotificationPriority.LOW,
        onlyAlertOnce: true,
      ),
      iosNotificationOptions: const IOSNotificationOptions(
        showNotification: false,
        playSound: false,
      ),
      foregroundTaskOptions: ForegroundTaskOptions(
        eventAction: ForegroundTaskEventAction.repeat(300000), // 5 мин
        autoRunOnBoot: true,
        autoRunOnMyPackageReplaced: true,
        allowWakeLock: true,
        allowWifiLock: true,
      ),
    );

    final result = await FlutterForegroundTask.startService(
      serviceId: 100,
      notificationTitle: 'Power Monitor',
      notificationText: 'Мониторинг электроснабжения запущен',
      callback: startCallback,
    );

    if (result is ServiceRequestSuccess) {
      await PreferencesService.setServiceEnabled(true);
      setState(() => _serviceRunning = true);
      _showSnackBar('Мониторинг запущен');
    } else {
      _showSnackBar('Не удалось запустить сервис');
    }
  }

  Future<void> _stopService() async {
    await FlutterForegroundTask.stopService();
    await PreferencesService.setServiceEnabled(false);
    setState(() => _serviceRunning = false);
    _showSnackBar('Мониторинг остановлен');
  }

  void _sendTestMessage() {
    if (!_serviceRunning) {
      _showSnackBar('Сначала запустите мониторинг');
      return;
    }
    FlutterForegroundTask.sendDataToTask({'action': 'test'});
    _showSnackBar('Тестовое сообщение отправляется...');
  }

  void _showSnackBar(String text) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(text), duration: const Duration(seconds: 2)),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    return WithForegroundTask(
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Power Monitor'),
          backgroundColor: Theme.of(context).colorScheme.inversePrimary,
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Icon(
                Icons.circle,
                size: 12,
                color: _serviceRunning ? Colors.green : Colors.grey,
              ),
            ),
          ],
        ),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              _buildTelegramCard(),
              const SizedBox(height: 16),
              _buildServiceCard(),
              const SizedBox(height: 16),
              _buildEventLogCard(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTelegramCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Настройки Telegram',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _botTokenController,
              obscureText: _obscureToken,
              decoration: InputDecoration(
                labelText: 'Токен бота',
                hintText: '123456:ABC-DEF...',
                prefixIcon: const Icon(Icons.smart_toy),
                suffixIcon: IconButton(
                  icon: Icon(
                    _obscureToken ? Icons.visibility : Icons.visibility_off,
                  ),
                  onPressed: () =>
                      setState(() => _obscureToken = !_obscureToken),
                ),
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _chatIdController,
              decoration: const InputDecoration(
                labelText: 'Chat ID',
                hintText: '-1001234567890',
                prefixIcon: Icon(Icons.chat),
                border: OutlineInputBorder(),
              ),
              keyboardType: const TextInputType.numberWithOptions(
                signed: true,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _saveSettings,
                    icon: const Icon(Icons.save),
                    label: const Text('Сохранить'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _sendTestMessage,
                    icon: const Icon(Icons.send),
                    label: const Text('Тест'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Создайте бота через @BotFather.\n'
              'Узнайте Chat ID через @userinfobot.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.outline,
                  ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildServiceCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Мониторинг',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            SwitchListTile(
              title: const Text('Фоновый мониторинг'),
              subtitle: Text(
                _serviceRunning
                    ? 'Сервис запущен — отслеживаем зарядку'
                    : 'Сервис остановлен',
              ),
              value: _serviceRunning,
              onChanged: _toggleService,
              contentPadding: EdgeInsets.zero,
            ),
            if (!_serviceRunning)
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Theme.of(context)
                      .colorScheme
                      .errorContainer
                      .withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.info_outline,
                      color: Theme.of(context).colorScheme.error,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Включите мониторинг для отслеживания электроснабжения',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildEventLogCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Журнал событий',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                if (_eventLog.isNotEmpty)
                  TextButton(
                    onPressed: () => setState(() => _eventLog.clear()),
                    child: const Text('Очистить'),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            if (_eventLog.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Center(
                  child: Text(
                    'Нет событий',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: Theme.of(context).colorScheme.outline,
                        ),
                  ),
                ),
              )
            else
              ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: _eventLog.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (context, index) {
                  final event = _eventLog[index];
                  final eventType = event['event'] as String? ?? '';
                  final timestamp = event['timestamp'] as String? ?? '';
                  final sent = event['sent'] as bool? ?? false;

                  IconData icon;
                  Color iconColor;
                  String title;

                  switch (eventType) {
                    case 'charging':
                      icon = Icons.power;
                      iconColor = Colors.green;
                      title = 'Свет включён';
                    case 'discharging':
                      icon = Icons.power_off;
                      iconColor = Colors.red;
                      title = 'Свет отключён';
                    case 'test':
                      icon = Icons.check_circle;
                      iconColor = Colors.blue;
                      title = 'Тест отправлен';
                    case 'test_error':
                      icon = Icons.error;
                      iconColor = Colors.orange;
                      title = 'Ошибка теста';
                    default:
                      icon = Icons.info;
                      iconColor = Colors.grey;
                      title = eventType;
                  }

                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(icon, color: iconColor),
                    title: Text(title),
                    subtitle: Text(timestamp),
                    trailing: Icon(
                      sent ? Icons.check : Icons.schedule,
                      size: 16,
                      color: sent ? Colors.green : Colors.orange,
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}
