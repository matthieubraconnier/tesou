import 'dart:math';

String _signalId() {
  final random = Random.secure();
  final bytes = List.generate(16, (_) => random.nextInt(256));
  bytes[6] = (bytes[6] & 15) | 64;
  bytes[8] = (bytes[8] & 63) | 128;
  final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
      '${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
}

// An interrupted response does not imply the server rejected the write.
// Check that specific sign, never create a second one on a timeout.
Future<String> recordSign({
  required Future<void> Function(String) insert,
  required Future<bool> Function(String) exists,
}) async {
  final id = _signalId();
  try {
    await insert(id).timeout(const Duration(seconds: 10));
  } catch (_) {
    if (!await exists(id).timeout(const Duration(seconds: 4))) rethrow;
  }
  return id;
}
