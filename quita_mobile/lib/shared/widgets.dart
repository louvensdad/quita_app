import 'dart:math' as math;

import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../app/theme.dart';
import '../core/money.dart';

/// Ícone SVG do kit (traço 1,8), tingido pela cor do contexto.
class QIcon extends StatelessWidget {
  const QIcon(this.name, {super.key, this.size = 24, this.color, this.semanticLabel});
  final String name;
  final double size;
  final Color? color;
  final String? semanticLabel;
  @override
  Widget build(BuildContext context) {
    final c = color ?? IconTheme.of(context).color ?? context.q.text;
    final svg = SvgPicture.asset('assets/icons/$name.svg', width: size, height: size, colorFilter: ColorFilter.mode(c, BlendMode.srcIn), excludeFromSemantics: semanticLabel == null, semanticsLabel: semanticLabel);
    return SizedBox(width: size, height: size, child: svg);
  }
}

/// Marca do Quita (Q verde com moeda e seta douradas), vetorial.
class QuitaMark extends StatelessWidget {
  const QuitaMark({super.key, this.size = 40});
  final double size;
  @override
  Widget build(BuildContext context) => SvgPicture.asset('assets/brand/quita-mark.svg', width: size, height: size, excludeFromSemantics: true);
}

/// Ondas verdes discretas de fundo.
class Waves extends StatelessWidget {
  const Waves({super.key, this.opacity = .5, this.flip = false});
  final double opacity;
  final bool flip;
  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: ExcludeSemantics(
          child: Opacity(
            opacity: Theme.of(context).brightness == Brightness.dark ? opacity : opacity * .45,
            child: Transform.flip(flipY: flip, child: SvgPicture.asset('assets/brand/ondas.svg', fit: BoxFit.fitWidth, alignment: Alignment.bottomCenter)),
          ),
        ),
      );
}

/// Valor em reais com algarismos tabulares. No modo discreto mostra "R$ ••••" e avisa o leitor de tela.
class MoneyText extends StatelessWidget {
  const MoneyText(this.cents, {super.key, this.style, this.hidden = false, this.prefix = '', this.textAlign});
  final int cents;
  final TextStyle? style;
  final bool hidden;
  final String prefix;
  final TextAlign? textAlign;
  @override
  Widget build(BuildContext context) {
    final text = hidden ? r'R$ ••••' : '$prefix${brl(cents)}';
    return Semantics(label: hidden ? 'Valor oculto' : null, excludeSemantics: hidden, child: Text(text, style: style, textAlign: textAlign, maxLines: 1, overflow: TextOverflow.fade, softWrap: false));
  }
}

/// Cartão padrão: superfície sólida, borda delicada, raio 20.
class QCard extends StatelessWidget {
  const QCard({super.key, required this.child, this.padding = const EdgeInsets.all(QSize.s16), this.onTap, this.color, this.borderColor, this.gradient});
  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;
  final Color? color, borderColor;
  final Gradient? gradient;
  @override
  Widget build(BuildContext context) {
    final q = context.q;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final deco = BoxDecoration(
      color: gradient == null ? (color ?? q.surface) : null,
      gradient: gradient ?? (color == null && dark ? const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF0B261D), QColors.surface]) : null),
      borderRadius: BorderRadius.circular(QSize.radiusCard),
      border: Border.all(color: borderColor ?? q.stroke),
    );
    final body = Padding(padding: padding, child: child);
    return DecoratedBox(
      decoration: deco,
      // Material transparente: listas e InkWell dentro do cartão mostram o efeito de toque.
      child: Material(type: MaterialType.transparency, child: onTap == null ? body : InkWell(borderRadius: BorderRadius.circular(QSize.radiusCard), onTap: onTap, child: body)),
    );
  }
}

/// Cartão hero: gradiente verde escuro com borda delicada e brilho contido. Sempre com texto claro.
class QuitaHeroCard extends StatelessWidget {
  const QuitaHeroCard({super.key, required this.child, this.padding = const EdgeInsets.all(QSize.s20), this.borderColor});
  final Widget child;
  final EdgeInsets padding;
  final Color? borderColor;
  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(QSize.radiusCard),
          border: Border.all(color: borderColor ?? QColors.primary.withValues(alpha: .45)),
          gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [QColors.heroA, QColors.heroB]),
          boxShadow: [BoxShadow(color: QColors.primary.withValues(alpha: .12), blurRadius: 24, offset: const Offset(0, 8))],
        ),
        child: DefaultTextStyle.merge(style: const TextStyle(color: QColors.text), child: IconTheme.merge(data: const IconThemeData(color: QColors.text), child: Padding(padding: padding, child: child))),
      );
}

