import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

void main() {
  runApp(const WaApp());
}

class WaApp extends StatelessWidget {
  const WaApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'Audio stream POC',
    theme: ThemeData(useMaterial3: true, colorSchemeSeed: Colors.blue),
    home: const ConnectionScreen(),
  );
}

class ConnectionScreen extends StatefulWidget {
  const ConnectionScreen({super.key});
  @override
  State<ConnectionScreen> createState() => _ConnectionScreenState();
}

class _ConnectionScreenState extends State<ConnectionScreen> {
  final _url = TextEditingController(text: 'http://192.168.1.50:8080/audio');
  final _service = AudioWebSocketService();
  String _status = 'Disconnected';
  String? _error;

  @override
  void initState() {
    super.initState();
    _service.status.listen((value) {
      if (mounted) setState(() => _status = value);
    });
  }

  Future<void> _connect() async {
    setState(() => _error = null);
    try {
      await _service.connect(_url.text.trim());
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  @override
  void dispose() {
    _service.dispose();
    _url.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Audio stream POC')),
    body: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _url,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(
              labelText: 'HTTP stream URL',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(onPressed: _connect, child: const Text('Connect')),
          const SizedBox(height: 24),
          Text('Status: $_status'),
          if (_error != null)
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
        ],
      ),
    ),
  );
}

class AudioWebSocketService {
  static const _channel = MethodChannel('wa/audio');
  final _status = StreamController<String>.broadcast();
  final _queue = <Uint8List>[];
  WebSocket? _socket;
  bool _writing = false;
  Stream<String> get status => _status.stream;

  Future<void> connect(String input) async {
    final uri = Uri.tryParse(input);
    if (uri == null || uri.scheme != 'http' || uri.host.isEmpty)
      throw const FormatException('Enter a valid http:// URL.');
    await disconnect();
    _status.add('Connecting');
    _socket = await WebSocket.connect(uri.replace(scheme: 'ws').toString());
    await _channel.invokeMethod('start', {'sampleRate': 48000, 'channels': 2});
    _socket!.add(jsonEncode({'type': 'subscribe', 'stream': 'system-audio'}));
    _status.add('Subscribed / listening');
    _socket!.listen((message) {
      if (message is List<int>) {
        _queue.add(Uint8List.fromList(message));
        _drain();
      }
    }, onDone: () => _status.add('Disconnected'));
  }

  Future<void> _drain() async {
    if (_writing) return;
    _writing = true;
    try {
      while (_queue.isNotEmpty)
        await _channel.invokeMethod('write', _queue.removeAt(0));
    } finally {
      _writing = false;
    }
  }

  Future<void> disconnect() async {
    await _socket?.close();
    _socket = null;
    _queue.clear();
    await _channel.invokeMethod('stop');
  }

  Future<void> dispose() async {
    await disconnect();
    await _status.close();
  }
}
