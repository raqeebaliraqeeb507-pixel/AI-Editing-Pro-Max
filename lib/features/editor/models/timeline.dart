import 'package:uuid/uuid.dart';

const _uuid = Uuid();
String newId() => _uuid.v4();

enum TrackType { video, audio, text, effect }

/// Keyframe values are relative to the owning clip. [timeMs] is measured from
/// the clip's start on the timeline. x/y are -1..1 (fraction of half-frame).
class Keyframe {
  final int timeMs;
  final double scale, opacity, x, y, rotation;
  const Keyframe({
    required this.timeMs,
    this.scale = 1,
    this.opacity = 1,
    this.x = 0,
    this.y = 0,
    this.rotation = 0,
  });
  static const identity = Keyframe(timeMs: 0);

  Keyframe copyWith({int? timeMs}) => Keyframe(
      timeMs: timeMs ?? this.timeMs,
      scale: scale, opacity: opacity, x: x, y: y, rotation: rotation);

  Map<String, dynamic> toJson() =>
      {'t': timeMs, 's': scale, 'o': opacity, 'x': x, 'y': y, 'r': rotation};
  factory Keyframe.fromJson(Map<String, dynamic> j) => Keyframe(
        timeMs: j['t'] as int,
        scale: (j['s'] as num).toDouble(),
        opacity: (j['o'] as num).toDouble(),
        x: (j['x'] as num).toDouble(),
        y: (j['y'] as num).toDouble(),
        rotation: (j['r'] as num).toDouble(),
      );

  static Keyframe lerp(Keyframe a, Keyframe b, double t) {
    double l(double p, double q) => p + (q - p) * t;
    return Keyframe(
      timeMs: (a.timeMs + (b.timeMs - a.timeMs) * t).round(),
      scale: l(a.scale, b.scale),
      opacity: l(a.opacity, b.opacity),
      x: l(a.x, b.x),
      y: l(a.y, b.y),
      rotation: l(a.rotation, b.rotation),
    );
  }
}

class TimelineClip {
  final String id;
  final TrackType type;
  final String? sourcePath; // local path, or 'remote:<url>' inside templates
  final bool isImage, hasAudio;
  final int sourceDurationMs; // how far the clip can be extended
  final int startMs;          // position on the timeline
  final int inMs, outMs;      // trimmed range inside the source
  final double speed;
  final String? preset;       // filter id (video) or effect id (effect clip)
  final String? text;
  final double volume;
  final List<Keyframe> keyframes;
  final bool isPlaceholder;   // template slot waiting for user media
  final int? slotIndex;

  const TimelineClip({
    required this.id,
    required this.type,
    this.sourcePath,
    this.isImage = false,
    this.hasAudio = false,
    this.sourceDurationMs = 3600000,
    this.startMs = 0,
    this.inMs = 0,
    required this.outMs,
    this.speed = 1,
    this.preset,
    this.text,
    this.volume = 1,
    this.keyframes = const [],
    this.isPlaceholder = false,
    this.slotIndex,
  });

  int get durationMs => ((outMs - inMs) / speed).round();
  int get endMs => startMs + durationMs;

  TimelineClip copyWith({
    String? id,
    String? sourcePath,
    bool clearSource = false,
    bool? isImage,
    bool? hasAudio,
    int? sourceDurationMs,
    int? startMs,
    int? inMs,
    int? outMs,
    double? speed,
    String? preset,
    bool clearPreset = false,
    String? text,
    double? volume,
    List<Keyframe>? keyframes,
    bool? isPlaceholder,
    int? slotIndex,
  }) =>
      TimelineClip(
        id: id ?? this.id,
        type: type,
        sourcePath: clearSource ? null : (sourcePath ?? this.sourcePath),
        isImage: isImage ?? this.isImage,
        hasAudio: hasAudio ?? this.hasAudio,
        sourceDurationMs: sourceDurationMs ?? this.sourceDurationMs,
        startMs: startMs ?? this.startMs,
        inMs: inMs ?? this.inMs,
        outMs: outMs ?? this.outMs,
        speed: speed ?? this.speed,
        preset: clearPreset ? null : (preset ?? this.preset),
        text: text ?? this.text,
        volume: volume ?? this.volume,
        keyframes: keyframes ?? this.keyframes,
        isPlaceholder: isPlaceholder ?? this.isPlaceholder,
        slotIndex: slotIndex ?? this.slotIndex,
      );

  Keyframe sampleAt(int relMs) {
    if (keyframes.isEmpty) return Keyframe.identity;
    final ks = [...keyframes]..sort((a, b) => a.timeMs.compareTo(b.timeMs));
    if (relMs <= ks.first.timeMs) return ks.first;
    if (relMs >= ks.last.timeMs) return ks.last;
    for (var i = 0; i < ks.length - 1; i++) {
      final a = ks[i], b = ks[i + 1];
      if (relMs >= a.timeMs && relMs <= b.timeMs) {
        final span = b.timeMs - a.timeMs;
        return Keyframe.lerp(a, b, span == 0 ? 0 : (relMs - a.timeMs) / span);
      }
    }
    return ks.last;
  }

