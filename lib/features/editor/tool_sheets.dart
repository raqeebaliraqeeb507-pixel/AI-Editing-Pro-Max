import 'dart:io';
import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import '../../core/theme/app_theme.dart';
import '../../data/providers.dart';
import 'editor_controller.dart';
import 'media_probe.dart';
import 'models/presets.dart';
import 'models/timeline.dart';

const _sheetShape =
    RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20)));

Future<T?> _sheet<T>(BuildContext context, WidgetBuilder b) => showModalBottomSheet<T>(
    context: context, backgroundColor: Palette.surface, shape: _sheetShape, isScrollControlled: true, builder: b);

void toast(BuildContext c, String m) {
  if (c.mounted) ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(m)));
}

// ---------------------------------------------------------------- add media
Future<void> showAddSheet(BuildContext context, WidgetRef ref) {
  final ctrl = ref.read(editorProvider.notifier);

  Future<void> addFromPicker(TrackType type, Future<String?> Function() pick) async {
    Navigator.pop(context);
    try {
      final path = await pick();
      if (path == null) return;
      final info = await MediaProbe.probe(path);
      if (!info.isImage && info.durationMs <= 0) {
        toast(context, 'Could not read that file. Try a different one.');
        return;
      }
      ctrl.addClip(clipFromMedia(path, info, type));
    } catch (e) {
      toast(context, 'Could not add media: $e');
    }
  }

  final picker = ImagePicker();
  Widget tile(IconData i, String t, VoidCallback f) =>
      ListTile(leading: Icon(i, color: Palette.violet), title: Text(t), onTap: f);

  return _sheet(context, (_) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const SizedBox(height: 8),
          tile(Icons.videocam_outlined, 'Video', () => addFromPicker(TrackType.video, () async => (await picker.pickVideo(source: ImageSource.gallery))?.path)),
          tile(Icons.image_outlined, 'Photo', () => addFromPicker(TrackType.video, () async => (await picker.pickImage(source: ImageSource.gallery))?.path)),
          tile(Icons.music_note_outlined, 'Music or audio file', () => addFromPicker(TrackType.audio, () async => (await FilePicker.platform.pickFiles(type: FileType.audio))?.files.single.path)),
          tile(Icons.audiotrack_outlined, 'Extract audio from a video', () => addFromPicker(TrackType.audio, () async {
                final v = await picker.pickVideo(source: ImageSource.gallery);
                if (v == null) return null;
                final dir = await getTemporaryDirectory();
                final out = '${dir.path}/audio_${DateTime.now().millisecondsSinceEpoch}.m4a';
                final s = await FFmpegKit.executeWithArguments(['-y', '-i', v.path, '-vn', '-c:a', 'aac', '-b:a', '192k', out]);
                return ReturnCode.isSuccess(await s.getReturnCode()) && File(out).existsSync() ? out : null;
              })),
          tile(Icons.title, 'Text', () {
            Navigator.pop(context);
            ctrl.addClip(TimelineClip(id: newId(), type: TrackType.text, text: 'Your text', outMs: 2500));
          }),
          tile(Icons.auto_awesome, 'Effect', () {
            Navigator.pop(context);
            ctrl.addClip(TimelineClip(id: newId(), type: TrackType.effect, preset: 'flash', outMs: 1500));
            toast(context, 'Tap Filters / Effects to choose the effect.');
          }),
          const SizedBox(height: 8),
        ]),
      ));
}

// -------------------------------------------------------------------- speed
Future<void> showSpeedSheet(BuildContext context, WidgetRef ref, TimelineClip clip) {
  final ctrl = ref.read(editorProvider.notifier);
  var v = clip.speed;
  return _sheet(context, (_) => StatefulBuilder(builder: (context, set) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Speed: ${v.toStringAsFixed(2)}x', style: Theme.of(context).textTheme.titleMedium),
            Slider(
              value: v, min: 0.25, max: 4, divisions: 15,
              onChanged: (x) => set(() => v = x),
              onChangeEnd: (x) => ctrl.setSpeed(clip.id, x),
            ),
            Wrap(spacing: 8, children: [
              for (final s in [0.5, 1.0, 1.5, 2.0, 3.0])
                ActionChip(label: Text('${s}x'), onPressed: () { set(() => v = s); ctrl.setSpeed(clip.id, s); }),
            ]),
          ]),
        );
      }));
}

