import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;

class VoiceState {
  final bool available, listening;
  final String transcript;
  final String? error;
  const VoiceState({this.available = true, this.listening = false, this.transcript = '', this.error});
}

/// Last thing the voice system did or heard, shown next to the mic button.
final voiceFeedbackProvider = StateProvider<String>((_) => '');

class VoiceController extends StateNotifier<VoiceState> {
  VoiceController() : super(const VoiceState());

  final _stt = stt.SpeechToText();
  bool _ready = false, _delivered = false;
  void Function(String)? _onFinal;

  void _emit(VoiceState s) {
    if (mounted) state = s;
  }

  String _friendly(String code) {
    switch (code) {
      case 'error_no_match':
        return "Didn't catch that. Try again.";
      case 'error_speech_timeout':
        return 'No speech heard.';
      case 'error_permission':
        return 'Allow microphone access in Settings to use voice commands.';
      case 'error_network':
      case 'error_network_timeout':
        return 'Voice recognition needs a connection on this device.';
      default:
        return 'Voice error: $code';
    }
  }

  void _deliverOnce(String text) {
    if (_delivered || text.trim().isEmpty) return;
    _delivered = true;
    _onFinal?.call(text);
  }

  Future<bool> _init() async {
    if (_ready) return true;
    try {
      _ready = await _stt.initialize(
        onError: (e) => _emit(VoiceState(listening: false, transcript: state.transcript, error: _friendly(e.errorMsg))),
        onStatus: (s) {
          if (s == 'notListening' || s == 'done') {
            _emit(VoiceState(listening: false, transcript: state.transcript, error: state.error));
            _deliverOnce(state.transcript); // some devices never flag finalResult
          }
        },
      );
    } catch (_) {
      _ready = false;
    }
    if (!_ready) {
      _emit(const VoiceState(
          available: false,
          error: 'Voice recognition is not available on this device, or microphone access was denied.'));
    }
    return _ready;
  }

  Future<void> listen(void Function(String text) onFinal) async {
    if (!await _init()) return;
    _delivered = false;
    _onFinal = onFinal;
    _emit(const VoiceState(listening: true));
    await _stt.listen(
      onResult: (r) {
        _emit(VoiceState(listening: !r.finalResult, transcript: r.recognizedWords));
        if (r.finalResult) _deliverOnce(r.recognizedWords);
      },
      listenFor: const Duration(seconds: 10),
      pauseFor: const Duration(seconds: 2),
      listenOptions: stt.SpeechListenOptions(
        partialResults: true,
        cancelOnError: true,
        listenMode: stt.ListenMode.confirmation,
      ),
    );
  }

  Future<void> stop() async {
    await _stt.stop();
    _emit(VoiceState(listening: false, transcript: state.transcript));
  }

  @override
  void dispose() {
    _stt.cancel();
    super.dispose();
  }
}

final voiceProvider = StateNotifierProvider<VoiceController, VoiceState>((ref) => VoiceController());
