// Tab 4: Details (Authentic Yamaha DTX Touch — Lime Green #9CE800 Accent)
//
// Grouped Menu Structure matching DTX Touch:
//   1. Advance Settings
//        - Kit Edit | Trigger | Click | Song | Wave (500-Slot Manager) | Utility
//   2. Internal Data Management
//        - Export Internal Data | Import Internal Data (.kit700 Librarian & Bulk Dump)
//   3. DTX700 Reference & Data List
//        - Interactive Searchable Browser of dtx700_en_dl_a0.pdf
//   4. Miscellaneous
//        - Language | Open Source License | About (Tentang Aplikasi)

import 'package:flutter/material.dart';

import '../core/app_i18n.dart';
import '../core/app_info.dart';
import '../menus/file_menu.dart';
import '../menus/song_menu.dart';
import '../menus/wave_menu.dart';
import '../models/dtx700_state.dart';
import '../tabs/bulk_dump_tab.dart';
import '../tabs/librarian_tab.dart';
import '../theme/dtx_touch_theme.dart';
import '../widgets/about_dialog.dart';
import '../widgets/external_sampler_panel.dart';
import '../widgets/hihat_monitor_widget.dart';
import '../widgets/kit_job_dialog.dart';
import '../widgets/midi_assign_panel.dart';
import '../widgets/pad_song_panel.dart';
import 'data_list_reference_screen.dart';
import 'details_advance_pages.dart';
import 'midi_monitor_screen.dart';
import 'training_screen.dart';

enum DetailsSubPage {
  home,
  advanceKitEdit,
  midiAssign,
  padSong,
  advanceTrigger,
  advanceClick,
  training,
  song,
  wave,
  externalSampler,
  utility,
  librarian,
  fileManager,
  bulkDump,
  midiMonitor,
  hiHatMonitor,
  dataListReference,
}

String detailsSubPageTitle(DetailsSubPage page) {
  return switch (page) {
    DetailsSubPage.home => 'Details',
    DetailsSubPage.advanceKitEdit => 'Advance · Kit Edit',
    DetailsSubPage.midiAssign => 'MIDI -> Assign & Note Map (0–127)',
    DetailsSubPage.padSong => 'Kit · Pad Song / Phrase Trigger',
    DetailsSubPage.advanceTrigger => 'Advance · Trigger',
    DetailsSubPage.advanceClick => 'Advance · Click & Tap Tempo',
    DetailsSubPage.training => 'Training · Groove Check & Rhythm Gate',
    DetailsSubPage.song => 'Advance · Song (01–63)',
    DetailsSubPage.wave => 'Wave Manager (001–500)',
    DetailsSubPage.externalSampler => 'External Sampler Bank (.smp700)',
    DetailsSubPage.utility => 'Advance · Utility & Auto-Sync',
    DetailsSubPage.librarian => 'Internal Data · Librarian (.kit700)',
    DetailsSubPage.fileManager => 'File / USB Device (.T7A · .T7K · .T7T · .kit700)',
    DetailsSubPage.bulkDump => 'Bulk Dump Manager (Kits · Trigger · System)',
    DetailsSubPage.midiMonitor => 'MIDI Monitor & SysEx Inspector',
    DetailsSubPage.hiHatMonitor => 'Hi-Hat Controller & Calibration (CC#4)',
    DetailsSubPage.dataListReference => 'DTX700 Reference & Data List',
  };
}

class DetailsScreen extends StatelessWidget {
  const DetailsScreen({
    super.key,
    required this.studio,
    required this.subPage,
    required this.onSubPageChanged,
    required this.defaultKitPath,
    required this.onEditKitFromLibrarian,
  });

  final Dtx700StudioController studio;
  final DetailsSubPage subPage;
  final ValueChanged<DetailsSubPage> onSubPageChanged;
  final String defaultKitPath;
  final ValueChanged<int> onEditKitFromLibrarian;

