import 'package:flutter/material.dart';

class WeatherSectionTitle extends StatelessWidget {
  const WeatherSectionTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    const style = TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w900,
      letterSpacing: 1.2,
      color: Color(0xFF334155),
    );
    final label = text.toUpperCase();
    final title = Text(label, style: style);
    return LayoutBuilder(
      builder: (context, constraints) {
        if (!constraints.hasBoundedWidth) return title;
        // Let phrases wrap at spaces. Scale down only if a single word
        // would otherwise split even on a line of its own.
        final measure = TextPainter(
          text: TextSpan(
            text: label,
            style: DefaultTextStyle.of(context).style.merge(style),
          ),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          locale: Localizations.maybeLocaleOf(context),
        )..layout();
        final wordWidth = measure.minIntrinsicWidth.ceilToDouble();
        measure.dispose();
        if (wordWidth <= constraints.maxWidth) return title;
        return FittedBox(
          alignment: AlignmentDirectional.centerStart,
          fit: BoxFit.scaleDown,
          child: SizedBox(width: wordWidth, child: title),
        );
      },
    );
  }
}
