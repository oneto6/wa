import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_pcm_sound_plus/flutter_pcm_sound_plus.dart';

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
