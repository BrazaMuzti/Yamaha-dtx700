// Yamaha DTX700 Studio & Touch
// ----------------------------
// Authentic Yamaha DTX Touch Dark Studio UI (#1E2025 / #2A2D34 / #3A3E47)
// with Dynamic Per-Tab Accent Colors & Complete Official Yamaha DTX700
// Hardware + Data List (`dtx700_en_dl_a0.pdf`) Integration:
//   - Tab 1: Kit Edit     (Cyan   #00E5FF) -> Kit Selection + KIT MODIFIER,
//                                             Edit Kit (Individual Pad / Mixer),
//                                             Layer Sound 2x2, Effect 4-tabs
//   - Tab 2: Trigger Edit (Amber  #FFB300) -> Minimalist Drum Visual, Pad Type,
//                                             Velocity Curve Detail
//   - Tab 3: Mixer        (Purple #B388FF) -> Master EQ & Phones EQ (5-Band
//                                             Parametric Graph + Table + Shape)
//   - Tab 4: Details      (Lime   #9CE800) -> Advance Settings (Kit Edit, Trigger,
//                                             Click, Song, Wave 001–500, Utility),
//                                             Internal Data Management, Official
//                                             DTX700 Data List Reference, About

import 'dart:async';
import 'dart:io';

import 'package:dtx700_app/core/app_info.dart';
import 'package:dtx700_app/core/dtx700_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'core/app_i18n.dart';
import 'core/ui_layout_mode.dart';
import 'kit_model.dart';
import 'models/dtx700_state.dart';
import 'models/qwerty_mapping.dart';
import 'midi/midi_service.dart';
import 'screens/details_screen.dart';
import 'screens/kit_edit_screen.dart';
import 'screens/master_eq_screen.dart';
import 'screens/trigger_edit_screen.dart';
import 'theme/dtx_touch_theme.dart';
import 'widgets/about_dialog.dart';
import 'widgets/drum_kit_visual.dart';
import 'widgets/midi_header_bar.dart';
import 'widgets/qwerty_mapping_dialog.dart';
import 'widgets/startup_checklist_dialog.dart';

export 'audio/external_wav_sampler.dart';
export 'audio/song_recorder_engine.dart';
export 'core/app_info.dart';
export 'core/ui_layout_mode.dart';
export 'core/dtx700_data_list.dart';
export 'kit_model.dart';
export 'menus/click_menu.dart';
export 'menus/file_menu.dart';
export 'menus/kit_menu.dart';
export 'menus/mixer_menu.dart';
export 'menus/song_menu.dart';
export 'menus/trigger_menu.dart';
export 'menus/utility_menu.dart';
export 'menus/wave_menu.dart';
export 'midi/midi_service.dart';
export 'models/dtx700_state.dart';
export 'models/qwerty_mapping.dart';
export 'screens/data_list_reference_screen.dart';
export 'screens/details_advance_pages.dart';
export 'screens/details_screen.dart';
export 'screens/kit_edit_screen.dart';
export 'screens/master_eq_screen.dart';
export 'screens/midi_monitor_screen.dart';
export 'screens/trigger_edit_screen.dart';
export 'tabs/bulk_dump_tab.dart';
export 'tabs/kit_pad_tab.dart';
export 'tabs/librarian_tab.dart';
export 'tabs/wav_tab.dart';
export 'theme/dtx_touch_theme.dart';
export 'wav_encoder.dart';
export 'widgets/about_dialog.dart';
export 'widgets/drum_kit_visual.dart';
export 'widgets/external_sampler_panel.dart';
export 'widgets/grouped_mixer_panel.dart';
export 'widgets/hihat_monitor_widget.dart';
export 'widgets/inst_selection_sheet.dart';
export 'widgets/interactive_drum_pads.dart';
export 'widgets/kit_selection_sheet.dart';
export 'widgets/layer_sound_modal.dart';
export 'widgets/midi_assign_panel.dart';
export 'widgets/midi_header_bar.dart';
export 'widgets/midi_note_occupancy_board.dart';
export 'widgets/midi_port_selector.dart';
export 'widgets/pad_effect_page.dart';
export 'widgets/pad_tools_dialog.dart';
export 'widgets/param_controls.dart';
export 'widgets/parametric_eq_widget.dart';
export 'widgets/qwerty_mapping_dialog.dart';
export 'widgets/rotary_controls.dart';
export 'widgets/startup_checklist_dialog.dart';
export 'widgets/studio_widgets.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: Color(0xFF181A1F),
      systemNavigationBarIconBrightness: Brightness.light,
      systemNavigationBarContrastEnforced: false,
    ),
  );
  await UiLayoutConfig.loadFromPreferences();
  runApp(const Dtx700StudioApp());
}

/// Factory container shipped with the Windows DTX700 Tools build, used as the
/// default path in Librarian & File menus.
const String kDefaultKitPath =
    '/home/indranm/Proyek/Yamaha_DTX700_Tools/extracted/app/FACTORY.kit700';

class Dtx700StudioApp extends StatefulWidget {
  const Dtx700StudioApp({
    super.key,
    this.initialContainer,
    this.initialKitPath,
    this.midiTransport,
    this.midiController,
    this.qwertyController,
    this.initialTabIndex = 0,
    this.initialKitDepth = KitEditDepth.kitSelection,
    this.persistWaveNames = true,
    this.onExitConfirmed,
  });

  final Kit700Container? initialContainer;
  final String? initialKitPath;
  final MidiTransport? midiTransport;
  final Dtx700MidiController? midiController;
  final QwertyMappingController? qwertyController;
  final int initialTabIndex;
  final KitEditDepth initialKitDepth;
  final bool persistWaveNames;
  final VoidCallback? onExitConfirmed;

  @override
  State<Dtx700StudioApp> createState() => _Dtx700StudioAppState();
}

class _Dtx700StudioAppState extends State<Dtx700StudioApp> {
  late int _activeTab = widget.initialTabIndex.clamp(0, 3);

  @override
  Widget build(BuildContext context) {
    final accent = DtxTouchColors.accentForTab(_activeTab);
    return MaterialApp(
      title: kAppTitle,
      debugShowCheckedModeBanner: false,
      theme: buildDtxTouchTheme(accent),
      home: StudioHome(
        initialContainer: widget.initialContainer,
        initialKitPath: widget.initialKitPath,
        midiTransport: widget.midiTransport,
        midiController: widget.midiController,
        qwertyController: widget.qwertyController,
        activeTabIndex: _activeTab,
        initialKitDepth: widget.initialKitDepth,
        persistWaveNames: widget.persistWaveNames,
        onExitConfirmed: widget.onExitConfirmed,
        onTabChanged: (t) => setState(() => _activeTab = t.clamp(0, 3)),
      ),
    );
  }
}

class StudioHome extends StatefulWidget {
  const StudioHome({
    super.key,
    this.initialContainer,
    this.initialKitPath,
    this.midiTransport,
    this.midiController,
    this.qwertyController,
    required this.activeTabIndex,
    required this.onTabChanged,
    this.initialKitDepth = KitEditDepth.kitSelection,
    this.persistWaveNames = true,
    this.onExitConfirmed,
  });

  final Kit700Container? initialContainer;
  final String? initialKitPath;
  final MidiTransport? midiTransport;
  final Dtx700MidiController? midiController;
  final QwertyMappingController? qwertyController;
  final int activeTabIndex;
  final ValueChanged<int> onTabChanged;
  final KitEditDepth initialKitDepth;
  final bool persistWaveNames;
  final VoidCallback? onExitConfirmed;

  @override
  State<StudioHome> createState() => _StudioHomeState();
}

class _StudioHomeState extends State<StudioHome> {
  late KitEditDepth _kitDepth = widget.initialKitDepth;
  bool _triggerInDetail = false;
  DetailsSubPage _detailsSubPage = DetailsSubPage.home;
  bool _showQwertyStrip = false;
  bool _showDesktopSidePads = true;
  bool _velocityHudVisible = false;
  int _velocityHudDelta = 0;
  Timer? _velocityHudTimer;

  late final Dtx700MidiController _midi;
  late final bool _ownsMidi;
  late final QwertyMappingController _qwerty;
  late final bool _ownsQwerty;
  late final Dtx700StudioController _studio;
  late final Listenable _mergedStudioListenable;

