import 'dart:math';

/// Room codes are the only secret of a private room, so they avoid look-alike
/// characters (0/O, 1/I) and symbols that break links.
class RoomCode {
  RoomCode._();

  static const String alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  static const int publicLength = 6;
  static const int privateLength = 10;

  static final RegExp _valid = RegExp(r'^[A-HJ-NP-Z2-9]{6,10}$');

  /// A fresh random code. Pass a seeded [random] in tests.
  static String generate({required bool private, Random? random}) {
    final rng = random ?? Random.secure();
    final length = private ? privateLength : publicLength;
    final buffer = StringBuffer();
    for (var i = 0; i < length; i++) {
      buffer.write(alphabet[rng.nextInt(alphabet.length)]);
    }
    return buffer.toString();
  }

  /// Upper-cases and trims what a person typed or pasted.
  static String normalize(String raw) => raw.trim().toUpperCase();

  static bool isValid(String code) => _valid.hasMatch(code);

  /// A private room code is the long form.
  static bool isPrivateLength(String code) => code.length >= privateLength;
}