  @override
  Widget build(BuildContext context) {
    return switch (subPage) {
      DetailsSubPage.home => _buildDetailsMenu(context),
      DetailsSubPage.advanceKitEdit => AdvanceKitEditPage(studio: studio),
      DetailsSubPage.midiAssign => MidiAssignPanel(
          studio: studio,
          accentColor: DtxTouchColors.accentDetails,
        ),
      DetailsSubPage.padSong => PadSongPanel(
          studio: studio,
          accentColor: DtxTouchColors.accentDetails,
        ),
      DetailsSubPage.advanceTrigger => AdvanceTriggerPage(studio: studio),
      DetailsSubPage.advanceClick => AdvanceClickPage(studio: studio),
      DetailsSubPage.training => TrainingScreen(studio: studio),
      DetailsSubPage.song => SongMenuPage(studio: studio),
      DetailsSubPage.wave => WaveMenuPage(studio: studio),
      DetailsSubPage.externalSampler => ExternalSamplerPanel(
          studio: studio,
          accentColor: DtxTouchColors.accentDetails,
        ),
      DetailsSubPage.utility => AdvanceUtilityPage(studio: studio),
      DetailsSubPage.librarian => LibrarianTab(
          container: studio.container,
          kitPath: studio.kitPath,
          defaultKitPath: defaultKitPath,
          error: studio.kitError,
          selected: studio.selectedKitIndex,
          hasUnsavedChanges: studio.hasUnsavedChanges,
          onLoaded: studio.setLoadedContainer,
          onError: studio.setLoadError,
          onSelect: studio.selectKit,
          onRenameKit: studio.renameKit,
          onEditKit: onEditKitFromLibrarian,
          onSaved: studio.markSaved,
          onReorderKit: studio.reorderKit,
        ),
      DetailsSubPage.fileManager => FileMenuPage(
          studio: studio,
          defaultKitPath: defaultKitPath,
        ),
      DetailsSubPage.bulkDump => BulkDumpTab(
          container: studio.container,
          selected: studio.selectedKitIndex,
          midiController: studio.midi,
          onBankReceived: studio.setReceivedBank,
          onSingleKitReceived: studio.setReceivedSingleKit,
        ),
      DetailsSubPage.midiMonitor => MidiMonitorScreen(studio: studio),
      DetailsSubPage.hiHatMonitor => ListView(
          padding: const EdgeInsets.all(12),
          children: <Widget>[
            HiHatCalibrationMonitor(
              studio: studio,
              accentColor: DtxTouchColors.accentDetails,
            ),
          ],
        ),
      DetailsSubPage.dataListReference => const DataListReferenceScreen(),
    };
  }

