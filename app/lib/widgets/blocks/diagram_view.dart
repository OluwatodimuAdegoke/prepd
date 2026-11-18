import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../models/models.dart';
import '../../theme/app_colors.dart';
import 'layered_graph.dart';

/// Lays out a [DiagramBlock] by its preset. A simple stand-in for the full
/// node editor (vyuh_node_flow plus auto layout) that comes later; the data
/// shape is the same, so swapping the renderer won't touch notes.
class DiagramView extends StatelessWidget {
  const DiagramView({super.key, required this.diagram});

  final DiagramBlock diagram;

  @override
  Widget build(BuildContext context) {
    final outline = diagram.outline;
    return Semantics(
      label:
          '${diagram.preset.label}: ${diagram.title}. '
          '${diagram.nodes.map((n) => n.label).join(', ')}. ${outline.join('. ')}',
      child: ExcludeSemantics(
        child: switch (diagram.preset) {
          DiagramPreset.cycle => _Cycle(diagram),
          DiagramPreset.stack => _Stack(diagram),
          // Flowcharts, state diagrams, hierarchies and mind maps all read
          // top-down, branching sideways.
          _ => LayeredGraph(diagram: diagram),
        },
      ),
    );
  }
}

class NodeChip extends StatelessWidget {
  const NodeChip(this.node, {super.key, this.round = false, this.wide = false});

  final DiagramNode node;
  final bool round;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: wide ? double.infinity : null,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: node.emphasis ? AppColors.accent : AppColors.fill,
        borderRadius: BorderRadius.circular(round ? 99 : 10),
      ),
      child: Text(
        node.label,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 13,
          fontWeight: node.emphasis ? FontWeight.w700 : FontWeight.w600,
          color: node.emphasis ? AppColors.onAccent : AppColors.ink,
        ),
      ),
    );
  }
}

/// Follows edges from the first node with nothing pointing at it.
List<DiagramNode> _chain(DiagramBlock d) {
  final targets = d.edges.map((e) => e.to).toSet();
  final start = d.nodes.firstWhere(
    (n) => !targets.contains(n.id),
    orElse: () => d.nodes.first,
  );
  final out = <DiagramNode>[start];
  final seen = {start.id};
  var current = start.id;
  while (true) {
    final next = d.edges.where(
      (e) => e.from == current && !seen.contains(e.to),
    );
    if (next.isEmpty) break;
    final node = d.node(next.first.to);
    if (node == null) break;
    out.add(node);
    seen.add(node.id);
    current = node.id;
  }
  for (final n in d.nodes) {
    if (!seen.contains(n.id)) out.add(n);
  }
  return out;
}

class _Cycle extends StatelessWidget {
  const _Cycle(this.d);
  final DiagramBlock d;

  @override
  Widget build(BuildContext context) {
    final nodes = _chain(d);
    return SizedBox(
      height: 190,
      child: LayoutBuilder(
        builder: (context, box) {
          final cx = box.maxWidth / 2;
          const cy = 95.0;
          final r = math.min(box.maxWidth / 2 - 50, 70.0);
          return Stack(
            children: [
              Positioned.fill(
                child: CustomPaint(painter: _RingPainter(Offset(cx, cy), r)),
              ),
              for (var i = 0; i < nodes.length; i++)
                () {
                  final a = -math.pi / 2 + 2 * math.pi * i / nodes.length;
                  return Positioned(
                    left: cx + r * math.cos(a) - 50,
                    top: cy + r * math.sin(a) - 18,
                    width: 100,
                    child: Center(child: NodeChip(nodes[i], round: true)),
                  );
                }(),
            ],
          );
        },
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.c, this.r);
  final Offset c;
  final double r;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = AppColors.borderStrong
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas.drawCircle(c, r, p);
    // Arrowheads show the direction (clockwise).
    for (final a in [0.25, 0.75, 1.25, 1.75]) {
      final ang = a * math.pi;
      final pt = c + Offset(math.cos(ang), math.sin(ang)) * r;
      final dir = Offset(-math.sin(ang), math.cos(ang));
      final back = pt - dir * 8;
      final side = Offset(-dir.dy, dir.dx) * 5;
      final path = Path()
        ..moveTo(pt.dx, pt.dy)
        ..lineTo(back.dx + side.dx, back.dy + side.dy)
        ..lineTo(back.dx - side.dx, back.dy - side.dy)
        ..close();
      canvas.drawPath(path, Paint()..color = AppColors.muted);
    }
  }

  @override
  bool shouldRepaint(covariant _RingPainter old) => old.c != c || old.r != r;
}

class _Stack extends StatelessWidget {
  const _Stack(this.d);
  final DiagramBlock d;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (final n in d.nodes)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: NodeChip(n, wide: true),
          ),
      ],
    );
  }
}
