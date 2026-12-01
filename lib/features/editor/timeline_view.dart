import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_theme.dart';
import 'editor_controller.dart';
import 'models/timeline.dart';

const double kLabelW = 40, kTrackH = 50, kRulerH = 26;

Color trackColor(TrackType t) => switch (t) {
      TrackType.video => const Color(0xFF5B45D6),
      TrackType.audio => const Color(0xFF1F9C8B),
      TrackType.text => const Color(0xFFC98A1B),
      TrackType.effect => const Color(0xFFB5467A),
    };

IconData trackIcon(TrackType t) => switch (t) {
      TrackType.video => Icons.videocam_outlined,
      TrackType.audio => Icons.graphic_eq,
      TrackType.text => Icons.title,
      TrackType.effect => Icons.auto_awesome,
    };

class TimelineView extends ConsumerStatefulWidget {
  const TimelineView({super.key});
  @override
  ConsumerState<TimelineView> createState() => _TimelineViewState();
}

class _TimelineViewState extends ConsumerState<TimelineView> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final data = ref.watch(editorProvider.select((s) => (s.project.timeline, s.selectedId, s.pxPerSec)));
    final tl = data.$1;
    final selectedId = data.$2;
    final pxPerMs = data.$3 / 1000;
    final ctrl = ref.read(editorProvider.notifier);
    final width = MediaQuery.of(context).size.width - kLabelW;
    final contentW = math.max(width, (tl.totalMs + 5000) * pxPerMs + 80);

    // Keep the playhead visible during playback.
    ref.listen<int>(editorProvider.select((s) => s.playheadMs), (_, ms) {
      if (!ref.read(editorProvider).playing || !_scroll.hasClients) return;
      final x = ms * pxPerMs;
      final off = _scroll.offset, vw = _scroll.position.viewportDimension;
      if (x > off + vw - 40 || x < off) {
        _scroll.jumpTo((x - vw / 3).clamp(0, _scroll.position.maxScrollExtent).toDouble());
      }
    });

    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Column(children: [
        const SizedBox(width: kLabelW, height: kRulerH),
        for (final t in tl.tracks)
          SizedBox(
              width: kLabelW,
              height: kTrackH,
              child: Icon(trackIcon(t.type), size: 18, color: Palette.muted)),
      ]),
      Expanded(
        child: SingleChildScrollView(
          controller: _scroll,
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: contentW,
            height: kRulerH + kTrackH * tl.tracks.length,
            child: Stack(children: [
              Column(children: [
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: (d) => ctrl.setPlayhead((d.localPosition.dx / pxPerMs).round()),
                  onHorizontalDragUpdate: (d) => ctrl.setPlayhead((d.localPosition.dx / pxPerMs).round()),
                  child: CustomPaint(
                      size: Size(contentW, kRulerH), painter: _RulerPainter(pxPerMs: pxPerMs)),
                ),
                for (final t in tl.tracks)
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => ctrl.select(null),
                    child: Container(
                      height: kTrackH,
                      width: contentW,
                      decoration: const BoxDecoration(
                          border: Border(top: BorderSide(color: Palette.line, width: 0.5))),
                      child: Stack(children: [
                        for (final c in t.clips)
                          _ClipTile(
                              key: ValueKey(c.id),
                              clip: c,
                              pxPerMs: pxPerMs,
                              selected: c.id == selectedId),
                      ]),
                    ),
                  ),
              ]),
              Consumer(builder: (context, ref, _) {
                final ms = ref.watch(editorProvider.select((s) => s.playheadMs));
                return Positioned(
                  left: ms * pxPerMs - 1,
                  top: 0,
                  bottom: 0,
                  child: IgnorePointer(child: Container(width: 2, color: Colors.white)),
                );
              }),
            ]),
          ),
        ),
      ),
    ]);
  }
}

class _ClipTile extends ConsumerStatefulWidget {
  final TimelineClip clip;
  final double pxPerMs;
  final bool selected;
  const _ClipTile({super.key, required this.clip, required this.pxPerMs, required this.selected});
  @override
  ConsumerState<_ClipTile> createState() => _ClipTileState();
}

