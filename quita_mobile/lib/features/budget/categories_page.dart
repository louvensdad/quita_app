import 'package:material_ui/material_ui.dart' hide Split;

import '../../app/app.dart';
import '../../app/shell.dart';
import '../../app/theme.dart';
import '../../core/money.dart';
import '../../domain/ledger.dart';
import '../../shared/widgets.dart';
import 'entries_page.dart';

const categoryIcons = ['moradia', 'carteira', 'carro', 'escudo', 'curso', 'viagem', 'cartao', 'calendario', 'dividas', 'perfil', 'energia', 'guardar', 'conquista', 'mais'];

/// Categorias de gasto e de receita, com limites. As padrão podem ganhar limite; as criadas pela pessoa também mudam de nome e saem.
class CategoriesPage extends StatelessWidget {
  const CategoriesPage({super.key});

  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    final l = st.ledger;
    final hide = st.privacy;
    Widget row(Category c) {
      final lim = st.limitOf(c.id);
      return ActionRow(
        icon: c.icon,
        title: c.name,
        subtitle: [if (!c.income) lim == null ? 'Sem limite' : 'Limite ${hide ? r'R$ ••••' : brl(lim)} por mês', if (!c.builtIn) 'criada por você'].join(' · '),
        onTap: () => showCategorySheet(context, c),
      );
    }

    return QPage(
      waves: false,
      header: const SubHeader('Categorias e limites', subtitle: 'Toque numa categoria para definir o limite do mês.'),
      children: [
        const SectionTitle('Gastos'),
        QCard(padding: EdgeInsets.zero, child: Column(children: [for (final c in l.expenseCategories) row(c)])),
        const SectionTitle('Receitas'),
        QCard(padding: EdgeInsets.zero, child: Column(children: [for (final c in l.incomeCategories) row(c)])),
        SecondaryButton('Nova categoria', icon: 'adicionar', onPressed: () => showCategorySheet(context, null)),
        Text('Corrigir a categoria de um lançamento ensina o app a sugerir melhor da próxima vez. Os lançamentos antigos não mudam sozinhos.', style: context.t.bodySmall),
      ],
    );
  }
}

/// Criar categoria, ou ajustar uma existente (nome e ícone só nas criadas pela pessoa; limite em qualquer gasto).
Future<void> showCategorySheet(BuildContext context, Category? c) async {
  final st = AppScope.read(context);
  final name = TextEditingController(text: c?.name ?? '');
  var icon = c?.icon ?? 'mais';
  var income = c?.income ?? false;
  final form = GlobalKey<FormState>();
  final editable = c == null || !c.builtIn;
  final action = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.of(ctx).viewInsets.bottom),
        child: Form(
          key: form,
          child: ListView(shrinkWrap: true, children: [
            Text(c == null ? 'Nova categoria' : c.name, style: ctx.t.titleLarge),
            const SizedBox(height: 12),
            if (c == null) ...[
              QSegmented<bool>(options: const [(false, 'Gasto'), (true, 'Receita')], value: income, onChanged: (v) => set(() => income = v)),
              const SizedBox(height: 12),
            ],
            if (editable) ...[
              TextFormField(
                controller: name,
                maxLength: 30,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(labelText: 'Nome', hintText: 'Ex.: Pet, Presentes'),
                validator: (v) {
                  final t = (v ?? '').trim();
                  if (t.isEmpty) return 'Dê um nome.';
                  if (st.ledger.categories.any((x) => x.id != c?.id && x.name.trim().toLowerCase() == t.toLowerCase())) return 'Já existe uma categoria com esse nome.';
                  return null;
                },
              ),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final i in categoryIcons)
                  ChoiceChip(
                    label: QIcon(i, size: 20),
                    selected: icon == i,
                    tooltip: i,
                    showCheckmark: false,
                    onSelected: (_) => set(() => icon = i),
                  ),
              ]),
              const SizedBox(height: 16),
              PrimaryButton(c == null ? 'Criar categoria' : 'Salvar', onPressed: () {
                if (form.currentState!.validate()) Navigator.pop(ctx, 'save');
              }),
            ] else
              Text('Categoria padrão: o nome fica.', style: ctx.t.bodySmall),
            if (c != null && !c.income) ...[
              const SizedBox(height: 8),
              SecondaryButton(st.limitOf(c.id) == null ? 'Definir limite' : 'Mudar limite', icon: 'orcamento', onPressed: () => Navigator.pop(ctx, 'limit')),
              const SizedBox(height: 8),
              SecondaryButton('Ver os gastos do mês', icon: 'avancar', onPressed: () => Navigator.pop(ctx, 'list')),
            ],
            if (c != null && !c.builtIn) ...[
              const SizedBox(height: 8),
              TextButton(onPressed: () => Navigator.pop(ctx, 'delete'), child: Text('Excluir categoria', style: TextStyle(color: ctx.q.dangerInk))),
            ],
          ]),
        ),
      ),
    ),
  );
  if (!context.mounted || action == null) return;
  switch (action) {
    case 'save':
      if (c == null) {
        final n = await st.addCategory(name.text, icon: icon, income: income);
        if (context.mounted) toast(context, 'Categoria ${n.name} criada.');
      } else {
        await st.renameCategory(c, name.text, icon);
      }
    case 'limit':
      await showLimitSheet(context, c!);
    case 'list':
      ShellScope.of(context).push(EntriesPage(month: st.currentMonth, categoryId: c!.id));
    case 'delete':
      final err = await st.deleteCategory(c!);
      if (context.mounted) toast(context, err ?? 'Categoria ${c.name} excluída.');
  }
}