/// Ícone dentro de um quadrado arredondado (raio 14).
class IconTile extends StatelessWidget {
  const IconTile(this.icon, {super.key, this.size = 44, this.color, this.background});
  final String icon;
  final double size;
  final Color? color, background;
  @override
  Widget build(BuildContext context) {
    final q = context.q;
    final c = color ?? q.accentInk;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: background ?? c.withValues(alpha: .14), borderRadius: BorderRadius.circular(QSize.radiusIcon)),
      alignment: Alignment.center,
      child: QIcon(icon, size: size * .5, color: c),
    );
  }
}

/// Barra de progresso (500 ms, respeita redução de movimento).
class QProgressBar extends StatelessWidget {
  const QProgressBar({super.key, required this.value, this.height = 10, this.color, this.track, this.label});
  final double value; // 0..1
  final double height;
  final Color? color, track;
  final String? label;
  @override
  Widget build(BuildContext context) {
    final q = context.q;
    final reduce = MediaQuery.of(context).disableAnimations;
    final v = value.clamp(0.0, 1.0);
    return Semantics(
      label: label,
      value: '${(v * 100).round()}%',
      child: ClipRRect(
        borderRadius: BorderRadius.circular(height),
        child: SizedBox(
          height: height,
          width: double.infinity,
          child: Stack(fit: StackFit.expand, children: [
            ColoredBox(color: track ?? q.raised),
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: v),
              duration: reduce ? Duration.zero : QMotion.chart,
              builder: (_, x, _) => FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: x,
                child: DecoratedBox(decoration: BoxDecoration(borderRadius: BorderRadius.circular(height), gradient: color == null ? const LinearGradient(colors: [QColors.primary, QColors.accent]) : null, color: color)),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Anel de progresso. Sem valor (null) mostra "—": progresso indisponível, nunca 0% inventado.
class ProgressRing extends StatelessWidget {
  const ProgressRing({super.key, required this.percent, this.size = 104, this.stroke = 11, this.caption, this.onDark = false});
  final double? percent;
  final double size, stroke;
  final String? caption;
  final bool onDark;
  @override
  Widget build(BuildContext context) {
    final q = context.q;
    final reduce = MediaQuery.of(context).disableAnimations;
    final p = percent;
    final fg = onDark ? QColors.accent : q.ring;
    final bg = onDark ? Colors.white.withValues(alpha: .12) : q.raised;
    final txt = onDark ? QColors.text : q.text;
    return Semantics(
      label: p == null ? 'Progresso indisponível: nenhum pagamento registrado' : '${p.round()}% ${caption ?? 'concluído'}',
      excludeSemantics: true,
      child: SizedBox(
        width: size,
        height: size,
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: (p ?? 0) / 100),
          duration: reduce ? Duration.zero : QMotion.chart,
          builder: (_, v, _) => CustomPaint(
            painter: _RingPainter(v, p != null, fg, bg, stroke),
            child: Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(p == null ? '—' : '${p.round()}%', style: TextStyle(fontFamily: 'PlusJakartaSans', fontWeight: FontWeight.w800, fontSize: size * .22, color: txt)),
                if (caption != null && p != null) Text(caption!, style: TextStyle(fontFamily: 'PlusJakartaSans', fontSize: 12, fontWeight: FontWeight.w600, color: txt.withValues(alpha: .8))),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.v, this.show, this.fg, this.bg, this.stroke);
  final double v, stroke;
  final bool show;
  final Color fg, bg;
  @override
  void paint(Canvas canvas, Size size) {
    final r = Rect.fromLTWH(stroke / 2, stroke / 2, size.width - stroke, size.height - stroke);
    canvas.drawArc(r, 0, math.pi * 2, false, Paint()..style = PaintingStyle.stroke..strokeWidth = stroke..color = bg);
    if (show && v > 0) canvas.drawArc(r, -math.pi / 2, math.max(.04, math.pi * 2 * v), false, Paint()..style = PaintingStyle.stroke..strokeWidth = stroke..strokeCap = StrokeCap.round..color = fg);
  }

  @override
  bool shouldRepaint(_RingPainter o) => o.v != v || o.show != show || o.fg != fg;
}

enum ChipTone { ok, warn, danger, neutral, accent }

/// Selo de situação. Vermelho só para atraso e risco; dourado para conquista.
class StatusChip extends StatelessWidget {
  const StatusChip(this.label, {super.key, this.tone = ChipTone.neutral, this.icon});
  final String label;
  final ChipTone tone;
  final String? icon;
  @override
  Widget build(BuildContext context) {
    final q = context.q;
    final (fg, bg) = switch (tone) {
      ChipTone.ok => (q.okInk, q.okBg),
      ChipTone.warn => (q.warnInk, q.warnBg),
      ChipTone.danger => (q.dangerInk, q.dangerBg),
      ChipTone.accent => (q.accentInk, q.accentInk.withValues(alpha: .14)),
      ChipTone.neutral => (q.muted, q.raised),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(QSize.radiusChip)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (icon != null) ...[QIcon(icon!, size: 14, color: fg), const SizedBox(width: 5)],
        Flexible(child: Text(label, style: TextStyle(fontFamily: 'PlusJakartaSans', fontSize: 12.5, fontWeight: FontWeight.w700, color: fg), overflow: TextOverflow.ellipsis)),
      ]),
    );
  }
}

/// Botão principal (lima no escuro, verde no claro), altura mínima 48 e raio 16.
class PrimaryButton extends StatelessWidget {
  const PrimaryButton(this.label, {super.key, required this.onPressed, this.icon, this.busy = false});
  final String label;
  final VoidCallback? onPressed;
  final String? icon;
  final bool busy;
  @override
  Widget build(BuildContext context) {
    final ink = context.q.ctaInk;
    return FilledButton(
      onPressed: busy ? null : onPressed,
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (busy) SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.4, color: ink)) else if (icon != null) QIcon(icon!, size: 20, color: onPressed == null ? null : ink),
        if (busy || icon != null) const SizedBox(width: 8),
        Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
      ]),
    );
  }
}

class SecondaryButton extends StatelessWidget {
  const SecondaryButton(this.label, {super.key, required this.onPressed, this.icon});
  final String label;
  final VoidCallback? onPressed;
  final String? icon;
  @override
  Widget build(BuildContext context) => OutlinedButton(
        onPressed: onPressed,
        child: Row(mainAxisSize: MainAxisSize.min, children: [if (icon != null) ...[QIcon(icon!, size: 20), const SizedBox(width: 8)], Flexible(child: Text(label, overflow: TextOverflow.ellipsis))]),
      );
}

/// Linha de ação em lista (ícone, título, subtítulo opcional, seta ou elemento à direita). Alvo mínimo 56.
class ActionRow extends StatelessWidget {
  const ActionRow({super.key, required this.icon, required this.title, this.subtitle, this.onTap, this.trailing, this.iconColor});
  final String icon, title;
  final String? subtitle;
  final VoidCallback? onTap;
  final Widget? trailing;
  final Color? iconColor;
  @override
  Widget build(BuildContext context) {
    final q = context.q;
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 60),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(children: [
            IconTile(icon, size: 38, color: iconColor),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text(title, style: context.t.titleSmall?.copyWith(fontSize: 15)),
                if (subtitle != null) Text(subtitle!, style: context.t.bodySmall),
              ]),
            ),
            trailing ?? (onTap != null ? QIcon('avancar', size: 20, color: q.muted) : const SizedBox.shrink()),
          ]),
        ),
      ),
    );
  }
}

