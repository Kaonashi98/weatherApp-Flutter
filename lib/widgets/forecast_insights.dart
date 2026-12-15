import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../l10n/app_strings.dart';
import '../models/weather_models.dart';
import 'weather_section_title.dart';

const _ink = Color(0xff163461);
const _blue = Color(0xff076ba7);

DateTime _stamp(HourlyForecast h) => h.instant ?? h.localDateTime;

List<HourlyForecast> forecastWindow(List<HourlyForecast> hours, int count) {
  if (hours.isEmpty) return const [];
  final end = _stamp(hours.first).add(Duration(hours: count));
  return hours
      .takeWhile((h) => _stamp(h).isBefore(end))
      .toList(growable: false);
}

String _label(HourlyForecast h, DateTime today, AppStrings s) {
  final date = h.localDateTime;
  final days = DateTime.utc(
    date.year,
    date.month,
    date.day,
  ).difference(DateTime.utc(today.year, today.month, today.day)).inDays;
  final day = switch (days) {
    0 => '',
    1 => s.text('Domani ', 'Tomorrow '),
    _ => '${date.day}/${date.month} ',
  };
  return '$day${h.timeLabel}';
}

HourlyForecast _prevailing(List<HourlyForecast> hours) {
  final counts = <String, int>{};
  for (final h in hours) {
    counts.update(h.description, (n) => n + 1, ifAbsent: () => 1);
  }
  return hours.reduce((a, b) {
    final diff = counts[a.description]! - counts[b.description]!;
    if (diff != 0) return diff > 0 ? a : b;
    return a.precipitationProbability >= b.precipitationProbability ? a : b;
  });
}

