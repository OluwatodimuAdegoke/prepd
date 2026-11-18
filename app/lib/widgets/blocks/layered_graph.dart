import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../models/models.dart';
import '../../theme/app_colors.dart';

/// Where each node sits, worked out from the edges: a top-down layered
/// layout (the usual way to draw flowcharts). Roots go at the top, every
/// node one row below its deepest parent, and siblings spread side by side.
///
/// An edge that skips rows gets an invisible waypoint in each row it
/// passes, so it bends around the boxes instead of through them. Edges that
/// point back up (loops, like Running → Ready) run up the right side.
class GraphLayout {
  GraphLayout._(this.rows, this.chains, this.backEdges);

  /// Ids per row, top to bottom, left to right. Waypoints start with '~'.
  final List<List<String>> rows;

  /// For each drawn edge, the ids it passes through, start to end.
  final Map<DiagramEdge, List<String>> chains;

  /// Edges drawn as loops up the right side.
  final List<DiagramEdge> backEdges;

  static bool isWaypoint(String id) => id.startsWith('~');

  factory GraphLayout.of(DiagramBlock d) {
    final ids = [for (final n in d.nodes) n.id];
    final idSet = ids.toSet();
    var edges = [
      for (final e in d.edges)
        if (idSet.contains(e.from) && idSet.contains(e.to) && e.from != e.to) e,
    ];
    // A mind map or hierarchy given without links: hang everything off the
    // first node.
    if (edges.isEmpty && ids.length > 1) {
      edges = [for (final id in ids.skip(1)) DiagramEdge(ids.first, id)];
    }
    final out = <String, List<DiagramEdge>>{for (final id in ids) id: []};
    final incoming = <String, int>{for (final id in ids) id: 0};
    for (final e in edges) {
      out[e.from]!.add(e);
      incoming[e.to] = incoming[e.to]! + 1;
    }

    // Edges that close a loop, found with a depth-first walk from the roots.
    final back = <DiagramEdge>[];
    final state = <String, int>{}; // 1 = on the current path, 2 = done
    void walk(String id) {
      state[id] = 1;
      for (final e in out[id]!) {
        final s = state[e.to];
        if (s == 1) {
          back.add(e);
        } else if (s == null) {
          walk(e.to);
        }
      }
      state[id] = 2;
    }

    final roots = [
      for (final id in ids)
        if (incoming[id] == 0) id,
    ];
    for (final r in roots.isEmpty ? [ids.first] : roots) {
      if (state[r] == null) walk(r);
    }
    for (final id in ids) {
      if (state[id] == null) walk(id);
    }

    // Row = longest path from a root over the forward edges.
    final forward = [
      for (final e in edges)
        if (!back.contains(e)) e,
    ];
    final row = <String, int>{for (final id in ids) id: 0};
    for (var pass = 0; pass <= ids.length; pass++) {
      var changed = false;
      for (final e in forward) {
        if (row[e.to]! < row[e.from]! + 1) {
          row[e.to] = row[e.from]! + 1;
          changed = true;
        }
      }
      if (!changed) break;
    }

    // Waypoints for edges that skip rows.
    final chains = <DiagramEdge, List<String>>{};
    final parents = <String, List<String>>{for (final id in ids) id: []};
    var w = 0;
    for (final e in forward) {
      final chain = [e.from];
      for (var r = row[e.from]! + 1; r < row[e.to]!; r++) {
        final wid = '~${w++}';
        row[wid] = r;
        parents[wid] = [chain.last];
        chain.add(wid);
      }
      parents[e.to]!.add(chain.last);
      chain.add(e.to);
      chains[e] = chain;
    }
    for (final e in back) {
      chains[e] = [e.from, e.to];
    }

    final depth = row.values.fold(0, math.max);
    final rows = [
      for (var r = 0; r <= depth; r++)
        [
          for (final id in row.keys)
            if (row[id] == r) id,
        ],
    ];

    // Order each row by where its parents sit, so lines cross less. Two
    // sweeps down settle most diagrams.
    for (var sweep = 0; sweep < 2; sweep++) {
      for (var r = 1; r < rows.length; r++) {
        final above = {
          for (final (i, id) in rows[r - 1].indexed) id: i.toDouble(),
        };
        double centre(String id) {
          final ps = [
            for (final p in parents[id] ?? const <String>[]) ?above[p],
          ];
          return ps.isEmpty ? 1e9 : ps.reduce((a, b) => a + b) / ps.length;
        }

        final original = {for (final (i, id) in rows[r].indexed) id: i};
        rows[r].sort((a, b) {
          final c = centre(a).compareTo(centre(b));
          return c != 0 ? c : original[a]!.compareTo(original[b]!);
        });
      }
    }
    return GraphLayout._(rows, chains, back);
  }
}

