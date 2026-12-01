import 'dart:math' as math;
import '../export/text_to_video_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_theme.dart';
import '../../data/providers.dart';
import 'ai_service.dart';
import 'editor_controller.dart';
import 'media_probe.dart';
import 'text_to_video_sheet.dart';
import 'models/timeline.dart';
import 'tool_sheets.dart';

Future<void> showAiPanel(BuildContext context, WidgetRef ref) {
  return showModalBottomSheet(
    context: context,
    backgroundColor: Palette.surface,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (sheetCtx) => Consumer(builder: (_, ref, __) {
      final q = ref.watch(quotaProvider).valueOrNull;
      final hint = q == null
          ? ''
          : q.isVip
              ? 'VIP: unlimited AI'
              : '${q.totalRemaining} free AI run${q.totalRemaining == 1 ? '' : 's'} left';

      Widget tile(AiTool t, IconData icon, String sub) => ListTile(
            leading: Icon(icon, color: Palette.violet),
            title: Text(t.title),
            subtitle: Text(sub, style: const TextStyle(color: Palette.muted)),
            onTap: () {
              Navigator.pop(sheetCtx);
              runAiTool(context, ref, t);
            },
          );

      return SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
            child: Row(children: [
              Text('AI tools', style: Theme.of(context).textTheme.titleMedium),
              const Spacer(),
              Text(hint, style: const TextStyle(color: Palette.amber, fontSize: 12)),
            ]),
          ),
          tile(AiTool.textToVideo, Icons.movie_creation_outlined, 'Describe a scene and get a new clip'),
          tile(AiTool.relight, Icons.wb_twilight, 'Relight the selected video clip'),
          tile(AiTool.removeBackground, Icons.content_cut, 'Cut out the subject of the selected clip'),
          tile(AiTool.autoCaptions, Icons.closed_caption_outlined, 'Turn speech in the selected clip into text'),
          const SizedBox(height: 8),
        ]),
      );
    }),
  );
}

Future<String?> _pick(BuildContext context, String title, List<String> options) => showDialog<String>(
      context: context,
      builder: (d) => SimpleDialog(title: Text(title), children: [
        for (final o in options) SimpleDialogOption(onPressed: () => Navigator.pop(d, o), child: Text(o)),
      ]),
    );

Future<void> runAiTool(BuildContext context, WidgetRef ref, AiTool tool) async {
  final ctrl = ref.read(editorProvider.notifier);
  final st = ref.read(editorProvider);
  final sel = st.selected;
  final params = <String, dynamic>{};
  String? source;

  switch (tool) {
    case AiTool.textToVideo:
      final req = await showTextToVideoSheet(context, ref);
      if (req == null) return;
      params.addAll({'prompt': req.prompt, 'style': req.style, 'duration_s': req.durationS, 'aspect': '9:16'});
    case AiTool.relight:
    case AiTool.removeBackground:
      if (sel == null || sel.type != TrackType.video || sel.sourcePath == null) {
        toast(context, 'Select a video or photo clip first.');
        return;
      }
      if (tool == AiTool.relight) {
        if (!context.mounted) return;
        final look = await _pick(context, 'Lighting', ['Golden hour', 'Soft studio', 'Neon night', 'Overcast daylight']);
        if (look == null) return;
        params['preset'] = look;
      }
      source = sel.sourcePath;
      params.addAll({'in_ms': sel.inMs, 'out_ms': sel.outMs, 'is_image': sel.isImage});
    case AiTool.autoCaptions:
      if (sel == null || !sel.hasAudio || sel.sourcePath == null) {
        toast(context, 'Select a clip that has speech or audio first.');
        return;
      }
      source = sel.sourcePath;
      params.addAll({'language': 'auto', 'in_ms': sel.inMs, 'out_ms': sel.outMs});
  }
  if (!context.mounted) return;

  // The project row must exist before a grant is recorded against it.
  try {
    await Future.value(null);
  } catch (_) {}

  final status = ValueNotifier<String>('Starting');
  showDialog(
    context: context,
    barrierDismissible: false,
    builder: (_) => PopScope(
      canPop: false,
      child: AlertDialog(
        content: Row(children: [
          const SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 3)),
          const SizedBox(width: 16),
          Expanded(child: ValueListenableBuilder<String>(valueListenable: status, builder: (_, v, __) => Text(v))),
        ]),
      ),
    ),
  );

  final ai = AiService(ref.read(supabaseProvider), ref.read(quotaRepoProvider));
  final res = tool == AiTool.autoCaptions
      ? await ai.transcribe(
          projectId: st.project.id,
          sourcePath: source!,
          inMs: sel!.inMs,
          outMs: sel.outMs,
          onStatus: (s) => status.value = s,
        )
      : await ai.run(
          tool: tool,
          projectId: st.project.id,
          params: params,
          sourcePath: source,
          onStatus: (s) => status.value = s,
        );
  if (context.mounted) Navigator.of(context, rootNavigator: true).pop();
  ref.invalidate(quotaProvider);
  if (!context.mounted) return;

  if (res.needsPaywall) {
    Navigator.of(context).pushNamed('/paywall');
    return;
  }
  if (!res.ok) {
    toast(context, res.message ?? 'The AI job failed. Your credit was returned.');
    return;
  }

  switch (tool) {
    case AiTool.textToVideo:
      final info = await MediaProbe.probe(res.filePath!);
      ctrl.addClip(clipFromMedia(res.filePath!, info, TrackType.video));
    case AiTool.relight:
    case AiTool.removeBackground:
      ctrl.replaceMedia(sel!.id, res.filePath!, hasAudio: sel.hasAudio);
    case AiTool.autoCaptions:
      // Segment times are relative to the clip's trimmed start (audio was cut at inMs).
      final c = sel!;
      final len = c.outMs - c.inMs;
      ctrl.addTextClips([
        for (final s in res.captions)
          if (s.startMs < len)
            (
              startMs: c.startMs + (s.startMs / c.speed).round(),
              endMs: c.startMs + (math.min<num>(s.endMs as num, len) / c.speed).round(),
              text: s.text
            )
      ]);
  }
  toast(context, '${tool.title} is ready.');
}