class DayBrief extends StatelessWidget {
  const DayBrief({super.key, required this.weather, this.titleKey});
  final Key? titleKey;
  final WeatherViewModel weather;
  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    // Older offline snapshots only contain future hours.
    final hours = weather.todayHours.isNotEmpty
        ? weather.todayHours
        : weather.hourlyForecast;
    final labels = [s.morning, s.afternoon, s.evening];
    final tiles = <_DayPeriod>[];
    for (final (index, label) in labels.indexed) {
      final period = hours
          .where(
            (h) =>
                DateUtils.isSameDay(h.localDateTime, weather.localNow) &&
                h.localDateTime.hour ~/ 6 == index + 1,
          )
          .toList(growable: false);
      if (period.isEmpty) {
        tiles.add(
          _DayPeriod(
            label: label,
            description: s.notAvailable,
            icon: '',
            temperature: '—',
          ),
        );
        continue;
      }
      final typical = _prevailing(period);
      final temperatures = period.map((h) => h.temperature);
      tiles.add(
        _DayPeriod(
          label: label,
          description: typical.description,
          icon: typical.iconUrl,
          temperature: _range(
            s,
            temperatures.reduce(math.min),
            temperatures.reduce(math.max),
            typical.temperatureUnit,
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        WeatherSectionTitle(
          s.text('La tua giornata', 'Your day'),
          key: titleKey,
        ),
        const SizedBox(height: 10),
        _Panel(
          child: LayoutBuilder(
            builder: (context, constraints) {
              // Keep the three periods side by side, with room for whole words.
              final measure = TextPainter(
                textDirection: Directionality.of(context),
                textScaler: MediaQuery.textScalerOf(context),
              );
              final base = DefaultTextStyle.of(context).style;
              double width = constraints.maxWidth / 3;
              for (final tile in tiles) {
                measure.text = TextSpan(
                  text: tile.description,
                  style: base.copyWith(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                );
                measure.layout();
                width = math.max(
                  width,
                  measure.minIntrinsicWidth.ceilToDouble() + 8,
                );
              }
              measure.dispose();
              width = math.max(
                width,
                MediaQuery.textScalerOf(context).scale(13) * 6.7,
              );
              final table = Table(
                border: const TableBorder(
                  verticalInside: BorderSide(color: Color(0xffc2dced)),
                ),
                children: [TableRow(children: tiles)],
              );
              if (width * 3 <= constraints.maxWidth + 0.01) return table;
              return Column(
                children: [
                  SingleChildScrollView(
                    key: const ValueKey('day-period-scroll'),
                    scrollDirection: Axis.horizontal,
                    child: SizedBox(width: width * 3, child: table),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    s.text(
                      'Scorri per vedere le fasce orarie',
                      'Swipe to see all periods',
                    ),
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 12, color: _blue),
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  static String _range(AppStrings s, int low, int high, String unit) {
    String degrees(int value) => value.toString().replaceFirst('-', '−');
    final end = '${degrees(high)}$unit';
    if (low == high) return end;
    final start = '${degrees(low)}°';
    return s.text('Da $start a $end', 'From $start to $end');
  }
}

class _DayPeriod extends StatelessWidget {
  const _DayPeriod({
    required this.label,
    required this.description,
    required this.icon,
    required this.temperature,
  });
  final String label, description, icon, temperature;

  @override
  Widget build(BuildContext context) {
    final title = Text(
      label,
      style: const TextStyle(
        color: _blue,
        fontSize: 13,
        fontWeight: FontWeight.w800,
      ),
    );
    final condition = Text(
      description,
      textAlign: TextAlign.center,
      style: const TextStyle(
        color: _ink,
        fontSize: 13,
        fontWeight: FontWeight.w500,
      ),
    );
    final degrees = Text(
      temperature,
      style: const TextStyle(
        color: Color(0xff102d50),
        fontWeight: FontWeight.w800,
        fontSize: 15,
      ),
    );
    final symbol = icon.isEmpty
        ? const SizedBox.square(dimension: 38)
        : Image.asset(
            icon,
            width: 38,
            height: 38,
            excludeFromSemantics: true,
            errorBuilder: (_, _, _) => const SizedBox.square(dimension: 38),
          );
    final scale = MediaQuery.textScalerOf(context);
    Widget line(Widget text, double size) => SizedBox(
      height: scale.scale(size) * 1.45,
      child: Center(
        child: FittedBox(fit: BoxFit.scaleDown, child: text),
      ),
    );
    return Column(
      children: [
        line(title, 13),
        const SizedBox(height: 8),
        symbol,
        const SizedBox(height: 7),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3),
          child: line(degrees, 15),
        ),
        const SizedBox(height: 2),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3),
          child: condition,
        ),
      ],
    );
  }
}

class _BriefRow extends StatelessWidget {
  const _BriefRow(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.spaceBetween,
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: 10,
    runSpacing: 2,
    children: [
      Text(
        label,
        style: const TextStyle(color: _ink, fontWeight: FontWeight.w500),
      ),
      Text(
        value,
        style: const TextStyle(color: _ink, fontWeight: FontWeight.w700),
      ),
    ],
  );
}

class _OpenUmbrella extends CustomPainter {
  const _OpenUmbrella();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 28, size.height / 28);
    final handle = Paint()
      ..color = _ink
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 2;
    canvas.drawPath(
      Path()
        ..moveTo(14, 2)
        ..lineTo(14, 22)
        ..cubicTo(14, 27, 21, 27, 21, 22),
      handle,
    );
    canvas.drawPath(
      Path()
        ..moveTo(1, 16)
        ..cubicTo(1, 0, 27, 0, 27, 16)
        ..quadraticBezierTo(23, 12, 19, 16)
        ..quadraticBezierTo(14, 12, 9, 16)
        ..quadraticBezierTo(5, 12, 1, 16),
      Paint()..color = _blue,
    );
    canvas.drawPath(
      Path()
        ..moveTo(9, 16)
        ..quadraticBezierTo(9, 7, 14, 4)
        ..quadraticBezierTo(19, 7, 19, 16)
        ..quadraticBezierTo(14, 12, 9, 16),
      Paint()..color = const Color(0xff179ddd),
    );
  }

  @override
  bool shouldRepaint(_OpenUmbrella oldDelegate) => false;
}

String formatPrecipitation(double value, String unit, AppStrings s) {
  // Avoid displaying a positive trace as zero, including imperial values.
  final digits = unit == 'in' ? 3 : 2;
  final rounded = value.toStringAsFixed(digits);
  final number = value > 0 && double.parse(rounded) == 0
      ? '< ${unit == 'in' ? '0.001' : '0.01'}'
      : rounded.replaceFirst(RegExp(r'\.?0+$'), '');
  return "${s.isEnglish ? number : number.replaceAll('.', ',')} $unit";
}

class PrecipitationCard extends StatelessWidget {
  const PrecipitationCard({super.key, required this.weather, this.titleKey});
  final Key? titleKey;
  final WeatherViewModel weather;

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final hours = forecastWindow(weather.hourlyForecast, 24);
    final chance = weather.precipitationProbability;
    final amount = weather.precipitationAmount;
    final unit = weather.precipitationUnit;
    final hasCurrent = chance != null || amount != null;
    const heading = TextStyle(
      color: _blue,
      fontSize: 14,
      fontWeight: FontWeight.w900,
    );
    return Column(
      key: const ValueKey('precipitation-card'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        WeatherSectionTitle(s.precipitation, key: titleKey),
        const SizedBox(height: 10),
        _Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (hasCurrent) ...[
                Text(
                  s.text('Adesso', 'Now'),
                  key: const ValueKey('precipitation-current'),
                  style: heading,
                ),
                const SizedBox(height: 4),
                if (chance == 0 && amount == 0 && weather.weatherCode < 51)
                  Text(
                    s.text('Nessuna precipitazione', 'No precipitation'),
                    style: const TextStyle(
                      color: _ink,
                      fontWeight: FontWeight.w700,
                    ),
                  )
                else ...[
                  if (chance != null)
                    _BriefRow(s.text('Probabilità', 'Chance'), '$chance%'),
                  if (amount != null)
                    _BriefRow(
                      s.text('Quantità', 'Amount'),
                      formatPrecipitation(amount, unit, s),
                    ),
                ],
              ],
              if (hours.isNotEmpty) ...[
                if (hasCurrent)
                  const Divider(height: 24, color: Color(0xffc2dced)),
                Text(
                  hours.length == 24
                      ? s.text('Prossime 24 ore', 'Next 24 hours')
                      : s.text('Previsione oraria', 'Hourly forecast'),
                  style: heading,
                ),
                const SizedBox(height: 6),
                ..._forecast(hours, s),
              ],
            ],
          ),
        ),
      ],
    );
  }

