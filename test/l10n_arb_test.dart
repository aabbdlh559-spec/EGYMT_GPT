import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _loadArb(String path) {
  return jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;
}

Set<String> _messageKeys(Map<String, dynamic> arb) {
  return arb.keys.where((key) => !key.startsWith('@')).toSet();
}

/// Names inside {braces} that are real placeholders (not the branches of a plural).
Set<String> _placeholders(String message) {
  return RegExp(r'\{([A-Za-z_][A-Za-z0-9_]*)(?=[,}])')
      .allMatches(message)
      .map((m) => m.group(1)!)
      .toSet();
}

Iterable<File> _dartFilesUnderLib() {
  return Directory('lib')
      .listSync(recursive: true)
      .whereType<File>()
      .where((f) => f.path.endsWith('.dart') && !f.path.contains('lib/l10n/app_localizations'));
}

void main() {
  final en = _loadArb('lib/l10n/app_en.arb');
  final ar = _loadArb('lib/l10n/app_ar.arb');

  test('English and Arabic ARB files define exactly the same keys', () {
    expect(_messageKeys(ar), _messageKeys(en));
  });

  test('no translation is empty', () {
    for (final arb in [en, ar]) {
      for (final key in _messageKeys(arb)) {
        expect((arb[key] as String).trim(), isNotEmpty, reason: 'empty value for $key');
      }
    }
  });

  test('each ARB file declares its locale', () {
    expect(en['@@locale'], 'en');
    expect(ar['@@locale'], 'ar');
  });

  test('both languages use the same placeholders for every message', () {
    for (final key in _messageKeys(en)) {
      expect(_placeholders(ar[key] as String), _placeholders(en[key] as String),
          reason: 'placeholders differ for $key');
    }
  });

  test('every placeholder is declared in the template (English) metadata', () {
    for (final key in _messageKeys(en)) {
      final used = _placeholders(en[key] as String);
      final meta = en['@$key'] as Map<String, dynamic>?;
      final declared = ((meta?['placeholders'] as Map<String, dynamic>?) ?? {}).keys.toSet();
      expect(declared, used, reason: 'placeholder metadata mismatch for $key');
    }
  });

  test('Arabic is written in Arabic, except brand names and language names', () {
    const allowedLatin = {'appName', 'languageEnglish'};
    final arabic = RegExp(r'[؀-ۿ]');
    for (final key in _messageKeys(ar)) {
      if (allowedLatin.contains(key)) continue;
      expect(arabic.hasMatch(ar[key] as String), isTrue, reason: '$key has no Arabic text');
    }
  });

  test('every key used in the code exists, and every key is used', () {
    final defined = _messageKeys(en);
    final usage = RegExp(r'(?:l10n|\bl|AppLocalizations\.of\(context\)!)\.([A-Za-z0-9]+)');
    final used = <String>{};
    for (final file in _dartFilesUnderLib()) {
      final source = file.readAsStringSync().replaceAll(RegExp(r'//.*'), '');
      for (final match in usage.allMatches(source)) {
        used.add(match.group(1)!);
      }
    }
    expect(used.difference(defined), isEmpty, reason: 'keys used but missing from the ARB files');
    expect(defined.difference(used), isEmpty, reason: 'keys defined but never used');
  });

  test('no Arabic text is hard-coded in Dart source', () {
    final arabic = RegExp(r'[؀-ۿ]');
    for (final file in _dartFilesUnderLib()) {
      final source = file.readAsStringSync().replaceAll(RegExp(r'//.*'), '');
      expect(arabic.hasMatch(source), isFalse, reason: 'hard-coded Arabic in ${file.path}');
    }
  });

  test('screens do not pass literal English text to Text widgets', () {
    final literalText = RegExp(r'''Text\(\s*(const\s+)?["'][^"'$]*[A-Za-z]{3}''');
    for (final file in _dartFilesUnderLib()) {
      if (file.path.endsWith('egymt_widgets.dart')) continue; // brand wordmark
      final source = file.readAsStringSync().replaceAll(RegExp(r'//.*'), '');
      expect(literalText.hasMatch(source), isFalse, reason: 'literal text in ${file.path}');
    }
  });
}
