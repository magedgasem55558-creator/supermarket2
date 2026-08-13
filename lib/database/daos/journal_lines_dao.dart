import 'package:drift/drift.dart';

import '../app_database.dart';
import '../tables/journal_lines_table.dart';

part 'journal_lines_dao.g.dart';

@DriftAccessor(tables: [JournalLines])
class JournalLinesDao extends DatabaseAccessor<AppDatabase>
    with _$JournalLinesDaoMixin {
  JournalLinesDao(super.db);

  Future<List<JournalLine>> byEntry(int entryId) =>
      (select(journalLines)..where((row) => row.entryId.equals(entryId))).get();
  Future<int> insertLine(JournalLinesCompanion value) =>
      into(journalLines).insert(value);
  Future<int> deleteAll() => delete(journalLines).go();

  Future<double> balance(int accountId) async {
    final result = await customSelect(
      'SELECT COALESCE(SUM(debit - credit), 0) AS value FROM journal_lines WHERE account_id = ?',
      variables: [Variable.withInt(accountId)],
      readsFrom: {journalLines},
    ).getSingle();
    return result.read<double>('value');
  }
}
