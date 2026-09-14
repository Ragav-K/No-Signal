// PURE DART. No Flutter imports.
import 'dart:math';

/// A housie ticket: three rows of nine, fifteen numbers, five to a row.
///
/// `null` is a blank square. Column 0 holds 1–9, column 1 holds 10–19, and so
/// on to column 8 which holds 80–90 — so every number has exactly one column
/// it can live in, and a glance down the ticket tells you roughly where to
/// look when a number is called.
typedef Ticket = List<List<int?>>;

const kTicketRows = 3;
const kTicketCols = 9;
const kNumbersPerRow = 5;
const kTicketNumbers = kTicketRows * kNumbersPerRow;

/// The highest number in the bag.
const kMaxNumber = 90;

/// Lowest and highest number for each column.
({int low, int high}) columnRange(int col) => col == 0
    ? (low: 1, high: 9)
    : col == kTicketCols - 1
    ? (low: 80, high: 90)
    : (low: col * 10, high: col * 10 + 9);

/// Which column a called number belongs to.
int columnOf(int number) => number == 90 ? 8 : number ~/ 10;

/// Build one valid ticket.
///
/// The constraints all have to hold at once, which is what makes this more
/// than a shuffle:
///
///  * fifteen numbers, five in every row
///  * every column has at least one and at most three
///  * numbers in a column run downwards in order
///
/// Done in two passes — decide how many numbers each column gets, then decide
/// which rows they sit in — with a bounded retry, because the row assignment
/// can paint itself into a corner and it is far simpler to start again than to
/// backtrack.
Ticket buildTicket(Random rng) {
  for (var attempt = 0; attempt < 200; attempt++) {
    final ticket = _tryTicket(rng);
    if (ticket != null) return ticket;
  }
  // Unreachable in practice; 200 failures in a row is not a thing that
  // happens. Throwing beats returning a malformed ticket.
  throw StateError('could not build a valid ticket');
}

Ticket? _tryTicket(Random rng) {
  // How many numbers in each column. One each to start, then six more spread
  // about, never more than three in a column.
  final counts = List.filled(kTicketCols, 1);
  var spare = kTicketNumbers - kTicketCols;
  while (spare > 0) {
    final col = rng.nextInt(kTicketCols);
    if (counts[col] >= 3) continue;
    counts[col]++;
    spare--;
  }

  // Which rows each column's numbers occupy. Fullest columns first: a column
  // of three has no choice at all, so placing it early never blocks anything.
  final order = List.generate(kTicketCols, (i) => i)
    ..sort((a, b) => counts[b] - counts[a]);

  final rowsFor = List.generate(kTicketCols, (_) => <int>[]);
  final rowCounts = List.filled(kTicketRows, 0);

  for (final col in order) {
    final want = counts[col];

    // Rows with room, emptiest first, shuffled so the ticket is not the same
    // shape every time.
    final candidates = List.generate(kTicketRows, (r) => r)
      ..removeWhere((r) => rowCounts[r] >= kNumbersPerRow)
      ..shuffle(rng)
      ..sort((a, b) => rowCounts[a] - rowCounts[b]);

    if (candidates.length < want) return null;

    final chosen = candidates.take(want).toList()..sort();
    rowsFor[col] = chosen;
    for (final r in chosen) {
      rowCounts[r]++;
    }
  }

  if (rowCounts.any((c) => c != kNumbersPerRow)) return null;

  // Now the numbers themselves, ascending down each column.
  final ticket = List.generate(
    kTicketRows,
    (_) => List<int?>.filled(kTicketCols, null),
  );

  for (var col = 0; col < kTicketCols; col++) {
    final range = columnRange(col);
    final pool = [for (var n = range.low; n <= range.high; n++) n]
      ..shuffle(rng);
    final picked = pool.take(counts[col]).toList()..sort();

    for (var i = 0; i < rowsFor[col].length; i++) {
      ticket[rowsFor[col][i]][col] = picked[i];
    }
  }

  return ticket;
}

/// Every number on a ticket, in reading order.
List<int> numbersOn(Ticket ticket) => [
  for (final row in ticket)
    for (final cell in row) ?cell,
];

/// The five numbers in one row.
List<int> rowNumbers(Ticket ticket, int row) => [
  for (final cell in ticket[row]) ?cell,
];

/// The four corners: the outermost number of the top row and of the bottom.
List<int> cornerNumbers(Ticket ticket) {
  final top = rowNumbers(ticket, 0);
  final bottom = rowNumbers(ticket, kTicketRows - 1);
  return [top.first, top.last, bottom.first, bottom.last];
}