// ------------------------------------------------------ filters and effects
Future<void> showFilterSheet(BuildContext context, WidgetRef ref, TimelineClip clip) {
  final isEffect = clip.type == TrackType.effect;
  if (clip.type != TrackType.video && !isEffect) {
    toast(context, 'Filters work on video clips, effects on effect clips.');
    return Future.value();
  }
  final ctrl = ref.read(editorProvider.notifier);
  final items = isEffect
      ? [for (final e in kEffects) (id: e.id, name: e.name, premium: e.premium)]
      : [for (final f in kFilters) (id: f.id, name: f.name, premium: f.premium)];

  return _sheet(context, (sheetCtx) => Consumer(builder: (context, ref, _) {
        final isVip = ref.watch(quotaProvider).valueOrNull?.isVip ?? false;
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 28),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(isEffect ? 'Effects' : 'Filters', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: [
              if (!isEffect)
                ChoiceChip(label: const Text('None'), selected: clip.preset == null, onSelected: (_) { ctrl.setPreset(clip.id, null); Navigator.pop(sheetCtx); }),
              for (final it in items)
                ChoiceChip(
                  avatar: it.premium && !isVip ? const Icon(Icons.lock, size: 14, color: Palette.amber) : null,
                  label: Text(it.name),
                  selected: clip.preset == it.id,
                  onSelected: (_) async {
                    if (it.premium && !isVip) {
                      final go = await showDialog<bool>(
                        context: context,
                        builder: (d) => AlertDialog(
                          title: Text('${it.name} is a VIP look'),
                          content: const Text('Go VIP to unlock every filter and effect.'),
                          actions: [
                            TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Not now')),
                            FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('See VIP')),
                          ],
                        ),
                      );
                      if (go == true && context.mounted) Navigator.of(context).pushNamed('/paywall');
                      return;
                    }
                    ctrl.setPreset(clip.id, it.id);
                    if (sheetCtx.mounted) Navigator.pop(sheetCtx);
                  },
                ),
            ]),
          ]),
        );
      }));
}

// ----------------------------------------------------------------- keyframe
Future<void> showKeyframeSheet(BuildContext context, WidgetRef ref, TimelineClip clip) {
  if (clip.type != TrackType.video) {
    toast(context, 'Keyframes are available on video clips.');
    return Future.value();
  }
  final ctrl = ref.read(editorProvider.notifier);
  final rel = (ref.read(editorProvider).playheadMs - clip.startMs).clamp(0, clip.durationMs).toInt();
  var k = clip.sampleAt(rel);
  String fmt(int ms) => '${(ms / 1000).toStringAsFixed(1)}s';

  return _sheet(context, (_) => StatefulBuilder(builder: (context, set) {
        Widget row(String label, double v, double min, double max, void Function(double) on) => Row(children: [
              SizedBox(width: 72, child: Text(label, style: const TextStyle(color: Palette.muted))),
              Expanded(child: Slider(value: v.clamp(min, max).toDouble(), min: min, max: max, onChanged: (x) => set(() => on(x)))),
            ]);
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Keyframe at ${fmt(rel)}', style: Theme.of(context).textTheme.titleMedium),
            row('Scale', k.scale, 0.2, 3, (x) => k = Keyframe(timeMs: rel, scale: x, opacity: k.opacity, x: k.x, y: k.y, rotation: k.rotation)),
            row('Opacity', k.opacity, 0, 1, (x) => k = Keyframe(timeMs: rel, scale: k.scale, opacity: x, x: k.x, y: k.y, rotation: k.rotation)),
            row('Move X', k.x, -1, 1, (x) => k = Keyframe(timeMs: rel, scale: k.scale, opacity: k.opacity, x: x, y: k.y, rotation: k.rotation)),
            row('Move Y', k.y, -1, 1, (x) => k = Keyframe(timeMs: rel, scale: k.scale, opacity: k.opacity, x: k.x, y: x, rotation: k.rotation)),
            row('Rotate', k.rotation, -180, 180, (x) => k = Keyframe(timeMs: rel, scale: k.scale, opacity: k.opacity, x: k.x, y: k.y, rotation: x)),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: () { ctrl.upsertKeyframe(k); Navigator.pop(context); },
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
              child: const Text('Set keyframe here'),
            ),
            if (clip.keyframes.isNotEmpty) ...[
              const SizedBox(height: 12),
              Wrap(spacing: 8, children: [
                for (final kf in clip.keyframes)
                  InputChip(
                    label: Text(fmt(kf.timeMs)),
                    onDeleted: () { ctrl.removeKeyframe(kf.timeMs); Navigator.pop(context); },
                  ),
              ]),
              const SizedBox(height: 6),
              const Text('Move the playhead between keyframes to preview the animation.',
                  style: TextStyle(color: Palette.muted, fontSize: 12)),
            ],
          ]),
        );
      }));
}

// --------------------------------------------------------------------- text
Future<void> showTextDialog(BuildContext context, WidgetRef ref, TimelineClip clip) async {
  final c = TextEditingController(text: clip.text ?? '');
  final res = await showDialog<String>(
    context: context,
    builder: (d) => AlertDialog(
      title: const Text('Edit text'),
      content: TextField(controller: c, autofocus: true, maxLines: 3, minLines: 1),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(d, c.text), child: const Text('Save')),
      ],
    ),
  );
  if (res != null) ref.read(editorProvider.notifier).setText(clip.id, res);
}
