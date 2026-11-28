import 'package:material_ui/material_ui.dart';

import '../../app/app.dart';
import '../../app/theme.dart';
import '../../core/money.dart';
import '../../domain/model.dart';
import '../../shared/widgets.dart';
import 'auth_page.dart';

/// Fluxo fora da casca principal: apresentação → escolha → (dados próprios) → app. Login em rota empilhada.
class OnboardingFlow extends StatelessWidget {
  const OnboardingFlow({super.key});
  @override
  Widget build(BuildContext context) => Navigator(onGenerateRoute: (_) => MaterialPageRoute(builder: (_) => const OnboardingPage()));
}

class OnboardingPage extends StatefulWidget {
  const OnboardingPage({super.key});
  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage> {
  final _pc = PageController();
  int _i = 0;
  static const _steps = [
    ('dividas', 'Organize', 'Junte suas dívidas em um só lugar, com saldo, parcela e vencimento de cada uma.'),
    ('plano', 'Planeje', 'Proteja o essencial e veja um plano possível: bola de neve ou avalanche, com os mesmos números.'),
    ('conquista', 'Conquiste', 'Registre cada pagamento e acompanhe o caminho até a sua liberdade financeira.'),
  ];

  void _next() {
    if (_i < _steps.length - 1) {
      _pc.nextPage(duration: MediaQuery.of(context).disableAnimations ? const Duration(milliseconds: 1) : QMotion.normal, curve: Curves.easeOut);
    } else {
      _start();
    }
  }

  void _start() => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const StartChoicePage()));

  @override
  void dispose() {
    _pc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final q = context.q;
    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          Align(alignment: Alignment.centerRight, child: Padding(padding: const EdgeInsets.only(right: 8), child: TextButton(onPressed: _start, child: const Text('Pular')))),
          const QuitaMark(size: 88),
          const SizedBox(height: 6),
          Semantics(header: true, child: Text('Quita', style: context.t.headlineMedium?.copyWith(fontSize: 38))),
          Text('Sua liberdade começa aqui', style: context.t.titleMedium?.copyWith(fontWeight: FontWeight.w500, color: q.text.withValues(alpha: .85))),
          const SizedBox(height: 8),
          const Expanded(flex: 4, child: _JourneyArt()),
          Expanded(
            flex: 4,
            child: PageView.builder(
              controller: _pc,
              itemCount: _steps.length,
              onPageChanged: (i) => setState(() => _i = i),
              itemBuilder: (_, i) {
                final (icon, title, text) = _steps[i];
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 28),
                  child: Column(children: [
                    IconTile(icon, size: 52),
                    const SizedBox(height: 10),
                    Text(title, style: context.t.headlineMedium?.copyWith(fontSize: 26)),
                    const SizedBox(height: 6),
                    Text(text, textAlign: TextAlign.center, style: context.t.bodyLarge?.copyWith(color: q.text.withValues(alpha: .85))),
                  ]),
                );
              },
            ),
          ),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (var i = 0; i < _steps.length; i++)
              Semantics(
                button: true,
                selected: i == _i,
                label: 'Passo ${i + 1} de ${_steps.length}: ${_steps[i].$2}',
                excludeSemantics: true,
                child: InkWell(
                  onTap: () => _pc.animateToPage(i, duration: QMotion.normal, curve: Curves.easeOut),
                  child: SizedBox(
                    width: 40,
                    height: 40,
                    child: Center(child: AnimatedContainer(duration: QMotion.normal, width: i == _i ? 24 : 8, height: 8, decoration: BoxDecoration(color: i == _i ? QColors.primary : q.stroke, borderRadius: BorderRadius.circular(8)))),
                  ),
                ),
              ),
          ]),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
            child: Column(children: [
              PrimaryButton(_i < _steps.length - 1 ? 'Continuar' : 'Começar agora', onPressed: _next),
              const SizedBox(height: 10),
              SecondaryButton('Já tenho uma conta', onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AuthPage()))),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// Ilustração original da jornada: sol, cidade e caminho verde. Fica só na apresentação, nunca atrás de texto.
class _JourneyArt extends StatelessWidget {
  const _JourneyArt();
  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return ExcludeSemantics(child: CustomPaint(painter: _ArtPainter(dark), size: Size.infinite));
  }
}

