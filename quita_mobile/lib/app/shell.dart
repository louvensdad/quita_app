import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../features/budget/budget_page.dart';
import '../features/debts/debt_detail_page.dart';
import '../features/debts/debts_page.dart';
import '../features/home/home_page.dart';
import '../features/money/money_page.dart';
import '../features/more/alerts_page.dart';
import '../features/more/more_page.dart';
import '../features/more/my_space_page.dart';
import '../features/plan/plan_page.dart';
import '../shared/widgets.dart';
import 'app.dart';
import 'theme.dart';

enum QTab { today, debts, plan, budget, more }

/// Ações de navegação disponíveis para as telas dentro da casca.
class ShellScope extends InheritedWidget {
  const ShellScope({super.key, required this.controller, required super.child});
  final ShellController controller;
  static ShellController of(BuildContext context) => context.getInheritedWidgetOfExactType<ShellScope>()!.controller;
  @override
  bool updateShouldNotify(ShellScope old) => false;
}

abstract class ShellController {
  void goTab(QTab tab);
  /// Abre uma tela empilhada na aba atual (a barra inferior continua visível).
  Future<T?> push<T>(Widget page);
  /// Abre uma subpágina de Mais (Mais fica ativo).
  Future<T?> pushMore<T>(Widget page);
}

/// Barra inferior fixa com as cinco abas. IndexedStack preserva o estado; cada aba tem seu navegador.
class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> implements ShellController {
  QTab _tab = QTab.today;
  final _keys = {for (final t in QTab.values) t: GlobalKey<NavigatorState>()};
  StreamSubscription<String>? _taps;

  @override
  void initState() {
    super.initState();
    // Toque num lembrete abre a dívida na aba Dívidas, com a barra inferior visível.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final device = AppScope.read(context).device;
      _taps = device.taps.listen(openPayload);
      final p = await device.launchPayload();
      if (p != null && mounted) openPayload(p);
    });
  }

  @override
  void dispose() {
    _taps?.cancel();
    super.dispose();
  }

  void openPayload(String payload) {
    if (payload == 'money') {
      goTab(QTab.today);
      _keys[QTab.today]!.currentState?.popUntil((r) => r.isFirst);
      _keys[QTab.today]!.currentState?.push(MaterialPageRoute(builder: (_) => const MoneyPage()));
      return;
    }
    final id = payload.startsWith('debt:') ? int.tryParse(payload.substring(5)) : null;
    if (id == null || AppScope.read(context).debtById(id) == null) return;
    goTab(QTab.debts);
    _keys[QTab.debts]!.currentState?.popUntil((r) => r.isFirst);
    _keys[QTab.debts]!.currentState?.push(MaterialPageRoute(builder: (_) => DebtDetailPage(debtId: id)));
  }

  @override
  void goTab(QTab tab) {
    if (tab == _tab) {
      _keys[tab]!.currentState?.popUntil((r) => r.isFirst);
    }
    setState(() => _tab = tab);
  }

  @override
  Future<T?> push<T>(Widget page) => _keys[_tab]!.currentState!.push<T>(MaterialPageRoute(builder: (_) => page));

  @override
  Future<T?> pushMore<T>(Widget page) {
    setState(() => _tab = QTab.more);
    return _keys[QTab.more]!.currentState!.push<T>(MaterialPageRoute(builder: (_) => page));
  }

  Widget _root(QTab t) => switch (t) {
        QTab.today => const HomePage(),
        QTab.debts => const DebtsPage(),
        QTab.plan => const PlanPage(),
        QTab.budget => const BudgetPage(),
        QTab.more => const MorePage(),
      };

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return ShellScope(
      controller: this,
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) return;
          final nav = _keys[_tab]!.currentState!;
          if (nav.canPop()) {
            nav.pop();
          } else if (_tab != QTab.today) {
            setState(() => _tab = QTab.today);
          } else {
            SystemNavigator.pop();
          }
        },
        child: AnnotatedRegion<SystemUiOverlayStyle>(
          value: dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
          child: Scaffold(
            body: IndexedStack(
              index: _tab.index,
              children: [
                for (final t in QTab.values)
                  HeroControllerScope.none(
                    child: Navigator(key: _keys[t], onGenerateRoute: (_) => MaterialPageRoute(builder: (_) => _root(t))),
                  ),
              ],
            ),
            bottomNavigationBar: QuitaBottomNav(current: _tab, onSelect: goTab),
          ),
        ),
      ),
    );
  }
}