  Widget _buildDetailsMenu(BuildContext context) {
    const accent = DtxTouchColors.accentDetails;

    return ListenableBuilder(
      listenable: studio,
      builder: (context, _) {
        return ListView(
          padding: const EdgeInsets.fromLTRB(8, 6, 8, 12),
          children: <Widget>[
            // 1. ADVANCE SETTINGS
            _DetailsGroupCard(
              header: 'Advance Settings',
              accent: accent,
              items: <_DetailsRowSpec>[
                _DetailsRowSpec(
                  icon: Icons.album_outlined,
                  title: 'Kit Edit',
                  subtitle:
                      'Common, Trigger Input, Layer A/B/C/D, Voice & MIDI Assign',
                  onTap: () => onSubPageChanged(DetailsSubPage.advanceKitEdit),
                ),
                _DetailsRowSpec(
                  icon: Icons.cable_rounded,
                  title: AppI18n.t(
                    studio.utility.language,
                    id: 'MIDI -> Assign & Papan Note (0–127)',
                    en: 'MIDI -> Assign & Note Map (0–127)',
                  ),
                  subtitle:
                      'Note (4 Layer · Stack/Alt/Hold), CC, PC, Start/Continue/Stop & Occupancy Board',
                  onTap: () => onSubPageChanged(DetailsSubPage.midiAssign),
                ),
                _DetailsRowSpec(
                  icon: Icons.playlist_play_rounded,
                  title: 'Pad Song / Phrase Trigger',
                  subtitle: AppI18n.t(
                    studio.utility.language,
                    id: 'Picu Song 01–63 dari pukulan Pad (Play · Chase · Cutoff · Repeat · Vel Switch)',
                    en: 'Trigger Song 01–63 from Pad hits (Play · Chase · Cutoff · Repeat · Vel Switch)',
                  ),
                  onTap: () => onSubPageChanged(DetailsSubPage.padSong),
                ),
                _DetailsRowSpec(
                  icon: Icons.sensors_outlined,
                  title: 'Trigger',
                  subtitle: 'Input Mode (paired/separate), Custom Curve & 14-Pad Crosstalk',
                  onTap: () => onSubPageChanged(DetailsSubPage.advanceTrigger),
                ),
                _DetailsRowSpec(
                  icon: Icons.av_timer_outlined,
                  title: 'Click',
                  subtitle: 'Tap Tempo, Sound Set, Count Off, Human Voice & Beat Categories',
                  onTap: () => onSubPageChanged(DetailsSubPage.advanceClick),
                ),
                _DetailsRowSpec(
                  icon: Icons.speed_rounded,
                  title: 'Training (Groove Check & Rhythm Gate)',
                  subtitle: AppI18n.t(
                    studio.utility.language,
                    id: 'Meter akurasi tempo Early/Just/Late, Gate Easy/Normal/Strict & Measure Break',
                    en: 'Timing accuracy meter Early/Just/Late, Gate Easy/Normal/Strict & Measure Break',
                  ),
                  onTap: () => onSubPageChanged(DetailsSubPage.training),
                ),
                _DetailsRowSpec(
                  icon: Icons.queue_music_outlined,
                  title: 'Song',
                  subtitle: '63 Official Songs, Loop, Tempo, MIDI & Import SMF',
                  onTap: () => onSubPageChanged(DetailsSubPage.song),
                ),
                _DetailsRowSpec(
                  icon: Icons.graphic_eq,
                  title: 'Wave',
                  subtitle:
                      '500-Slot Wave Manager (001–500), External Sampler Tab, USB Scan & WAV Converter',
                  onTap: () => onSubPageChanged(DetailsSubPage.wave),
                ),
                _DetailsRowSpec(
                  icon: Icons.library_music_outlined,
                  title: 'External WAV Sampler Bank (.smp700)',
                  subtitle:
                      'Polyphonic 64-Voice 16/24-bit WAV Engine · Low-Latency Buffer · Unlimited RAM',
                  onTap: () => onSubPageChanged(DetailsSubPage.externalSampler),
                ),
                _DetailsRowSpec(
                  icon: Icons.settings_outlined,
                  title: 'Utility',
                  subtitle:
                      'Group Output Levels, Output Gain dB, Routing, Humanize, MIDI & FactSet',
                  onTap: () => onSubPageChanged(DetailsSubPage.utility),
                ),
              ],
            ),
            const SizedBox(height: 14),

            // 2. INTERNAL DATA MANAGEMENT
            _DetailsGroupCard(
              header: 'Internal Data Management',
              accent: accent,
              items: <_DetailsRowSpec>[
                _DetailsRowSpec(
                  icon: Icons.file_upload_outlined,
                  title: 'Export Internal Data',
                  subtitle: 'Save / Manage User Kits (.kit700) & Transmit SysEx Bulk Dump',
                  onTap: () => onSubPageChanged(DetailsSubPage.librarian),
                ),
                _DetailsRowSpec(
                  icon: Icons.usb_rounded,
                  title: 'File / USB Device (.T7A · .T7K · .T7T · .kit700)',
                  subtitle:
                      'Save / Load All Data (.T7A), Single Kit (.T7K/.kit), Trigger (.T7T), Rename, Delete & Format',
                  onTap: () => onSubPageChanged(DetailsSubPage.fileManager),
                ),
                _DetailsRowSpec(
                  icon: Icons.build_circle_outlined,
                  title: 'Kit Job (Copy · Exchange · Initialize)',
                  subtitle: AppI18n.t(
                    studio.utility.language,
                    id: 'Salin, tukar posisi, inisialisasi slot Kit & ekspor/impor Single Kit (.T7K)',
                    en: 'Copy, exchange, initialize Kit slots & export/import Single Kit (.T7K)',
                  ),
                  onTap: () => showKitJobDialog(context, studio: studio),
                ),
                _DetailsRowSpec(
                  icon: Icons.file_download_outlined,
                  title: 'Bulk Dump Manager (Kits · Trigger · System · .syx)',
                  subtitle:
                      'Receive / Transmit Single Kit, 60 User Kits, Trigger 01–20, System & .syx',
                  onTap: () => onSubPageChanged(DetailsSubPage.bulkDump),
                ),
                _DetailsRowSpec(
                  icon: Icons.terminal_rounded,
                  title: 'MIDI Monitor & SysEx Inspector',
                  subtitle: AppI18n.t(
                    studio.utility.language,
                    id: 'Log lalu-lintas MIDI IN/OUT real-time (hex & terjemahan parameter) + Copy SysEx',
                    en: 'Real-time MIDI IN/OUT traffic log (hex & decoded parameters) + Copy SysEx',
                  ),
                  onTap: () => onSubPageChanged(DetailsSubPage.midiMonitor),
                ),
                _DetailsRowSpec(
                  icon: Icons.hdr_weak,
                  title: 'Hi-Hat Controller & Calibration Monitor (CC#4)',
                  subtitle: AppI18n.t(
                    studio.utility.language,
                    id: 'Posisi pedal Hi-Hat real-time (0–127), Foot Close & Foot Splash Sensitivity',
                    en: 'Real-time Hi-Hat pedal position (0–127), Foot Close & Foot Splash Sensitivity',
                  ),
                  onTap: () => onSubPageChanged(DetailsSubPage.hiHatMonitor),
                ),
              ],
            ),
            const SizedBox(height: 14),

            // 3. DTX700 REFERENCE & DATA LIST
            _DetailsGroupCard(
              header: 'DTX700 Reference & Data List',
              accent: accent,
              items: <_DetailsRowSpec>[
                _DetailsRowSpec(
                  icon: Icons.menu_book_outlined,
                  title: 'Official DTX700 Data List (dtx700_en_dl_a0.pdf)',
                  subtitle:
                      '50 Preset Kits · 1,118 Instruments · 1,409 Voices · 63 Songs · 46 Effects · MIDI Format',
                  onTap: () =>
                      onSubPageChanged(DetailsSubPage.dataListReference),
                ),
              ],
            ),
            const SizedBox(height: 14),

            // 4. MISCELLANEOUS
            _DetailsGroupCard(
              header: 'Miscellaneous',
              accent: accent,
              items: <_DetailsRowSpec>[
                _DetailsRowSpec(
                  icon: Icons.language_outlined,
                  title: AppI18n.t(
                    studio.utility.language,
                    id: 'Bahasa (Language)',
                    en: 'Language (English / Bahasa Indonesia)',
                  ),
                  subtitle: AppI18n.isEnglish(studio.utility.language)
                      ? 'English (Tap to switch to Bahasa Indonesia)'
                      : 'Bahasa Indonesia (Ketuk untuk ganti ke English)',
                  onTap: studio.toggleAppLanguage,
                ),
                _DetailsRowSpec(
                  icon: Icons.description_outlined,
                  title: 'Open Source License',
                  subtitle: 'Flutter & third-party package licenses',
                  onTap: () => showLicensePage(
                    context: context,
                    applicationName: kAppTitle,
                    applicationVersion: kAppVersionFallback,
                  ),
                ),
                _DetailsRowSpec(
                  icon: Icons.info_outline,
                  title: AppI18n.t(
                    studio.utility.language,
                    id: 'About (Tentang Aplikasi)',
                    en: 'About App',
                  ),
                  subtitle:
                      '$kAppTitle · v$kAppVersionFallback · Update $kAppLastUpdated',
                  onTap: () => showAppAboutDialog(context),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _DetailsRowSpec {
  const _DetailsRowSpec({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
}

class _DetailsGroupCard extends StatelessWidget {
  const _DetailsGroupCard({
    required this.header,
    required this.accent,
    required this.items,
  });

  final String header;
  final Color accent;
  final List<_DetailsRowSpec> items;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 4),
          child: Text(
            header.toUpperCase(),
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w900,
              letterSpacing: 0.9,
              color: accent,
            ),
          ),
        ),
        Container(
          decoration: BoxDecoration(
            color: DtxTouchColors.surface,
            borderRadius: BorderRadius.circular(11),
            border: Border.all(
              color: DtxTouchColors.border.withValues(alpha: 0.65),
            ),
          ),
          child: Column(
            children: <Widget>[
              for (var i = 0; i < items.length; i++) ...<Widget>[
                ListTile(
                  dense: true,
                  visualDensity:
                      const VisualDensity(horizontal: 0, vertical: -3),
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 0),
                  leading: Icon(items[i].icon, color: accent, size: 18),
                  title: Text(
                    items[i].title,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  subtitle: Text(
                    items[i].subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 10.5,
                      color: DtxTouchColors.textSecondary,
                    ),
                  ),
                  trailing: const Icon(
                    Icons.chevron_right,
                    size: 16,
                    color: DtxTouchColors.textSecondary,
                  ),
                  onTap: items[i].onTap,
                ),
                if (i < items.length - 1)
                  Divider(
                    height: 1,
                    indent: 42,
                    color: DtxTouchColors.border.withValues(alpha: 0.4),
                  ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
