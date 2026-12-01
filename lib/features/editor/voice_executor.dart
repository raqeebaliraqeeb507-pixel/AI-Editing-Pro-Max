import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../data/providers.dart';
import '../editor/ai_panel.dart';
import '../editor/ai_service.dart';
import '../editor/editor_controller.dart';
import '../editor/models/presets.dart';
import '../editor/models/timeline.dart';
import '../editor/tool_sheets.dart';
import 'voice_command.dart';

/// Runs a parsed command against the editor and returns a short message
/// describing what happened (shown to the user).
Future<String> executeVoiceCommand({
  required BuildContext context,
  required WidgetRef ref,
  required VoiceCommand cmd,
  required VoidCallback onExport,
}) async {
  final ctrl = ref.read(editorProvider.notifier);
  EditorState st() => ref.read(editorProvider);

  /// Selected clip, or whichever clip sits under the playhead.
  TimelineClip? target() {
    final s = st();
    if (s.selected != null) return s.selected;
    for (final t in TrackType.values) {
      for (final c in s.project.timeline.track(t).clips) {
        if (s.playheadMs >= c.startMs && s.playheadMs < c.endMs) {
          ctrl.select(c.id);
          return c;
        }
      }
    }
    return null;
  }

  const needClip = 'Select a clip, or move the playhead onto one, first.';

  switch (cmd.action) {
    case VoiceAction.play:
    {
        if (st().project.timeline.totalMs == 0) return 'Nothing to play yet.';
        if (!st().playing) ctrl.togglePlay();
        return 'Playing';
    }
    case VoiceAction.pause:
    {
        if (st().playing) ctrl.togglePlay();
        return 'Paused';
    }
    case VoiceAction.split:
    {
        if (target() == null) return needClip;
        return ctrl.split() ? 'Split at the playhead' : 'Move the playhead inside the clip to split it.';
    }
    case VoiceAction.delete:
    {
        if (target() == null) return needClip;
        ctrl.deleteSelected();
        return 'Clip deleted';
    }
    case VoiceAction.undo:
    {
        if (st().undoDepth == 0) return 'Nothing to undo.';
        ctrl.undo();
        return 'Undone';
    }
    case VoiceAction.trimStart:
    case VoiceAction.trimEnd:
    {
        final c = target();
        if (c == null) return needClip;
        final p = st().playheadMs;
        if (p <= c.startMs + EditorController.minClipMs || p >= c.endMs - EditorController.minClipMs) {
          return 'Move the playhead inside the clip, then say trim again.';
        }
        final start = cmd.action == VoiceAction.trimStart;
        ctrl.trimToPlayhead(start: start);
        return start ? 'Trimmed the start' : 'Trimmed the end';
    }
    case VoiceAction.setSpeed:
    case VoiceAction.speedUp:
    case VoiceAction.slowDown:
    {
        final c = target();
        if (c == null) return needClip;
        if (c.type != TrackType.video && c.type != TrackType.audio) return 'Speed works on video and audio clips.';
        final next = cmd.action == VoiceAction.setSpeed
            ? cmd.number!
            : cmd.action == VoiceAction.speedUp
                ? c.speed * 2
                : c.speed / 2;
        final clamped = next.clamp(0.25, 4.0).toDouble();
        ctrl.setSpeed(c.id, clamped);
        return 'Speed ${clamped.toStringAsFixed(clamped % 1 == 0 ? 0 : 2)}x';
    }
    case VoiceAction.filter:
    {
        final c = target();
        if (c == null) return needClip;
        if (c.type != TrackType.video) return 'Filters work on video clips.';
        final preset = visualPresetById(cmd.arg);
        if (preset == null) return "I don't know that filter.";
        final isVip = ref.read(quotaProvider).valueOrNull?.isVip ?? false;
        if (preset.premium && !isVip) {
          if (context.mounted) Navigator.of(context).pushNamed('/paywall');
          return '${preset.name} is a VIP look.';
        }
        ctrl.setPreset(c.id, preset.id);
        return '${preset.name} filter applied';
    }
    case VoiceAction.noFilter:
    {
        final c = target();
        if (c == null) return needClip;
        ctrl.setPreset(c.id, null);
        return 'Filter removed';
    }
    case VoiceAction.addText:
    {
        final id = ctrl.addClip(TimelineClip(id: newId(), type: TrackType.text, text: 'Your text', outMs: 2500));
        final clip = st().project.timeline.find(id);
        if (clip != null && context.mounted) await showTextDialog(context, ref, clip);
        return 'Text added';
    }
    case VoiceAction.export:
    {
        onExport();
        return 'Opening export';
    }
    case VoiceAction.zoomIn:
    {
        ctrl.setZoom(st().pxPerSec * 1.4);
        return 'Zoomed in';
    }
    case VoiceAction.zoomOut:
    {
        ctrl.setZoom(st().pxPerSec / 1.4);
        return 'Zoomed out';
    }
    case VoiceAction.goStart:
    {
        ctrl.setPlayhead(0);
        return 'At the start';
    }
    case VoiceAction.goEnd:
    {
        ctrl.setPlayhead(st().project.timeline.totalMs);
        return 'At the end';
    }
    case VoiceAction.nextClip:
    case VoiceAction.prevClip:
    {
        final clips = [...st().project.timeline.track(TrackType.video).clips]
          ..sort((a, b) => a.startMs.compareTo(b.startMs));
        final p = st().playheadMs;
        final next = cmd.action == VoiceAction.nextClip;
        final hit = next
            ? clips.where((c) => c.startMs > p + 50).firstOrNull
            : clips.where((c) => c.startMs < p - 50).lastOrNull;
        if (hit == null) return next ? 'Already at the last clip.' : 'Already at the first clip.';
        ctrl.setPlayhead(hit.startMs);
        ctrl.select(hit.id);
        return next ? 'Next clip' : 'Previous clip';
    }
    case VoiceAction.captions:
    {
        target();
        if (context.mounted) runAiTool(context, ref, AiTool.autoCaptions);
        return 'Starting auto captions';
    }
    case VoiceAction.textToVideo:
    {
        if (context.mounted) runAiTool(context, ref, AiTool.textToVideo);
        return 'Opening text to video';
    }
    case VoiceAction.help:
    {
        if (context.mounted) {
          await showDialog<void>(
            context: context,
            builder: (d) => AlertDialog(
              title: const Text('Voice commands'),
              content: const SingleChildScrollView(
                child: Text(
                  'Playback: play, pause, go to start, go to end, next clip, previous clip\n\n'
                  'Editing: split, delete, undo, trim start, trim end\n\n'
                  'Speed: speed 2, slow motion, slow down, speed up, normal speed\n\n'
                  'Looks: warm filter, cool, black and white, vivid, fade, no filter\n\n'
                  'Other: add text, zoom in, zoom out, auto captions, text to video, export',
                  style: TextStyle(height: 1.5),
                ),
              ),
              actions: [TextButton(onPressed: () => Navigator.pop(d), child: const Text('Close'))],
            ),
          );
        }
        return 'Showing commands';
    }
    case VoiceAction.unknown:
    {
        return 'Did not catch a command in "${cmd.heard}". Say "help" for the list.';
    }
  }
}
