import 'dart:async';
import 'dart:convert';
import 'dart:ui' show Color;

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:share_plus/share_plus.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../domain/reminders.dart';

/// Agendamento de lembretes e compartilhamento de arquivo. Interface separada para os testes.
abstract class DeviceServices {
  /// Pede permissão para notificar. true se concedida.
  Future<bool> requestPermission();
  /// Substitui todos os lembretes agendados por [specs].
  Future<void> replaceAll(List<ReminderSpec> specs);
  /// Toques em notificações (payload `debt:<id>`).
  Stream<String> get taps;
  /// Payload da notificação que abriu o app, se houver.
  Future<String?> launchPayload();
  /// Abre a folha de compartilhamento do sistema com um arquivo de texto.
  Future<void> shareFile(String name, String mime, String content, {String? subject});
}

/// Para testes e para quando o plugin não está disponível: só registra o que seria feito.
class MemoryDeviceServices implements DeviceServices {
  bool permission = true;
  List<ReminderSpec> scheduled = [];
  final shared = <(String, String)>[];
  final _taps = StreamController<String>.broadcast();
  @override
  Future<bool> requestPermission() async => permission;
  @override
  Future<void> replaceAll(List<ReminderSpec> specs) async => scheduled = [...specs];
  @override
  Stream<String> get taps => _taps.stream;
  void tap(String payload) => _taps.add(payload);
  @override
  Future<String?> launchPayload() async => null;
  @override
  Future<void> shareFile(String name, String mime, String content, {String? subject}) async => shared.add((name, content));
}

/// Notificações locais (flutter_local_notifications) com fuso do aparelho, e compartilhamento (share_plus).
class LocalDeviceServices implements DeviceServices {
  final _plugin = FlutterLocalNotificationsPlugin();
  final _taps = StreamController<String>.broadcast();
  Future<void>? _ready;

  Future<void> _init() => _ready ??= () async {
        tzdata.initializeTimeZones();
        try {
          tz.setLocalLocation(tz.getLocation((await FlutterTimezone.getLocalTimezone()).identifier));
        } catch (_) {
          tz.setLocalLocation(tz.getLocation('America/Sao_Paulo'));
        }
        await _plugin.initialize(
          settings: const InitializationSettings(
            android: AndroidInitializationSettings('ic_stat_quita'),
            iOS: DarwinInitializationSettings(requestAlertPermission: false, requestBadgePermission: false, requestSoundPermission: false),
          ),
          onDidReceiveNotificationResponse: (r) {
            if (r.payload != null) _taps.add(r.payload!);
          },
        );
      }();

  @override
  Future<bool> requestPermission() async {
    await _init();
    if (defaultTargetPlatform == TargetPlatform.android) {
      return await _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()?.requestNotificationsPermission() ?? false;
    }
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      return await _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>()?.requestPermissions(alert: true, sound: true) ?? false;
    }
    return false;
  }

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails('vencimentos', 'Vencimentos', channelDescription: 'Lembretes das parcelas das suas dívidas', importance: Importance.high, priority: Priority.high, color: Color(0xFF00C875)),
    iOS: DarwinNotificationDetails(),
  );

  @override
  Future<void> replaceAll(List<ReminderSpec> specs) async {
    await _init();
    await _plugin.cancelAll();
    final now = tz.TZDateTime.now(tz.local);
    for (final s in specs) {
      final when = tz.TZDateTime(tz.local, s.when.year, s.when.month, s.when.day, s.when.hour, s.when.minute);
      if (!when.isAfter(now)) continue; // o plugin recusa horário passado
      try {
        // Inexato: dispensa a permissão de alarme exato; o aviso pode atrasar alguns minutos.
        await _plugin.zonedSchedule(id: s.id, scheduledDate: when, notificationDetails: _details, androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle, title: s.title, body: s.body, payload: s.payload);
      } catch (_) {
        // Um agendamento recusado não impede os outros.
      }
    }
  }

  @override
  Stream<String> get taps => _taps.stream;

  @override
  Future<String?> launchPayload() async {
    await _init();
    final d = await _plugin.getNotificationAppLaunchDetails();
    return d?.didNotificationLaunchApp == true ? d!.notificationResponse?.payload : null;
  }

  @override
  Future<void> shareFile(String name, String mime, String content, {String? subject}) async {
    final bytes = Uint8List.fromList(utf8.encode(content));
    await SharePlus.instance.share(ShareParams(files: [XFile.fromData(bytes, mimeType: mime, name: name)], fileNameOverrides: [name], subject: subject));
  }
}
