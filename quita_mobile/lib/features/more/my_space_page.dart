import 'package:material_ui/material_ui.dart';

import '../../app/app.dart';
import '../../app/shell.dart';
import '../../app/theme.dart';
import '../../shared/widgets.dart';
import '../entry/auth_page.dart';
import 'achievements_page.dart';
import 'alerts_page.dart';
import 'connections_page.dart';
import 'help_page.dart';

/// Meu espaço: perfil local (convidado), tema, modo discreto, conta, ajuda e exclusão de dados. Sem inventar nome ou e-mail.
class MySpacePage extends StatelessWidget {
  const MySpacePage({super.key});

  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    final shell = ShellScope.of(context);
    final q = context.q;
    final initials = st.name.trim().isEmpty ? 'Q' : st.name.trim().split(RegExp(r'\s+')).take(2).map((w) => w[0].toUpperCase()).join();
    return QPage(header: const SubHeader('Meu espaço'), children: [
      QuitaHeroCard(
        child: Row(children: [
          Container(
            width: 64,
            height: 64,
            alignment: Alignment.center,
            decoration: BoxDecoration(shape: BoxShape.circle, gradient: const LinearGradient(colors: [QColors.primary, QColors.primaryDark]), border: Border.all(color: QColors.accent.withValues(alpha: .6), width: 3)),
            child: Text(initials, style: const TextStyle(fontFamily: 'PlusJakartaSans', fontWeight: FontWeight.w800, fontSize: 22, color: QColors.background)),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(st.name.isEmpty ? 'Sem nome' : st.name, style: const TextStyle(fontFamily: 'PlusJakartaSans', fontSize: 20, fontWeight: FontWeight.w800, color: QColors.text)),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(color: QColors.accent.withValues(alpha: .16), borderRadius: BorderRadius.circular(24)),
                child: Text(st.demo ? 'Convidado · dados de exemplo' : 'Convidado · dados neste aparelho', style: const TextStyle(fontFamily: 'PlusJakartaSans', fontWeight: FontWeight.w700, fontSize: 12.5, color: QColors.accent)),
              ),
            ]),
          ),
        ]),
      ),
      QCard(
        padding: EdgeInsets.zero,
        child: Column(children: [
          ActionRow(icon: 'perfil', title: 'Meu perfil', subtitle: 'Como o app chama você', onTap: () => _editName(context)),
          ActionRow(
            icon: 'configuracoes',
            title: 'Aparência',
            subtitle: switch (st.themeMode) { ThemeMode.system => 'Automático, segue o sistema', ThemeMode.light => 'Claro', ThemeMode.dark => 'Escuro' },
            onTap: () => _theme(context),
          ),
          ActionRow(
            icon: st.privacy ? 'cadeado' : 'visibilidade',
            title: 'Modo discreto',
            subtitle: 'Oculta os valores em toda a interface',
            onTap: st.togglePrivacy,
            trailing: Switch(value: st.privacy, onChanged: (_) => st.togglePrivacy()),
          ),
          ActionRow(icon: 'notificacoes', title: 'Avisos', subtitle: 'Calculados neste aparelho', onTap: () => shell.push(const AlertsPage())),
          ActionRow(icon: 'conquista', title: 'Metas e conquistas', iconColor: QColors.gold, onTap: () => shell.push(const AchievementsPage())),
          if (st.account.signedIn)
            ActionRow(icon: 'cadeado', title: st.account.displayName, subtitle: 'Conta conectada · enviar, trazer ou sair', onTap: () => shell.push(const ConnectionsPage()))
          else
            ActionRow(
                icon: 'cadeado',
                title: 'Entrar ou criar conta',
                subtitle: st.account.available ? 'Guarde uma cópia e use na versão web' : 'Login ainda não configurado no app',
                onTap: () => Navigator.of(context, rootNavigator: true).push(MaterialPageRoute(builder: (_) => const AuthPage()))),
          ActionRow(icon: 'escudo', title: 'Ajuda e privacidade', onTap: () => shell.push(const HelpPage())),
          ActionRow(icon: 'exportar', title: 'Copiar e restaurar dados', subtitle: 'Em Contas e conexões', onTap: () => shell.push(const ConnectionsPage())),
        ]),
      ),
      const SectionTitle('Recomeçar'),
      if (!st.demo)
        SecondaryButton('Explorar com exemplos', icon: 'ia', onPressed: () async {
          final ok = await confirmSheet(context, title: 'Trocar pelos exemplos?', text: 'Seus dados atuais deste aparelho serão substituídos por dados fictícios. Isto não pode ser desfeito.', confirm: 'Usar exemplos', danger: true);
          if (ok) await st.startDemo();
        }),
      OutlinedButton(
        style: OutlinedButton.styleFrom(foregroundColor: q.dangerInk, side: BorderSide(color: q.dangerInk.withValues(alpha: .5))),
        onPressed: () async {
          final ok = await confirmSheet(context, title: 'Apagar todos os dados?', text: 'Dívidas, orçamento, histórico e preferências deste aparelho serão apagados. Isto não pode ser desfeito.', confirm: 'Apagar tudo', danger: true);
          if (ok) await st.eraseAll();
        },
        child: const Text('Apagar meus dados deste aparelho'),
      ),
      Text('Quita 1.0.0 · app nativo (Flutter) · dados guardados só neste aparelho.', style: context.t.bodySmall, textAlign: TextAlign.center),
    ]);
  }

  Future<void> _editName(BuildContext context) async {
    final st = AppScope.read(context);
    final c = TextEditingController(text: st.name);
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.of(ctx).viewInsets.bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Meu perfil', style: ctx.t.titleLarge),
          const SizedBox(height: 12),
          TextField(controller: c, maxLength: 60, autofocus: true, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Como podemos chamar você?')),
          PrimaryButton('Salvar', onPressed: () => Navigator.pop(ctx, true)),
        ]),
      ),
    );
    if (ok == true) await st.setName(c.text);
  }

  Future<void> _theme(BuildContext context) async {
    final st = AppScope.read(context);
    final m = await showModalBottomSheet<ThemeMode>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          for (final (mode, label) in [(ThemeMode.system, 'Automático (segue o sistema)'), (ThemeMode.light, 'Claro'), (ThemeMode.dark, 'Escuro')])
            ListTile(
              minTileHeight: 56,
              title: Text(label),
              trailing: st.themeMode == mode ? QIcon('check', color: ctx.q.accentInk) : null,
              onTap: () => Navigator.pop(ctx, mode),
            ),
        ]),
      ),
    );
    if (m != null) await st.setTheme(m);
  }
}