  Map<String, dynamic> toJson() => {
        'id': id, 'type': type.name, 'src': sourcePath, 'img': isImage,
        'aud': hasAudio, 'srcDur': sourceDurationMs, 'start': startMs,
        'in': inMs, 'out': outMs, 'speed': speed, 'preset': preset,
        'text': text, 'vol': volume,
        'kf': keyframes.map((k) => k.toJson()).toList(),
        'ph': isPlaceholder, 'slot': slotIndex,
      };

  factory TimelineClip.fromJson(Map<String, dynamic> j) => TimelineClip(
        id: j['id'] as String,
        type: TrackType.values.byName(j['type'] as String),
        sourcePath: j['src'] as String?,
        isImage: j['img'] as bool? ?? false,
        hasAudio: j['aud'] as bool? ?? false,
        sourceDurationMs: j['srcDur'] as int? ?? 3600000,
        startMs: j['start'] as int,
        inMs: j['in'] as int,
        outMs: j['out'] as int,
        speed: (j['speed'] as num?)?.toDouble() ?? 1,
        preset: j['preset'] as String?,
        text: j['text'] as String?,
        volume: (j['vol'] as num?)?.toDouble() ?? 1,
        keyframes: [
          for (final k in (j['kf'] as List? ?? const []))
            Keyframe.fromJson(Map<String, dynamic>.from(k as Map))
        ],
        isPlaceholder: j['ph'] as bool? ?? false,
        slotIndex: j['slot'] as int?,
      );
}

class EditTrack {
  final String id;
  final TrackType type;
  final List<TimelineClip> clips;
  const EditTrack(this.id, this.type, this.clips);
}

class EditTimeline {
  final List<EditTrack> tracks;
  const EditTimeline(this.tracks);

  factory EditTimeline.empty() => const EditTimeline([
        EditTrack('video', TrackType.video, []),
        EditTrack('audio', TrackType.audio, []),
        EditTrack('text', TrackType.text, []),
        EditTrack('effect', TrackType.effect, []),
      ]);

  EditTrack track(TrackType t) => tracks.firstWhere((x) => x.type == t);
  Iterable<TimelineClip> get allClips => tracks.expand((t) => t.clips);

  TimelineClip? find(String id) {
    for (final c in allClips) {
      if (c.id == id) return c;
    }
    return null;
  }

  /// Length of the final video = end of the last video-track clip.
  int get totalMs {
    final v = track(TrackType.video).clips;
    final src = v.isNotEmpty ? v : allClips.toList();
    var m = 0;
    for (final c in src) {
      if (c.endMs > m) m = c.endMs;
    }
    return m;
  }

  List<TimelineClip> get slots => track(TrackType.video)
      .clips
      .where((c) => c.isPlaceholder)
      .toList()
    ..sort((a, b) => (a.slotIndex ?? 0).compareTo(b.slotIndex ?? 0));

  EditTimeline mapClip(String id, TimelineClip Function(TimelineClip) f) =>
      EditTimeline([
        for (final t in tracks)
          EditTrack(t.id, t.type,
              [for (final c in t.clips) c.id == id ? f(c) : c])
      ]);

  EditTimeline mapTrack(
          TrackType type, List<TimelineClip> Function(List<TimelineClip>) f) =>
      EditTimeline([
        for (final t in tracks)
          t.type == type ? EditTrack(t.id, t.type, f(t.clips)) : t
      ]);

  EditTimeline add(TimelineClip c) => mapTrack(c.type, (l) => [...l, c]);

  EditTimeline remove(String id) => EditTimeline([
        for (final t in tracks)
          EditTrack(t.id, t.type, [for (final c in t.clips) if (c.id != id) c])
      ]);

  Map<String, dynamic> toJson() => {
        'tracks': [
          for (final t in tracks)
            {
              'id': t.id,
              'type': t.type.name,
              'clips': t.clips.map((c) => c.toJson()).toList()
            }
        ]
      };

  factory EditTimeline.fromJson(Map<String, dynamic> j) {
    final parsed = <EditTrack>[
      for (final t in (j['tracks'] as List))
        EditTrack(
          (t as Map)['id'] as String,
          TrackType.values.byName(t['type'] as String),
          [
            for (final c in (t['clips'] as List))
              TimelineClip.fromJson(Map<String, dynamic>.from(c as Map))
          ],
        )
    ];
    // Guarantee all four lanes exist.
    for (final type in TrackType.values) {
      if (!parsed.any((t) => t.type == type)) {
        parsed.add(EditTrack(type.name, type, const []));
      }
    }
    return EditTimeline(parsed);
  }
}

class Project {
  final String id;
  final String title;
  final EditTimeline timeline;
  const Project({required this.id, required this.title, required this.timeline});

  factory Project.blank() =>
      Project(id: newId(), title: 'Untitled project', timeline: EditTimeline.empty());

  Project copyWith({String? title, EditTimeline? timeline}) => Project(
      id: id, title: title ?? this.title, timeline: timeline ?? this.timeline);
}
