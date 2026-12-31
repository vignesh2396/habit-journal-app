import 'package:flutter_test/flutter_test.dart';
import 'package:habit_journal_app/domain/dates.dart';
import 'package:habit_journal_app/domain/ids.dart';

void main() {
  test('PocketBase-compatible ID generator produces 15 lowercase alphanumeric chars', () {
    for (var i = 0; i < 20; i++) {
      final id = IdGenerator.newId();
      expect(IdGenerator.isValid(id), isTrue, reason: 'Invalid ID: $id');
    }
  });

  test('LocalDate formats and parses calendar dates without UTC shifting', () {
    final dt = DateTime(2026, 12, 27, 23, 59);
    expect(LocalDate.format(dt), '2026-12-27');
    expect(LocalDate.parse('2026-12-27'), DateTime(2026, 12, 27));
  });
}
