import 'package:speech_to_text/speech_to_text.dart';

class VoiceDictationService {
  final SpeechToText _speech = SpeechToText();
  bool _initialized = false;

  Future<void> startListening({
    required void Function(String text) onResult,
    required void Function(String message) onError,
    required void Function() onEnded,
  }) async {
    await stopListening();

    if (!_initialized) {
      _initialized = await _speech.initialize(
        onStatus: (status) {
          if (status == 'done' || status == 'notListening') {
            onEnded();
          }
        },
        onError: (err) {
          onError('Dettatura non disponibile (${err.errorMsg}).');
          onEnded();
        },
      );
    }

    if (!_initialized) {
      onError('Riconoscimento vocale non disponibile su questo dispositivo.');
      onEnded();
      return;
    }

    await _speech.listen(
      listenOptions: SpeechListenOptions(
        localeId: 'it_IT',
        listenMode: ListenMode.dictation,
        partialResults: false,
      ),
      onResult: (result) {
        if (result.finalResult) {
          final clean = result.recognizedWords.trim();
          if (clean.isNotEmpty) {
            onResult(clean);
          }
          onEnded();
        }
      },
    );
  }

  Future<void> stopListening() async {
    if (_speech.isListening) {
      await _speech.stop();
    }
  }
}
