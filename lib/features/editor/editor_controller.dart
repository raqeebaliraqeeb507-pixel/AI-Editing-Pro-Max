import 'dart:async';
import 'dart:math' as math;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'models/timeline.dart';

class EditorState {
  final Project project;
  final String? selectedId;
  final int playheadMs;
  final bool playing;
  final double pxPerSec;
  final int undoDepth;

  const EditorState({
    required this.project,
    this.selectedId,
    this.playheadMs = 0,
    this.playing = false,
    this.pxPerSec = 90,
    this.undoDepth = 0,
  });

  TimelineClip? get selected =>
      selectedId == null ? null : project.timeline.find(selectedId!);

  EditorState copyWith({
    Project? project,
    String? selectedId,
    bool clearSelection = false,
    int? playheadMs,
    bool? playing,
    double? pxPerSec,
    int? undoDepth,
  }) =>
      EditorState(
        project: project ?? this.project,
        selectedId: clearSelection ? null : (selectedId ?? this.selectedId),
        playheadMs: playheadMs ?? this.playheadMs,
        playing: playing ?? this.playing,
        pxPerSec: pxPerSec ?? this.pxPerSec,
        undoDepth: undoDepth ?? this.undoDepth,
      );
}

class EditorController extends StateNotifier<EditorState> {
  EditorController() : super(EditorState(project: Project.blank()));

  static const minClipMs = 200;
  final _undo = <EditTimeline>[];
  Timer? _ticker;

  EditTimeline get _tl => state.project.timeline;

  void load(Project p) {
    _stop();
    _undo.clear();
    state = EditorState(project: p);
  }

  void rename(String title) =>
      state = state.copyWith(project: state.project.copyWith(title: title));

  // ---- history -----------------------------------------------------------
  void checkpoint() {
    _undo.add(_tl);
    if (_undo.length > 50) _undo.removeAt(0);
    state = state.copyWith(undoDepth: _undo.length);
  }

  void _set(EditTimeline t) =>
      state = state.copyWith(project: state.project.copyWith(timeline: t));

  void _commit(EditTimeline t, {String? select}) {
    checkpoint();
    _set(t);
    if (select != null) state = state.copyWith(selectedId: select);
  }

  void undo() {
    if (_undo.isEmpty) return;
    _stop();
    final t = _undo.removeLast();
    _set(t);
    final sel = state.selectedId;
    state = state.copyWith(
      undoDepth: _undo.length,
      clearSelection: sel != null && t.find(sel) == null,
      playheadMs: math.min(state.playheadMs, t.totalMs),
    );
  }

  // ---- transport ---------------------------------------------------------
  void togglePlay() => state.playing ? _stop() : _play();

  void _play() {
    final total = _tl.totalMs;
    if (total == 0) return;
    var base = state.playheadMs >= total ? 0 : state.playheadMs;
    final sw = Stopwatch()..start();
    state = state.copyWith(playing: true, playheadMs: base);
    _ticker = Timer.periodic(const Duration(milliseconds: 33), (_) {
      final next = base + sw.elapsedMilliseconds;
      if (next >= _tl.totalMs) {
        _ticker?.cancel();
        state = state.copyWith(playheadMs: _tl.totalMs, playing: false);
      } else {
        state = state.copyWith(playheadMs: next);
      }
    });
  }

  void _stop() {
    _ticker?.cancel();
    _ticker = null;
    if (state.playing) state = state.copyWith(playing: false);
  }

  void setPlayhead(int ms) {
    _stop();
    state = state.copyWith(playheadMs: ms.clamp(0, math.max(0, _tl.totalMs)).toInt());
  }

  void setZoom(double pxPerSec) =>
      state = state.copyWith(pxPerSec: pxPerSec.clamp(24, 320).toDouble());

  void select(String? id) =>
      state = state.copyWith(selectedId: id, clearSelection: id == null);

  // ---- editing -----------------------------------------------------------
  String addClip(TimelineClip c) {
    final start = c.type == TrackType.video
        ? _tl.track(TrackType.video).clips.fold<int>(0, (m, x) => math.max(m, x.endMs))
        : state.playheadMs;
    final clip = c.copyWith(startMs: start);
    _commit(_tl.add(clip), select: clip.id);
    return clip.id;
  }

  bool _overlapsVideo(String id, int start, int dur) => _tl
      .track(TrackType.video)
      .clips
      .any((o) => o.id != id && start < o.endMs && start + dur > o.startMs);

  /// Live drag: call [checkpoint] once before the drag starts.
  void moveClip(String id, int newStart) {
    final c = _tl.find(id);
    if (c == null) return;
    var s = math.max(0, newStart);
    if (c.type == TrackType.video) {
      final d = c.durationMs;
      for (final o in _tl.track(TrackType.video).clips.where((o) => o.id != id)) {
        if (s < o.endMs && s + d > o.startMs) {
          s = (s + d / 2 < o.startMs + o.durationMs / 2) ? o.startMs - d : o.endMs;
        }
      }
      s = math.max(0, s);
      if (_overlapsVideo(id, s, d)) return;
    }
    _set(_tl.mapClip(id, (x) => x.copyWith(startMs: s)));
  }

  void trimStart(String id, int newIn) {
    final c = _tl.find(id);
    if (c == null) return;
    final minSrc = (minClipMs * c.speed).round();
    final upper = math.max(0, c.outMs - minSrc);
    final inMs = newIn.clamp(0, upper).toInt();
    final start = c.startMs + ((inMs - c.inMs) / c.speed).round();
    if (start < 0) return;
    final dur = ((c.outMs - inMs) / c.speed).round();
    if (c.type == TrackType.video && _overlapsVideo(id, start, dur)) return;
    _set(_tl.mapClip(id, (x) => x.copyWith(inMs: inMs, startMs: start)));
  }

