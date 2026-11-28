import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

import 'app/app.dart';
import 'data/account.dart';
import 'data/app_state.dart';
import 'data/reminders_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('pt_BR');
  final state = AppState(device: LocalDeviceServices(), account: AccountService(config: AuthConfig.fromEnvironment()));
  runApp(QuitaApp(state: state));
  // Carrega o estado local depois do primeiro quadro: a splash aparece só enquanto isso acontece.
  await state.load();
  await state.account.load();
}
