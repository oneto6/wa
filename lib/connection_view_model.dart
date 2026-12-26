import 'dart:async';

import 'package:material_ui/material_ui.dart' hide ConnectionState;
import 'package:wa/audio_web_socket_service.dart';
import 'package:wa/connection_state.dart';

class ConnectionViewModel extends ChangeNotifier {
  final AudioWebSocketService _service;
  ConnectionViewModel(AudioWebSocketService service) : _service = service {
    _service.onDisconnected = _handleDisconnected;
    _service.onListeningFailed = _handleListeningFailed;
  }

  ConnectionState state = const NotConnected();

  Future<void> connect(String url) async {
    state = const Connecting();
    notifyListeners();

    try {
      await _service.connect(url.trim());
      state = const Connected(NotListening());
    } catch (error) {
      await _service.disconnect();
      state = ConnectionFailed('$error');
    }
    notifyListeners();
  }

  Future<void> disconnect() async {
    state = const Disconnected();
    notifyListeners();
    await _service.disconnect();
  }

  Future<void> toggleListening() async {
    final currentState = state;
    if (currentState is! Connected) return;

    if (currentState.listeningState is Listening) {
      try {
        await _service.pauseListening();
        state = const Connected(NotListening());
      } catch (error) {
        state = Connected(ListeningFailed('$error'));
      }
    } else {
      try {
        await _service.startListening();
        state = const Connected(Listening());
      } catch (error) {
        state = Connected(ListeningFailed('$error'));
      }
    }
    notifyListeners();
  }

  void _handleDisconnected() {
    if (state is! Connected) return;
    state = const Disconnected();
    notifyListeners();
  }

  void _handleListeningFailed(Object error) {
    if (state is! Connected) return;
    state = Connected(ListeningFailed('$error'));
    notifyListeners();
  }

  @override
  void dispose() {
    unawaited(_service.dispose());
    super.dispose();
  }
}
