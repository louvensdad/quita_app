import 'package:material_ui/material_ui.dart';

import '../../app/app.dart';
import '../../app/theme.dart';
import '../../shared/widgets.dart';
import '../account/account_actions.dart';

/// Entrar / criar conta. O login usa OIDC com PKCE no navegador do sistema (o app nunca pede a senha).
/// Sem provedor configurado no build, a tela explica e oferece o modo convidado.
class AuthPage extends StatefulWidget {
  const AuthPage({super.key});
  @override
  State<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends State<AuthPage> {
  bool _signup = false;
  final _email = TextEditingController();

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final q = context.q;
    final acc = AppScope.of(context).account;
    final available = acc.available;
    return Scaffold(
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(20), children: [
          Row(children: [
            IconButton(tooltip: 'Voltar', onPressed: () => Navigator.pop(context), icon: const QIcon('voltar'), constraints: const BoxConstraints(minWidth: 48, minHeight: 48)),
            const Spacer(),
            const QuitaMark(size: 36),
            const SizedBox(width: 8),
            Text('Quita', style: context.t.titleLarge),
            const Spacer(),
            const SizedBox(width: 48),
          ]),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(color: q.surface, borderRadius: BorderRadius.circular(20), border: Border.all(color: q.stroke)),
            child: Row(children: [
              for (final (v, label) in [(false, 'Entrar'), (true, 'Criar conta')])
                Expanded(
                  child: Semantics(
                    selected: _signup == v,
                    button: true,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(15),
                      onTap: () => setState(() => _signup = v),
                      child: AnimatedContainer(
                        duration: QMotion.fast,
                        height: 48,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(color: _signup == v ? q.ctaBg : Colors.transparent, borderRadius: BorderRadius.circular(15)),
                        child: Text(label, style: TextStyle(fontFamily: 'PlusJakartaSans', fontWeight: FontWeight.w700, fontSize: 15, color: _signup == v ? q.ctaInk : q.text)),
                      ),
                    ),
                  ),
                ),
            ]),
          ),
          const SizedBox(height: 16),
          if (!available) DecoratedBox(
            decoration: BoxDecoration(color: q.warnBg, borderRadius: BorderRadius.circular(16), border: Border.all(color: q.warnInk.withValues(alpha: .4))),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                QIcon('cadeado', size: 22, color: q.warnInk),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Login ainda não configurado no app', style: TextStyle(fontFamily: 'PlusJakartaSans', fontWeight: FontWeight.w800, color: q.warnInk)),
                    const SizedBox(height: 4),
                    Text(
                      _signup
                          ? 'Criar conta depende de um provedor de login (OIDC) configurado para o app. Enquanto isso, use o Quita sem conta: os dados ficam só neste aparelho.'
                          : 'Entrar depende de um provedor de login (OIDC) configurado para o app. Enquanto isso, use o Quita sem conta: os dados ficam só neste aparelho.',
                      style: TextStyle(fontFamily: 'PlusJakartaSans', color: q.warnInk),
                    ),
                  ]),
                ),
              ]),
            ),
          ),
          if (available)
            Text(_signup ? 'Crie a conta na página segura do provedor. Depois, seus dados podem ficar guardados nela.' : 'Entre na página segura do provedor. Se a conta já tiver dados, eles vêm para este aparelho.', style: context.t.bodyMedium),
          const SizedBox(height: 16),
          TextField(controller: _email, enabled: available, keyboardType: TextInputType.emailAddress, autofillHints: const [AutofillHints.email], decoration: InputDecoration(labelText: available ? 'E-mail (opcional)' : 'E-mail', prefixIcon: Padding(padding: const EdgeInsets.all(12), child: QIcon('perfil', size: 20, color: q.muted)))),
          const SizedBox(height: 10),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            QIcon('cadeado', size: 18, color: q.accentInk),
            const SizedBox(width: 8),
            Expanded(child: Text(available ? 'A senha, o cadastro e a recuperação de senha são feitos na página segura do provedor, aberta no navegador do sistema. O app nunca pede a sua senha.' : 'Quando o login estiver ativo, a senha, o cadastro e a recuperação de senha serão feitos na página segura do provedor, aberta no navegador do sistema. O app nunca pede a sua senha.', style: context.t.bodySmall)),
          ]),
          const SizedBox(height: 16),
          ListenableBuilder(
            listenable: acc,
            builder: (context, _) => PrimaryButton(_signup ? 'Continuar para criar conta' : 'Continuar para entrar',
                busy: acc.busy, onPressed: available ? () => signInFlow(context, signup: _signup, email: _email.text, closePage: true) : null),
          ),
          const SizedBox(height: 16),
          Row(children: [Expanded(child: Divider(color: q.stroke)), Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: Text('ou', style: context.t.bodySmall)), Expanded(child: Divider(color: q.stroke))]),
          const SizedBox(height: 16),
          SecondaryButton('Continuar sem conta', onPressed: () => Navigator.pop(context)),
          const SizedBox(height: 20),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            QIcon('escudo', size: 18, color: q.accentInk),
            const SizedBox(width: 8),
            Expanded(child: Text('Login com Google ou Apple só aparece quando estiver configurado no provedor e aprovado pelas lojas.', style: context.t.bodySmall)),
          ]),
        ]),
      ),
    );
  }
}
