import 'package:material_ui/material_ui.dart';

import '../../app/app.dart';
import '../../app/theme.dart';
import '../../data/account.dart';
import '../../data/app_state.dart';
import '../../data/sync_mapping.dart';
import '../../shared/widgets.dart';
import '../entry/onboarding_page.dart';

String _err(Object e) => e is ApiException ? e.message : e is FormatException ? e.message : 'Algo deu errado. Seus dados continuam neste aparelho.';

/// Entrar ou criar conta no navegador do sistema. No primeiro acesso, traz os dados da conta, se houver.
/// [closePage]: fecha a tela de login ao terminar (vale para a AuthPage; em Conexões a tela fica e mostra a conta).
Future<void> signInFlow(BuildContext context, {bool signup = false, String? email, bool closePage = false}) async {
  final st = AppScope.read(context);
  final acc = st.account;
  try {
    await acc.signIn(signup: signup, loginHint: email == null || email.trim().isEmpty ? null : email.trim());
  } on AuthCancelled {
    return;
  } catch (e) {
    if (context.mounted) toast(context, _err(e));
    return;
  }
  if (!context.mounted) return;
  if (st.onboarded) {
    toast(context, 'Conta conectada: ${acc.displayName}.');
    if (closePage) Navigator.of(context).maybePop();
    return;
  }
  // Primeiro acesso: se a conta já tem dados, eles viram os dados deste aparelho.
  try {
    final export = await acc.download();
    final preview = st.previewImport(exportToLocalJson(export, st))!;
    final hasData = preview.debts > 0 || preview.goals > 0 || (export['budget'] != null);
    if (!context.mounted) return;
    if (hasData) {
      await st.applyImport(preview);
      return; // a raiz troca para as abas
    }
    toast(context, 'Conta conectada. Ela ainda não tem dados: comece com os seus números.');
    Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const StartChoicePage()));
  } catch (e) {
    if (context.mounted) toast(context, 'Conta conectada, mas não deu para trazer os dados: ${_err(e)}');
  }
}

/// Trazer da conta: mostra o que vem e só substitui depois de confirmar.
Future<void> pullFlow(BuildContext context) async {
  final st = AppScope.read(context);
  final ImportPreview p;
  try {
    p = st.previewImport(exportToLocalJson(await st.account.download(), st))!;
  } catch (e) {
    if (context.mounted) toast(context, _err(e));
    return;
  }
  if (!context.mounted) return;
  final ok = await confirmSheet(
    context,
    title: 'Trazer os dados da conta?',
    text: 'A conta tem ${p.debts} ${p.debts == 1 ? 'dívida' : 'dívidas'}, ${p.movements} ${p.movements == 1 ? 'registro' : 'registros'} de pagamento e correção e ${p.goals} ${p.goals == 1 ? 'caixinha' : 'caixinhas'}. '
        'Os dados deste aparelho serão substituídos por eles. Se há algo aqui que ainda não foi enviado, envie antes.',
    confirm: 'Substituir pelos dados da conta',
    danger: true,
  );
  if (!ok || !context.mounted) return;
  await st.applyImport(p);
  if (context.mounted) toast(context, 'Dados da conta trazidos para este aparelho.');
}

/// Enviar para a conta: pede autorização (consentimento DATA_SYNC), mostra a prévia e envia. Repetir não duplica.
Future<void> pushFlow(BuildContext context) async {
  final st = AppScope.read(context);
  final acc = st.account;
  try {
    final consent = await acc.syncConsent();
    if (consent == null || !consent.current) {
      if (!context.mounted) return;
      final ok = await confirmSheet(
        context,
        title: consent == null ? 'Autorizar o envio dos dados?' : 'Os termos de envio mudaram',
        text: 'Para guardar seus dados na conta, o Quita envia ao servidor: orçamento, dívidas (nome, saldo, taxa, parcela, vencimento), pagamentos registrados e caixinhas com seus registros. '
            'Serve só para você acessar os dados em outros aparelhos e na versão web. Você pode revogar a autorização quando quiser, aqui mesmo. Termos de $dataSyncTerms.',
        confirm: 'Autorizar envio',
      );
      if (!ok) return;
      await acc.grantSync();
    }
    final payload = buildImportPayload(st);
    final r = await acc.previewUpload(payload);
    if (!context.mounted) return;
    final nothing = r.n('debtsCreated') + r.n('paymentsCreated') + r.n('goalsCreated') + r.n('movesCreated') == 0 && r.budget != 'criado';
    if (nothing) {
      toast(context, 'A conta já tem tudo o que está neste aparelho.');
      return;
    }
    final ok = await confirmSheet(
      context,
      title: 'Enviar para a conta?',
      text: [
        'Novos na conta: ${r.n('debtsCreated')} ${r.n('debtsCreated') == 1 ? 'dívida' : 'dívidas'}, ${r.n('paymentsCreated')} ${r.n('paymentsCreated') == 1 ? 'pagamento' : 'pagamentos'}, ${r.n('goalsCreated')} ${r.n('goalsCreated') == 1 ? 'caixinha' : 'caixinhas'} e ${r.n('movesCreated')} ${r.n('movesCreated') == 1 ? 'registro' : 'registros'} de caixinha.',
        if (r.n('debtsExisting') > 0) '${r.n('debtsExisting')} ${r.n('debtsExisting') == 1 ? 'dívida já está' : 'dívidas já estão'} na conta e não ${r.n('debtsExisting') == 1 ? 'muda' : 'mudam'}: o envio não atualiza saldo de dívida que já existe lá.',
        'Orçamento: ${r.budget}.',
        'Nada é apagado na conta e nada sai deste aparelho.',
      ].join('\n\n'),
      confirm: 'Enviar',
    );
    if (!ok) return;
    final done = await acc.upload(payload);
    if (context.mounted) toast(context, 'Enviado: ${done.n('debtsCreated')} ${done.n('debtsCreated') == 1 ? 'dívida' : 'dívidas'} e ${done.n('paymentsCreated')} ${done.n('paymentsCreated') == 1 ? 'pagamento' : 'pagamentos'} novos na conta.');
  } catch (e) {
    if (context.mounted) toast(context, _err(e));
  }
}

