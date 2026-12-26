import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart' hide ConnectionState;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wa/connection_state.dart';
import 'package:wa/connection_view_model.dart';

const debugURL = String.fromEnvironment('URL');
late SharedPreferences pref;
void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  pref = await SharedPreferences.getInstance();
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

class ConnectionScreen extends StatefulWidget {
  const ConnectionScreen({super.key});

  @override
  State<ConnectionScreen> createState() => _ConnectionScreenState();
}

class _ConnectionScreenState extends State<ConnectionScreen> {
  late final TextEditingController _urlController;

  @override
  void initState() {
    super.initState();
    String? text = pref.getString('url');
    if (kDebugMode && debugURL.isNotEmpty) {
      text = debugURL;
    }
    debugPrint(text);
    _urlController = TextEditingController(text: text);
  }

  @override
  void dispose() {
    _urlController.dispose();
    super.dispose();
  }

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
                _urlField(true),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () async {
                    final url = _urlController.text.trim();
                    await pref.setString('url', url);
                    model.connect(url);
                  },
                  child: const Text('Connect'),
                ),
              ],
              Connecting() => [
                _urlField(false),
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

  Widget _urlField(bool enable) => TextField(
    controller: _urlController,
    enabled: enable,
    onChanged: (value) async {
      await pref.setString('url', value);
    },
    keyboardType: TextInputType.url,
    decoration: const InputDecoration(
      hintText: 'http://example.com/audio',
      labelText: 'HTTP or WS stream URL',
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
  Widget build(BuildContext context) {
    debugPrint(message);
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Text(
        message,
        style: TextStyle(color: Theme.of(context).colorScheme.error),
      ),
    );
  }
}
