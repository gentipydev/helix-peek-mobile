/// A protein of the replication scene: what a reader who taps it is told.
/// One line each, in plain words, saying what the design's research says of
/// it (`docs/design/replication-fork.md`).
enum ProteinKind {
  helicase(
    'CMG helicase',
    'Unzips the double helix so that each strand can be copied.',
  ),
  mcm(
    'MCM2–7',
    'The helicase’s ring, loaded on the origin and not yet switched on.',
  ),
  cdc45('Cdc45', 'Joins the MCM2–7 ring to switch the helicase on.'),
  gins('GINS', 'Joins the MCM2–7 ring to switch the helicase on.'),
  topoisomerase(
    'Topoisomerase II',
    'Relieves the twist that builds up ahead of the fork.',
  ),
  rpa('RPA', 'Coats single strands, keeping them apart and protected.'),
  primase(
    'Primase–Pol α',
    'Lays down the short primer every new strand starts from.',
  ),
  polEpsilon(
    'Pol ε',
    'The DNA polymerase that copies the leading strand in one run.',
  ),
  polDelta(
    'Pol δ',
    'The DNA polymerase that copies the lagging strand, a fragment at a '
        'time.',
  ),
  pcna('PCNA', 'A sliding clamp that holds a polymerase on the DNA.'),
  rfc('RFC', 'Opens the sliding clamp and loads it onto the DNA.'),
  fen1('FEN1', 'Cuts away the RNA primer the next fragment pushes aside.'),
  ligase(
    'DNA ligase I',
    'Seals the last break, joining fragments into one strand.',
  ),
  orc('ORC', 'Marks the origin, where replication starts.'),
  cdc6('Cdc6', 'Helps ORC load the helicase’s rings.'),
  cdt1('Cdt1', 'Escorts each MCM2–7 ring to the origin.');

  const ProteinKind(this.title, this.role);

  /// Its name, as the full tour's labels write it.
  final String title;

  /// What it does, in one line.
  final String role;
}
