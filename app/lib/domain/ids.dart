import 'dart:math';

/// Generates 15-character lowercase alphanumeric IDs (`[a-z0-9]{15}`)
/// compatible with PocketBase record IDs so offline records can be upserted
/// directly without ID-mapping mismatches.
class IdGenerator {
  IdGenerator._();

  static const _alphabet = 'abcdefghijklmnopqrstuvwxyz0123456789';
  static final _random = Random.secure();

  static String newId() {
    final chars = List<String>.generate(
      15,
      (_) => _alphabet[_random.nextInt(_alphabet.length)],
      growable: false,
    );
    return chars.join();
  }

  static bool isValid(String id) =>
      id.length == 15 && RegExp(r'^[a-z0-9]{15}$').hasMatch(id);
}
