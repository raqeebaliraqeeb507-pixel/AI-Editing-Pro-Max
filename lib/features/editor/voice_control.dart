import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_theme.dart';
import 'voice_command.dart';
import 'voice_executor.dart';
import 'voice_service.dart';

/// Mic button + live transcript / result text. Tap, say a command, it runs.
class VoiceControl extends ConsumerWidget {
  final VoidCallback onExport;
  const VoiceControl({super.key, required this.onExport});

  Future<void> _toggle(BuildContext context, WidgetRef ref) async {
    final voice = ref.read(voiceProvider.notifier);
    if (ref.read(voiceProvider).listening) {
      await voice.stop();
      return;
    }
    ref.read(voiceFeedbackProvider.notifier).state = '';
    await voice.listen((text) async {
      final cmd = parseVoiceCommand(text);
      if (!context.mounted) return;
      final msg = await executeVoiceCommand(context: context, ref: ref, cmd: cmd, onExport: onExport);
      if (!context.mounted) return;
      ref.read(voiceFeedbackProvider.notifier).state = msg;
    });
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = ref.watch(voiceProvider);
    final feedback = ref.watch(voiceFeedbackProvider);
    final text = v.listening
        ? (v.transcript.isEmpty ? 'Listening...' : v.transcript)
        : (v.error ?? (feedback.isNotEmpty ? feedback : 'Tap the mic'));
    return Row(children: [
      IconButton(
        tooltip: 'Voice commands',
        onPressed: () => _toggle(context, ref),
        icon: Icon(v.listening ? Icons.mic : Icons.mic_none, color: v.listening ? Colors.redAccent : Colors.white),
      ),
      Expanded(
        child: Text(text,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 10, color: v.error != null ? Colors.orangeAccent : Palette.muted)),
      ),
    ]);
  }
}