/// Draws a diagram top-down with branches side by side.
class LayeredGraph extends StatelessWidget {
  const LayeredGraph({super.key, required this.diagram});

  final DiagramBlock diagram;

  static const _nodeH = 44.0;
  static const _rowGap = 48.0;
  static const _gap = 10.0;
  static const _waypointW = 16.0;

  @override
  Widget build(BuildContext context) {
    if (diagram.nodes.isEmpty) return const SizedBox();
    final layout = GraphLayout.of(diagram);
    final loops = layout.backEdges.length;
    // Room on the right for loop lines, 10 px apart.
    final laneSpace = loops == 0 ? 0.0 : 18.0 + 10.0 * loops;
    final rowCount = layout.rows.length;
    final height = rowCount * _nodeH + (rowCount - 1) * _rowGap;

    return LayoutBuilder(
      builder: (context, box) {
        final usable = box.maxWidth - laneSpace;
        final rects = <String, Rect>{};
        for (final (r, row) in layout.rows.indexed) {
          final real = row.where((id) => !GraphLayout.isWaypoint(id)).length;
          final ways = row.length - real;
          final free = usable - (row.length - 1) * _gap - ways * _waypointW;
          final nodeW = real == 0 ? 0.0 : math.min(150.0, free / real);
          final total =
              real * nodeW + ways * _waypointW + (row.length - 1) * _gap;
          var x = (usable - total) / 2;
          final y = r * (_nodeH + _rowGap);
          for (final id in row) {
            final wdt = GraphLayout.isWaypoint(id) ? _waypointW : nodeW;
            rects[id] = Rect.fromLTWH(x, y, wdt, _nodeH);
            x += wdt + _gap;
          }
        }

        return SizedBox(
          height: height,
          width: box.maxWidth,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: _EdgePainter(
                    layout: layout,
                    rects: rects,
                    laneStart: usable + 10,
                    line: AppColors.borderStrong,
                    arrow: AppColors.muted,
                    labelBg: AppColors.surface,
                    labelStyle: TextStyle(
                      color: AppColors.muted,
                      fontSize: 10.5,
                    ),
                  ),
                ),
              ),
              for (final n in diagram.nodes)
                if (rects[n.id] case final rect?)
                  Positioned.fromRect(rect: rect, child: _Node(n)),
            ],
          ),
        );
      },
    );
  }
}

class _Node extends StatelessWidget {
  const _Node(this.node);
  final DiagramNode node;

  @override
  Widget build(BuildContext context) {
    return Container(
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: node.emphasis ? AppColors.accent : AppColors.fill,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: node.emphasis ? AppColors.accent : AppColors.border,
        ),
      ),
      child: Text(
        node.label,
        textAlign: TextAlign.center,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 12.5,
          height: 1.2,
          fontWeight: node.emphasis ? FontWeight.w700 : FontWeight.w600,
          color: node.emphasis ? AppColors.onAccent : AppColors.ink,
        ),
      ),
    );
  }
}

class _EdgePainter extends CustomPainter {
  _EdgePainter({
    required this.layout,
    required this.rects,
    required this.laneStart,
    required this.line,
    required this.arrow,
    required this.labelBg,
    required this.labelStyle,
  });