class _ArtPainter extends CustomPainter {
  _ArtPainter(this.dark);
  final bool dark;
  @override
  void paint(Canvas c, Size s) {
    final w = s.width, h = s.height;
    final sun = Offset(w * .68, h * .48);
    c.drawCircle(sun, h * .42, Paint()..shader = RadialGradient(colors: [const Color(0xFFFFE27A), QColors.gold.withValues(alpha: .6), QColors.gold.withValues(alpha: 0)], stops: const [0, .35, 1]).createShader(Rect.fromCircle(center: sun, radius: h * .42)));
    final city = Paint()..color = dark ? const Color(0xFF164A36) : const Color(0xFFB5D3C2);
    final base = h * .78;
    for (final (x, bw, bh) in [(.52, .05, .22), (.58, .06, .32), (.65, .05, .42), (.71, .06, .28), (.78, .05, .2), (.84, .06, .34), (.9, .05, .24)]) {
      c.drawRect(Rect.fromLTWH(w * x, base - h * bh, w * bw, h * bh), city);
    }
    final ground = Path()
      ..moveTo(0, h)
      ..cubicTo(w * .3, h * .82, w * .5, h * .8, w * .7, h * .78)
      ..cubicTo(w * .85, h * .76, w * .95, h * .77, w, h * .78)
      ..lineTo(w, h)
      ..close();
    c.drawPath(ground, Paint()..color = dark ? const Color(0xFF0B2E21) : const Color(0xFFD3E7DA));
    final road = Path()
      ..moveTo(-10, h * .98)
      ..cubicTo(w * .35, h * .82, w * .55, h * .86, w * .68, h * .78)
      ..cubicTo(w * .8, h * .7, w * .9, h * .7, w + 10, h * .69);
    c.drawPath(road, Paint()..style = PaintingStyle.stroke..strokeWidth = 5..strokeCap = StrokeCap.round..shader = const LinearGradient(colors: [Color(0x1A00C875), QColors.primary, QColors.accent]).createShader(Rect.fromLTWH(0, 0, w, h)));
    final person = Paint()..color = const Color(0xFF03110D);
    final px = sun.dx, py = h * .74;
    c.drawCircle(Offset(px, py - h * .2), h * .035, person);
    c.drawPath(Path()..moveTo(px - h * .045, py - h * .15)..lineTo(px + h * .045, py - h * .15)..lineTo(px + h * .055, py - h * .03)..lineTo(px + h * .03, py - h * .03)..lineTo(px + h * .025, py + h * .04)..lineTo(px - h * .025, py + h * .04)..lineTo(px - h * .03, py - h * .03)..lineTo(px - h * .055, py - h * .03)..close(), person);
  }

  @override
  bool shouldRepaint(_ArtPainter o) => o.dark != dark;
}

/// Escolha: exemplos claramente identificados ou dados próprios (começa sem dívidas). Explica o armazenamento.
class StartChoicePage extends StatelessWidget {
  const StartChoicePage({super.key});
  @override
  Widget build(BuildContext context) {
    final st = AppScope.read(context);
    return Scaffold(
      appBar: AppBar(backgroundColor: Colors.transparent, leading: IconButton(tooltip: 'Voltar', onPressed: () => Navigator.pop(context), icon: const QIcon('voltar'))),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(20), children: [
          Semantics(header: true, child: Text('Como você quer começar?', style: context.t.headlineMedium)),
          const SizedBox(height: 8),
          Text('Com seus próprios números ou explorando com exemplos fictícios, que ficam separados dos seus dados.', style: context.t.bodyLarge?.copyWith(color: context.q.muted)),
          const SizedBox(height: 20),
          QCard(
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SetupPage())),
            child: const _Choice(icon: 'editar', title: 'Usar meus números', text: 'Leva uns 3 minutos. Você informa renda, essenciais e reserva, e depois cadastra as dívidas.'),
          ),
          const SizedBox(height: 12),
          QCard(onTap: st.startDemo, child: const _Choice(icon: 'ia', title: 'Explorar com exemplos', text: 'Veja como funciona com dados fictícios, marcados como exemplo. Dá para apagar depois.')),
          const SizedBox(height: 20),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            QIcon('escudo', size: 20, color: context.q.accentInk),
            const SizedBox(width: 10),
            Expanded(child: Text('Sem conta, tudo fica guardado só neste aparelho. Nada é enviado a servidores. Você pode apagar tudo em Meu espaço.', style: context.t.bodyMedium)),
          ]),
        ]),
      ),
    );
  }
}

