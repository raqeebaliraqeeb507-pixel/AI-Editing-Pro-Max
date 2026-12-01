import 'package:ffmpeg_kit_flutter_new/ffprobe_kit.dart';
import 'models/timeline.dart';

class MediaInfo {
  final int durationMs;
  final bool hasAudio, isImage;
  const MediaInfo({required this.durationMs, required this.hasAudio, required this.isImage});
}

class MediaProbe {
  static const _img = {'jpg', 'jpeg', 'png', 'webp', 'heic', 'heif', 'gif', 'bmp'};

  static bool looksLikeImage(String path) =>
      _img.contains(path.split('.').last.toLowerCase());

  static Future<MediaInfo> probe(String path) async {
    if (looksLikeImage(path)) {
      return const MediaInfo(durationMs: 3000, hasAudio: false, isImage: true);
    }
    final session = await FFprobeKit.getMediaInformation(path);
    final info = session.getMediaInformation();
    final secs = double.tryParse(info?.getDuration() ?? '') ?? 0;
    final streams = info?.getStreams() ?? const [];
    final hasAudio = streams.any((s) => s.getType() == 'audio');
    return MediaInfo(durationMs: (secs * 1000).round(), hasAudio: hasAudio, isImage: false);
  }
}

TimelineClip clipFromMedia(String path, MediaInfo m, TrackType type) =>
    TimelineClip(
      id: newId(),
      type: type,
      sourcePath: path,
      isImage: m.isImage,
      hasAudio: m.hasAudio || type == TrackType.audio,
      sourceDurationMs: m.isImage ? 3600000 : m.durationMs,
      outMs: m.isImage ? 3000 : m.durationMs,
    );