  List<Widget> _forecast(List<HourlyForecast> hours, AppStrings s) {
    final now = weather.localNow;
    final wet = hours.reduce(
      (a, b) =>
          a.precipitationProbability >= b.precipitationProbability ? a : b,
    );
    final amounts = hours
        .map((h) => h.precipitationAmount)
        .whereType<double>()
        .where((v) => v >= 0);
    final total = hours.length == 24 && amounts.length == hours.length
        ? amounts.fold<double>(0, (a, b) => a + b)
        : null;
    final unit = weather.precipitationUnit;
    final window = hours
        .where((h) => h.precipitationProbability >= 50)
        .toList();
    final ranges = <String>[];
    for (int i = 0; i < window.length; i++) {
      final start = window[i];
      while (i + 1 < window.length &&
          _stamp(window[i + 1]).difference(_stamp(window[i])) ==
              const Duration(hours: 1)) {
        i++;
      }
      final end = window[i];
      final startDay = DateUtils.isSameDay(start.localDateTime, now)
          ? s.today
          : s.tomorrow;
      final endDay = DateUtils.isSameDay(start.localDateTime, end.localDateTime)
          ? ''
          : '${s.tomorrow} ';
      ranges.add(
        '$startDay ${start.timeLabel}' +
            (start == end ? '' : ' – $endDay${end.timeLabel}'),
      );
    }
    final probability = wet.precipitationProbability;
    final peakTime = DateUtils.isSameDay(wet.localDateTime, now)
        ? s.text('alle ${wet.timeLabel}', 'at ${wet.timeLabel}')
        : s.text(
            'domani alle ${wet.timeLabel}',
            'tomorrow at ${wet.timeLabel}',
          );
    return [
      if (hours.length < 24) ...[
        Text(
          s.text(
            'Previsione parziale · ${hours.length} ore disponibili',
            'Partial forecast · ${hours.length} hours available',
          ),
          style: const TextStyle(color: _ink),
        ),
        const SizedBox(height: 4),
      ],
      if (probability == 0 && total == 0)
        Text(
          s.text(
            'Nessuna precipitazione prevista',
            'No precipitation expected',
          ),
          style: const TextStyle(color: _ink, fontWeight: FontWeight.w700),
        )
      else ...[
        if (probability > 0) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
            decoration: BoxDecoration(
              color: const Color(0xffd5ecff),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                const CustomPaint(
                  size: Size.square(28),
                  painter: _OpenUmbrella(),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        ranges.isEmpty
                            ? s.text(
                                'Precipitazioni possibili',
                                'Possible precipitation',
                              )
                            : s.text(
                                'Precipitazioni probabili',
                                'Precipitation likely',
                              ),
                        style: const TextStyle(
                          color: _ink,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      if (ranges.isEmpty)
                        Text(
                          '$probability% $peakTime',
                          style: const TextStyle(
                            color: _ink,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      for (final range in ranges)
                        Text(
                          range,
                          style: const TextStyle(
                            color: _ink,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
        ],
        if (ranges.isNotEmpty)
          _BriefRow(
            s.text('Probabilità più alta', 'Peak chance'),
            '$probability% $peakTime',
          ),
        if (total != null) ...[
          if (ranges.isNotEmpty) const SizedBox(height: 4),
          if (total == 0)
            Text(
              s.text('Nessun accumulo previsto', 'No accumulation expected'),
              style: const TextStyle(color: _ink, fontWeight: FontWeight.w600),
            )
          else
            _BriefRow(
              s.text('Totale previsto', 'Forecast total'),
              formatPrecipitation(total, unit, s),
            ),
        ],
      ],
      if (probability > 0) ...[
        const SizedBox(height: 12),
        Text(
          s.text('Probabilità ora per ora', 'Hourly chance'),
          style: const TextStyle(
            fontSize: 12,
            color: _blue,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 6),
        SizedBox(
          height: 36,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final h in hours)
                Expanded(
                  child: Tooltip(
                    message:
                        '${_label(h, now, s)} · ${h.precipitationProbability}%',
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 1),
                      height: 2 + 34 * h.precipitationProbability / 100,
                      decoration: BoxDecoration(
                        color: h.precipitationProbability >= 50
                            ? _blue
                            : const Color(0xff77c7ed),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        _ChartDates(hours: hours),
      ],
    ];
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      gradient: const LinearGradient(
        colors: [Color(0xfff8fbff), Color(0xffe0f2fe)],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: Colors.white),
    ),
    child: child,
  );
}

class _ChartDates extends StatelessWidget {
  const _ChartDates({required this.hours, this.range});

  final List<HourlyForecast> hours;
  final String? range;

  @override
  Widget build(BuildContext context) {
    final dates = MaterialLocalizations.of(context);
    Widget endpoint(HourlyForecast hour, TextAlign align) => Expanded(
      child: Text.rich(
        TextSpan(
          text: dates.formatMediumDate(hour.localDateTime),
          children: [
            TextSpan(
              text: '\n${hour.timeLabel}',
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
            ),
          ],
        ),
        textAlign: align,
        style: const TextStyle(color: _ink, fontSize: 12, height: 1.35),
      ),
    );
    final limits = range == null
        ? null
        : Text(
            range!,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: _ink,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          );
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact =
            constraints.maxWidth <
            260 * MediaQuery.textScalerOf(context).scale(1);
        return Column(
          children: [
            Row(
              children: [
                endpoint(hours.first, TextAlign.left),
                if (!compact && limits != null) Expanded(child: limits),
                if (hours.length > 1) endpoint(hours.last, TextAlign.right),
              ],
            ),
            if (compact && limits != null) limits,
          ],
        );
      },
    );
  }
}

class ForecastChart extends StatefulWidget {
  const ForecastChart({super.key, required this.hours});
  final List<HourlyForecast> hours;
  @override
  State<ForecastChart> createState() => _ForecastChartState();
}

class _ForecastChartState extends State<ForecastChart> {
  int index = 0, metric = 0;
  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final hours = widget.hours;
    final selected = index.clamp(0, hours.length - 1);
    final h = hours[selected];
    final series = <(String, String, num? Function(HourlyForecast))>[
      (
        s.text('Temperatura', 'Temperature'),
        h.temperatureUnit,
        (v) => v.temperature,
      ),
      (s.feelsLike, h.temperatureUnit, (v) => v.apparentTemperature),
      (
        s.text('Probabilità precipitazioni', 'Precipitation chance'),
        '%',
        (v) => v.precipitationProbability,
      ),
      (
        s.text('Precipitazioni', 'Precipitation'),
        h.precipitationUnit,
        (v) => v.precipitationAmount,
      ),
      (s.text('Vento', 'Wind'), h.windSpeedUnit, (v) => v.windSpeed),
      (s.text('Raffiche', 'Gusts'), h.windSpeedUnit, (v) => v.windGust),
      (s.text('Umidità', 'Humidity'), '%', (v) => v.humidity),
      (s.text('Nuvolosità', 'Cloud cover'), '%', (v) => v.cloudCover),
    ];
    final (_, unit, read) = series[metric];
    final values = hours.map(read).toList();
    final known = values.whereType<num>();
    final min = unit == '%' || metric == 3
        ? 0
        : known.isEmpty
        ? 0
        : known.reduce(math.min);
    final max = unit == '%'
        ? 100
        : known.isEmpty
        ? 0
        : known.reduce(math.max);
    // Keep a fixed percentage axis, but report only the observed forecast range.
    String reading(num v) => metric == 3
        ? formatPrecipitation(v.toDouble(), unit, s)
        : unit == '%'
        ? '$v%'
        : '$v $unit';
    String range() {
      final low = known.reduce(math.min);
      final high = known.reduce(math.max);
      if (low == high) return reading(high);
      if (metric == 3) return '${reading(low)} – ${reading(high)}';
      return '$low – ${reading(high)}';
    }

    final value = read(h);
    final separator = MediaQuery.textScalerOf(context).scale(16) > 21
        ? '\n'
        : '   ·   ';
    final label =
        '${MaterialLocalizations.of(context).formatMediumDate(h.localDateTime)} ${h.timeLabel}$separator${value == null ? '—' : reading(value)}';
    return RepaintBoundary(
      child: _Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DropdownButton<int>(
              key: const ValueKey('chart-metric'),
              isDense: false,
              itemHeight: null,
              selectedItemBuilder: (context) => [
                for (final entry in series)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(entry.$1),
                    ),
                  ),
              ],
              isExpanded: true,
              value: metric,
              items: [
                for (int i = 0; i < series.length; i++)
                  DropdownMenuItem(value: i, child: Text(series[i].$1)),
              ],
              onChanged: (v) => setState(() => metric = v ?? metric),
            ),
            Text(
              label,
              key: const ValueKey('chart-reading'),
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontWeight: FontWeight.w900,
                color: _blue,
                fontSize: 16,
              ),
            ),
            if (known.isEmpty)
              Text(s.text('Dati non disponibili', 'No data available'))
            else
              LayoutBuilder(
                builder: (context, c) {
                  void select(double x) {
                    final i = ((x - 6) / (c.maxWidth - 12) * (hours.length - 1))
                        .round()
                        .clamp(0, hours.length - 1);
                    if (i != index) setState(() => index = i);
                  }

                  return Semantics(
                    label: label,
                    onIncrease: selected + 1 < hours.length
                        ? () => setState(() => index = selected + 1)
                        : null,
                    onDecrease: selected > 0
                        ? () => setState(() => index = selected - 1)
                        : null,
                    child: GestureDetector(
                      key: const ValueKey('forecast-plot'),
                      behavior: HitTestBehavior.opaque,
                      onTapUp: (e) => select(e.localPosition.dx),
                      onHorizontalDragUpdate: (e) => select(e.localPosition.dx),
                      child: CustomPaint(
                        size: Size(c.maxWidth, 115),
                        painter: _Trend(
                          values,
                          min,
                          max,
                          selected,
                          metric == 2 || metric == 3,
                        ),
                      ),
                    ),
                  );
                },
              ),
            if (known.isNotEmpty) ...[
              _ChartDates(hours: hours, range: range()),
              Text(
                s.text(
                  'Tocca o scorri sul grafico',
                  'Tap or drag across the chart',
                ),
                style: const TextStyle(color: _blue, fontSize: 12),
                textAlign: TextAlign.center,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Trend extends CustomPainter {
  _Trend(this.values, this.min, this.max, this.selected, this.bars);
  final List<num?> values;
  final num min, max;
  final int selected;
  final bool bars;
  @override
  void paint(Canvas canvas, Size size) {
    final step = (size.width - 12) / math.max(1, values.length - 1);
    final pen = Paint()
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xffc2dced);
    for (int j = 0; j <= 4; j++) {
      final y = 10 + (size.height - 20) * j / 4;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), pen);
    }
    final x = 6 + step * selected;
    canvas.drawLine(
      Offset(x, 4),
      Offset(x, size.height - 4),
      pen..color = _ink,
    );
    Offset? last;
    for (int i = 0; i < values.length; i++) {
      final v = values[i];
      if (v == null) {
        last = null;
        continue;
      }
      final ratio = max == min ? (bars ? 0.0 : 0.5) : (v - min) / (max - min);
      final point = Offset(
        6 + step * i,
        size.height - 10 - ratio * (size.height - 20),
      );
      pen.color = _blue;
      if (bars) {
        canvas.drawLine(
          Offset(point.dx, size.height - 10),
          point,
          pen..strokeWidth = math.min(8, step * .65),
        );
      } else if (last != null) {
        canvas.drawLine(last, point, pen..strokeWidth = 2.5);
      }
      canvas.drawCircle(
        point,
        i == selected ? 5 : 1.75,
        pen..color = i == selected ? const Color(0xffea580c) : _blue,
      );
      last = point;
    }
  }

  @override
  bool shouldRepaint(_Trend old) =>
      old.selected != selected ||
      old.bars != bars ||
      old.min != min ||
      old.max != max ||
      old.values != values;
}
