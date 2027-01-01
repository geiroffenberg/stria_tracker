/// Musical delay-tap time for [rows] pattern rows, using the pattern's BASE
/// bpm/lines-per-beat (never the per-beat line-count override, and never a
/// runtime BPM-FX tempo nudge) — so a synced tap always lands on the same
/// musical grid position no matter what a single beat elsewhere is doing.
double delayMsForRows(int rows, double bpm, int linesPerBeat) {
  final safeBpm = bpm <= 0 ? 120.0 : bpm;
  final safeLpb = linesPerBeat <= 0 ? 4 : linesPerBeat;
  final msPerRow = 60000.0 / (safeBpm * safeLpb);
  return (rows * msPerRow).clamp(1.0, 2000.0);
}