class QuitaBottomNav extends StatelessWidget {
  const QuitaBottomNav({super.key, required this.current, required this.onSelect});
  final QTab current;
  final ValueChanged<QTab> onSelect;
  static const _items = [(QTab.today, 'hoje', 'Hoje'), (QTab.debts, 'dividas', 'Dívidas'), (QTab.plan, 'plano', 'Plano'), (QTab.budget, 'orcamento', 'Orçamento'), (QTab.more, 'mais', 'Mais')];

  @override
  Widget build(BuildContext context) {
    final q = context.q;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(color: q.surface, border: Border(top: BorderSide(color: q.stroke)), borderRadius: const BorderRadius.vertical(top: Radius.circular(24))),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: QSize.navHeight,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: Row(children: [
              for (final (tab, icon, label) in _items)
                Expanded(
                  child: Semantics(
                    selected: tab == current,
                    button: true,
                    label: label,
                    excludeSemantics: true,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(18),
                      onTap: () => onSelect(tab),
                      child: AnimatedContainer(
                        duration: QMotion.fast,
                        margin: const EdgeInsets.symmetric(horizontal: 2),
                        decoration: BoxDecoration(
                          color: tab == current ? (dark ? QColors.accent.withValues(alpha: .14) : QColors.lightAccent.withValues(alpha: .10)) : Colors.transparent,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: tab == current ? q.accentInk.withValues(alpha: .45) : Colors.transparent),
                        ),
                        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                          QIcon(icon, size: 24, color: tab == current ? q.accentInk : q.text.withValues(alpha: .72)),
                          const SizedBox(height: 3),
                          Text(label, maxLines: 1, overflow: TextOverflow.fade, softWrap: false, style: TextStyle(fontFamily: 'PlusJakartaSans', fontSize: QSize.nav, fontWeight: FontWeight.w700, color: tab == current ? q.accentInk : q.text.withValues(alpha: .72))),
                        ]),
                      ),
                    ),
                  ),
                ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Topo das telas principais: marca Q, título Quita, notificações e perfil. Não duplica cabeçalhos.
class QuitaAppBar extends StatelessWidget {
  const QuitaAppBar({super.key});
  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    final q = context.q;
    final pending = st.alertList.where((a) => a.level.index < 2).length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(QSize.pagePadding, 8, QSize.pagePadding, 4),
      child: Row(children: [
        const QuitaMark(size: 44),
        const SizedBox(width: 10),
        Expanded(
          child: Semantics(
            header: true,
            label: 'Quita, sua liberdade começa aqui',
            excludeSemantics: true,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Quita', style: context.t.titleLarge?.copyWith(fontSize: 24, height: 1.1)),
              Text('Sua liberdade começa aqui.', style: context.t.bodySmall?.copyWith(color: q.text.withValues(alpha: .8)), maxLines: 1, overflow: TextOverflow.ellipsis),
            ]),
          ),
        ),
        _RoundIcon(icon: 'notificacoes', label: pending > 0 ? 'Avisos: $pending pedem atenção' : 'Avisos', dot: pending > 0, onTap: () => ShellScope.of(context).push(const AlertsPage())),
        const SizedBox(width: 8),
        _RoundIcon(icon: 'perfil', label: 'Meu espaço', onTap: () => ShellScope.of(context).pushMore(const MySpacePage())),
      ]),
    );
  }
}

