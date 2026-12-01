import '../../core/config/app_config.dart';
import 'models/presets.dart';
import 'models/timeline.dart';

/// Turns an [EditTimeline] into one FFmpeg invocation (argument list, so no
/// shell-quoting problems). Canvas is 9:16. Video-track clips are concatenated
/// (gaps become black), audio-track clips are mixed in, effects and text are
/// timed overlays, and the free-tier watermark is the very last filter.
///
/// Known v1 limits: keyframes are preview-only (not baked into the export yet);
/// text uses the bundled font, so Latin glyphs only.
class TimelineRenderer {
  static const fps = 30;
  static String _s(int ms) => (ms / 1000).toStringAsFixed(3);

  static List<String> _atempo(double speed) {
    final parts = <String>[];
    var s = speed;
    while (s < 0.5) {
      parts.add('atempo=0.5');
      s /= 0.5;
    }
    while (s > 2.0) {
      parts.add('atempo=2.0');
      s /= 2.0;
    }
    if ((s - 1).abs() > 0.001) parts.add('atempo=${s.toStringAsFixed(4)}');
    return parts;
  }

  static String _esc(String t) => t
      .replaceAll('\\', '')
      .replaceAll("'", '\u2019')
      .replaceAll('%', r'\%')
      .replaceAll('\n', ' ');

  static List<String> buildArgs({
    required EditTimeline timeline,
    required String output,
    required bool watermark,
    required String fontFile,
    int height = 1920,
  }) {
    final h = height;
    final w = ((h * 9 / 16) / 2).round() * 2;
    final vClips = [...timeline.track(TrackType.video).clips]
      ..sort((a, b) => a.startMs.compareTo(b.startMs));
    if (vClips.isEmpty) throw StateError('Add a video or photo before exporting.');

    final args = <String>['-y'];
    final fc = <String>[];
    final concat = StringBuffer();
    var input = 0, seg = 0, cursor = 0;

    String silence(int ms) =>
        'anullsrc=r=44100:cl=stereo,atrim=duration=${_s(ms)},asetpts=PTS-STARTPTS';

    for (final c in vClips) {
      if (c.sourcePath == null) throw StateError('A template slot still needs media.');
      final gap = c.startMs - cursor;
      if (gap > 30) {
        fc.add('color=c=black:s=${w}x$h:r=$fps:d=${_s(gap)},format=yuv420p,setsar=1[v$seg]');
        fc.add('${silence(gap)}[a$seg]');
        concat.write('[v$seg][a$seg]');
        seg++;
      }
      if (c.isImage) {
        args.addAll(['-loop', '1', '-framerate', '$fps', '-t', _s(c.outMs - c.inMs), '-i', c.sourcePath!]);
      } else {
        args.addAll(['-ss', _s(c.inMs), '-t', _s(c.outMs - c.inMs), '-i', c.sourcePath!]);
      }
      final preset = visualPresetById(c.preset);
      final vf = [
        'scale=$w:$h:force_original_aspect_ratio=decrease',
        'pad=$w:$h:(ow-iw)/2:(oh-ih)/2:black',
        'setsar=1',
        'fps=$fps',
        'setpts=(PTS-STARTPTS)/${c.speed.toStringAsFixed(4)}',
        if (preset != null) preset.ffmpeg,
        'format=yuv420p',
      ];
      fc.add('[$input:v]${vf.join(',')}[v$seg]');
      if (!c.isImage && c.hasAudio) {
        final af = [
          'aresample=44100',
          'aformat=channel_layouts=stereo',
          ..._atempo(c.speed),
          'volume=${c.volume.toStringAsFixed(2)}',
          'asetpts=PTS-STARTPTS',
        ];
        fc.add('[$input:a]${af.join(',')}[a$seg]');
      } else {
        fc.add('${silence(c.durationMs)}[a$seg]');
      }
      concat.write('[v$seg][a$seg]');
      seg++;
      input++;
      cursor = c.endMs;
    }
    fc.add('${concat}concat=n=$seg:v=1:a=1[vcat][acat]');

    // Effects, then text, then watermark (last, so nothing can cover it).
    var v = 'vcat', n = 0;
    final effects = timeline.track(TrackType.effect).clips;
    for (final e in effects) {
      final p = effectPresetById(e.preset);
      if (p == null) continue;
      final out = 'fx${n++}';
      fc.add('[$v]${p.ffmpegFor(_s(e.startMs), _s(e.endMs))}[$out]');
      v = out;
    }
    for (final t in timeline.track(TrackType.text).clips) {
      if ((t.text ?? '').trim().isEmpty) continue;
      final out = 'tx${n++}';
      fc.add("[$v]drawtext=fontfile='$fontFile':text='${_esc(t.text!)}'"
          ':fontsize=h*0.05:fontcolor=white:borderw=3:bordercolor=black@0.6'
          ":x=(w-text_w)/2:y=h*0.75-text_h/2:enable='between(t,${_s(t.startMs)},${_s(t.endMs)})'[$out]");
      v = out;
    }
    if (watermark) {
      fc.add("[$v]drawtext=fontfile='$fontFile':text='${_esc(AppConfig.watermarkText)}'"
          ':fontsize=h*0.032:fontcolor=white@0.55:shadowcolor=black@0.45:shadowx=1:shadowy=1'
          ':x=w-tw-w*0.03:y=h-th-h*0.03[vout]');
    } else {
      fc.add('[$v]null[vout]');
    }

    // Audio-track clips: delayed to their timeline position and mixed over the main audio.
    var a = 'acat';
    final aClips = timeline.track(TrackType.audio).clips.where((c) => c.sourcePath != null).toList();
    if (aClips.isNotEmpty) {
      final mix = StringBuffer('[acat]');
      for (final c in aClips) {
        args.addAll(['-ss', _s(c.inMs), '-t', _s(c.outMs - c.inMs), '-i', c.sourcePath!]);
        final af = [
          'aresample=44100',
          'aformat=channel_layouts=stereo',
          ..._atempo(c.speed),
          'volume=${c.volume.toStringAsFixed(2)}',
          'adelay=delays=${c.startMs}:all=1',
        ];
        fc.add('[$input:a]${af.join(',')}[m$input]');
        mix.write('[m$input]');
        input++;
      }
      fc.add('${mix}amix=inputs=${aClips.length + 1}:duration=first:normalize=0[aout]');
      a = 'aout';
    }

    return [
      ...args,
      '-filter_complex', fc.join(';'),
      '-map', '[vout]', '-map', '[$a]',
      '-c:v', 'libx264', '-preset', 'veryfast', '-crf', '20', '-pix_fmt', 'yuv420p',
      '-r', '$fps', '-c:a', 'aac', '-b:a', '160k', '-movflags', '+faststart',
      output,
    ];
  }
}