class _Choice extends StatelessWidget {
  const _Choice({required this.icon, required this.title, required this.text});
  final String icon, title, text;
  @override
  Widget build(BuildContext context) => Row(children: [
        IconTile(icon, size: 48),
        const SizedBox(width: 14),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: context.t.titleMedium), const SizedBox(height: 4), Text(text, style: context.t.bodyMedium)])),
        QIcon('avancar', size: 20, color: context.q.muted),
      ]);
}

/// Dados próprios: nome opcional, renda, essenciais, reserva e plano. Mostra o disponível ao vivo.
class SetupPage extends StatefulWidget {
  const SetupPage({super.key});
  @override
  State<SetupPage> createState() => _SetupPageState();
}

class _SetupPageState extends State<SetupPage> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController(), _income = TextEditingController(), _exp = TextEditingController(), _res = TextEditingController(text: '0'), _day = TextEditingController();

  int _c(TextEditingController t) => parseCents(t.text) ?? 0;

  @override
  Widget build(BuildContext context) {
    final b = Budget(income: _c(_income), expenses: _c(_exp), reserve: _c(_res));
    return Scaffold(
      appBar: AppBar(backgroundColor: Colors.transparent, leading: IconButton(tooltip: 'Voltar', onPressed: () => Navigator.pop(context), icon: const QIcon('voltar'))),
      body: SafeArea(
        child: Form(
          key: _form,
          onChanged: () => setState(() {}),
          child: ListView(padding: const EdgeInsets.all(20), children: [
            Semantics(header: true, child: Text('Primeiro, o seu mês', style: context.t.headlineMedium)),
            const SizedBox(height: 8),
            Text('O essencial e a reserva vêm antes das dívidas. Se a renda varia, use um valor que você consegue cumprir.', style: context.t.bodyMedium),
            const SizedBox(height: 20),
            TextFormField(controller: _name, maxLength: 60, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Como podemos chamar você? (opcional)')),
            const SizedBox(height: 8),
            FormMoneyField(controller: _income, label: 'Renda mensal líquida', allowZero: false),
            const SizedBox(height: 14),
            TextFormField(
              controller: _day,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Dia em que você recebe (opcional)', helperText: 'Usado no calendário.'),
              validator: (v) {
                if ((v ?? '').trim().isEmpty) return null;
                final d = int.tryParse(v!.trim());
                return d == null || d < 1 || d > 31 ? 'Use um dia de 1 a 31.' : null;
              },
            ),
            const SizedBox(height: 14),
            FormMoneyField(controller: _exp, label: 'Despesas essenciais', helper: 'Moradia, comida, transporte, contas básicas. Sem as parcelas das dívidas.'),
            const SizedBox(height: 14),
            FormMoneyField(controller: _res, label: 'Reserva mensal', helper: 'Pode ser zero. Não é usada para pagar dívidas.'),
            const SizedBox(height: 16),
            QuitaHeroCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Disponível para dívidas', style: TextStyle(fontWeight: FontWeight.w600)),
                Text(brl(b.available), style: context.t.displaySmall?.copyWith(color: QColors.text, fontSize: 28)),
                if (b.income > 0 && b.expenses + b.reserve > b.income) const Text('Essencial e reserva passam da renda. Revise antes de continuar.', style: TextStyle(color: Color(0xFFFF8E8A))),
              ]),
            ),
            const SizedBox(height: 20),
            PrimaryButton('Continuar', onPressed: () async {
              if (!_form.currentState!.validate()) return;
              final st = AppScope.read(context);
              await st.startOwn(name: _name.text, budget: Budget(income: _c(_income), expenses: _c(_exp), reserve: _c(_res), plan: b.available, incomeDay: int.tryParse(_day.text.trim())));
            }),
            const SizedBox(height: 8),
            Text('O valor mensal do plano começa igual ao disponível. Você ajusta em Orçamento.', style: context.t.bodySmall),
          ]),
        ),
      ),
    );
  }
}