/// Estado vazio com chamada clara.
class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.title, required this.text, this.action, this.onAction});
  final String icon, title, text;
  final String? action;
  final VoidCallback? onAction;
  @override
  Widget build(BuildContext context) => QCard(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
        child: Column(children: [
          IconTile(icon, size: 56),
          const SizedBox(height: 12),
          Text(title, style: context.t.titleMedium, textAlign: TextAlign.center),
          const SizedBox(height: 6),
          Text(text, style: context.t.bodyMedium, textAlign: TextAlign.center),
          if (action != null) ...[const SizedBox(height: 16), PrimaryButton(action!, onPressed: onAction, icon: 'adicionar')],
        ]),
      );
}

/// Campo de valor em reais. Aceita "1.234,56". Valida não negativo.
class FormMoneyField extends StatelessWidget {
  const FormMoneyField({super.key, required this.controller, required this.label, this.helper, this.required = true, this.allowZero = true, this.max});
  final TextEditingController controller;
  final String label;
  final String? helper;
  final bool required, allowZero;
  final int? max;
  @override
  Widget build(BuildContext context) => TextFormField(
        controller: controller,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(labelText: label, prefixText: r'R$ ', helperText: helper),
        validator: (v) {
          if ((v ?? '').trim().isEmpty) return required ? 'Informe um valor.' : null;
          final c = parseCents(v!);
          if (c == null) return 'Use números, por exemplo 1.234,56.';
          if (!allowZero && c == 0) return 'O valor precisa ser maior que zero.';
          if (max != null && c > max!) return 'O valor passa do limite de ${brl(max!)}.';
          return null;
        },
      );
}