  @override
  void initState() {
    super.initState();
    if (widget.midiController != null) {
      _midi = widget.midiController!;
      _ownsMidi = false;
    } else {
      _midi = Dtx700MidiController(transport: widget.midiTransport);
      _ownsMidi = true;
    }

    if (widget.qwertyController != null) {
      _qwerty = widget.qwertyController!;
      _ownsQwerty = false;
    } else {
      _qwerty = QwertyMappingController();
      _ownsQwerty = true;
    }

    _studio = Dtx700StudioController(
      midi: _midi,
      initialContainer: widget.initialContainer,
      initialKitPath: widget.initialKitPath,
      persistWaveNames: widget.persistWaveNames,
    );
    _mergedStudioListenable = Listenable.merge(<Listenable>[
      _studio,
      _midi,
      _qwerty,
    ]);
    final isTestEnv =
        !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');
    _midi
        .refreshPorts(
          autoConnectDtx: !isTestEnv && _studio.autoConnectLastMidiDevice,
        )
        .then((_) {
          if (!isTestEnv &&
              _midi.isConnected &&
              _studio.autoReceiveKitOnConnect) {
            _studio.handleMidiAutoConnected();
          }
        });
    if (!isTestEnv) {
      unawaited(_studio.sampler.initialize());
      _midi.setHotPlugAutoConnect(_studio.autoConnectLastMidiDevice);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (_studio.suppressStartupChecklistWhenAllGreen &&
            _studio.allStartupChecklistItemsReady) {
          return;
        }
        _openStartupChecklistDialog();
      });
    }
    HardwareKeyboard.instance.addHandler(_handleGlobalKeyEvent);
  }

  Future<void> _openStartupChecklistDialog() async {
    await showStartupChecklistDialog(
      context,
      studio: _studio,
      onOpenMidiSheet: _openMidiConnectionSheet,
      onOpenUtilityMidi: () => _openDetailsTarget(DetailsSubPage.utility),
      onOpenWaveManager: () => _openDetailsTarget(DetailsSubPage.wave),
      onOpenBulkDump: () => _openDetailsTarget(DetailsSubPage.bulkDump),
    );
  }

  @override
  void dispose() {
    _velocityHudTimer?.cancel();
    HardwareKeyboard.instance.removeHandler(_handleGlobalKeyEvent);
    _studio.dispose();
    if (_ownsQwerty) _qwerty.dispose();
    if (_ownsMidi) {
      _midi.disconnect();
      _midi.dispose();
    }
    super.dispose();
  }

  /// Auto-disable QWERTY Pad Play whenever any text field has focus.
  bool _isTypingInTextField() {
    final focus = FocusManager.instance.primaryFocus;
    final ctx = focus?.context;
    if (ctx == null) return false;
    if (ctx.widget is EditableText) return true;
    return ctx.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  void _adjustQwertyVelocity(int delta) {
    final next = (_qwerty.keyVelocity + delta).clamp(1, 127);
    _qwerty.setKeyVelocity(next);
    _velocityHudTimer?.cancel();
    setState(() {
      _velocityHudDelta = delta;
      _velocityHudVisible = true;
    });
    _velocityHudTimer = Timer(const Duration(milliseconds: 1400), () {
      if (mounted) {
        setState(() => _velocityHudVisible = false);
      }
    });
  }

  bool _handleGlobalKeyEvent(KeyEvent event) {
    if (event is! KeyDownEvent) return false;
    if (_isTypingInTextField()) return false;
    final kb = HardwareKeyboard.instance;

    // Global UI Zoom shortcuts (Ctrl+= / Ctrl+- / Ctrl+0)
    if (kb.isControlPressed && !kb.isAltPressed && !kb.isMetaPressed) {
      final key = event.logicalKey;
      final ch = event.character;
      if (key == LogicalKeyboardKey.equal ||
          key == LogicalKeyboardKey.add ||
          key == LogicalKeyboardKey.numpadAdd ||
          ch == '+' ||
          ch == '=') {
        _studio.zoomIn();
        return true;
      }
      if (key == LogicalKeyboardKey.minus ||
          key == LogicalKeyboardKey.underscore ||
          key == LogicalKeyboardKey.numpadSubtract ||
          ch == '-' ||
          ch == '_') {
        _studio.zoomOut();
        return true;
      }
      if (key == LogicalKeyboardKey.digit0 ||
          key == LogicalKeyboardKey.numpad0 ||
          ch == '0') {
        _studio.resetUiZoom();
        return true;
      }
    }

    // Global Key Velocity shortcuts (+ / = / Numpad+ and - / _ / Numpad-):
    //   Normal: ±10 | Shift: ±1 | Alt: ±20 (inactive while typing in text fields)
    if (!kb.isControlPressed && !kb.isMetaPressed) {
      final key = event.logicalKey;
      final ch = event.character;
      final isPlus =
          key == LogicalKeyboardKey.equal ||
          key == LogicalKeyboardKey.add ||
          key == LogicalKeyboardKey.numpadAdd ||
          ch == '+' ||
          ch == '=';
      final isMinus =
          key == LogicalKeyboardKey.minus ||
          key == LogicalKeyboardKey.underscore ||
          key == LogicalKeyboardKey.numpadSubtract ||
          ch == '-' ||
          ch == '_';
      if (isPlus || isMinus) {
        final step = kb.isAltPressed ? 20 : (kb.isShiftPressed ? 1 : 10);
        _adjustQwertyVelocity(isPlus ? step : -step);
        return true;
      }
    }

    // Global Undo / Redo keyboard shortcuts (Ctrl+Z / Ctrl+Y / Ctrl+Shift+Z)
    if (kb.isControlPressed && !kb.isAltPressed && !kb.isMetaPressed) {
      if (event.logicalKey == LogicalKeyboardKey.keyZ) {
        if (kb.isShiftPressed) {
          if (_studio.redo()) return true;
        } else {
          if (_studio.undo()) return true;
        }
      } else if (event.logicalKey == LogicalKeyboardKey.keyY) {
        if (_studio.redo()) return true;
      }
      return false;
    }

    if (!_qwerty.enabled) return false;
    if (kb.isControlPressed || kb.isAltPressed || kb.isMetaPressed) {
      return false;
    }
    final label =
        event.logicalKey == LogicalKeyboardKey.space
            ? 'SPACE'
            : event.logicalKey.keyLabel;
    final zoneId = _qwerty.zoneForKey(label);
    if (zoneId == null) return false;

    final zone = findPadZoneById(zoneId);
    final velocity = _qwerty.computePlayVelocity(
      softModifier: kb.isShiftPressed,
    );
    final normX = ((velocity - 20) / 107.0).clamp(0.15, 0.85);
    _studio.triggerPadZone(zone, velocity, normX: normX, fromQwerty: true);
    return true;
  }

  void _showSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
    );
  }

  Future<void> _handleGlobalSave() async {
    final msg = await _studio.saveProjectToDisk();
    _showSnack(msg);
  }

  Future<void> _handleGlobalStore() async {
    var targetSlot = _studio.selectedKitIndex.clamp(0, kDtxUserKitCount - 1);
    final confirmedSlot = await showDialog<int>(
      context: context,
      builder:
          (ctx) => StatefulBuilder(
            builder:
                (ctx, setLocal) => AlertDialog(
                  title: const Text('Store Kit ke Modul DTX700'),
                  content: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      const Text(
                        'Kirim perintah SysEx Kit Store agar perubahan tersimpan permanen '
                        'ke slot User Kit (U01–U10 / Kit 51–60) di memori internal modul Yamaha DTX700.',
                        style: TextStyle(fontSize: 12.5),
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<int>(
                        value: targetSlot,
                        decoration: const InputDecoration(
                          labelText:
                              'Slot Tujuan User Kit (U01–U10 · Kit 51–60)',
                          isDense: true,
                        ),
                        items: List<DropdownMenuItem<int>>.generate(
                          kDtxUserKitCount,
                          (i) => DropdownMenuItem<int>(
                            value: i,
                            child: Text(
                              '${formatKitNumber(i)} (Kit ${51 + i})',
                            ),
                          ),
                        ),
                        onChanged: (v) {
                          if (v != null) setLocal(() => targetSlot = v);
                        },
                      ),
                    ],
                  ),
                  actions: <Widget>[
                    TextButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      child: const Text('Batal'),
                    ),
                    FilledButton.icon(
                      onPressed: () => Navigator.of(ctx).pop(targetSlot),
                      icon: const Icon(Icons.memory, size: 16),
                      label: Text('Store ke ${formatKitNumber(targetSlot)}'),
                    ),
                  ],
                ),
          ),
    );
    if (confirmedSlot == null || !mounted) return;
    final msg = await _studio.storeActiveKitToModule(
      targetSlotIndex: confirmedSlot,
    );
    _showSnack(msg);
  }

  Future<void> _handleGlobalRevert() async {
    final ok = await showDialog<bool>(
      context: context,
      builder:
          (ctx) => AlertDialog(
            title: const Text('Reset (Revert) Sebelum Edit?'),
            content: Text(
              'Kembalikan seluruh parameter ${_studio.activeKitDisplayLabel} '
              'ke kondisi awal saat kit dibuka (sebelum diedit)?',
            ),
            actions: <Widget>[
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('Batal'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(ctx).pop(true),
                child: const Text('Revert'),
              ),
            ],
          ),
    );
    if (ok == true && mounted) {
      if (_studio.revertActiveKit()) {
        _showSnack('Parameter dikembalikan ke kondisi awal sebelum edit.');
      }
    }
  }

  Future<void> _handleGlobalFactoryReset() async {
    final ok = await showDialog<bool>(
      context: context,
      builder:
          (ctx) => AlertDialog(
            title: const Row(
              children: <Widget>[
                Icon(Icons.warning_amber_rounded, color: Colors.redAccent),
                SizedBox(width: 8),
                Expanded(child: Text('Konfirmasi Factory Reset')),
              ],
            ),
            content: const Text(
              'Kembalikan parameter Kit, Pad, Layer, Master/Phones EQ, dan Utility '
              'ke nilai default pabrik Yamaha DTX700? Aksi ini juga dapat di-Undo '
              'pada sesi ini.',
            ),
            actions: <Widget>[
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('Batal'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.redAccent,
                  foregroundColor: Colors.white,
                ),
                onPressed: () => Navigator.of(ctx).pop(true),
                child: const Text('Ya, Factory Reset'),
              ),
            ],
          ),
    );
    if (ok == true && mounted) {
      _studio.executeFactoryReset();
      _showSnack('Factory Reset DTX700 berhasil dijalankan.');
    }
  }

  bool get _canGoBack {
    return switch (widget.activeTabIndex) {
      0 => _kitDepth != KitEditDepth.kitSelection,
      1 => _triggerInDetail,
      3 => _detailsSubPage != DetailsSubPage.home,
      _ => false,
    };
  }

  bool _exitDialogOpen = false;

  void _handleBack() {
    setState(() {
      switch (widget.activeTabIndex) {
        case 0:
          if (_kitDepth == KitEditDepth.padEffect) {
            _kitDepth = KitEditDepth.editKit;
          } else if (_kitDepth == KitEditDepth.editKit) {
            _kitDepth = KitEditDepth.kitSelection;
          }
        case 1:
          _triggerInDetail = false;
        case 3:
          _detailsSubPage = DetailsSubPage.home;
      }
    });
  }

  /// Unified Back handler for Android system Back button, swipe-back gesture
  /// (`PopScope`), and the top-left header Back icon:
  ///   - Closes active sub-page first when `_canGoBack` is true.
  ///   - When already on the root/home screen, opens the bilingual Exit
  ///     Confirmation Warning dialog instead of exiting abruptly.
  void _handleSystemOrHeaderBack() {
    if (_canGoBack) {
      _handleBack();
      return;
    }
    _requestExitConfirmation();
  }

  Future<void> _requestExitConfirmation() async {
    if (_exitDialogOpen || !mounted) return;
    _exitDialogOpen = true;
    final lang = _studio.utility.language;
    final hasUnsaved = _studio.hasUnsavedChanges;
    String? choice;
    try {
      choice = await showDialog<String>(
        context: context,
        builder:
            (ctx) => AlertDialog(
              key: const Key('exit_confirmation_dialog'),
              backgroundColor: DtxTouchColors.surface,
              title: Row(
                children: <Widget>[
                  Icon(
                    hasUnsaved
                        ? Icons.warning_amber_rounded
                        : Icons.exit_to_app_rounded,
                    color: hasUnsaved ? Colors.amberAccent : Colors.redAccent,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      AppI18n.t(
                        lang,
                        id: 'Keluar dari Aplikasi?',
                        en: 'Exit Application?',
                      ),
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    AppI18n.t(
                      lang,
                      id:
                          'Pastikan Anda sudah menyimpan perubahan Kit/Trigger ke modul Yamaha DTX700 sebelum keluar.',
                      en:
                          'Make sure you have saved your Kit/Trigger changes to the Yamaha DTX700 module before exiting.',
                    ),
                    style: const TextStyle(fontSize: 12.5),
                  ),
                  if (hasUnsaved) ...<Widget>[
                    const SizedBox(height: 10),
                    Container(
                      key: const Key('exit_unsaved_warning'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.amberAccent.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: Colors.amberAccent.withValues(alpha: 0.7),
                        ),
                      ),
                      child: Row(
                        children: <Widget>[
                          const Icon(
                            Icons.info_outline_rounded,
                            size: 16,
                            color: Colors.amberAccent,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              AppI18n.t(
                                lang,
                                id:
                                    'Ada perubahan Kit/Trigger yang belum disimpan!',
                                en: 'You have unsaved Kit/Trigger changes!',
                              ),
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: Colors.amberAccent,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
              actions: <Widget>[
                TextButton(
                  key: const Key('exit_cancel_button'),
                  onPressed: () => Navigator.of(ctx).pop('cancel'),
                  child: Text(AppI18n.t(lang, id: 'Batal', en: 'Cancel')),
                ),
                if (hasUnsaved)
                  FilledButton.tonalIcon(
                    key: const Key('exit_save_and_exit_button'),
                    onPressed: () => Navigator.of(ctx).pop('save_and_exit'),
                    icon: const Icon(Icons.save_rounded, size: 16),
                    label: Text(
                      AppI18n.t(lang, id: 'Simpan & Keluar', en: 'Save & Exit'),
                    ),
                  ),
                FilledButton.icon(
                  key: const Key('exit_confirm_button'),
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.redAccent,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () => Navigator.of(ctx).pop('exit'),
                  icon: const Icon(Icons.exit_to_app_rounded, size: 16),
                  label: Text(AppI18n.t(lang, id: 'Keluar', en: 'Exit')),
                ),
              ],
            ),
      );
    } finally {
      _exitDialogOpen = false;
    }

    if (!mounted) return;
    if (choice == 'save_and_exit') {
      try {
        await _studio.saveProjectToDisk();
      } catch (_) {}
      if (_midi.isConnected) {
        try {
          await _studio.storeActiveKitToModule(
            targetSlotIndex: _studio.selectedKitIndex.clamp(
              0,
              kDtxUserKitCount - 1,
            ),
          );
        } catch (_) {}
      }
      await _performCleanExit();
    } else if (choice == 'exit') {
      await _performCleanExit();
    }
  }

  Future<void> _performCleanExit() async {
    try {
      await _midi.disconnect();
    } catch (_) {}
    if (widget.onExitConfirmed != null) {
      widget.onExitConfirmed!();
      return;
    }
    if (!kIsWeb && Platform.isAndroid) {
      await SystemNavigator.pop();
    } else if (!kIsWeb &&
        (Platform.isLinux || Platform.isWindows || Platform.isMacOS)) {
      exit(0);
    }
  }

  String get _pageTitle {
    return switch (widget.activeTabIndex) {
      0 => switch (_kitDepth) {
        KitEditDepth.kitSelection => 'Kit Selection',
        KitEditDepth.editKit => 'Edit Kit · ${_studio.activeKitDisplayLabel}',
        KitEditDepth.padEffect => 'Effect · ${_studio.selectedZone.id}',
      },
      1 =>
        _triggerInDetail
            ? 'Trigger Detail · ${_studio.selectedZone.id}'
            : 'Trigger Edit',
      2 => 'Master & Phones EQ',
      _ => detailsSubPageTitle(_detailsSubPage),
    };
  }

  Future<void> _openMidiConnectionSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: DtxTouchColors.surface,
      builder:
          (ctx) => Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    const Icon(Icons.usb, color: DtxTouchColors.connectedGreen),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'MIDI IN / OUT (ALSA Seq qpwgraph · RawMIDI · USB OTG)',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                MidiHeaderBar(
                  controller: _midi,
                  studio: _studio,
                  qwerty: _qwerty,
                ),
              ],
            ),
          ),
    );
  }

  void _openDetailsTarget(DetailsSubPage target) {
    widget.onTabChanged(3);
    setState(() => _detailsSubPage = target);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _mergedStudioListenable,
      builder: (context, _) {
        final tabIdx = widget.activeTabIndex;
        final accent = DtxTouchColors.accentForTab(tabIdx);
        final zoom = _studio.uiZoom.clamp(0.70, 1.50);
        final rawMq = MediaQuery.of(context);
        final scaledSize = Size(
          rawMq.size.width / zoom,
          rawMq.size.height / zoom,
        );
        final width = scaledSize.width;
        final isWideDesktop =
            UiLayoutConfig.isStudioWide(context, sizeOverride: scaledSize) &&
            (width >= 1060 ||
                UiLayoutConfig.mode.value == UiLayoutMode.studioWide);
        final isLandscapeCompact = UiLayoutConfig.isCompactLandscape(
          context,
          sizeOverride: scaledSize,
        );
        final isCompactHeader = isLandscapeCompact || isWideDesktop;
        final showSideDock =
            isWideDesktop &&
            _showDesktopSidePads &&
            (tabIdx == 2 || tabIdx == 3);

        final activeBody = switch (tabIdx) {
          0 => KitEditScreen(
            studio: _studio,
            qwerty: _qwerty,
            depth: _kitDepth,
            onDepthChanged: (d) => setState(() => _kitDepth = d),
          ),
          1 => TriggerEditScreen(
            studio: _studio,
            qwerty: _qwerty,
            inDetail: _triggerInDetail,
            onInDetailChanged: (v) => setState(() => _triggerInDetail = v),
          ),
          2 => MasterEqScreen(studio: _studio, qwerty: _qwerty),
          _ => DetailsScreen(
            studio: _studio,
            subPage: _detailsSubPage,
            onSubPageChanged: (p) => setState(() => _detailsSubPage = p),
            defaultKitPath: kDefaultKitPath,
            onEditKitFromLibrarian: (kitIdx) {
              _studio.selectKit(kitIdx);
              widget.onTabChanged(0);
              setState(() => _kitDepth = KitEditDepth.editKit);
            },
          ),
        };

        final scaffold = PopScope(
          key: const Key('app_root_pop_scope'),
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (didPop) return;
            _handleSystemOrHeaderBack();
          },
          child: SafeArea(
            key: const Key('app_root_safe_area'),
            top: true,
            bottom: false,
            left: true,
            right: true,
            child: Scaffold(
              key: const Key('main_app_scaffold'),
              extendBody: false,
              extendBodyBehindAppBar: false,
              appBar: AppBar(
                toolbarHeight:
                    isLandscapeCompact ? 38 : (isWideDesktop ? 42 : 46),
                titleSpacing: 4,
                leadingWidth: isCompactHeader ? 72 : 78,
                leading: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    IconButton(
                      key: const Key('header_back_button'),
                      tooltip:
                          _canGoBack
                              ? 'Back'
                              : AppI18n.t(
                                _studio.utility.language,
                                id: 'Keluar dari Aplikasi',
                                en: 'Exit Application',
                              ),
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 32,
                        minHeight: 32,
                      ),
                      onPressed: _handleSystemOrHeaderBack,
                      icon: Icon(
                        Icons.chevron_left,
                        size: 24,
                        color:
                            _canGoBack ? accent : DtxTouchColors.textSecondary,
                      ),
                    ),
                    Padding(
                      padding: EdgeInsets.zero,
                      child: InkWell(
                        onTap: _openStartupChecklistDialog,
                        onLongPress: _openMidiConnectionSheet,
                        borderRadius: BorderRadius.circular(16),
                        child: Tooltip(
                          message:
                              _midi.isConnected
                                  ? 'MIDI Connected (${_midi.connectedPort?.name ?? 'YAMAHA DTX700'}) — Tap: Connection Checklist'
                                  : 'MIDI Disconnected — Tap: Quick Setup Checklist',
                          child: Container(
                            width: isCompactHeader ? 26 : 28,
                            height: isCompactHeader ? 26 : 28,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: DtxTouchColors.surface,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color:
                                    _midi.isConnected
                                        ? DtxTouchColors.connectedGreen
                                        : DtxTouchColors.border,
                                width: 1.4,
                              ),
                            ),
                            child: Container(
                              width: 10,
                              height: 10,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color:
                                    _midi.isConnected
                                        ? DtxTouchColors.connectedGreen
                                        : DtxTouchColors.textSecondary
                                            .withValues(alpha: 0.45),
                                boxShadow:
                                    _midi.isConnected
                                        ? const <BoxShadow>[
                                          BoxShadow(
                                            color:
                                                DtxTouchColors.connectedGreen,
                                            blurRadius: 7,
                                          ),
                                        ]
                                        : null,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                title: Text(
                  _pageTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: isLandscapeCompact ? 13.5 : 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                centerTitle: width >= 960,
                actions: <Widget>[
                  // Quick Auto-Sync toggle button in Header
                  if (width >= 560)
                    Padding(
                      padding: const EdgeInsets.only(right: 3),
                      child: Tooltip(
                        message:
                            _studio.autoSyncParameterChanges
                                ? 'Auto-Sync Parameter Changes: ON (Tap untuk matikan)'
                                : 'Auto-Sync Parameter Changes: OFF (Tap untuk aktifkan)',
                        child: InkWell(
                          onTap:
                              () => _studio.setAutoSyncParameterChanges(
                                !_studio.autoSyncParameterChanges,
                              ),
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            padding: EdgeInsets.symmetric(
                              horizontal: isLandscapeCompact ? 5 : 7,
                              vertical: isLandscapeCompact ? 3 : 4,
                            ),
                            decoration: BoxDecoration(
                              color:
                                  _studio.autoSyncParameterChanges
                                      ? DtxTouchColors.connectedGreen
                                          .withValues(alpha: 0.16)
                                      : DtxTouchColors.surface,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color:
                                    _studio.autoSyncParameterChanges
                                        ? DtxTouchColors.connectedGreen
                                        : DtxTouchColors.border,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                Icon(
                                  Icons.sync_rounded,
                                  size: 13,
                                  color:
                                      _studio.autoSyncParameterChanges
                                          ? DtxTouchColors.connectedGreen
                                          : DtxTouchColors.textSecondary,
                                ),
                                const SizedBox(width: 3),
                                Text(
                                  _studio.autoSyncParameterChanges
                                      ? 'Sync ON'
                                      : 'Sync OFF',
                                  style: TextStyle(
                                    fontSize: isLandscapeCompact ? 9.5 : 10,
                                    fontWeight: FontWeight.w700,
                                    color:
                                        _studio.autoSyncParameterChanges
                                            ? DtxTouchColors.connectedGreen
                                            : DtxTouchColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  // Quick Global UI Zoom controls (A- / 100% / A+) in Header
                  if (width >= 640)
                    Padding(
                      padding: const EdgeInsets.only(right: 3),
                      child: Container(
                        decoration: BoxDecoration(
                          color: DtxTouchColors.surface,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: DtxTouchColors.border),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            InkWell(
                              key: const Key('header_zoom_out'),
                              onTap: _studio.zoomOut,
                              borderRadius: const BorderRadius.horizontal(
                                left: Radius.circular(7),
                              ),
                              child: Padding(
                                padding: EdgeInsets.symmetric(
                                  horizontal: isLandscapeCompact ? 4 : 6,
                                  vertical: isLandscapeCompact ? 3 : 4,
                                ),
                                child: Text(
                                  'A-',
                                  style: TextStyle(
                                    fontSize: isLandscapeCompact ? 9.5 : 10,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ),
                            InkWell(
                              key: const Key('header_zoom_reset'),
                              onTap: _studio.resetUiZoom,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 5,
                                  vertical: 5,
                                ),
                                child: Text(
                                  '${_studio.uiZoomPercent}%',
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800,
                                    color:
                                        _studio.uiZoomPercent == 100
                                            ? DtxTouchColors.textSecondary
                                            : accent,
                                  ),
                                ),
                              ),
                            ),
                            InkWell(
                              key: const Key('header_zoom_in'),
                              onTap: _studio.zoomIn,
                              borderRadius: const BorderRadius.horizontal(
                                right: Radius.circular(9),
                              ),
                              child: const Padding(
                                padding: EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 5,
                                ),
                                child: Text(
                                  'A+',
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  // Quick TAP TEMPO button in Header (Android Landscape & Desktop width >= 580)
                  if (width >= 580)
                    Padding(
                      padding: const EdgeInsets.only(right: 3),
                      child: Tooltip(
                        message:
                            'Tap Tempo (${_studio.click.tempo} BPM) — Ketuk berulang untuk set tempo Click & Kit secara real-time',
                        child: InkWell(
                          key: const Key('header_tap_tempo_button'),
                          onTap: _studio.tapTempo,
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            padding: EdgeInsets.symmetric(
                              horizontal: isLandscapeCompact ? 5 : 7,
                              vertical: isLandscapeCompact ? 3 : 4,
                            ),
                            decoration: BoxDecoration(
                              color: DtxTouchColors.surface,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: DtxTouchColors.accentTriggerEdit
                                    .withValues(alpha: 0.7),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                const Icon(
                                  Icons.touch_app_rounded,
                                  size: 13,
                                  color: DtxTouchColors.accentTriggerEdit,
                                ),
                                const SizedBox(width: 3),
                                Text(
                                  'TAP ${_studio.click.tempo}',
                                  style: TextStyle(
                                    fontSize: isLandscapeCompact ? 9.5 : 10,
                                    fontWeight: FontWeight.w800,
                                    color: DtxTouchColors.accentTriggerEdit,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  // Quick Language Switcher (EN | ID) in Header
                  Padding(
                    padding: const EdgeInsets.only(right: 3),
                    child: Tooltip(
                      message: AppI18n.t(
                        _studio.utility.language,
                        id: 'Ganti Bahasa (Bahasa Indonesia / English)',
                        en: 'Switch Language (English / Bahasa Indonesia)',
                      ),
                      child: InkWell(
                        key: const Key('header_language_toggle'),
                        onTap: _studio.toggleAppLanguage,
                        borderRadius: BorderRadius.circular(8),
                        child: Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: isLandscapeCompact ? 5 : 6,
                            vertical: isLandscapeCompact ? 3 : 4,
                          ),
                          decoration: BoxDecoration(
                            color: DtxTouchColors.surface,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color:
                                  _studio.isEnglish
                                      ? accent.withValues(alpha: 0.7)
                                      : DtxTouchColors.border,
                            ),
                          ),
                          child: Text(
                            _studio.isEnglish ? 'EN' : 'ID',
                            style: TextStyle(
                              fontSize: isLandscapeCompact ? 9.5 : 10,
                              fontWeight: FontWeight.w900,
                              color:
                                  _studio.isEnglish
                                      ? accent
                                      : DtxTouchColors.textPrimary,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  // Quick External WAV Sampler Bank button in Header
                  Padding(
                    padding: const EdgeInsets.only(right: 4),
                    child: Tooltip(
                      message:
                          'External WAV Sampler Bank (.smp700) — ${_studio.activeKitExternalWavCount} WAV aktif',
                      child: InkWell(
                        key: const Key('header_sampler_button'),
                        onTap:
                            () => _openDetailsTarget(
                              DetailsSubPage.externalSampler,
                            ),
                        borderRadius: BorderRadius.circular(10),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color:
                                _studio.activeKitExternalWavCount > 0
                                    ? DtxTouchColors.accentDetails.withValues(
                                      alpha: 0.2,
                                    )
                                    : DtxTouchColors.surface,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color:
                                  _studio.activeKitExternalWavCount > 0
                                      ? DtxTouchColors.accentDetails
                                      : DtxTouchColors.border,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              Icon(
                                Icons.graphic_eq_rounded,
                                size: 15,
                                color:
                                    _studio.activeKitExternalWavCount > 0
                                        ? DtxTouchColors.accentDetails
                                        : DtxTouchColors.textPrimary,
                              ),
                              if (width >= 540) ...<Widget>[
                                const SizedBox(width: 4),
                                Text(
                                  _studio.activeKitExternalWavCount > 0
                                      ? 'Sampler (${_studio.activeKitExternalWavCount})'
                                      : 'Sampler',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color:
                                        _studio.activeKitExternalWavCount > 0
                                            ? DtxTouchColors.accentDetails
                                            : DtxTouchColors.textPrimary,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  // Quick QWERTY Pad Play + Key Velocity toggle button
                  Padding(
                    padding: const EdgeInsets.only(right: 4),
                    child: InkWell(
                      onTap:
                          () => setState(
                            () => _showQwertyStrip = !_showQwertyStrip,
                          ),
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color:
                              _qwerty.enabled
                                  ? accent.withValues(alpha: 0.22)
                                  : DtxTouchColors.surface,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color:
                                _qwerty.enabled
                                    ? accent
                                    : DtxTouchColors.border,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Icon(
                              Icons.keyboard_outlined,
                              size: 15,
                              color:
                                  _qwerty.enabled
                                      ? accent
                                      : DtxTouchColors.textSecondary,
                            ),
                            if (width >= 480) ...<Widget>[
                              const SizedBox(width: 5),
                              Text(
                                'QWERTY ${_qwerty.enabled ? 'ON' : 'OFF'} · V${_qwerty.keyVelocity}',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color:
                                      _qwerty.enabled
                                          ? accent
                                          : DtxTouchColors.textPrimary,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (isWideDesktop && (tabIdx == 2 || tabIdx == 3))
                    IconButton(
                      tooltip:
                          _showDesktopSidePads
                              ? 'Hide Split-View Drum Pads'
                              : 'Show Split-View Drum Pads',
                      onPressed:
                          () => setState(
                            () => _showDesktopSidePads = !_showDesktopSidePads,
                          ),
                      icon: Icon(
                        Icons.view_sidebar_outlined,
                        size: 20,
                        color:
                            _showDesktopSidePads
                                ? accent
                                : DtxTouchColors.textSecondary,
                      ),
                    ),
                  // Overflow Menu (⋮): MIDI Ports, Kit Save/Load, Bulk Dump, Key Mapping, About
                  PopupMenuButton<String>(
                    tooltip: 'Menu',
                    icon: const Icon(Icons.more_vert),
                    onSelected: (choice) {
                      switch (choice) {
                        case 'target_lock':
                          _openTargetLockDialog();
                        case 'language':
                          _studio.toggleAppLanguage();
                        case 'checklist':
                          _openStartupChecklistDialog();
                        case 'midi':
                          _openMidiConnectionSheet();
                        case 'monitor':
                          _openDetailsTarget(DetailsSubPage.midiMonitor);
                        case 'midi_assign':
                          _openDetailsTarget(DetailsSubPage.midiAssign);
                        case 'qwerty':
                          showQwertyMappingDialog(context, controller: _qwerty);
                        case 'save_load':
                          _openDetailsTarget(DetailsSubPage.librarian);
                        case 'bulk':
                          _openDetailsTarget(DetailsSubPage.bulkDump);
                        case 'wave':
                          _openDetailsTarget(DetailsSubPage.wave);
                        case 'sampler':
                          _openDetailsTarget(DetailsSubPage.externalSampler);
                        case 'about':
                          showAppAboutDialog(context);
                      }
                    },
                    itemBuilder: (_) {
                      final lang = _studio.utility.language;
                      return <PopupMenuEntry<String>>[
                        PopupMenuItem<String>(
                          value: 'target_lock',
                          child: Row(
                            children: <Widget>[
                              Icon(
                                _studio.hasAnyTargetLock
                                    ? Icons.lock_rounded
                                    : Icons.lock_open_rounded,
                                size: 18,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  _studio.hasAnyTargetLock
                                      ? 'Target Lock (LOCKED: ${_studio.targetLockBadgeLabel})'
                                      : AppI18n.t(
                                        lang,
                                        id: 'Target Lock (Pad / Zone / Layer)',
                                        en: 'Target Lock (Pad / Zone / Layer)',
                                      ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        PopupMenuItem<String>(
                          value: 'language',
                          child: Row(
                            children: <Widget>[
                              const Icon(Icons.language_rounded, size: 18),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  AppI18n.t(
                                    lang,
                                    id: 'Bahasa: Indonesia → English',
                                    en: 'Language: English → Bahasa Indonesia',
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const PopupMenuDivider(),
                        const PopupMenuItem<String>(
                          value: 'checklist',
                          child: Row(
                            children: <Widget>[
                              Icon(Icons.checklist_rtl_rounded, size: 18),
                              SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Quick Setup & Connection Checklist',
                                ),
                              ),
                            ],
                          ),
                        ),
                        const PopupMenuItem<String>(
                          value: 'midi',
                          child: Row(
                            children: <Widget>[
                              Icon(Icons.usb, size: 18),
                              SizedBox(width: 8),
                              Expanded(
                                child: Text('MIDI Ports (ALSA Seq / USB OTG)'),
                              ),
                            ],
                          ),
                        ),
                        const PopupMenuItem<String>(
                          value: 'monitor',
                          child: Row(
                            children: <Widget>[
                              Icon(Icons.terminal_rounded, size: 18),
                              SizedBox(width: 8),
                              Expanded(
                                child: Text('MIDI Monitor & SysEx Inspector'),
                              ),
                            ],
                          ),
                        ),
                        const PopupMenuItem<String>(
                          value: 'midi_assign',
                          child: Row(
                            children: <Widget>[
                              Icon(Icons.cable_rounded, size: 18),
                              SizedBox(width: 8),
                              Expanded(
                                child: Text('MIDI Assign & Note Map (0–127)'),
                              ),
                            ],
                          ),
                        ),
                        const PopupMenuItem<String>(
                          value: 'qwerty',
                          child: Row(
                            children: <Widget>[
                              Icon(Icons.keyboard_outlined, size: 18),
                              SizedBox(width: 8),
                              Expanded(child: Text('Edit QWERTY Key Mapping')),
                            ],
                          ),
                        ),
                        const PopupMenuDivider(),
                        const PopupMenuItem<String>(
                          value: 'save_load',
                          child: Row(
                            children: <Widget>[
                              Icon(Icons.save_outlined, size: 18),
                              SizedBox(width: 8),
                              Expanded(
                                child: Text('Kit Save / Load (.kit700)'),
                              ),
                            ],
                          ),
                        ),
                        const PopupMenuItem<String>(
                          value: 'bulk',
                          child: Row(
                            children: <Widget>[
                              Icon(Icons.swap_vert_circle_outlined, size: 18),
                              SizedBox(width: 8),
                              Expanded(child: Text('SysEx Bulk Dump')),
                            ],
                          ),
                        ),
                        const PopupMenuItem<String>(
                          value: 'wave',
                          child: Row(
                            children: <Widget>[
                              Icon(Icons.graphic_eq, size: 18),
                              SizedBox(width: 8),
                              Expanded(child: Text('Wave Manager (001–500)')),
                            ],
                          ),
                        ),
                        const PopupMenuItem<String>(
                          value: 'sampler',
                          child: Row(
                            children: <Widget>[
                              Icon(Icons.library_music_outlined, size: 18),
                              SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'External WAV Sampler Bank (.smp700)',
                                ),
                              ),
                            ],
                          ),
                        ),
                        const PopupMenuDivider(),
                        PopupMenuItem<String>(
                          value: 'about',
                          child: Row(
                            children: <Widget>[
                              const Icon(Icons.info_outline, size: 18),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  AppI18n.t(
                                    lang,
                                    id: 'About (Tentang Aplikasi)',
                                    en: 'About Application',
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ];
                    },
                  ),
                ],
              ),
              body: ClipRect(
                key: const Key('main_scaffold_body_clip'),
                child: Stack(
                  children: <Widget>[
                    Column(
                      children: <Widget>[
                        // 1. Permanent Global Action Toolbar:
                        //    Undo | Redo | Save | Store | Revert | Factory Reset | MIDI Learn | Posisi Drum Pad
                        _buildGlobalActionToolbar(
                          context,
                          accent,
                          compact: isLandscapeCompact,
                        ),
                        // 2. Collapsible QWERTY Pad Play + Key Velocity Strip
                        if (_showQwertyStrip ||
                            (width >= 960 && !isLandscapeCompact))
                          _buildCompactQwertyBar(context, accent),
                        Expanded(
                          child: Row(
                            children: <Widget>[
                              // Desktop Split-View Drum Pad Dock (Left) when in Mixer or Details
                              if (showSideDock &&
                                  _studio.drumPadDockPosition !=
                                      DrumPadDockPosition.right)
                                _buildSideDrumDock(accent, isRight: false),
                              Expanded(child: activeBody),
                              // Desktop Split-View Drum Pad Dock (Right) when positioned Right
                              if (showSideDock &&
                                  _studio.drumPadDockPosition ==
                                      DrumPadDockPosition.right)
                                _buildSideDrumDock(accent, isRight: true),
                            ],
                          ),
                        ),
                      ],
                    ),
                    // Real-time Floating Key Velocity HUD Overlay (+ / - shortcuts)
                    if (_velocityHudVisible)
                      Positioned(
                        top: 12,
                        right: 14,
                        child: IgnorePointer(
                          child: Container(
                            key: const Key('velocity_hud_overlay'),
                            width: 215,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 9,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xEE181B22),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: accent, width: 1.5),
                              boxShadow: <BoxShadow>[
                                BoxShadow(
                                  color: accent.withValues(alpha: 0.35),
                                  blurRadius: 14,
                                ),
                              ],
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Row(
                                  children: <Widget>[
                                    Icon(
                                      Icons.speed_rounded,
                                      size: 15,
                                      color: accent,
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        'Key Velocity: ${_qwerty.keyVelocity}',
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w900,
                                          color: accent,
                                        ),
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 1,
                                      ),
                                      decoration: BoxDecoration(
                                        color: accent.withValues(alpha: 0.2),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        _velocityHudDelta >= 0
                                            ? '+$_velocityHudDelta'
                                            : '$_velocityHudDelta',
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w800,
                                          color: accent,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(4),
                                  child: LinearProgressIndicator(
                                    value: _qwerty.keyVelocity / 127.0,
                                    minHeight: 5,
                                    backgroundColor: DtxTouchColors.track,
                                    valueColor: AlwaysStoppedAnimation<Color>(
                                      accent,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              // Authentic Yamaha DTX Touch 4-Tab Bottom Navigation Bar with crisp top divider
              bottomNavigationBar: _DtxTouchBottomNavBar(
                key: const Key('main_bottom_navigation_bar'),
                selectedIndex: tabIdx,
                compact: isWideDesktop || isLandscapeCompact,
                onSelected: widget.onTabChanged,
              ),
            ),
          ),
        );

        if ((zoom - 1.0).abs() < 0.001) {
          return scaffold;
        }
        return ClipRect(
          child: OverflowBox(
            alignment: Alignment.topLeft,
            minWidth: scaledSize.width,
            maxWidth: scaledSize.width,
            minHeight: scaledSize.height,
            maxHeight: scaledSize.height,
            child: Transform.scale(
              scale: zoom,
              alignment: Alignment.topLeft,
              child: MediaQuery(
                data: rawMq.copyWith(
                  size: scaledSize,
                  padding: rawMq.padding / zoom,
                  viewPadding: rawMq.viewPadding / zoom,
                  viewInsets: rawMq.viewInsets / zoom,
                  textScaler: TextScaler.noScaling,
                ),
                child: scaffold,
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildSideDrumDock(Color accent, {required bool isRight}) {
    return Container(
      width: 390,
      decoration: BoxDecoration(
        color: DtxTouchColors.bg,
        border: Border(
          left:
              isRight
                  ? BorderSide(
                    color: DtxTouchColors.border.withValues(alpha: 0.65),
                  )
                  : BorderSide.none,
          right:
              !isRight
                  ? BorderSide(
                    color: DtxTouchColors.border.withValues(alpha: 0.65),
                  )
                  : BorderSide.none,
        ),
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(10),
        child: DrumKitVisualView(
          studio: _studio,
          qwerty: _qwerty,
          compact: true,
          accentColor: accent,
          showVoiceNavBar: true,
        ),
      ),
    );
  }

  Future<void> _openTargetLockDialog() async {
    await showDialog<void>(
      context: context,
      builder:
          (ctx) => ListenableBuilder(
            listenable: _studio,
            builder: (ctx, _) {
              final lang = _studio.utility.language;
              const lockAccent = DtxTouchColors.accentTriggerEdit;
              return AlertDialog(
                key: const Key('target_lock_dialog'),
                backgroundColor: DtxTouchColors.surface,
                title: Row(
                  children: <Widget>[
                    Icon(
                      _studio.hasAnyTargetLock
                          ? Icons.lock_rounded
                          : Icons.lock_open_rounded,
                      color:
                          _studio.hasAnyTargetLock
                              ? lockAccent
                              : DtxTouchColors.textPrimary,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        AppI18n.t(
                          lang,
                          id: 'Edit Target Lock (Kunci Fokus Edit)',
                          en: 'Edit Target Lock (Lock Edit Focus)',
                        ),
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    if (_studio.hasAnyTargetLock)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: lockAccent.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(5),
                          border: Border.all(color: lockAccent),
                        ),
                        child: Text(
                          'LOCKED: ${_studio.targetLockBadgeLabel}',
                          style: const TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w900,
                            color: lockAccent,
                          ),
                        ),
                      ),
                  ],
                ),
                content: SizedBox(
                  width: 390,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      SwitchListTile(
                        key: const Key('lock_pad_toggle'),
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        activeColor: lockAccent,
                        title: const Text(
                          'Lock Pad',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        subtitle: Text(
                          AppI18n.t(
                            lang,
                            id:
                                'Pukulan pad fisik & QWERTY tetap berbunyi tetapi tidak memindahkan fokus Pad.',
                            en:
                                'Physical pad hits & QWERTY still sound normally without switching the focused Pad.',
                          ),
                          style: const TextStyle(fontSize: 11),
                        ),
                        value: _studio.lockPad,
                        onChanged: _studio.setLockPad,
                      ),
                      SwitchListTile(
                        key: const Key('lock_zone_toggle'),
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        activeColor: lockAccent,
                        title: const Text(
                          'Lock Zone',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        subtitle: Text(
                          AppI18n.t(
                            lang,
                            id:
                                'Pukulan multi-zona (Head/OpRm/ClRm, Cl/Op/Ft) tidak menggeser seleksi Zone.',
                            en:
                                'Multi-zone hits (Head/OpRm/ClRm, Cl/Op/Ft) will not shift the active Zone.',
                          ),
                          style: const TextStyle(fontSize: 11),
                        ),
                        value: _studio.lockZone,
                        onChanged: _studio.setLockZone,
                      ),
                      SwitchListTile(
                        key: const Key('lock_layer_toggle'),
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        activeColor: lockAccent,
                        title: const Text(
                          'Lock Layer (A/B/C/D)',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        subtitle: Text(
                          AppI18n.t(
                            lang,
                            id:
                                'Perubahan velocity tidak memindahkan fokus Layer A/B/C/D (LED tetap menyala).',
                            en:
                                'Velocity changes will not shift active Layer A/B/C/D focus (LEDs still flash).',
                          ),
                          style: const TextStyle(fontSize: 11),
                        ),
                        value: _studio.lockLayer,
                        onChanged: _studio.setLockLayer,
                      ),
                    ],
                  ),
                ),
                actions: <Widget>[
                  OutlinedButton.icon(
                    key: const Key('lock_all_toggle_btn'),
                    onPressed: _studio.toggleLockAll,
                    icon: Icon(
                      _studio.lockAll
                          ? Icons.lock_open_rounded
                          : Icons.lock_rounded,
                      size: 16,
                    ),
                    label: Text(_studio.lockAll ? 'Unlock All' : 'Lock All'),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    child: Text(AppI18n.t(lang, id: 'Selesai', en: 'Done')),
                  ),
                ],
              );
            },
          ),
    );
  }

  /// Permanent Global Action Toolbar directly beneath the main AppBar:
  /// `Undo`, `Redo`, `Save`, `Store`, `Revert`, `Factory Reset`, `Target Lock`,
  /// `MIDI Learn`, and `Posisi Drum Pad: Kiri | Tengah | Kanan`.
  Widget _buildGlobalActionToolbar(
    BuildContext context,
    Color accent, {
    bool compact = false,
  }) {
    final pos = _studio.drumPadDockPosition;
    final hasLock = _studio.hasAnyTargetLock;
    const lockAccent = DtxTouchColors.accentTriggerEdit;
    return Container(
      key: const Key('global_action_toolbar'),
      width: double.infinity,
      padding: EdgeInsets.symmetric(horizontal: 8, vertical: compact ? 2 : 3),
      decoration: BoxDecoration(
        color: const Color(0xFF23262E),
        border: Border(
          bottom: BorderSide(
            color: DtxTouchColors.border.withValues(alpha: 0.65),
          ),
        ),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: <Widget>[
            // Quick Edit Target Lock Button (`Lock Pad` / `Lock Zone` / `Lock Layer` / `Lock All`)
            InkWell(
              key: const Key('global_target_lock_button'),
              onTap: _openTargetLockDialog,
              borderRadius: BorderRadius.circular(7),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color:
                      hasLock
                          ? lockAccent.withValues(alpha: 0.22)
                          : DtxTouchColors.surface,
                  borderRadius: BorderRadius.circular(7),
                  border: Border.all(
                    color:
                        hasLock
                            ? lockAccent
                            : DtxTouchColors.border.withValues(alpha: 0.8),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Icon(
                      hasLock ? Icons.lock_rounded : Icons.lock_open_rounded,
                      size: 13,
                      color:
                          hasLock ? lockAccent : DtxTouchColors.textSecondary,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      hasLock
                          ? 'LOCKED: ${_studio.targetLockBadgeLabel}'
                          : 'Target Lock',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        color:
                            hasLock ? lockAccent : DtxTouchColors.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 6),
            _GlobalActionButton(
              icon: Icons.undo_rounded,
              label:
                  _studio.undoCount > 0
                      ? 'Undo (${_studio.undoCount})'
                      : 'Undo',
              enabled: _studio.canUndo,
              accent: accent,
              onPressed: () {
                if (_studio.undo()) {
                  _showSnack('Undo diterapkan.');
                }
              },
            ),
            const SizedBox(width: 5),
            _GlobalActionButton(
              icon: Icons.redo_rounded,
              label:
                  _studio.redoCount > 0
                      ? 'Redo (${_studio.redoCount})'
                      : 'Redo',
              enabled: _studio.canRedo,
              accent: accent,
              onPressed: () {
                if (_studio.redo()) {
                  _showSnack('Redo diterapkan.');
                }
              },
            ),
            const SizedBox(width: 6),
            _GlobalActionButton(
              icon: Icons.save_outlined,
              label: _studio.hasUnsavedChanges ? 'Save •' : 'Save',
              enabled: true,
              highlighted: _studio.hasUnsavedChanges,
              accent: accent,
              onPressed: _handleGlobalSave,
            ),
            const SizedBox(width: 5),
            _GlobalActionButton(
              icon: Icons.memory_rounded,
              label: 'Store',
              enabled: true,
              accent: DtxTouchColors.accentTriggerEdit,
              onPressed: _handleGlobalStore,
            ),
            const SizedBox(width: 5),
            _GlobalActionButton(
              icon: Icons.history_rounded,
              label: 'Revert',
              enabled: _studio.canRevert,
              accent: DtxTouchColors.textSecondary,
              onPressed: _handleGlobalRevert,
            ),
            const SizedBox(width: 5),
            _GlobalActionButton(
              icon: Icons.restart_alt_rounded,
              label: 'Factory Reset',
              enabled: true,
              accent: Colors.redAccent,
              onPressed: _handleGlobalFactoryReset,
            ),
            const SizedBox(width: 6),
            _GlobalActionButton(
              icon: Icons.sensors,
              label: 'MIDI Learn',
              enabled: true,
              highlighted: _studio.autoSelectPadOnHit,
              accent: DtxTouchColors.connectedGreen,
              onPressed:
                  () => _studio.setAutoSelectPadOnHit(
                    !_studio.autoSelectPadOnHit,
                  ),
            ),
            const SizedBox(width: 6),
            Container(
              height: 24,
              padding: const EdgeInsets.symmetric(horizontal: 4),
              decoration: BoxDecoration(
                color: DtxTouchColors.surface,
                borderRadius: BorderRadius.circular(7),
                border: Border.all(color: DtxTouchColors.border),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  const Text(
                    'Pad:',
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
                      color: DtxTouchColors.textSecondary,
                    ),
                  ),
                  const SizedBox(width: 4),
                  for (final entry in const <(DrumPadDockPosition, String)>[
                    (DrumPadDockPosition.left, 'Kiri'),
                    (DrumPadDockPosition.center, 'Tengah'),
                    (DrumPadDockPosition.right, 'Kanan'),
                  ])
                    InkWell(
                      onTap: () => _studio.setDrumPadDockPosition(entry.$1),
                      borderRadius: BorderRadius.circular(5),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color:
                              pos == entry.$1
                                  ? accent.withValues(alpha: 0.22)
                                  : Colors.transparent,
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: Text(
                          entry.$2,
                          style: TextStyle(
                            fontSize: 9.5,
                            fontWeight:
                                pos == entry.$1
                                    ? FontWeight.w800
                                    : FontWeight.w600,
                            color:
                                pos == entry.$1
                                    ? accent
                                    : DtxTouchColors.textSecondary,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCompactQwertyBar(BuildContext context, Color accent) {
    final vel = _qwerty.keyVelocity;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: const Color(0xFF191B20),
        border: Border(
          bottom: BorderSide(
            color: DtxTouchColors.border.withValues(alpha: 0.55),
          ),
        ),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: <Widget>[
            FilterChip(
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              avatar: Icon(Icons.keyboard_outlined, size: 14, color: accent),
              label: Text(
                'QWERTY Pad Play: ${_qwerty.enabled ? 'ON' : 'OFF'}',
                style: const TextStyle(fontSize: 11.5),
              ),
              selected: _qwerty.enabled,
              onSelected: _qwerty.setEnabled,
            ),
            const SizedBox(width: 8),
            Text(
              'Key Velocity: $vel',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                color: accent,
              ),
            ),
            SizedBox(
              width: 110,
              height: 24,
              child: SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 3,
                  thumbShape: const RoundSliderThumbShape(
                    enabledThumbRadius: 6,
                  ),
                  overlayShape: const RoundSliderOverlayShape(
                    overlayRadius: 11,
                  ),
                ),
                child: Slider(
                  value: vel.toDouble(),
                  min: 1,
                  max: 127,
                  onChanged: (v) => _qwerty.setKeyVelocity(v.round()),
                ),
              ),
            ),
            _QuickVelPill(
              label: 'Soft 45',
              selected: vel == 45,
              accent: accent,
              onTap: () => _qwerty.setKeyVelocity(45),
            ),
            const SizedBox(width: 4),
            _QuickVelPill(
              label: 'Med 90',
              selected: vel == 90,
              accent: accent,
              onTap: () => _qwerty.setKeyVelocity(90),
            ),
            const SizedBox(width: 4),
            _QuickVelPill(
              label: 'Hard 127',
              selected: vel == 127,
              accent: accent,
              onTap: () => _qwerty.setKeyVelocity(127),
            ),
            const SizedBox(width: 6),
            FilterChip(
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              label: const Text(
                'Randomize ±10',
                style: TextStyle(fontSize: 11),
              ),
              selected: _qwerty.randomizeVelocity,
              onSelected: _qwerty.setRandomizeVelocity,
            ),
            const SizedBox(width: 6),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 8),
              ),
              onPressed:
                  () => showQwertyMappingDialog(context, controller: _qwerty),
              icon: const Icon(Icons.tune, size: 13),
              label: const Text(
                'Edit Key Mapping',
                style: TextStyle(fontSize: 11),
              ),
            ),
            const SizedBox(width: 6),
            FilterChip(
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              avatar: const Icon(Icons.sensors, size: 14),
              label: const Text('MIDI Learn', style: TextStyle(fontSize: 11)),
              selected: _studio.autoSelectPadOnHit,
              onSelected: _studio.setAutoSelectPadOnHit,
            ),
          ],
        ),
      ),
    );
  }
}

class _GlobalActionButton extends StatelessWidget {
  const _GlobalActionButton({
    required this.icon,
    required this.label,
    required this.enabled,
    required this.accent,
    required this.onPressed,
    this.highlighted = false,
  });

  final IconData icon;
  final String label;
  final bool enabled;
  final Color accent;
  final VoidCallback onPressed;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final fg =
        !enabled
            ? DtxTouchColors.textSecondary.withValues(alpha: 0.4)
            : highlighted
            ? accent
            : DtxTouchColors.textPrimary;
    return InkWell(
      onTap: enabled ? onPressed : null,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        height: 26,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          color:
              highlighted
                  ? accent.withValues(alpha: 0.18)
                  : DtxTouchColors.surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color:
                !enabled
                    ? DtxTouchColors.border.withValues(alpha: 0.35)
                    : highlighted
                    ? accent
                    : DtxTouchColors.border,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(icon, size: 14, color: enabled ? accent : fg),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: highlighted ? FontWeight.w800 : FontWeight.w600,
                color: fg,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuickVelPill extends StatelessWidget {
  const _QuickVelPill({
    required this.label,
    required this.selected,
    required this.accent,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(
          color:
              selected
                  ? accent.withValues(alpha: 0.24)
                  : DtxTouchColors.surface,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: selected ? accent : DtxTouchColors.border),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
            color: selected ? accent : DtxTouchColors.textPrimary,
          ),
        ),
      ),
    );
  }
}

/// Custom 4-Tab Yamaha DTX Touch Bottom Navigation Bar featuring a thick
/// colored top indicator line per active tab:
///   0. Kit Edit     -> Cyan   (#00E5FF)
///   1. Trigger Edit -> Amber  (#FFB300)
///   2. Mixer        -> Purple (#B388FF)
///   3. Details      -> Lime   (#9CE800)
class _DtxTouchBottomNavBar extends StatelessWidget {
  const _DtxTouchBottomNavBar({
    super.key,
    required this.selectedIndex,
    required this.onSelected,
    this.compact = false,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final bool compact;

  static const List<(String, IconData, Color)> _tabs =
      <(String, IconData, Color)>[
        ('Kit Edit', Icons.album_outlined, DtxTouchColors.accentKitEdit),
        (
          'Trigger Edit',
          Icons.sensors_outlined,
          DtxTouchColors.accentTriggerEdit,
        ),
        ('Mixer', Icons.equalizer_rounded, DtxTouchColors.accentMixer),
        (
          'Details',
          Icons.dashboard_customize_outlined,
          DtxTouchColors.accentDetails,
        ),
      ];

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFF181A1F),
      elevation: 0,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          color: Color(0xFF181A1F),
          border: Border(top: BorderSide(color: Color(0xFF4B515E), width: 1.0)),
        ),
        child: SafeArea(
          key: const Key('bottom_nav_safe_area'),
          top: false,
          bottom: true,
          left: true,
          right: true,
          maintainBottomViewPadding: true,
          child: SizedBox(
            height: compact ? 44 : 52,
            child: Row(
              children: <Widget>[
                for (var i = 0; i < _tabs.length; i++)
                  Expanded(
                    child: InkWell(
                      onTap: () => onSelected(i),
                      child: Column(
                        children: <Widget>[
                          // Thick dynamic top accent bar on active tab
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 160),
                            height: 3.0,
                            width: double.infinity,
                            color:
                                selectedIndex == i
                                    ? _tabs[i].$3
                                    : Colors.transparent,
                          ),
                          Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: <Widget>[
                                Icon(
                                  _tabs[i].$2,
                                  size: compact ? 18 : 20,
                                  color:
                                      selectedIndex == i
                                          ? _tabs[i].$3
                                          : DtxTouchColors.textSecondary,
                                ),
                                const SizedBox(height: 1),
                                Text(
                                  _tabs[i].$1,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: compact ? 10 : 10.5,
                                    fontWeight:
                                        selectedIndex == i
                                            ? FontWeight.w800
                                            : FontWeight.w500,
                                    color:
                                        selectedIndex == i
                                            ? _tabs[i].$3
                                            : DtxTouchColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
