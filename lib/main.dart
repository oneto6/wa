import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_pcm_sound_plus/flutter_pcm_sound_plus.dart';
import 'package:material_ui/material_ui.dart' hide ConnectionState;
import 'package:provider/provider.dart';
import 'package:wa/connection_state.dart';

const String host = String.fromEnvironment('HOST');

void main() {
  if (host.isEmpty) throw 'env error host == empty';
  runApp(
    ChangeNotifierProvider(
      create: (_) => ConnectionViewModel(.new()),
      child: const WaApp(),
    ),
  );
}

class WaApp extends StatelessWidget {
  const WaApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Audio stream POC',
    theme: ThemeData(useMaterial3: true, colorSchemeSeed: Colors.blue),
    home: const ConnectionScreen(),
  );
}

class ConnectionViewModel extends ChangeNotifier {
  final AudioWebSocketService _service;
  ConnectionViewModel(AudioWebSocketService service) : _service = service {
    _service.onDisconnected = _handleDisconnected;
    _service.onListeningFailed = _handleListeningFailed;
  }

  String url = 'http://$host:8080/audio';
  ConnectionState state = const NotConnected();

  Future<void> connect() async {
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

class ConnectionScreen extends StatelessWidget {
  const ConnectionScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final model = context.watch<ConnectionViewModel>();
    final state = model.state;

    return Scaffold(
      appBar: AppBar(title: const Text('Audio stream POC')),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ...switch (state) {
              NotConnected() || ConnectionFailed() || Disconnected() => [
                _urlField(model),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: model.connect,
                  child: const Text('Connect'),
                ),
              ],
              Connecting() => [
                _urlField(model),
                const SizedBox(height: 16),
                const FilledButton(
                  onPressed: null,
                  child: Text('Connecting...'),
                ),
              ],
              Connected(listeningState: Listening()) => [
                OutlinedButton(
                  onPressed: model.disconnect,
                  child: const Text('Disconnect'),
                ),
                const SizedBox(height: 8),
                FilledButton.tonal(
                  onPressed: model.toggleListening,
                  child: const Text('Pause'),
                ),
              ],
              Connected(listeningState: NotListening()) => [
                OutlinedButton(
                  onPressed: model.disconnect,
                  child: const Text('Disconnect'),
                ),
                const SizedBox(height: 8),
                FilledButton.tonal(
                  onPressed: model.toggleListening,
                  child: const Text('Listen'),
                ),
              ],
              Connected(listeningState: ListeningFailed()) => [
                OutlinedButton(
                  onPressed: model.disconnect,
                  child: const Text('Disconnect'),
                ),
                const SizedBox(height: 8),
                FilledButton.tonal(
                  onPressed: model.toggleListening,
                  child: const Text('Retry listening'),
                ),
              ],
            },
            const SizedBox(height: 24),
            Text('Status: ${_statusText(state)}'),
            if (state case ConnectionFailed(:final error))
              _ErrorText(message: error),
            if (state case Connected(
              listeningState: ListeningFailed(:final error),
            ))
              _ErrorText(message: error),
          ],
        ),
      ),
    );
  }

  Widget _urlField(ConnectionViewModel model) => TextFormField(
    initialValue: model.url,
    onChanged: (value) => model.url = value,
    keyboardType: TextInputType.url,
    decoration: const InputDecoration(
      labelText: 'HTTP stream URL',
      border: OutlineInputBorder(),
    ),
  );

  String _statusText(ConnectionState state) => switch (state) {
    NotConnected() => 'Not connected',
    Connecting() => 'Connecting',
    ConnectionFailed() => 'Connection failed',
    Disconnected() => 'Disconnected',
    Connected(listeningState: Listening()) => 'Connected · Listening',
    Connected(listeningState: NotListening()) => 'Connected · Not listening',
    Connected(listeningState: ListeningFailed()) =>
      'Connected · Listening failed',
  };
}

class _ErrorText extends StatelessWidget {
  const _ErrorText({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Text(
      message,
      style: TextStyle(color: Theme.of(context).colorScheme.error),
    ),
  );
}

class AudioWebSocketService {
  final _queue = <Uint8List>[];
  WebSocket? _socket;
  bool _writing = false;
  bool _audioReady = false;
  bool _audioInitialized = false;
  bool _isListening = false;
  int? _pendingLowByte;
  void Function()? onDisconnected;
  void Function(Object error)? onListeningFailed;

  Future<void> connect(String input) async {
    final uri = Uri.tryParse(input);
    if (uri == null || uri.scheme != 'http' || uri.host.isEmpty) {
      throw const FormatException('Enter a valid http:// URL.');
    }

    await disconnect();
    _socket = await WebSocket.connect(uri.replace(scheme: 'ws').toString());
    await FlutterPcmSound.setup(sampleRate: 48000, channelCount: 2);
    await FlutterPcmSound.setFeedThreshold(9600);
    _audioInitialized = true;
    _audioReady = true;
    _socket!.add('{"type":"subscribe","stream":"system-audio"}');
    _socket!.listen(
      (message) {
        if (message is List<int> && _isListening) {
          _queue.add(Uint8List.fromList(message));
          unawaited(_drain());
        }
      },
      onDone: () {
        _audioReady = false;
        _isListening = false;
        onDisconnected?.call();
      },
      onError: (Object error) {
        _audioReady = false;
        _isListening = false;
        onDisconnected?.call();
      },
    );
  }

  Future<void> startListening() async {
    if (!_audioInitialized) {
      await FlutterPcmSound.setup(sampleRate: 48000, channelCount: 2);
      await FlutterPcmSound.setFeedThreshold(9600);
      _audioInitialized = true;
      _audioReady = true;
    }
    _isListening = true;
  }

  Future<void> pauseListening() async {
    _isListening = false;
    _queue.clear();
    _pendingLowByte = null;
    _audioReady = false;
    if (_audioInitialized) {
      await FlutterPcmSound.release();
      _audioInitialized = false;
    }
  }

  Future<void> _drain() async {
    if (_writing) return;
    _writing = true;
    try {
      while (_queue.isNotEmpty && _audioReady && _isListening) {
        final bytes = _queue.removeAt(0);
        final samples = <int>[];
        var offset = 0;
        if (_pendingLowByte != null && bytes.isNotEmpty) {
          samples.add(_pendingLowByte! | (bytes[0] << 8));
          _pendingLowByte = null;
          offset = 1;
        }
        while (offset + 1 < bytes.length) {
          samples.add(bytes[offset] | (bytes[offset + 1] << 8));
          offset += 2;
        }
        if (offset < bytes.length) _pendingLowByte = bytes[offset];
        if (samples.isNotEmpty) {
          await FlutterPcmSound.feed(PcmArrayInt16.fromList(samples));
        }
      }
    } catch (error) {
      _isListening = false;
      _queue.clear();
      onListeningFailed?.call(error);
    } finally {
      _writing = false;
      if (_queue.isNotEmpty && _audioReady && _isListening) {
        unawaited(_drain());
      }
    }
  }

  Future<void> disconnect() async {
    final socket = _socket;
    _socket = null;
    _audioReady = false;
    _isListening = false;
    _queue.clear();
    _pendingLowByte = null;
    await socket?.close();
    if (_audioInitialized) {
      await FlutterPcmSound.release();
      _audioInitialized = false;
    }
  }

  Future<void> dispose() => disconnect();
}