/// Seção com título.
class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.trailing});
  final String text;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 2),
        child: Row(children: [Expanded(child: Semantics(header: true, child: Text(text, style: context.t.titleMedium))), ?trailing]),
      );
}

/// Folha de confirmação para ações destrutivas ou irreversíveis.
Future<bool> confirmSheet(BuildContext context, {required String title, required String text, required String confirm, bool danger = false}) async {
  final ok = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) {
      final q = ctx.q;
      return SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(title, style: ctx.t.titleLarge),
            const SizedBox(height: 8),
            Text(text, style: ctx.t.bodyLarge?.copyWith(color: q.muted)),
            const SizedBox(height: 20),
            FilledButton(
              style: danger ? FilledButton.styleFrom(backgroundColor: q.dangerInk, foregroundColor: Theme.of(ctx).brightness == Brightness.dark ? QColors.background : Colors.white) : null,
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(confirm),
            ),
            const SizedBox(height: 10),
            OutlinedButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          ]),
        ),
      );
    },
  );
  return ok ?? false;
}

void toast(BuildContext context, String text, {String? actionLabel, VoidCallback? onAction}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text), action: actionLabel == null ? null : SnackBarAction(label: actionLabel, onPressed: onAction ?? () {}), duration: const Duration(seconds: 5)));
}

/// Seletor segmentado do kit (fundo de superfície, opção ativa em lima/verde). Alvo de 48.
class QSegmented<T> extends StatelessWidget {
  const QSegmented({super.key, required this.options, required this.value, required this.onChanged});
  final List<(T, String)> options;
  final T value;
  final ValueChanged<T> onChanged;
  @override
  Widget build(BuildContext context) {
    final q = context.q;
    return Container(
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(color: q.surface, borderRadius: BorderRadius.circular(20), border: Border.all(color: q.stroke)),
      child: Row(children: [
        for (final (v, label) in options)
          Expanded(
            child: Semantics(
              selected: v == value,
              button: true,
              child: InkWell(
                borderRadius: BorderRadius.circular(15),
                onTap: () => onChanged(v),
                child: AnimatedContainer(
                  duration: QMotion.fast,
                  constraints: const BoxConstraints(minHeight: 46),
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: v == value ? q.ctaBg : Colors.transparent, borderRadius: BorderRadius.circular(15)),
                  child: Text(label, textAlign: TextAlign.center, style: TextStyle(fontFamily: 'PlusJakartaSans', fontWeight: FontWeight.w700, fontSize: 14, color: v == value ? q.ctaInk : q.text)),
                ),
              ),
            ),
          ),
      ]),
    );
  }
}

/// Botão que abre o seletor de data e mostra a data escolhida (dd/mm/aaaa).
class DateField extends StatelessWidget {
  const DateField({super.key, required this.label, required this.value, required this.onChanged, required this.first, required this.last});
  final String label;
  final DateTime value, first, last;
  final ValueChanged<DateTime> onChanged;
  @override
  Widget build(BuildContext context) {
    String br(DateTime d) => '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
    return OutlinedButton(
      onPressed: () async {
        final p = await showDatePicker(context: context, initialDate: value, firstDate: first, lastDate: last, helpText: label);
        if (p != null) onChanged(p);
      },
      child: Row(mainAxisSize: MainAxisSize.min, children: [const QIcon('calendario', size: 20), const SizedBox(width: 8), Flexible(child: Text('$label: ${br(value)}', overflow: TextOverflow.ellipsis))]),
    );
  }
}

/// Linha com rótulo à esquerda e valor à direita, para resumos.
class KeyValueRow extends StatelessWidget {
  const KeyValueRow(this.label, this.value, {super.key, this.strong = false, this.color});
  final String label, value;
  final bool strong;
  final Color? color;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          Expanded(child: Text(label, style: context.t.bodyMedium)),
          const SizedBox(width: 8),
          Flexible(child: Text(value, textAlign: TextAlign.end, style: (strong ? context.t.titleSmall : context.t.bodyLarge)?.copyWith(color: color, fontWeight: strong ? FontWeight.w800 : FontWeight.w600))),
        ]),
      );
}
