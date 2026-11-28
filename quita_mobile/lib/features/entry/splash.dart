import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../shared/widgets.dart';

/// Splash: marca Q e ondas sobre fundo escuro. Fica só enquanto o estado local carrega, sem atraso artificial.
class SplashPage extends StatelessWidget {
  const SplashPage({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: QColors.background,
        body: Stack(children: [
          const Positioned(left: -60, right: -60, top: 40, height: 220, child: Waves(opacity: .9, flip: true)),
          const Positioned(left: -60, right: -60, bottom: 40, height: 220, child: Waves(opacity: .9)),
          Center(
            child: Semantics(
              label: 'Quita, carregando',
              child: const Column(mainAxisSize: MainAxisSize.min, children: [
                QuitaMark(size: 132),
                SizedBox(height: 12),
                Text('Quita', style: TextStyle(fontFamily: 'PlusJakartaSans', fontSize: 44, fontWeight: FontWeight.w800, color: QColors.text)),
              ]),
            ),
          ),
        ]),
      );
}
