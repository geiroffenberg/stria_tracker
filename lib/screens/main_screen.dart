import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import '../main.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/transport_bar.dart';
import 'song_screen.dart';
import 'pattern_screen.dart';
import 'instrument_screen.dart';
import 'mixer_screen.dart';

/// Root scaffold with top navigation tabs and a global bottom transport bar.
class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  int _tabIndex = 0; // start on Song view

  static const _tabs = ['SONG', 'PATTERN', 'INST', 'MIXER'];
  static const _kHideBetaWelcome = 'hideBetaWelcome';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _showStartupDialogs());
  }

  Future<void> _showStartupDialogs() async {
    await _maybeShowBetaWelcome();
    await _maybeOfferRecovery();
  }

  Future<void> _maybeOfferRecovery() async {
    if (!mounted) return;
    final state = AppStateScope.of(context);
    await state.startupDone;
    final snapshot = state.pendingRecovery;
    if (!mounted || snapshot == null) return;
    final restore = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => PopScope(
        // Back must not count as a choice: discarding deletes the only copy.
        canPop: false,
        child: AlertDialog(
          backgroundColor: const Color(0xFF1A2A2A),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(6),
          ),
          title: Text(
            'RECOVER UNSAVED WORK?',
            style: kStyleHeader.copyWith(
              color: kColAccent,
              fontSize: 15,
              letterSpacing: 2,
            ),
          ),
          content: Text(
            'Stria found unsaved changes to "${snapshot.songName}" from '
            '${_formatRecoveryTime(snapshot.savedAt)}, probably from the app '
            'closing before you saved.\n\n'
            'Restoring does not overwrite your saved project until you save.',
            style: kStyleBase.copyWith(
              color: kColHeader,
              fontSize: 13,
              height: 1.5,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(
                'DISCARD',
                style: kStyleHeader.copyWith(color: kColInactive, fontSize: 14),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(
                'RESTORE',
                style: kStyleHeader.copyWith(color: kColAccent, fontSize: 14),
              ),
            ),
          ],
        ),
      ),
    );
    if (restore == true) {
      final ok = await state.restoreRecovery();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            ok
                ? 'Restored unsaved work on "${snapshot.songName}". '
                      'Save to keep it.'
                : 'Could not restore the unsaved work.',
          ),
          duration: const Duration(seconds: 4),
        ),
      );
    } else if (restore == false) {
      await state.discardRecovery();
    }
  }

  String _formatRecoveryTime(DateTime t) {
    String two(int n) => n.toString().padLeft(2, '0');
    final local = t.toLocal();
    return '${local.year}-${two(local.month)}-${two(local.day)} '
        '${two(local.hour)}:${two(local.minute)}';
  }

  Future<void> _maybeShowBetaWelcome() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_kHideBetaWelcome) == true) return;
    if (!mounted) return;
    await _showBetaWelcomeDialog(prefs);
  }

  Future<void> _showBetaWelcomeDialog(SharedPreferences prefs) async {
    bool dontShowAgain = false;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: const Color(0xFF1A2A2A),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
          title: Text(
            'STRIA TRACKER',
            style: kStyleHeader.copyWith(
              color: kColAccent,
              fontSize: 15,
              letterSpacing: 2,
            ),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Thanks to all the beta testers who helped get this app onto the Play Store!\n\n'
                'This goal is to make a fun and useful mobile tracker app. If you want to help shape its development, please post bug reports and feature requests in the STRIA TRACKER Facebook group:',
                style: kStyleBase.copyWith(
                  color: kColHeader,
                  fontSize: 13,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 10),
              GestureDetector(
                onTap: () => launchUrl(
                  Uri.parse('https://www.facebook.com/groups/1722797245837728'),
                  mode: LaunchMode.externalApplication,
                ),
                child: Text(
                  'facebook.com/groups/striatracker',
                  style: kStyleBase.copyWith(
                    color: kColAccent,
                    fontSize: 13,
                    decoration: TextDecoration.underline,
                    decorationColor: kColAccent,
                  ),
                ),
              ),
              const SizedBox(height: 20),
              GestureDetector(
                onTap: () =>
                    setDialogState(() => dontShowAgain = !dontShowAgain),
                child: Row(
                  children: [
                    SizedBox(
                      width: 20,
                      height: 20,
                      child: Checkbox(
                        value: dontShowAgain,
                        onChanged: (v) =>
                            setDialogState(() => dontShowAgain = v ?? false),
                        activeColor: kColAccent,
                        side: BorderSide(color: kColInactive),
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      "Don't show again",
                      style: kStyleBase.copyWith(
                        color: kColInactive,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () async {
                if (dontShowAgain) {
                  await prefs.setBool(_kHideBetaWelcome, true);
                }
                if (ctx.mounted) Navigator.of(ctx).pop();
              },
              child: Text(
                'OK',
                style: kStyleHeader.copyWith(color: kColAccent, fontSize: 14),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    AppStateScope.of(context); // subscribe to app state

    return ValueListenableBuilder<TrackerPalette>(
      valueListenable: paletteNotifier,
      builder: (_, _, _) => Scaffold(
        backgroundColor: kBgColor,
        body: SafeArea(
          child: Column(
            children: [
              _buildTopNav(),
              Expanded(
                child: IndexedStack(
                  index: _tabIndex,
                  children: [
                    SongScreen(),
                    PatternScreen(),
                    InstrumentScreen(),
                    MixerScreen(),
                  ],
                ),
              ),
              const Divider(
                height: 1,
                thickness: 1,
                color: Color(0xFF226666),
              ),
              TransportBar(),
            ],
          ),
        ),
      ),
    );
  }

  /// When navigating to the INST tab, select the most relevant instrument:
  /// 1. Instrument in the currently selected cell.
  /// 2. Last instrument explicitly written in this pattern session.
  /// 3. First instrument found in the current pattern (current track first).
  void _autoSelectInstrument(AppState state) {
    // Priority 1: selected cell has an instrument.
    final row = state.selectedRow;
    if (row != null) {
      final inst = state.currentTrack.cells[row].instrument;
      if (inst != null && inst > 0) {
        state.selectInstrument(inst - 1);
        return;
      }
    }

    // Priority 2: last instrument the user wrote in this pattern.
    final explicit = state.explicitLastInstrument;
    if (explicit != null && explicit > 0) {
      state.selectInstrument(explicit - 1);
      return;
    }

    // Priority 3: scan the pattern — current track first, then the rest.
    final currentTrack = state.currentTrack;
    final otherTracks = state.currentPattern.tracks.where(
      (t) => t != currentTrack,
    );
    for (final track in [currentTrack, ...otherTracks]) {
      for (final cell in track.cells) {
        if (cell.instrument != null && cell.instrument! > 0) {
          state.selectInstrument(cell.instrument! - 1);
          return;
        }
      }
    }
  }

  Widget _buildTopNav() {
    final state = AppStateScope.of(context);
    return Container(
      height: 52,
      decoration: BoxDecoration(
        color: kBgTopNav,
        border: const Border(
          bottom: BorderSide(color: Color(0xFF226666), width: 1),
        ),
      ),
      child: Row(
        children: List.generate(_tabs.length, (i) {
          final active = i == _tabIndex;
          return Expanded(
            child: GestureDetector(
              onTap: () {
                // Tapping the PATTERN tab uses the song-view timeline
                // selection anchor to decide which pattern + track to focus
                // on. Without an anchor, fall back to whatever pattern/track
                // are already current — no navigation surprises.
                if (i == 1) {
                  final anchor = state.songTimelineSelectionAnchor;
                  if (anchor != null) {
                    state.selectSongPattern(anchor.patternIndex);
                    state.selectTrack(anchor.trackIndex);
                  }
                }
                if (i == 2) _autoSelectInstrument(state);
                setState(() => _tabIndex = i);
                state.setActiveTabIndex(i);
              },
              child: Container(
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(
                      color: active ? kColAccent : Colors.transparent,
                      width: 2,
                    ),
                  ),
                ),
                alignment: Alignment.center,
                child: Text(
                  _tabs[i],
                  style: kStyleBase.copyWith(
                    fontSize: 18,
                    letterSpacing: 2,
                    color: active ? kColAccent : kColHeader,
                    fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }
}