class _RoundIcon extends StatelessWidget {
  const _RoundIcon({required this.icon, required this.label, required this.onTap, this.dot = false});
  final String icon, label;
  final VoidCallback onTap;
  final bool dot;
  @override
  Widget build(BuildContext context) {
    final q = context.q;
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(color: q.raised.withValues(alpha: .6), borderRadius: BorderRadius.circular(16), border: Border.all(color: q.stroke)),
          child: Stack(alignment: Alignment.center, children: [
            QIcon(icon, size: 22),
            if (dot) Positioned(top: 10, right: 11, child: Container(width: 9, height: 9, decoration: BoxDecoration(color: QColors.accent, shape: BoxShape.circle, border: Border.all(color: q.surface, width: 2)))),
          ]),
        ),
      ),
    );
  }
}

/// Cabeçalho de subpágina: seta de retorno e título (sem repetir a marca).
class SubHeader extends StatelessWidget {
  const SubHeader(this.title, {super.key, this.subtitle});
  final String title;
  final String? subtitle;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 8, QSize.pagePadding, 8),
        child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          IconButton(onPressed: () => Navigator.of(context).maybePop(), tooltip: 'Voltar', icon: const QIcon('voltar'), iconSize: 24, constraints: const BoxConstraints(minWidth: 48, minHeight: 48)),
          const SizedBox(width: 4),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Semantics(header: true, child: Text(title, style: context.t.headlineMedium?.copyWith(fontSize: 24))),
              if (subtitle != null) Text(subtitle!, style: context.t.bodyMedium),
            ]),
          ),
        ]),
      );
}

/// Esqueleto de página: fundo com ondas, área segura e rolagem com margens de 16.
class QPage extends StatelessWidget {
  const QPage({super.key, required this.children, this.header, this.floating, this.waves = true});
  final List<Widget> children;
  final Widget? header;
  final Widget? floating;
  final bool waves;
  @override
  Widget build(BuildContext context) => Scaffold(
        floatingActionButton: floating,
        body: Stack(children: [
          if (waves) const Positioned(left: -40, right: -40, bottom: -10, height: 220, child: Waves(opacity: .35)),
          SafeArea(
            bottom: false,
            child: CustomScrollView(slivers: [
              if (header != null) SliverToBoxAdapter(child: header),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(QSize.pagePadding, 4, QSize.pagePadding, 32),
                sliver: SliverList.separated(itemCount: children.length, itemBuilder: (_, i) => children[i], separatorBuilder: (_, _) => const SizedBox(height: QSize.cardGap)),
              ),
            ]),
          ),
        ]),
      );
}

/// Título de página com subtítulo e ilustração em ícone.
class PageTitle extends StatelessWidget {
  const PageTitle(this.title, {super.key, this.subtitle, this.icon, this.gold = false, this.trailing});
  final String title;
  final String? subtitle, icon;
  final bool gold;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) => Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Semantics(header: true, child: Text(title, style: context.t.headlineMedium)),
            if (subtitle != null) ...[const SizedBox(height: 4), Text(subtitle!, style: context.t.bodyMedium?.copyWith(color: context.q.text.withValues(alpha: .82)))],
            if (trailing != null) ...[const SizedBox(height: 8), trailing!],
          ]),
        ),
        if (icon != null) ...[const SizedBox(width: 12), ArtTile(icon!, gold: gold)],
      ]);
}

/// Ilustração em ícone grande com brilho contido (substitui as artes 3D, que não vieram como arquivos no kit).
class ArtTile extends StatelessWidget {
  const ArtTile(this.icon, {super.key, this.gold = false, this.size = 68});
  final String icon;
  final bool gold;
  final double size;
  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: gold ? const [Color(0xFF3A2A0C), QColors.heroB] : const [QColors.heroA, QColors.heroB]),
            border: Border.all(color: (gold ? QColors.gold : QColors.primary).withValues(alpha: .5)),
            boxShadow: [BoxShadow(color: (gold ? QColors.gold : QColors.primary).withValues(alpha: .18), blurRadius: 24, offset: const Offset(0, 8))],
          ),
          alignment: Alignment.center,
          child: QIcon(icon, size: size * .52, color: gold ? QColors.gold : QColors.accent),
        ),
      );
}