  void trimEnd(String id, int newOut) {
    final c = _tl.find(id);
    if (c == null) return;
    final minOut = c.inMs + (minClipMs * c.speed).round();
    final out = newOut.clamp(minOut, math.max(minOut, c.sourceDurationMs)).toInt();
    final dur = ((out - c.inMs) / c.speed).round();
    if (c.type == TrackType.video && _overlapsVideo(id, c.startMs, dur)) return;
    _set(_tl.mapClip(id, (x) => x.copyWith(outMs: out)));
  }

  /// Precise trim: cut the selected clip's start/end at the playhead.
  void trimToPlayhead({required bool start}) {
    final c = state.selected;
    if (c == null) return;
    final p = state.playheadMs;
    if (p <= c.startMs + minClipMs || p >= c.endMs - minClipMs) return;
    checkpoint();
    final srcAtPlayhead = c.inMs + ((p - c.startMs) * c.speed).round();
    start ? trimStart(c.id, srcAtPlayhead) : trimEnd(c.id, srcAtPlayhead);
  }

  bool split() {
    final c = state.selected;
    if (c == null) return false;
    final p = state.playheadMs;
    if (p <= c.startMs + minClipMs || p >= c.endMs - minClipMs) return false;
    final rel = p - c.startMs;
    final srcSplit = c.inMs + (rel * c.speed).round();
    final left = c.copyWith(
        outMs: srcSplit, keyframes: c.keyframes.where((k) => k.timeMs < rel).toList());
    final right = c.copyWith(
      id: newId(),
      startMs: p,
      inMs: srcSplit,
      keyframes: [
        for (final k in c.keyframes.where((k) => k.timeMs >= rel))
          k.copyWith(timeMs: k.timeMs - rel)
      ],
    );
    _commit(
      _tl.mapTrack(c.type, (l) => [
            for (final x in l)
              if (x.id == c.id) ...[left, right] else x
          ]),
      select: right.id,
    );
    return true;
  }

  void deleteSelected() {
    final c = state.selected;
    if (c == null) return;
    var tl = _tl.remove(c.id);
    if (c.type == TrackType.video) {
      final d = c.durationMs; // ripple: close the gap on the main track
      tl = tl.mapTrack(TrackType.video, (l) => [
            for (final x in l) x.startMs >= c.endMs ? x.copyWith(startMs: x.startMs - d) : x
          ]);
    }
    _commit(tl);
    state = state.copyWith(
        clearSelection: true, playheadMs: math.min(state.playheadMs, tl.totalMs));
  }

  void setSpeed(String id, double speed) {
    final c = _tl.find(id);
    if (c == null) return;
    final sp = speed.clamp(0.25, 4.0).toDouble();
    var tl = _tl.mapClip(id, (x) => x.copyWith(speed: sp));
    if (c.type == TrackType.video) {
      final newDur = ((c.outMs - c.inMs) / sp).round();
      final delta = newDur - c.durationMs;
      tl = tl.mapTrack(TrackType.video, (l) => [
            for (final x in l)
              x.id != id && x.startMs >= c.endMs ? x.copyWith(startMs: x.startMs + delta) : x
          ]);
    }
    _commit(tl);
  }

  void setPreset(String id, String? preset) => _commit(_tl.mapClip(
      id, (x) => x.copyWith(preset: preset, clearPreset: preset == null)));

  void setText(String id, String text) =>
      _commit(_tl.mapClip(id, (x) => x.copyWith(text: text)));

  void upsertKeyframe(Keyframe kf) {
    final c = state.selected;
    if (c == null) return;
    final rel = (state.playheadMs - c.startMs).clamp(0, c.durationMs).toInt();
    final next = [
      for (final k in c.keyframes) if ((k.timeMs - rel).abs() > 50) k,
      Keyframe(
          timeMs: rel, scale: kf.scale, opacity: kf.opacity, x: kf.x, y: kf.y, rotation: kf.rotation),
    ]..sort((a, b) => a.timeMs.compareTo(b.timeMs));
    _commit(_tl.mapClip(c.id, (x) => x.copyWith(keyframes: next)));
  }

  void removeKeyframe(int timeMs) {
    final c = state.selected;
    if (c == null) return;
    _commit(_tl.mapClip(c.id,
        (x) => x.copyWith(keyframes: [for (final k in x.keyframes) if (k.timeMs != timeMs) k])));
  }

  /// Used by AI tools (relight / background removal): swap the source file but
  /// keep the clip's trim length, because the worker only processes that range.
  void replaceMedia(String id, String path, {bool? hasAudio}) {
    final c = _tl.find(id);
    if (c == null) return;
    final len = c.outMs - c.inMs;
    _commit(_tl.mapClip(
        id,
        (x) => x.copyWith(
            sourcePath: path, inMs: 0, outMs: len, sourceDurationMs: len, hasAudio: hasAudio)));
  }

  /// Auto-captions: add many text clips in one undo step.
  void addTextClips(List<({int startMs, int endMs, String text})> segs) {
    if (segs.isEmpty) return;
    var tl = _tl;
    for (final s in segs) {
      tl = tl.add(TimelineClip(
          id: newId(),
          type: TrackType.text,
          text: s.text,
          startMs: s.startMs,
          outMs: math.max(minClipMs, s.endMs - s.startMs)));
    }
    _commit(tl);
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }
}

final editorProvider =
    StateNotifierProvider<EditorController, EditorState>((ref) => EditorController());