/// Revogar a autorização de envio. Os dados que já estão na conta continuam lá (apagar é na versão web, em Meu espaço).
Future<void> revokeFlow(BuildContext context) async {
  final acc = AppScope.read(context).account;
  try {
    final c = await acc.syncConsent();
    if (!context.mounted) return;
    if (c == null) {
      toast(context, 'Não há autorização de envio ativa.');
      return;
    }
    final ok = await confirmSheet(context,
        title: 'Revogar a autorização de envio?', text: 'Novos envios deste aparelho deixam de ser aceitos. Os dados que já estão na conta continuam lá.', confirm: 'Revogar', danger: true);
    if (!ok) return;
    await acc.revoke(c);
    if (context.mounted) toast(context, 'Autorização revogada.');
  } catch (e) {
    if (context.mounted) toast(context, _err(e));
  }
}

/// Cartão da conta em Conexões e Meu espaço: estado honesto e ações.
class AccountCard extends StatelessWidget {
  const AccountCard({super.key});
  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    final acc = st.account;
    return ListenableBuilder(
      listenable: acc,
      builder: (context, _) {
        if (!acc.available) {
          return const QuitaHeroCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                IconTile('perfil', color: QColors.accent),
                SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Modo convidado', style: TextStyle(fontFamily: 'PlusJakartaSans', fontWeight: FontWeight.w700, fontSize: 18, color: QColors.text)),
                    Text('Seus dados ficam só neste aparelho.', style: TextStyle(color: QColors.textMuted)),
                  ]),
                ),
              ]),
              SizedBox(height: 12),
              Text('Entrar com uma conta não está disponível nesta versão do app: o provedor de login não foi configurado no build.', style: TextStyle(color: QColors.text)),
            ]),
          );
        }
        if (!acc.signedIn) {
          return QuitaHeroCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Row(children: [
                IconTile('perfil', color: QColors.accent),
                SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Sem conta conectada', style: TextStyle(fontFamily: 'PlusJakartaSans', fontWeight: FontWeight.w700, fontSize: 18, color: QColors.text)),
                    Text('Seus dados ficam só neste aparelho.', style: TextStyle(color: QColors.textMuted)),
                  ]),
                ),
              ]),
              const SizedBox(height: 12),
              const Text('Entre para guardar uma cópia na conta e usar os mesmos dados na versão web. A senha é digitada na página do provedor, nunca no app.', style: TextStyle(color: QColors.text)),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: QColors.accent, foregroundColor: QColors.background),
                  onPressed: acc.busy ? null : () => signInFlow(context),
                  child: Text(acc.busy ? 'Abrindo o navegador…' : 'Entrar na conta'),
                ),
              ),
            ]),
          );
        }
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          QuitaHeroCard(
            child: Row(children: [
              const IconTile('perfil', color: QColors.accent),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(acc.displayName, style: const TextStyle(fontFamily: 'PlusJakartaSans', fontWeight: FontWeight.w700, fontSize: 18, color: QColors.text), maxLines: 1, overflow: TextOverflow.ellipsis),
                  if (acc.session?.email != null && acc.session?.email != acc.displayName) Text(acc.session!.email!, style: const TextStyle(color: QColors.textMuted), maxLines: 1, overflow: TextOverflow.ellipsis),
                  const Text('Conta conectada', style: TextStyle(color: QColors.accent, fontWeight: FontWeight.w700)),
                ]),
              ),
              if (acc.busy) const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: QColors.accent)),
            ]),
          ),
          const SizedBox(height: QSize.cardGap),
          QCard(
            padding: EdgeInsets.zero,
            child: Column(children: [
              ActionRow(icon: 'exportar', title: 'Enviar dados deste aparelho', subtitle: 'Guarda uma cópia na conta. Pode repetir: nada se duplica.', onTap: acc.busy ? null : () => pushFlow(context)),
              ActionRow(icon: 'conexoes', title: 'Trazer dados da conta', subtitle: 'Substitui os dados deste aparelho, depois de mostrar o que vem.', onTap: acc.busy ? null : () => pullFlow(context)),
              ActionRow(icon: 'escudo', title: 'Autorização de envio', subtitle: 'Revogar quando quiser.', onTap: acc.busy ? null : () => revokeFlow(context)),
              ActionRow(
                icon: 'voltar',
                title: 'Sair da conta',
                subtitle: 'Os dados continuam neste aparelho.',
                onTap: () async {
                  if (await confirmSheet(context, title: 'Sair da conta?', text: 'Os dados continuam neste aparelho. Para usar a conta de novo, entre outra vez.', confirm: 'Sair')) await acc.signOut();
                },
              ),
            ]),
          ),
          const SizedBox(height: 8),
          Text('A sincronização é manual: enviar não apaga nada na conta, e o envio não atualiza o saldo de uma dívida que já existe lá. Pagamentos desfeitos depois de enviados continuam na conta; desfaça também na versão web.', style: context.t.bodySmall),
        ]);
      },
    );
  }
}