class _ClipTileState extends ConsumerState<_ClipTile> {
  int _origStart = 0, _origIn = 0, _origOut = 0;
  double _dx = 0;

  String get _label {
    final c = widget.clip;
    if (c.isPlaceholder) return 'Slot ${(c.slotIndex ?? 0) + 1}';
    if (c.type == TrackType.text) return c.text ?? 'Text';
    if (c.type == TrackType.effect) return c.preset ?? 'Effect';
    final path = c.sourcePath;
    return path == null ? 'Clip' : path.split('/').last;
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.clip;
    final ctrl = ref.read(editorProvider.notifier);
    final w = math.max(18.0, c.durationMs * widget.pxPerMs);
    final color = trackColor(c.type);

    return Positioned(
      left: c.startMs * widget.pxPerMs,
      top: 4,
      width: w,
      height: kTrackH - 8,
      child: Stack(clipBehavior: Clip.none, children: [
        Positioned.fill(
          child: GestureDetector(
            onTap: () => ctrl.select(c.id),
            onLongPressStart: (_) {
              ctrl.select(c.id);
              ctrl.checkpoint();
              _origStart = c.startMs;
            },
            onLongPressMoveUpdate: (d) =>
                ctrl.moveClip(c.id, _origStart + (d.offsetFromOrigin.dx / widget.pxPerMs).round()),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              alignment: Alignment.centerLeft,
              decoration: BoxDecoration(
                color: color.withOpacity(c.isPlaceholder ? 0.35 : 0.9),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                    color: widget.selected ? Colors.white : Colors.transparent, width: 2),
              ),
              child: Row(children: [
                Expanded(
                    child: Text(_label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600))),
                if (c.speed != 1)
                  Text('${c.speed.toStringAsFixed(c.speed % 1 == 0 ? 0 : 2)}x',
                      style: const TextStyle(fontSize: 10)),
                if (c.keyframes.isNotEmpty) const Icon(Icons.diamond, size: 10),
              ]),
            ),
          ),
        ),
        if (widget.selected) ...[
          _handle(left: true, ctrl: ctrl),
          _handle(left: false, ctrl: ctrl),
        ],
      ]),
    );
  }

  Widget _handle({required bool left, required EditorController ctrl}) {
    final c = widget.clip;
    return Positioned(
      left: left ? -7 : null,
      right: left ? null : -7,
      top: 0,
      bottom: 0,
      width: 18,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragStart: (_) {
          ctrl.checkpoint();
          _dx = 0;
          _origIn = c.inMs;
          _origOut = c.outMs;
        },
        onHorizontalDragUpdate: (d) {
          _dx += d.delta.dx;
          final srcDelta = (_dx / widget.pxPerMs * c.speed).round();
          left ? ctrl.trimStart(c.id, _origIn + srcDelta) : ctrl.trimEnd(c.id, _origOut + srcDelta);
        },
        child: Center(
          child: Container(
            width: 6,
            height: 26,
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(3)),
          ),
        ),
      ),
    );
  }
}

class _RulerPainter extends CustomPainter {
  final double pxPerMs;
  _RulerPainter({required this.pxPerMs});

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()..color = Palette.muted..strokeWidth = 1;
    final stepSec = pxPerMs * 1000 >= 80 ? 1 : (pxPerMs * 1000 >= 40 ? 2 : 5);
    for (var s = 0; s * 1000 * pxPerMs < size.width; s += stepSec) {
      final x = s * 1000 * pxPerMs;
      canvas.drawLine(Offset(x, size.height - 8), Offset(x, size.height), line);
      final tp = TextPainter(
        text: TextSpan(
            text: '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}',
            style: const TextStyle(color: Palette.muted, fontSize: 9)),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(x + 3, 4));
    }
  }

  @override
  bool shouldRepaint(_RulerPainter old) => old.pxPerMs != pxPerMs;
}
