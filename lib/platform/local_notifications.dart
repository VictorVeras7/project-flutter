import 'package:flutter_local_notifications/flutter_local_notifications.dart';

// Notificação do sistema para as etapas do pedido. Os testes usam uma falsa.
abstract interface class LocalNotifications {
  Future<void> requestPermission();

  // Mesmo id substitui a notificação anterior (uma por pedido).
  Future<void> show(int id, String title, String body);
}

// Ponto de plataforma: o plugin flutter_local_notifications
// (Android: canal e POST_NOTIFICATIONS; iOS: UNUserNotificationCenter).
class DeviceNotifications implements LocalNotifications {
  final _plugin = FlutterLocalNotificationsPlugin();
  Future<void>? _ready;

  static const _channel = AndroidNotificationDetails(
    'orders',
    'Pedidos',
    channelDescription: 'Andamento dos seus pedidos',
    importance: Importance.high,
    priority: Priority.high,
    icon: 'ic_notification',
  );

  // Tocar na notificação abre o app (comportamento padrão do plugin).
  Future<void> _init() => _ready ??= _plugin.initialize(
    settings: const InitializationSettings(
      android: AndroidInitializationSettings('ic_notification'),
      // A permissão do iOS é pedida em requestPermission, não na abertura.
      iOS: DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      ),
    ),
  );

  @override
  Future<void> requestPermission() async {
    await _init();
    await _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.requestNotificationsPermission();
    await _plugin
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >()
        ?.requestPermissions(alert: true, sound: true);
  }

  @override
  Future<void> show(int id, String title, String body) async {
    await _init();
    await _plugin.show(
      id: id,
      title: title,
      body: body,
      notificationDetails: const NotificationDetails(
        android: _channel,
        // Banner também com o app aberto.
        iOS: DarwinNotificationDetails(
          presentAlert: true,
          presentBanner: true,
          presentList: true,
          presentSound: true,
        ),
      ),
    );
  }
}
