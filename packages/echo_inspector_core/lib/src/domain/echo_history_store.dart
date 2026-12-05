/// Storage for one sanitized ECHO history snapshot.
abstract interface class EchoHistoryStore {
  Future<String?> read();
  Future<void> write(String snapshot);
}
