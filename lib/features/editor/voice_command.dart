/// Pure text -> command parser (no Flutter, easy to unit-test).
/// Understands short English phrases such as "split", "speed 2", "slow motion",
/// "warm filter", "trim end", "go to start", "add text", "export".
enum VoiceAction {
  play, pause, split, delete, undo, trimStart, trimEnd,
  setSpeed, speedUp, slowDown, filter, noFilter, addText, export,
  zoomIn, zoomOut, goStart, goEnd, nextClip, prevClip,
  captions, textToVideo, help, unknown,
}

class VoiceCommand {
  final VoiceAction action;
  final double? number; // speed value
  final String? arg;    // filter id
  final String heard;
  const VoiceCommand(this.action, {this.number, this.arg, this.heard = ''});
}

const _numberWords = <String, double>{
  'half': 0.5, 'quarter': 0.25, 'normal': 1.0, 'one': 1.0,
  'two': 2.0, 'double': 2.0, 'three': 3.0, 'triple': 3.0, 'four': 4.0,
};

// spoken phrase -> filter id used in presets.dart (longest phrases first)
const _filterWords = <String, String>{
  'black and white': 'mono', 'monochrome': 'mono', 'mono': 'mono',
  'warm': 'warm', 'cool': 'cool', 'cold': 'cool',
  'vivid': 'vivid', 'vibrant': 'vivid',
  'faded': 'fade', 'fade': 'fade',
  'noir': 'noir',
  'cinematic': 'cinema', 'cinema': 'cinema', 'movie': 'cinema',
};

VoiceCommand parseVoiceCommand(String raw) {
  final t = ' ${raw.toLowerCase().replaceAll(RegExp(r'[^a-z0-9. ]'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim()} ';
  bool any(List<String> ws) => ws.any((w) => t.contains(' $w '));
  VoiceCommand cmd(VoiceAction a, {double? n, String? arg}) =>
      VoiceCommand(a, number: n, arg: arg, heard: raw);

  double? number() {
    final m = RegExp(r'(\d+(?:\.\d+)?)').firstMatch(t);
    if (m != null) return double.tryParse(m.group(1)!);
    for (final e in _numberWords.entries) {
      if (t.contains(' ${e.key} ')) return e.value;
    }
    return null;
  }

  if (any(['help', 'what can i say', 'commands'])) return cmd(VoiceAction.help);
  if (any(['undo'])) return cmd(VoiceAction.undo);
  if (any(['export', 'render', 'save video', 'save the video'])) return cmd(VoiceAction.export);
  if (any(['captions', 'caption', 'subtitles', 'subtitle', 'transcribe'])) return cmd(VoiceAction.captions);
  if (t.contains(' text to video ') ||
      any(['generate video', 'generate a video', 'create video', 'create a video', 'make a video'])) {
    return cmd(VoiceAction.textToVideo);
  }

  if (any(['no filter', 'remove filter', 'clear filter', 'remove the filter', 'filter off'])) {
    return cmd(VoiceAction.noFilter);
  }
  for (final e in _filterWords.entries) {
    if (t.contains(' ${e.key} ')) return cmd(VoiceAction.filter, arg: e.value);
  }

  // speed
  if (any(['normal speed', 'regular speed', 'reset speed'])) return cmd(VoiceAction.setSpeed, n: 1.0);
  final n = number();
  if (any(['slow motion', 'slow mo'])) return cmd(VoiceAction.setSpeed, n: n ?? 0.5);
  if (any(['slow down', 'slower'])) {
    return n != null ? cmd(VoiceAction.setSpeed, n: n) : cmd(VoiceAction.slowDown);
  }
  if (any(['speed up', 'faster', 'fast forward'])) {
    return n != null ? cmd(VoiceAction.setSpeed, n: n) : cmd(VoiceAction.speedUp);
  }
  if (t.contains(' speed ') && n != null) return cmd(VoiceAction.setSpeed, n: n);

  if (t.contains(' trim ')) {
    if (any(['start', 'beginning', 'front', 'left'])) return cmd(VoiceAction.trimStart);
    if (any(['end', 'back', 'right'])) return cmd(VoiceAction.trimEnd);
  }
  if (any(['split', 'cut', 'cut here', 'divide', 'slice'])) return cmd(VoiceAction.split);
  if (any(['delete', 'remove', 'erase', 'remove clip'])) return cmd(VoiceAction.delete);
  if (any(['add text', 'add title', 'new text', 'insert text'])) return cmd(VoiceAction.addText);
  if (any(['zoom in', 'bigger'])) return cmd(VoiceAction.zoomIn);
  if (any(['zoom out', 'smaller'])) return cmd(VoiceAction.zoomOut);
  if (any(['go to start', 'go to the start', 'go to beginning', 'rewind', 'start over', 'beginning'])) {
    return cmd(VoiceAction.goStart);
  }
  if (any(['go to end', 'go to the end', 'jump to end', 'end of video'])) return cmd(VoiceAction.goEnd);
  if (any(['next clip', 'next'])) return cmd(VoiceAction.nextClip);
  if (any(['previous clip', 'previous', 'last clip'])) return cmd(VoiceAction.prevClip);
  if (any(['pause', 'stop', 'hold'])) return cmd(VoiceAction.pause);
  if (any(['play', 'resume', 'preview'])) return cmd(VoiceAction.play);

  return cmd(VoiceAction.unknown);
}
