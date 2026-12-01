import 'voice_control.dart';
import '../../export/export_service.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gal/gal.dart';
import '../../core/theme/app_theme.dart';
import '../../data/providers.dart';
import '../export/export_service.dart';
import '../export/export_sheet.dart';
import '../voice/voice_control.dart';
import 'ai_panel.dart';
import 'editor_controller.dart';
import 'models/timeline.dart';
import 'preview_pane.dart';
import 'timeline_renderer.dart';
import 'timeline_view.dart';
import 'tool_sheets.dart';

class EditorScreen extends ConsumerStatefulWidget {
  final Project? project;
  const EditorScreen({super.key, this.project});
  @override
  ConsumerState<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends ConsumerState<EditorScreen> {
  Timer? _autosave;

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      ref.read(editorProvider.notifier).load(widget.project ?? Project.blank());
      _save();
    });
  }

  @override
  void dispose() {
    _autosave?.cancel();
    super.dispose();
  }

  Future<void> _save() async {
    try {
      await ref.read(projectRepoProvider).save(ref.read(editorProvider).project);
    } catch (_) {/* offline: retried on next change */}
  }

  // ------------------------------------------------------------- export
  Future<void> _export() async {
    final st = ref.read(editorProvider);
    if (st.project.timeline.track(TrackType.video).clips.isEmpty) {
      toast(context, 'Add a video or photo before exporting.');
      return;
    }
    if (st.project.timeline.slots.isNotEmpty) {
      toast(context, 'Fill every template slot before exporting.');
      return;
    }
    ref.read(editorProvider.notifier).setPlayhead(st.playheadMs); // pause
    await _save();
    ref.invalidate(quotaProvider);
    if (!mounted) return;
    showModalBottomSheet(
      context: context,
      backgroundColor: Palette.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (sheetCtx) => ExportSheet(
        onExport: () {
          Navigator.pop(sheetCtx);
          _runExport();
        },
        onUpgrade: () {
          Navigator.pop(sheetCtx);
          Navigator.of(context).pushNamed('/paywall');
        },
      ),
    );
  }

  Future<void> _runExport() async {
    final project = ref.read(editorProvider).project;
    final tl = project.timeline;
    final progress = ValueNotifier<double>(0);
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => PopScope(
        canPop: false,
        child: AlertDialog(
          title: const Text('Exporting'),
          content: ValueListenableBuilder<double>(
            valueListenable: progress,
            builder: (_, v, __) => Column(mainAxisSize: MainAxisSize.min, children: [
              LinearProgressIndicator(value: v == 0 ? null : v),
              const SizedBox(height: 12),
              Text(v == 0 ? 'Preparing' : '${(v * 100).round()}%'),
            ]),
          ),
        ),
      ),
    );

    ExportResult res;
    try {
      final font = await ensureFontFile();
      res = await ExportService(ref.read(quotaRepoProvider)).run(
        projectId: project.id,
        totalMs: tl.totalMs,
        onProgress: (p) => progress.value = p,
        buildArgs: (wm, out) =>
            TimelineRenderer.buildArgs(timeline: tl, output: out, watermark: wm, fontFile: font),
      );
    } catch (e) {
      res = ExportResult(ExportOutcome.failed, message: '$e');
    }
    if (!mounted) return;
    Navigator.of(context, rootNavigator: true).pop();
    ref.invalidate(quotaProvider);

    switch (res.outcome) {
      case ExportOutcome.paywall:
        Navigator.of(context).pushNamed('/paywall');
      case ExportOutcome.failed:
        toast(context, 'Export failed. Your export was not counted. ${res.message ?? ''}');
      case ExportOutcome.success:
        try {
          if (!await Gal.hasAccess()) await Gal.requestAccess();
          await Gal.putVideo(res.outputPath!);
          toast(context, res.grant!.watermark ? 'Saved to your gallery (with watermark).' : 'Saved to your gallery.');
        } catch (_) {
          toast(context, 'Exported, but saving to the gallery failed. Allow photo access and try again.');
        }
    }
  }

  // ------------------------------------------------------------------ UI
  String _fmt(int ms) {
    final s = ms ~/ 1000;
    return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}.${((ms % 1000) ~/ 100)}';
  }

  @override
  Widget build(BuildContext context) {
    final st = ref.watch(editorProvider);
    final ctrl = ref.read(editorProvider.notifier);
    final sel = st.selected;
    final total = st.project.timeline.totalMs;

    ref.listen(editorProvider.select((s) => s.project.timeline), (_, __) {
      _autosave?.cancel();
      _autosave = Timer(const Duration(seconds: 3), _save);
    });

    Widget tool(IconData icon, String label, VoidCallback? onTap) => InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Opacity(
            opacity: onTap == null ? 0.35 : 1,
            child: SizedBox(
              width: 68,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Icon(icon, size: 22),
                const SizedBox(height: 4),
                Text(label, style: const TextStyle(fontSize: 11), maxLines: 1),
              ]),
            ),
          ),
        );

    return Scaffold(
      appBar: AppBar(
        title: Text(st.project.title, style: const TextStyle(fontSize: 16)),
        actions: [
          IconButton(
              tooltip: 'Undo',
              onPressed: st.undoDepth == 0 ? null : ctrl.undo,
              icon: const Icon(Icons.undo)),
          IconButton(
              tooltip: 'Publish as template',
              onPressed: total == 0
                  ? null
                  : () => Navigator.of(context).pushNamed('/template-create', arguments: st.project),
              icon: const Icon(Icons.dashboard_customize_outlined)),
          Padding(
            padding: const EdgeInsets.only(right: 12, left: 4),
            child: FilledButton(onPressed: _export, child: const Text('Export')),
          ),
        ],
      ),
      body: Column(children: [
        const Expanded(child: Center(child: AspectRatio(aspectRatio: 9 / 16, child: PreviewPane()))),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(children: [
            IconButton(
                onPressed: total == 0 ? null : ctrl.togglePlay,
                icon: Icon(st.playing ? Icons.pause_circle : Icons.play_circle, size: 34)),
            Text('${_fmt(st.playheadMs)} / ${_fmt(total)}',
                style: const TextStyle(color: Palette.muted, fontSize: 12)),
            Expanded(child: VoiceControl(onExport: _export)),
            IconButton(onPressed: () => ctrl.setZoom(st.pxPerSec / 1.4), icon: const Icon(Icons.zoom_out)),
            IconButton(onPressed: () => ctrl.setZoom(st.pxPerSec * 1.4), icon: const Icon(Icons.zoom_in)),
          ]),
        ),
        SizedBox(height: kRulerH + kTrackH * 4 + 4, child: const TimelineView()),
        const Divider(height: 1, color: Palette.line),
        SizedBox(
          height: 64,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            children: [
              tool(Icons.add_circle_outline, 'Add', () => showAddSheet(context, ref)),
              tool(Icons.content_cut, 'Split', sel == null ? null : () {
                if (!ctrl.split()) toast(context, 'Move the playhead inside the selected clip to split it.');
              }),
              tool(Icons.align_horizontal_left, 'Trim start', sel == null ? null : () => ctrl.trimToPlayhead(start: true)),
              tool(Icons.align_horizontal_right, 'Trim end', sel == null ? null : () => ctrl.trimToPlayhead(start: false)),
              tool(Icons.speed, 'Speed', sel == null || sel.type == TrackType.effect ? null : () => showSpeedSheet(context, ref, sel)),
              tool(Icons.filter_vintage_outlined, sel?.type == TrackType.effect ? 'Effect' : 'Filter',
                  sel == null ? null : () => showFilterSheet(context, ref, sel)),
              tool(Icons.animation, 'Keyframe', sel == null ? null : () => showKeyframeSheet(context, ref, sel)),
              if (sel?.type == TrackType.text) tool(Icons.edit_outlined, 'Edit text', () => showTextDialog(context, ref, sel!)),
              tool(Icons.delete_outline, 'Delete', sel == null ? null : ctrl.deleteSelected),
              tool(Icons.auto_awesome, 'AI tools', () => showAiPanel(context, ref)),
            ],
          ),
        ),
        const SafeArea(top: false, child: SizedBox(height: 4)),
      ]),
    );
  }
}
