import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:video_player/video_player.dart';
import 'editor_controller.dart';
import 'models/presets.dart';
import 'models/timeline.dart';

/// Live preview: the video-track clip under the playhead (with filter and
/// keyframe transform), active effects, and active text. Audio-track clips are
/// not previewed in v1; they are mixed at export.
class PreviewPane extends ConsumerStatefulWidget {
  const PreviewPane({super.key});
  @override
  ConsumerState<PreviewPane> createState() => _PreviewPaneState();
}

class _SyncReq {
  final TimelineClip? clip;
  final int playhead;
  final bool playing;
  _SyncReq(this.clip, this.playhead, this.playing);
}

class _PreviewPaneState extends ConsumerState<PreviewPane> {
  VideoPlayerController? _vc;
  String? _path;
  bool _busy = false;
  _SyncReq? _next;

  @override
  void dispose() {
    _vc?.dispose();
    super.dispose();
  }

  void _request(_SyncReq r) {
    _next = r;
    if (!_busy) _drain();
  }

  Future<void> _drain() async {
    _busy = true;
    while (_next != null) {
      final n = _next!;
      _next = null;
      try {
        await _apply(n);
      } catch (_) {}
    }
    _busy = false;
  }

  Future<void> _apply(_SyncReq r) async {
    final c = r.clip;
    if (c == null || c.isImage || c.sourcePath == null) {
      if (_vc != null) {
        final old = _vc;
        _path = null;
        if (mounted) setState(() => _vc = null);
        await old?.dispose();
      }
      return;
    }
    if (_path != c.sourcePath) {
      _path = c.sourcePath;
      final ctrl = VideoPlayerController.file(File(c.sourcePath!));
      await ctrl.initialize();
      if (!mounted || _path != c.sourcePath) {
        await ctrl.dispose();
        return;
      }
      final old = _vc;
      setState(() => _vc = ctrl);
      await old?.dispose();
    }
    final v = _vc!;
    final src = c.inMs + ((r.playhead - c.startMs) * c.speed).round();
    await v.setPlaybackSpeed(c.speed);
    await v.setVolume(c.volume);
    if (r.playing) {
      if (!v.value.isPlaying) {
        await v.seekTo(Duration(milliseconds: src));
        await v.play();
      } else if ((v.value.position.inMilliseconds - src).abs() > 500) {
        await v.seekTo(Duration(milliseconds: src));
      }
    } else {
      if (v.value.isPlaying) await v.pause();
      await v.seekTo(Duration(milliseconds: src));
    }
  }

  @override
  Widget build(BuildContext context) {
    final st = ref.watch(editorProvider);
    final p = st.playheadMs;
    final tl = st.project.timeline;

    TimelineClip? active(TrackType t) {
      for (final c in tl.track(t).clips) {
        if (p >= c.startMs && p < c.endMs) return c;
      }
      return null;
    }

    final vClip = active(TrackType.video);
    WidgetsBinding.instance.addPostFrameCallback((_) => _request(_SyncReq(vClip, p, st.playing)));

    final empty = tl.track(TrackType.video).clips.isEmpty;
    return ClipRect(
      child: ColoredBox(
        color: Colors.black,
        child: LayoutBuilder(builder: (context, box) {
          Widget? media;
          if (vClip != null) {
            if (vClip.isImage && vClip.sourcePath != null) {
              media = Image.file(File(vClip.sourcePath!), fit: BoxFit.contain,
                  width: box.maxWidth, height: box.maxHeight);
            } else if (_vc != null && _vc!.value.isInitialized) {
              final size = _vc!.value.size;
              media = FittedBox(
                fit: BoxFit.contain,
                child: SizedBox(width: size.width, height: size.height, child: VideoPlayer(_vc!)),
              );
            }
            if (media != null) {
              final preset = visualPresetById(vClip.preset);
              if (preset != null) {
                media = ColorFiltered(colorFilter: preset.colorFilter, child: media);
              }
              final kf = vClip.sampleAt(p - vClip.startMs);
              media = Opacity(
                opacity: kf.opacity.clamp(0.0, 1.0).toDouble(),
                child: Transform.translate(
                  offset: Offset(kf.x * box.maxWidth / 2, kf.y * box.maxHeight / 2),
                  child: Transform.rotate(
                    angle: kf.rotation * math.pi / 180,
                    child: Transform.scale(scale: kf.scale, child: media),
                  ),
                ),
              );
            }
          }

          // Effects over the picture.
          for (final e in tl.track(TrackType.effect).clips) {
            if (p < e.startMs || p >= e.endMs || media == null) continue;
            switch (e.preset) {
              case 'blur':
                media = ImageFiltered(
                    imageFilter: ui.ImageFilter.blur(sigmaX: 6, sigmaY: 6), child: media);
              case 'invert':
                media = ColorFiltered(
                    colorFilter: const ColorFilter.matrix(
                        [-1, 0, 0, 0, 255, 0, -1, 0, 0, 255, 0, 0, -1, 0, 255, 0, 0, 0, 1, 0]),
                    child: media);
              case 'flash':
                media = Stack(fit: StackFit.expand, children: [
                  media,
                  const ColoredBox(color: Color(0x59FFFFFF)),
                ]);
              default:
                break; // grain is export-only
            }
          }

          final texts = tl.track(TrackType.text).clips
              .where((c) => p >= c.startMs && p < c.endMs && (c.text ?? '').isNotEmpty);

          return Stack(fit: StackFit.expand, children: [
            if (media != null) Center(child: media),
            if (empty)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Text('Add a video or photo to start editing',
                      textAlign: TextAlign.center, style: TextStyle(color: Colors.white54)),
                ),
              ),
            for (final t in texts)
              Align(
                alignment: const Alignment(0, 0.5),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Text(
                    t.text!,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: box.maxHeight * 0.05,
                      fontWeight: FontWeight.w700,
                      shadows: const [Shadow(blurRadius: 6, color: Colors.black87)],
                    ),
                  ),
                ),
              ),
          ]);
        }),
      ),
    );
  }
}