  final GraphLayout layout;
  final Map<String, Rect> rects;
  final double laneStart;
  final Color line;
  final Color arrow;
  final Color labelBg;
  final TextStyle labelStyle;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = Paint()
      ..color = line
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    final head = Paint()..color = arrow;
    final labels = <(String, Offset, TextAlign)>[];

    // Forward edges: down through any waypoints, bending smoothly.
    for (final MapEntry(key: e, value: chain) in layout.chains.entries) {
      if (layout.backEdges.contains(e)) continue;
      final points = <Offset>[
        rects[chain.first]!.bottomCenter,
        for (final id in chain.sublist(1, chain.length - 1)) rects[id]!.center,
        rects[chain.last]!.topCenter - const Offset(0, 2),
      ];
      final path = Path()..moveTo(points.first.dx, points.first.dy);
      for (var i = 1; i < points.length; i++) {
        final a = points[i - 1], b = points[i];
        final bend = (b.dy - a.dy) / 2;
        path.cubicTo(a.dx, a.dy + bend, b.dx, b.dy - bend, b.dx, b.dy);
      }
      canvas.drawPath(path, stroke);
      _arrow(canvas, points.last, const Offset(0, 1), head);
      if (e.label case final l? when l.isNotEmpty) {
        // On the first stretch, just under the start box.
        final a = points[0], b = points[1];
        labels.add((l, Offset.lerp(a, b, 0.45)!, TextAlign.center));
      }
    }

    // Loops: out of the right side, up a lane, into the right side. The
    // label sits on the short line going into the target box.
    for (final (i, e) in layout.backEdges.indexed) {
      final a = rects[e.from]!, b = rects[e.to]!;
      final lane = laneStart + 10.0 * i;
      final start = a.centerRight + Offset(0, 6 - 4.0 * i);
      final end = b.centerRight + Offset(2, -6 + 4.0 * i);
      canvas.drawPath(
        Path()
          ..moveTo(start.dx, start.dy)
          ..lineTo(lane - 6, start.dy)
          ..quadraticBezierTo(lane, start.dy, lane, start.dy - 6)
          ..lineTo(lane, end.dy + 6)
          ..quadraticBezierTo(lane, end.dy, lane - 6, end.dy)
          ..lineTo(end.dx, end.dy),
        stroke,
      );
      _arrow(canvas, end, const Offset(-1, 0), head);
      if (e.label case final l? when l.isNotEmpty) {
        labels.add((
          l,
          // On the line leaving the source box: loops start from different
          // boxes, so their labels never stack.
          Offset((start.dx + lane) / 2, start.dy - 9),
          TextAlign.center,
        ));
      }
    }

    for (final (text, at, _) in labels) {
      _label(canvas, text, at, size.width);
    }
  }

  void _arrow(Canvas canvas, Offset tip, Offset dir, Paint paint) {
    final back = tip - dir * 8;
    final side = Offset(-dir.dy, dir.dx) * 4.5;
    canvas.drawPath(
      Path()
        ..moveTo(tip.dx, tip.dy)
        ..lineTo(back.dx + side.dx, back.dy + side.dy)
        ..lineTo(back.dx - side.dx, back.dy - side.dy)
        ..close(),
      paint,
    );
  }

  void _label(Canvas canvas, String text, Offset at, double maxWidth) {
    final tp = TextPainter(
      text: TextSpan(text: text, style: labelStyle),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: 96);
    final dx = (at.dx - tp.width / 2)
        .clamp(0.0, math.max(0.0, maxWidth - tp.width))
        .toDouble();
    final r = Rect.fromLTWH(
      dx - 4,
      at.dy - tp.height / 2 - 1,
      tp.width + 8,
      tp.height + 2,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(r, const Radius.circular(4)),
      Paint()..color = labelBg,
    );
    tp.paint(canvas, Offset(dx, at.dy - tp.height / 2));
  }

  @override
  bool shouldRepaint(_EdgePainter old) => true;
}
