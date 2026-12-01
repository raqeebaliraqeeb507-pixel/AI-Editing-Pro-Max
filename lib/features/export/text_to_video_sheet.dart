import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_theme.dart';
import '../../data/providers.dart';

class TextToVideoRequest {
  final String prompt, style;
  final int durationS;
  const TextToVideoRequest(this.prompt, this.style, this.durationS);
}

/// Prompt form for text-to-video. Returns null if the user cancels.
Future<TextToVideoRequest?> showTextToVideoSheet(BuildContext context, WidgetRef ref) {
  return showModalBottomSheet<TextToVideoRequest>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Palette.surface,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (_) => const _TtvForm(),
  );
}

class _TtvForm extends ConsumerStatefulWidget {
  const _TtvForm();
  @override
  ConsumerState<_TtvForm> createState() => _TtvFormState();
}

class _TtvFormState extends ConsumerState<_TtvForm> {
  final _prompt = TextEditingController();
  static const _styles = ['Cinematic', 'Documentary', 'Anime', '3D render', 'Vintage film'];
  static const _ideas = [
    'A drone shot over a misty mountain lake at sunrise',
    'Neon-lit city street in the rain, slow tracking shot',
    'Close-up of coffee being poured, steam rising',
  ];
  String _style = 'Cinematic';
  int _seconds = 5;

  @override
  void dispose() {
    _prompt.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final q = ref.watch(quotaProvider).valueOrNull;
    final hint = q == null ? '' : q.isVip ? 'VIP: unlimited' : '${q.totalRemaining} free run${q.totalRemaining == 1 ? '' : 's'} left';
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Text('Text to video', style: Theme.of(context).textTheme.titleMedium),
            const Spacer(),
            Text(hint, style: const TextStyle(color: Palette.amber, fontSize: 12)),
          ]),
          const SizedBox(height: 12),
          TextField(
            controller: _prompt,
            maxLength: 400,
            minLines: 3,
            maxLines: 5,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(hintText: 'Describe the scene, camera move and mood', border: OutlineInputBorder()),
          ),
          Wrap(spacing: 8, runSpacing: 4, children: [
            for (final i in _ideas)
              ActionChip(label: Text(i, style: const TextStyle(fontSize: 11)), onPressed: () => setState(() => _prompt.text = i)),
          ]),
          const SizedBox(height: 12),
          const Text('Style', style: TextStyle(color: Palette.muted)),
          Wrap(spacing: 8, children: [
            for (final s in _styles) ChoiceChip(label: Text(s), selected: _style == s, onSelected: (_) => setState(() => _style = s)),
          ]),
          const SizedBox(height: 12),
          const Text('Length', style: TextStyle(color: Palette.muted)),
          const SizedBox(height: 6),
          SegmentedButton<int>(
            segments: const [
              ButtonSegment(value: 3, label: Text('3 s')),
              ButtonSegment(value: 5, label: Text('5 s')),
              ButtonSegment(value: 8, label: Text('8 s')),
            ],
            selected: {_seconds},
            onSelectionChanged: (v) => setState(() => _seconds = v.first),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _prompt.text.trim().length < 8
                ? null
                : () => Navigator.pop(context, TextToVideoRequest(_prompt.text.trim(), _style, _seconds)),
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
            child: const Text('Generate'),
          ),
        ]),
      ),
    );
  }
}
