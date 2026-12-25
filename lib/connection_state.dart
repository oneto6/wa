sealed class ConnectionState {
  const ConnectionState();
}

final class NotConnected extends ConnectionState {
  const NotConnected();
}

final class Connecting extends ConnectionState {
  const Connecting();
}

final class ConnectionFailed extends ConnectionState {
  const ConnectionFailed(this.error);

  final String error;
}

final class Disconnected extends ConnectionState {
  const Disconnected();
}

final class Connected extends ConnectionState {
  const Connected(this.listeningState);

  final ListeningState listeningState;
}

sealed class ListeningState {
  const ListeningState();
}

final class Listening extends ListeningState {
  const Listening();
}

final class NotListening extends ListeningState {
  const NotListening();
}

final class ListeningFailed extends ListeningState {
  const ListeningFailed(this.error);

  final String error;
}
