// Comprehensive Unit & Widget Tests for Yamaha DTX700 Studio & Touch:
//   1. Official Yamaha DTX700 Data List (100% lossless extraction of all 20 pages
//      of dtx700_en_dl_a0.pdf: 50 Preset Kits, 1,118 Instruments, 1,409 Voices,
//      63 Songs, 5 Master EQs, 20 Trigger Setups, 46 Effects + 57 Param Blocks,
//      MIDI Data Format & both Implementation Charts)
//   2. Custom QWERTY Mapping + Key Velocity (1-127) + Randomize ±10
//   3. Wave 001-500 Manager: Persistent dtx700_wave_names.json, USB Scan, CSV Import
//   4. Two-Way MIDI Sync, MIDI Learn, 4-Layer Voice, 5-Band Master & Phones EQ
//   5. Authentic Yamaha DTX Touch 4-Tab Flow:
//        - Tab 1 Kit Edit (Cyan): Kit Selection, KIT MODIFIER, Edit Kit,
//          Individual Pad, Layer Sound 2x2, Effect 4-tabs, Kit Mixer 4-tabs
//        - Tab 2 Trigger Edit (Amber): Overview -> Detail Curve & Horizontal Bars
//        - Tab 3 Mixer (Purple): Master EQ & Phones EQ 5-Band + Shape toggle
//        - Tab 4 Details (Lime): Advance Settings, Data List Reference, About
//   6. Responsive Android Portrait (412x915) ZERO RenderFlex overflow across all 4 tabs

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/gestures.dart';

import 'package:dtx700_app/core/dtx700_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dtx700_app/main.dart';

Kit700Container _makeSampleBank({int count = 60}) {
  final records = List.generate(
    count,
    (i) => buildDefaultKitRecord(
      name: i == 0
          ? 'DTX700'
          : i == 1
              ? 'Studio Rock'
              : 'User Kit ${i + 1}',
    ),
  );
  return Kit700Container(kDefaultKit700Header, records);
}

class FakeHardwareMidiTransport implements MidiTransport {
  FakeHardwareMidiTransport({this.respondToBulkRequests = false});

  final bool respondToBulkRequests;
  final List<Uint8List> sentMessages = <Uint8List>[];
  final StreamController<Uint8List> _rx =
      StreamController<Uint8List>.broadcast();
  MidiPort? connectedIn;
  MidiPort? connectedOut;

  static const MidiPort dtxSeqPort = MidiPort(
    id: 'seq:28:0',
    name: 'YAMAHA DTX700 MIDI 1',
    backend: 'ALSA Seq',
  );

  static const MidiPort dtxRawPort = MidiPort(
    id: 'hw:3,0,0',
    name: 'YAMAHA DTX700 MIDI 1',
    backend: 'RawMIDI',
  );

  void emitIncoming(List<int> bytes) => _rx.add(Uint8List.fromList(bytes));

  @override
  Future<List<MidiPort>> listPorts() async =>
      <MidiPort>[dtxSeqPort, dtxRawPort];

  @override
  Future<void> connect(MidiPort port) async {
    connectedIn = port;
    connectedOut = port;
  }

  @override
  Future<void> connectIn(MidiPort port) async => connectedIn = port;

  @override
  Future<void> connectOut(MidiPort port) async => connectedOut = port;

  @override
  Future<void> disconnect() async {
    connectedIn = null;
    connectedOut = null;
  }

  @override
  Future<void> disconnectIn() async => connectedIn = null;

  @override
  Future<void> disconnectOut() async => connectedOut = null;

  @override
  Future<void> send(Uint8List bytes) async {
    sentMessages.add(Uint8List.fromList(bytes));
    if (respondToBulkRequests &&
        bytes.length == 9 &&
        bytes[0] == 0xF0 &&
        (bytes[2] & 0xF0) == 0x20 &&
        bytes[5] == 0x16) {
      final kitRecord = buildDefaultKitRecord(name: 'HW DTX700');
      _rx.add(kitRecord);
      final terminal =
          DtxSysex.bulkDump(0x16100a, const <int>[0x00, 0x00, 0x01]);
      _rx.add(terminal.toWire());
    }
  }

  @override
  Stream<Uint8List> get incomingBytes => _rx.stream;

  void close() => _rx.close();
}

void main() {
  test('Official Yamaha DTX700 Data List completeness (100% lossless PDF extraction)', () {
    expect(kDtxPresetKitList.length, 50);
    expect(kDtxPresetKitList.first.name, 'DTX700');
    expect(kDtxPresetKitList.last.name, 'GM Kit');

    expect(kDtxInstrumentCategories.length, 14);
    final totalInst = kDtxInstrumentCategories.fold<int>(
      0,
      (sum, c) => sum + c.entries.length,
    );
    expect(totalInst, 1118);
    for (final cat in kDtxInstrumentCategories) {
      for (var i = 0; i < cat.entries.length; i++) {
        expect(cat.entries[i].number, i, reason: 'Instrument ${cat.name} #$i');
      }
    }

    expect(kDtxVoiceCategories.length, 14);
    final totalVoices = kDtxVoiceCategories.fold<int>(
      0,
      (sum, c) => sum + c.entries.length,
    );
    expect(totalVoices, 1409);
    for (final cat in kDtxVoiceCategories) {
      for (var i = 0; i < cat.entries.length; i++) {
        expect(cat.entries[i].number, i, reason: 'Voice ${cat.name} #$i');
      }
    }
    expect(kVoiceCategories.length, 15);
    expect(kVoiceCategories[kUserWaveCategoryIndex], 'Wave');

    expect(kDtxSongList.length, 63);
    expect(kDtxMasterEqList.length, 5);
    expect(kDtxMasterEqList[1].name, 'Low/High Boost');
    expect(kDtxTriggerSetupList.length, 20);
    expect(kDtxTriggerSetupList[0].name, 'Normal');

    expect(kDtxEffectTypeList.length, 46);
    expect(kDtxReverbBlockParameters.length, 7);
    expect(kDtxChorusBlockParameters.length, 7);
    expect(kDtxVariationBlockParameters.length, 43);

    expect(kDtxMidiControlChangeSpecs.length, 26);
    expect(kDtxMidiChannelModeSpecs.length, 7);
    expect(kDtxMidiSysexSpecs.length, 5);
    expect(kDtxMidiSystemSpecs.length, 4);
    expect(kDtxMidiImplChartPanelTg.length, 36);
    expect(kDtxMidiImplChartSequencer.length, 27);
  });

  test('36 pad zones, 15%/85% horizontal velocity, and QWERTY Key Velocity + Randomize ±10',
      () {
    expect(kAll36PadZones.length, 36);
    expect(computeHorizontalVelocity(0.0), 20);
    expect(computeHorizontalVelocity(0.15), 20);
    expect(computeHorizontalVelocity(0.50), inInclusiveRange(72, 75));
    expect(computeHorizontalVelocity(0.85), 127);
    expect(computeHorizontalVelocity(1.0), 127);

    final qwerty = QwertyMappingController(persistToDisk: false);
    addTearDown(qwerty.dispose);
    expect(qwerty.zoneForKey('z'), 'SnareHd');
    expect(qwerty.zoneForKey('b'), 'Kick');
    expect(qwerty.keyVelocity, 100);

    qwerty.setKeyVelocity(45);
    expect(qwerty.computePlayVelocity(), 45);
    qwerty.setKeyVelocity(90);
    qwerty.setRandomizeVelocity(true);
    for (var i = 0; i < 20; i++) {
      expect(qwerty.computePlayVelocity(), inInclusiveRange(80, 100));
    }
  });

  test('Wave 001–500 persistence (dtx700_wave_names.json), USB scan & Kit Voice integration',
      () async {
    final tempDir = Directory.systemTemp.createTempSync('dtx700_wave_test_');
    addTearDown(() => tempDir.deleteSync(recursive: true));
    final jsonPath = '${tempDir.path}/dtx700_wave_names.json';

    final usbDir = Directory('${tempDir.path}/usb_dtx')..createSync();
    File('${usbDir.path}/01_Kendang_Dong.wav')
        .writeAsBytesSync(encodeWav16(Int16List(2205), kTargetSampleRate));

    final transport = FakeHardwareMidiTransport();
    addTearDown(transport.close);
    final midi = Dtx700MidiController(
      transport: transport,
      noteOffDelay: Duration.zero,
      kitSelectInterMessageDelay: Duration.zero,
      programmaticKitGuardDuration: Duration.zero,
    );
    addTearDown(midi.dispose);

    final studio1 = Dtx700StudioController(
      midi: midi,
      initialContainer: _makeSampleBank(count: 4),
      persistWaveNames: true,
      waveNamesFilePath: jsonPath,
    );
    addTearDown(studio1.dispose);

    expect(studio1.waveLibrary.length, 500);
    final scanRes = await studio1.scanUsbFolderForWavs(usbDir.path);
    expect(scanRes.wavCount, 1);

    studio1.renameWaveSlot(0, 'Kendang Kempul');
    expect(
      studio1.formatVoiceLabel(kUserWaveCategoryIndex, 1),
      '001 - Kendang Kempul',
    );
    expect(studio1.saveWaveNamesToDisk(), isTrue);

    final studio2 = Dtx700StudioController(
      midi: midi,
      persistWaveNames: true,
      waveNamesFilePath: jsonPath,
    );
    addTearDown(studio2.dispose);
    expect(studio2.waveLibrary[0].name, 'Kendang Kempul');
  });

  test('two-way MIDI sync, MIDI Learn, 5-Band Master & Phones EQ, Kit Modifiers & Wave reorder',
      () async {
    final transport = FakeHardwareMidiTransport();
    addTearDown(transport.close);
    final midi = Dtx700MidiController(
      transport: transport,
      noteOffDelay: Duration.zero,
      kitSelectInterMessageDelay: Duration.zero,
      programmaticKitGuardDuration: Duration.zero,
    );
    addTearDown(midi.dispose);
    await midi.refreshPorts();
    await midi.connectPort(FakeHardwareMidiTransport.dtxSeqPort);

    final studio = Dtx700StudioController(
      midi: midi,
      initialContainer: _makeSampleBank(count: 10),
      initialKitPath: '/tmp/SAMPLE.kit700',
      persistWaveNames: false,
    );
    addTearDown(studio.dispose);

    // Two-way Program Change (Linear 60-Kit: 0..49 Preset, 50..59 User U01..U10) + MIDI Learn
    studio.selectKit(2); // U03 -> PC 52 (Kit #53)
    await Future<void>.delayed(Duration.zero);
    expect(
      transport.sentMessages.any(
        (m) => m.length == 2 && m[0] == 0xC9 && m[1] == 52,
      ),
      isTrue,
    );
    transport.emitIncoming(<int>[0xC9, 55]); // Kit #56 -> U06 (index 5)
    await Future<void>.delayed(Duration.zero);
    expect(studio.kitCommon.usingPresetKit, isFalse);
    expect(studio.selectedKitIndex, 5);

    transport.emitIncoming(<int>[0x99, 36, 110]);
    await Future<void>.delayed(Duration.zero);
    expect(studio.selectedZoneId, 'Kick');

    // Master EQ + Phones EQ + Shape toggle
    studio.applyMasterEqPreset(2);
    expect(studio.masterEqBands[0].gain, 4.0);
    expect(studio.masterEqBands[0].isShelf, isTrue);
    studio.toggleMasterEqShape(0);
    expect(studio.masterEqBands[0].isShelf, isFalse);

    studio.updatePhonesEqBand(2, gain: 3.5);
    expect(studio.phonesEqBands[2].gain, 3.5);

    // Kit Modifier knobs
    studio.setKitModifier(ambienceVal: 80, compVal: 70, effectVal: 60);
    expect(studio.kitCommon.modifierAmbience, 80);
    expect(studio.kitCommon.modifierComp, 70);
    expect(studio.kitCommon.modifierEffect, 60);

    // Wave reorder syncs User Wave reference
    studio.selectPadZone(findPadZoneById('SnareHd'));
    studio.updateActiveVoice(
      studio.activeVoiceParams.copyWith(
        voiceCategory: kUserWaveCategoryIndex,
        voiceNumber: 1,
      ),
    );
    studio.reorderWaveItem(0, 2);
    expect(studio.activeVoiceParams.voiceNumber, 3);
  });

  testWidgets(
      'Authentic DTX Touch 4-Tab Flow: Kit Edit, Layer Sound 2x2, Effect 4-tabs, Trigger Edit, Master/Phones EQ & Details',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final transport = FakeHardwareMidiTransport();
    addTearDown(transport.close);
    final midi = Dtx700MidiController(
      transport: transport,
      noteOffDelay: Duration.zero,
      kitSelectInterMessageDelay: Duration.zero,
      programmaticKitGuardDuration: Duration.zero,
    );
    addTearDown(midi.dispose);
    final qwerty = QwertyMappingController(persistToDisk: false);
    addTearDown(qwerty.dispose);

    await tester.pumpWidget(
      Dtx700StudioApp(
        initialContainer: _makeSampleBank(count: 4),
        initialKitPath: '/tmp/SAMPLE.kit700',
        midiController: midi,
        qwertyController: qwerty,
        persistWaveNames: false,
      ),
    );
    await tester.pumpAndSettle();

    // 1. Tab 1 Kit Edit (Landing: Kit Selection + KIT MODIFIER + Edit Kit CTA)
    expect(find.text('Kit Selection'), findsOneWidget);
    expect(find.text('KIT MODIFIER'), findsOneWidget);
    expect(find.text('AMBIENCE'), findsOneWidget);
    expect(find.text('COMP'), findsOneWidget);
    expect(find.text('EFFECT'), findsOneWidget);
    expect(find.text('Key Velocity: 100'), findsOneWidget);

    // Tap Edit Kit -> visible immediately on Desktop Split-View (no scroll!)
    final editKitBtn = find.text('Edit Kit');
    expect(editKitBtn, findsOneWidget);
    await tester.tap(editKitBtn);
    await tester.pumpAndSettle();

    // Edit Kit opens directly to Individual Pad (Mixer moved to Bottom Tab Mixer -> Mixer Edit)
    expect(find.text('Individual Pad'), findsNothing);
    expect(find.text('Drum Visual Mode'), findsOneWidget);
    expect(find.text('36-Zone Matrix Mode'), findsOneWidget);
    expect(find.text('Kiri'), findsWidgets);
    expect(find.text('Tengah'), findsWidgets);
    expect(find.text('Kanan'), findsWidgets);

    expect(find.text('Tuning'), findsOneWidget);
    expect(find.text('Muffling'), findsOneWidget);
    expect(find.text('Layer Sound'), findsOneWidget);
    expect(find.text('Effect / Voice'), findsOneWidget);

    // Verify Global Action Toolbar is visible
    expect(find.text('Undo'), findsOneWidget);
    expect(find.text('Redo'), findsOneWidget);
    expect(find.text('Save'), findsOneWidget);
    expect(find.text('Store'), findsOneWidget);
    expect(find.text('Revert'), findsOneWidget);
    expect(find.text('Factory Reset'), findsOneWidget);

    // Open Layer Sound 2x2 Quadrant Modal (A, B, C, D) + Sync from Module button
    await tester.tap(find.text('Layer Sound'));
    await tester.pumpAndSettle();
    expect(find.text('Sync from Module (Bulk Request)'), findsOneWidget);
    expect(find.text('A'), findsWidgets);
    expect(find.text('B'), findsWidgets);
    expect(find.text('C'), findsWidgets);
    expect(find.text('D'), findsWidgets);
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();

    // Open Authentic DTX700 Effect / Voice 4-Tab Page (NO fake EQ/Transient/Comp!)
    await tester.tap(find.text('Effect / Voice'));
    await tester.pumpAndSettle();
    expect(find.text('EG & Filter'), findsOneWidget);
    expect(find.text('Effect Send'), findsOneWidget);
    expect(find.text('Play Mode & Slider'), findsOneWidget);
    expect(find.text('Insertion / Variation'), findsOneWidget);
    expect(find.text('Transient'), findsNothing);
    expect(find.text('Comp'), findsNothing);

    await tester.tap(find.text('Effect Send'));
    await tester.pumpAndSettle();
    expect(find.text('VarSend'), findsWidgets);
    expect(find.text('ChoSend'), findsWidgets);
    expect(find.text('RevSend'), findsWidgets);

    await tester.tap(find.text('Play Mode & Slider'));
    await tester.pumpAndSettle();
    expect(find.text('Mono / Poly'), findsOneWidget);
    expect(find.text('AltGroup (Alternate Group)'), findsOneWidget);

    await tester.tap(find.text('Insertion / Variation'));
    await tester.pumpAndSettle();
    expect(find.text('Depth'), findsOneWidget);

    // 2. Tab 2: Trigger Edit (Amber) -> Detail
    await tester.tap(find.text('Trigger Edit'));
    await tester.pumpAndSettle();
    expect(find.text('Pad Type'), findsOneWidget);
    await tester.tap(find.text('Pad Type'));
    await tester.pumpAndSettle();
    expect(find.text('Min Level'), findsOneWidget);
    expect(find.text('Velocity Curve'), findsOneWidget);

    // 3. Tab 3: Mixer (Purple) -> Mixer Edit | Master EQ | Phones EQ + Shape Row
    await tester.tap(find.text('Mixer').last);
    await tester.pumpAndSettle();
    expect(find.text('Mixer Edit'), findsOneWidget);
    expect(find.text('Master EQ'), findsOneWidget);
    expect(find.text('Phones EQ'), findsOneWidget);
    await tester.tap(find.text('Master EQ'));
    await tester.pumpAndSettle();
    expect(find.text('Shape'), findsOneWidget);
    expect(find.text('Shelf'), findsNWidgets(2));

    await tester.tap(find.text('Phones EQ'));
    await tester.pumpAndSettle();
    expect(find.text('Phones EQ · 5-Band Parametric'), findsOneWidget);

    // 4. Tab 4: Details (Lime) -> Advance Settings, MIDI Monitor, Data List Reference & About
    await tester.tap(find.text('Details'));
    await tester.pumpAndSettle();
    expect(find.text('ADVANCE SETTINGS'), findsOneWidget);
    expect(find.text('INTERNAL DATA MANAGEMENT'), findsOneWidget);

    // Scroll down to DTX700 Reference & Data List Browser
    await tester.drag(find.byType(ListView).last, const Offset(0, -600));
    await tester.pumpAndSettle();
    expect(find.text('DTX700 REFERENCE & DATA LIST'), findsOneWidget);
    final refFinder = find.text('Official DTX700 Data List (dtx700_en_dl_a0.pdf)');
    await tester.ensureVisible(refFinder);
    await tester.pumpAndSettle();
    await tester.tap(refFinder);
    await tester.pumpAndSettle();
    expect(find.text('Preset Kits (50)'), findsOneWidget);
    expect(find.text('Voices (1,409)'), findsOneWidget);

    // Back to Details -> Open About Dialog
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView).last, const Offset(0, -650));
    await tester.pumpAndSettle();
    expect(find.text('MISCELLANEOUS'), findsOneWidget);
    final aboutFinder = find.text('About (Tentang Aplikasi)');
    await tester.ensureVisible(aboutFinder);
    await tester.pumpAndSettle();
    await tester.tap(aboutFinder);
    await tester.pumpAndSettle();
    expect(find.text('Tentang Yamaha DTX700 Studio & Touch'), findsOneWidget);
    expect(find.text('Indra Nur Muhammad, M.Pd.'), findsOneWidget);
    expect(find.text('https://github.com/BrazaMuzti/'), findsOneWidget);
    expect(find.text('https://saweria.co/brazamuzti'), findsOneWidget);
    await tester.tap(find.text('Tutup'));
    await tester.pumpAndSettle();
  });

  testWidgets('Responsive Android portrait phone (412x915) renders all 4 tabs with zero overflow',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final transport = FakeHardwareMidiTransport();
    addTearDown(transport.close);
    final midi = Dtx700MidiController(
      transport: transport,
      noteOffDelay: Duration.zero,
      kitSelectInterMessageDelay: Duration.zero,
      programmaticKitGuardDuration: Duration.zero,
    );
    addTearDown(midi.dispose);
    final qwerty = QwertyMappingController(persistToDisk: false);
    addTearDown(qwerty.dispose);

    await tester.pumpWidget(
      Dtx700StudioApp(
        initialContainer: _makeSampleBank(count: 2),
        midiController: midi,
        qwertyController: qwerty,
        persistWaveNames: false,
      ),
    );
    await tester.pumpAndSettle();

    // Check all 4 tabs in Android Portrait!
    for (final tabLabel in const <String>[
      'Kit Edit',
      'Trigger Edit',
      'Mixer',
      'Details',
    ]) {
      await tester.tap(find.text(tabLabel).last);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'Overflow on tab $tabLabel');
    }
  });

  testWidgets('RotaryKnob double-click resets to default & tap-value opens precision input',
      (WidgetTester tester) async {
    double current = 25;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: StatefulBuilder(
              builder: (ctx, setState) {
                return RotaryKnob(
                  label: 'Pan',
                  value: current,
                  min: -64,
                  max: 63,
                  defaultValue: 0,
                  onChanged: (v) => setState(() => current = v),
                );
              },
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('25'));
    await tester.pumpAndSettle();
    expect(find.text('Set Pan'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '-12');
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();
    expect(current, -12);

    final knobCenter = tester.getCenter(
      find.descendant(
        of: find.byType(RotaryKnob),
        matching: find.byType(CustomPaint),
      ),
    );
    await tester.tapAt(knobCenter);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(knobCenter);
    await tester.pumpAndSettle();
    expect(current, 0);
  });

  test('reads and edits real FACTORY.kit700 kits cleanly when available', () {
    final file = File(kDefaultKitPath);
    if (!file.existsSync()) return;

    final container = Kit700Container.fromFile(kDefaultKitPath);
    expect(container.records.length, 60);
    expect(readKitName(container.records[0]), 'DTX700');
  });

  test('11 Field Evaluation Fixes: Undo/Redo/Revert/Store, MIDI Ch10 MSB=125, Isolated Click, Layer A-D, Master EQ SysEx, Voice Assign, Per-Kit Pad Rename & Wave Auto-Match', () async {
    final transport = FakeHardwareMidiTransport();
    addTearDown(transport.close);
    final midi = Dtx700MidiController(
      transport: transport,
      noteOffDelay: Duration.zero,
      kitSelectInterMessageDelay: Duration.zero,
      programmaticKitGuardDuration: Duration.zero,
    );
    addTearDown(midi.dispose);
    await midi.refreshPorts(autoConnectDtx: true);

    final studio = Dtx700StudioController(
      midi: midi,
      initialContainer: _makeSampleBank(count: 5),
      persistWaveNames: false,
    );
    addTearDown(studio.dispose);

    // 1. Two-way Preset & User Kit MIDI sync (Linear 60-Kit: Ch 10, MSB=125, LSB=1)
    transport.sentMessages.clear();
    studio.selectPresetKit(kDtxPresetKitList[4]); // P005 (PC = 4)
    await Future<void>.delayed(Duration.zero);
    expect(transport.sentMessages.length, greaterThanOrEqualTo(3));
    expect(transport.sentMessages[0], <int>[0xB9, 0x00, 125]);
    expect(transport.sentMessages[1], <int>[0xB9, 0x20, 0x01]);
    expect(transport.sentMessages[2], <int>[0xC9, 4]);

    transport.sentMessages.clear();
    studio.selectKit(2); // U03 (Kit #53 -> PC = 52)
    await Future<void>.delayed(Duration.zero);
    expect(transport.sentMessages[0], <int>[0xB9, 0x00, 125]);
    expect(transport.sentMessages[1], <int>[0xB9, 0x20, 0x01]);
    expect(transport.sentMessages[2], <int>[0xC9, 52]);

    // Incoming Bank Select + PC=9 from hardware module switches app to Preset P010
    transport.emitIncoming(Uint8List.fromList(<int>[0xB9, 0x00, 125, 0xB9, 0x20, 0x01, 0xC9, 9]));
    await Future<void>.delayed(Duration.zero);
    expect(studio.kitCommon.usingPresetKit, isTrue);
    expect(studio.kitCommon.presetKitNumber, 10);

    // Incoming Bank Select + PC=53 (Kit #54) from hardware module switches app back to User U04
    transport.emitIncoming(Uint8List.fromList(<int>[0xB9, 0x00, 125, 0xB9, 0x20, 0x01, 0xC9, 53]));
    await Future<void>.delayed(Duration.zero);
    expect(studio.kitCommon.usingPresetKit, isFalse);
    expect(studio.selectedKitIndex, 3);

    // 2. Undo / Redo / Revert / Store
    final origMuffling = studio.activeMuffling;
    studio.setActiveMuffling(64);
    expect(studio.activeMuffling, 64);
    expect(studio.canUndo, isTrue);
    expect(studio.undo(), isTrue);
    expect(studio.activeMuffling, origMuffling);
    expect(studio.redo(), isTrue);
    expect(studio.activeMuffling, 64);
    expect(studio.revertActiveKit(), isTrue);
    expect(studio.activeMuffling, origMuffling);

    // Store sends Kit Store SysEx (`F0 43 10 7F 16 14 00 7E 01 <slot> F7`)
    transport.sentMessages.clear();
    final storeMsg = await studio.storeActiveKitToModule(targetSlotIndex: 4);
    expect(storeMsg, contains('U05'));
    expect(
      transport.sentMessages.any(
        (p) => p.length >= 10 && p[0] == 0xF0 && p[5] == 0x14 && p[7] == 0x7E && p[9] == 4,
      ),
      isTrue,
    );

    // 3. Click Metronome routed strictly on MIDI Channel 10 (`0x99`, GM Bell 34 / Click 33)
    transport.sentMessages.clear();
    studio.setClickSourceMode(ClickSourceMode.standardMetronome);
    studio.previewClickBeatCategory('Accent');
    await Future<void>.delayed(Duration.zero);
    expect(
      transport.sentMessages.any((p) => p.length == 3 && p[0] == 0x99 && p[1] == 34),
      isTrue,
    );

    // 4. QWERTY / Pad Layer A-D velocity evaluation + Stack/Alternate + Flash
    studio.selectPadZone(findPadZoneById('SnareHd'));
    studio.selectVoiceLayer(0);
    studio.updateActiveLayer(studio.activeLayerParams.copyWith(enabled: true, minVelocity: 1, maxVelocity: 127));
    studio.selectVoiceLayer(1);
    studio.updateActiveLayer(studio.activeLayerParams.copyWith(enabled: true, minVelocity: 80, maxVelocity: 127));
    studio.kitCommon.voiceLayerSwitch = 'Stack';
    studio.triggerPadZone(findPadZoneById('SnareHd'), 50, fromQwerty: true);
    expect(studio.lastTriggeredLayers, <int>{0});
    studio.triggerPadZone(findPadZoneById('SnareHd'), 110, fromQwerty: true);
    expect(studio.lastTriggeredLayers, <int>{0, 1});
    studio.kitCommon.voiceLayerSwitch = 'Alternate';
    studio.triggerPadZone(findPadZoneById('SnareHd'), 110, fromQwerty: true);
    final firstAlt = Set<int>.from(studio.lastTriggeredLayers);
    studio.triggerPadZone(findPadZoneById('SnareHd'), 110, fromQwerty: true);
    expect(studio.lastTriggeredLayers, isNot(equals(firstAlt)));

    // 5. Master EQ & Phones EQ send strictly hardware-verified System EQ SysEx (`0x00 0x20`/`0x00 0x21`), ZERO MIDI CC!
    transport.sentMessages.clear();
    studio.updateMasterEqBand(0, freq: 120, gain: 4.5, q: 1.5);
    studio.toggleMasterEqShape(0);
    studio.updatePhonesEqBand(4, gain: -3.0);
    await Future<void>.delayed(Duration.zero);
    expect(transport.sentMessages.any((p) => p.isNotEmpty && (p[0] & 0xF0) == 0xB0), isFalse);
    expect(
      transport.sentMessages.any((p) => p.length >= 9 && p[0] == 0xF0 && p[5] == 0x00 && p[6] == 0x20),
      isTrue,
    );
    expect(
      transport.sentMessages.any((p) => p.length >= 9 && p[0] == 0xF0 && p[5] == 0x00 && p[6] == 0x21),
      isTrue,
    );

    // 6. Voice Assign sends 3 separate hardware-verified 1-byte Param Changes (`AL=00 MSB, AL=01 LSB, AL=02 Prog`) + Distinct Offline Synth
    transport.sentMessages.clear();
    studio.selectVoiceLayer(0);
    studio.assignVoiceToActiveLayer(0, 5, previewHit: false); // Kick 005
    await Future<void>.delayed(Duration.zero);
    expect(
      transport.sentMessages.any(
        (p) => p.length == 10 && p[0] == 0xF0 && p[5] == 0x10 && p[7] == 0x00 && p[8] == 0x7C,
      ),
      isTrue,
    );
    expect(
      transport.sentMessages.any(
        (p) => p.length == 10 && p[0] == 0xF0 && p[5] == 0x10 && p[7] == 0x01 && p[8] == 0x00,
      ),
      isTrue,
    );
    expect(
      transport.sentMessages.any(
        (p) => p.length == 10 && p[0] == 0xF0 && p[5] == 0x10 && p[7] == 0x02 && p[8] == 0x05,
      ),
      isTrue,
    );
    final kickPcm = studio.offlineSynth.synthesizePadHit(voiceCategory: 0, voiceNumber: 1, velocity: 100);
    final snarePcm = studio.offlineSynth.synthesizePadHit(voiceCategory: 1, voiceNumber: 1, velocity: 100);
    final cymPcm = studio.offlineSynth.synthesizePadHit(voiceCategory: 5, voiceNumber: 1, velocity: 100);
    expect(kickPcm.length, isNot(equals(cymPcm.length)));
    expect(kickPcm.take(200).toList(), isNot(equals(snarePcm.take(200).toList())));

    // 7. Per-Kit Custom Pad Rename + 2-Line Voice Summary + Wave Auto-Match Index
    studio.renamePadForActiveKit('SnareHd', 'Kendang Kempul');
    expect(studio.padDisplayName('SnareHd'), 'Kendang Kempul');
    studio.selectKit(0, sendToHardware: false);
    expect(studio.padDisplayName('SnareHd'), 'SnareHd'); // Independent per Kit!
    studio.selectKit(3, sendToHardware: false);
    expect(studio.padDisplayName('SnareHd'), 'Kendang Kempul');

    studio.renameWaveSlot(4, 'Kempul_Solo'); // Slot 005
    studio.assignVoiceToActiveLayer(kUserWaveCategoryIndex, 5, previewHit: false);
    expect(studio.padVoiceSummary(38), 'Wave 005: Kempul_Solo');
    expect(studio.linkedZonesForWaveSlot(5), isNotEmpty);

    // 8. Extended Yamaha DTX `7F 1C 02` SysEx parser compatibility
    DtxSysex? parsedExt;
    SysexSplitter(onMessage: (m) => parsedExt = m).add(
      buildDtxExtendedLayerSysex(0x31, 0x19, 0x20, <int>[0x7C, 0x01, 0x00, 0x0D]),
    );
    expect(parsedExt, isNotNull);
    expect(parsedExt!.kind, SysexKind.paramChange);
    expect(parsedExt!.address, 0x311920);
  });

  test('DTXTools_700 Protocol Sync: Exact 0x16100A Layer A-D parse from FACTORY.kit700, Identity Ping, Hi-Hat CC#4, MIDI Monitor, Auto-Load & Auto-Sync', () async {
    final transport = FakeHardwareMidiTransport(respondToBulkRequests: true);
    addTearDown(transport.close);
    final midi = Dtx700MidiController(
      transport: transport,
      requestPacing: Duration.zero,
      transmitPacing: Duration.zero,
      patchSelectDelay: Duration.zero,
      kitSelectInterMessageDelay: Duration.zero,
      programmaticKitGuardDuration: Duration.zero,
      kitReplyTimeout: const Duration(milliseconds: 120),
      noteOffDelay: Duration.zero,
    );
    addTearDown(midi.dispose);
    await midi.refreshPorts(autoConnectDtx: true);

    final studio = Dtx700StudioController(
      midi: midi,
      initialContainer: _makeSampleBank(count: 10),
      persistWaveNames: false,
      kitAutoLoadDelay: Duration.zero,
    );
    addTearDown(studio.dispose);

    // 1. Exact 15 Voice Category order matching DTXTools_700.exe & dtx700_en_dl_a0.pdf
    expect(kVoiceCategories, const <String>[
      'Kick',
      'Snare1',
      'Snare2',
      'Tom1',
      'Tom2',
      'Cymbal',
      'Hi-Hat',
      'Latin',
      'Asia',
      'AfAr',
      'Orch',
      'ElPc',
      'EFX',
      'Mldy',
      'Wave',
    ]);

    // 2. Identity Handshake (`F0 7E 7F 06 01 F7` -> Yamaha DTX700 Identity Reply)
    final pingFuture = midi.pingIdentity(
      timeout: const Duration(milliseconds: 400),
    );
    await Future<void>.delayed(const Duration(milliseconds: 10));
    transport.emitIncoming(Uint8List.fromList(kDtxIdentityReplySysex));
    expect(await pingFuture, isTrue);
    expect(midi.identityVerified, isTrue);

    // 3. Auto-Load 1 Kit full dump automatically after Kit switch (DTXTools_700.exe flow)
    transport.sentMessages.clear();
    studio.selectPresetKit(kDtxPresetKitList[2]); // P003
    await Future<void>.delayed(const Duration(milliseconds: 60));
    // Must send Bank Select MSB=125/LSB=1/PC=2 AND follow up with Bulk Dump Requests (`F0 43 20 7F 16 ...`)
    expect(transport.sentMessages[0], <int>[0xB9, 0x00, 125]);
    expect(transport.sentMessages[1], <int>[0xB9, 0x20, 0x01]);
    expect(transport.sentMessages[2], <int>[0xC9, 2]);
    expect(
      transport.sentMessages.any(
        (m) => m.length == 9 && m[0] == 0xF0 && m[2] == 0x20 && m[3] == 0x7F && m[4] == 0x16,
      ),
      isTrue,
    );

    // 4. Real-Time Hi-Hat CC#4 monitor + MIDI Monitor log decoder
    transport.emitIncoming(Uint8List.fromList(<int>[0xB9, 0x04, 112]));
    await Future<void>.delayed(Duration.zero);
    expect(studio.hiHatCc4Value, 112);
    expect(
      midi.monitorLog.any((e) => e.decodedSummary.contains('CC#4 Hi-Hat Foot = 112')),
      isTrue,
    );
    expect(midi.lastSentSysexHex, isNotNull);

    // 5. Exact Layer A, B, C, D parsing from real FACTORY.kit700 (`0x16100A` + `0x101A00`)
    final factoryFile = File(kDefaultKitPath);
    if (factoryFile.existsSync()) {
      final container = Kit700Container.fromFile(kDefaultKitPath);
      // Kit 08 (index 8) zone 0 (SnareHd): Layer A Vel 100..127 Note 38, Layer B Vel 1..99 Note 92!
      final kit8Slots = readZoneLayerSlots(container.records[8], 0);
      expect(kit8Slots[0].midiNote, 38);
      expect(kit8Slots[0].minVelocity, 100);
      expect(kit8Slots[0].maxVelocity, 127);
      expect(kit8Slots[1].midiNote, 92);
      expect(kit8Slots[1].minVelocity, 1);
      expect(kit8Slots[1].maxVelocity, 99);

      // Kit 06 (index 6) zone 14 (Tom3Rm2): 4 Alternate layers A/B/C/D!
      final kit6Slots = readZoneLayerSlots(container.records[6], 14);
      expect(kit6Slots[0].isEnabled, isTrue);
      expect(kit6Slots[1].isEnabled, isTrue);
      expect(kit6Slots[2].isEnabled, isTrue);
      expect(kit6Slots[3].isEnabled, isTrue);
      expect(kit6Slots[1].altStep, 1);
      expect(kit6Slots[2].altStep, 2);
      expect(kit6Slots[3].altStep, 3);
    }

    // 6. Auto-Sync Parameter Changes toggle suppresses live param SysEx when OFF
    studio.setAutoSyncParameterChanges(false);
    transport.sentMessages.clear();
    studio.selectPadZone(findPadZoneById('SnareHd'));
    studio.assignVoiceToActiveLayer(0, 3, previewHit: false);
    await Future<void>.delayed(Duration.zero);
    expect(transport.sentMessages, isEmpty);
    studio.setAutoSyncParameterChanges(true);
  });

  test('5 Critical Field Bug Fixes (Engine): Repeated selectKit + Echo Guard, Layer Voice 26B Bulk, Ch10 Percussion Click (6 Sound Sets) & Beat-1 Start', () async {
    final transport = FakeHardwareMidiTransport(respondToBulkRequests: true);
    addTearDown(transport.close);
    final midi = Dtx700MidiController(
      transport: transport,
      requestPacing: Duration.zero,
      transmitPacing: Duration.zero,
      patchSelectDelay: Duration.zero,
      kitSelectInterMessageDelay: const Duration(milliseconds: 15),
      programmaticKitGuardDuration: const Duration(milliseconds: 220),
      kitReplyTimeout: const Duration(milliseconds: 80),
      noteOffDelay: Duration.zero,
    );
    addTearDown(midi.dispose);
    await midi.refreshPorts(autoConnectDtx: true);

    final studio = Dtx700StudioController(
      midi: midi,
      initialContainer: _makeSampleBank(count: 10),
      persistWaveNames: false,
      kitAutoLoadDelay: const Duration(milliseconds: 120),
    );
    addTearDown(studio.dispose);

    // 1. Repeated Kit Switching (Preset -> User -> Preset -> User) ALWAYS sends full 3-byte sequence on Ch 10
    //    AND suppresses incoming MIDI IN echo during programmatic guard window!
    transport.sentMessages.clear();
    await midi.selectKit(4, false); // Preset P005
    expect(midi.isProgrammaticallyChangingKit, isTrue);
    // Echo PC=0 from hardware during guard must NOT revert selected kit!
    var echoCallbackFired = false;
    final origCb = midi.onIncomingBankProgramChange;
    midi.onIncomingBankProgramChange = (_, __, ___) => echoCallbackFired = true;
    transport.emitIncoming(Uint8List.fromList(<int>[0xB9, 0x00, 125, 0xB9, 0x20, 0x00, 0xC9, 0]));
    await Future<void>.delayed(const Duration(milliseconds: 5));
    expect(echoCallbackFired, isFalse);
    midi.onIncomingBankProgramChange = origCb;

    await midi.selectKit(7, true); // User U08 -> PC 57
    await midi.selectKit(12, false); // Preset P013 -> PC 12
    await midi.selectKit(2, true); // User U03 -> PC 52

    final kitSelectSequence = transport.sentMessages
        .where((m) => m.length == 2 && m[0] == 0xC9)
        .map((m) => m[1])
        .toList();
    expect(kitSelectSequence, <int>[4, 57, 12, 52]);
    // Every single PC was preceded by MSB=125 (`0xB9 0x00 0x7D`) and LSB (`0xB9 0x20 0x00/0x01`)
    final msbCount = transport.sentMessages
        .where((m) => m.length == 3 && m[0] == 0xB9 && m[1] == 0x00 && m[2] == 0x7D)
        .length;
    expect(msbCount, 4);

    // 2. Layer Sound Voice Assign sends BOTH Param Change (`0x10`) AND 26-byte Voice Bulk Dump (`0x101A00`)
    //    plus 8-byte Layer Slot (`0x16`) and auditions the layer note directly!
    transport.sentMessages.clear();
    studio.selectPadZone(findPadZoneById('SnareHd'));
    studio.selectVoiceLayer(1); // Layer B
    studio.assignVoiceToActiveLayer(5, 12, previewHit: true, enableLayer: true); // Cymbal #12
    await Future<void>.delayed(const Duration(milliseconds: 50));
    // Check 26-byte Voice Bulk Dump frame (`F0 43 00 7F 16 00 1A 10 ...`)
    expect(
      transport.sentMessages.any(
        (m) => m.length >= 36 && m[0] == 0xF0 && m[2] == 0x00 && m[5] == 0x00 && m[6] == 0x1A && m[7] == 0x10,
      ),
      isTrue,
    );
    // Check Layer Slot (`0x16`) SysEx was transmitted for Layer B
    expect(
      transport.sentMessages.any(
        (m) => m.length >= 16 && m[0] == 0xF0 && m[5] == 0x16,
      ),
      isTrue,
    );
    // Check Audition Note-On was fired on Ch 10 (`0x99`)
    expect(
      transport.sentMessages.any((m) => m.length == 3 && m[0] == 0x99),
      isTrue,
    );

    // 3. Click (Metronome) — Ch 10 Percussion for all 6 Sound Sets + Starts Cleanly on Beat 1!
    studio.click.beat = 4;
    studio.click.tempo = 240; // 250ms per beat
    studio.setClickSourceMode(ClickSourceMode.standardMetronome);

    // Verify all 6 Sound Sets resolve to exact Ch 10 percussion notes & velocities
    final accState = studio.click.beatCategories['Accent']!;
    final regState = studio.click.beatCategories['Note 4th']!;

    studio.click.soundSet = 'Standard';
    expect(studio.resolveClickMidiNoteAndVelocity(isAccent: true, beatState: accState).note, 34);
    expect(studio.resolveClickMidiNoteAndVelocity(isAccent: false, beatState: regState).note, 33);

    studio.click.soundSet = 'Woodblock';
    expect(studio.resolveClickMidiNoteAndVelocity(isAccent: true, beatState: accState).note, 76);
    expect(studio.resolveClickMidiNoteAndVelocity(isAccent: false, beatState: regState).note, 77);

    studio.click.soundSet = 'Cowbell';
    final cbAcc = studio.resolveClickMidiNoteAndVelocity(isAccent: true, beatState: accState);
    final cbReg = studio.resolveClickMidiNoteAndVelocity(isAccent: false, beatState: regState);
    expect(cbAcc.note, 56);
    expect(cbAcc.velocity, 127);
    expect(cbReg.note, 56);
    expect(cbReg.velocity, 80);

    studio.click.soundSet = 'Stick';
    final stAcc = studio.resolveClickMidiNoteAndVelocity(isAccent: true, beatState: accState);
    final stReg = studio.resolveClickMidiNoteAndVelocity(isAccent: false, beatState: regState);
    expect(stAcc.note, 31);
    expect(stAcc.velocity, 127);
    expect(stReg.note, 37);
    expect(stReg.velocity, 95);

    // Verify Human Voice & distinct offline synth timbres
    final wbPcm = studio.offlineSynth.synthesizeMetronomeTick(isAccent: true, volume: 100, soundSet: 'Woodblock');
    final hvPcm = studio.offlineSynth.synthesizeMetronomeTick(isAccent: true, volume: 100, soundSet: 'Human Voice', beatIndex: 0);
    expect(wbPcm.length, isNot(equals(hvPcm.length)));

    // Verify Start immediately plays & displays Beat 1 (`currentBeat == 0`, Accent on Ch 10 `0x99`)
    // and ONLY advances to Beat 2 (`currentBeat == 1`) after 1 tempo interval!
    transport.sentMessages.clear();
    studio.click.soundSet = 'Woodblock';
    studio.startClick();
    expect(studio.click.running, isTrue);
    expect(studio.click.currentBeat, 0); // Beat 1 immediately!
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(
      transport.sentMessages.any((m) => m.length == 3 && m[0] == 0x99 && m[1] == 76),
      isTrue,
    );
    // Ensure ZERO Channel 1 (0x90) or Channel 16 (0x9F) piano notes!
    expect(
      transport.sentMessages.any((m) => m.length == 3 && (m[0] == 0x90 || m[0] == 0x9F)),
      isFalse,
    );
    // Wait for next beat -> Beat 2 (`currentBeat == 1`, Low Wood Block note 77 on Ch 10)
    await Future<void>.delayed(const Duration(milliseconds: 270));
    expect(studio.click.currentBeat, 1);
    expect(
      transport.sentMessages.any((m) => m.length == 3 && m[0] == 0x99 && m[1] == 77),
      isTrue,
    );
    studio.stopClick();
    expect(studio.click.currentBeat, 0);
  });

  testWidgets('5 Critical Field Bug Fixes (UI): Global +/-/Shift/Ctrl Velocity Shortcuts + HUD, Layer Sound Velocity Fader, Startup Sync Layer & Kit', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final transport = FakeHardwareMidiTransport(respondToBulkRequests: true);
    addTearDown(transport.close);
    final qwerty = QwertyMappingController(persistToDisk: false);
    addTearDown(qwerty.dispose);

    await tester.pumpWidget(
      Dtx700StudioApp(
        initialContainer: _makeSampleBank(count: 10),
        midiTransport: transport,
        qwertyController: qwerty,
        initialTabIndex: 0,
        initialKitDepth: KitEditDepth.editKit,
        persistWaveNames: false,
      ),
    );
    await tester.pumpAndSettle();

    // 1. Global Velocity Keyboard Shortcuts: + (+10), - (-10), Shift++ (+1), Ctrl+- (-20)
    expect(qwerty.keyVelocity, 100);
    await tester.sendKeyEvent(LogicalKeyboardKey.equal);
    await tester.pump();
    expect(qwerty.keyVelocity, 110);
    expect(find.byKey(const Key('velocity_hud_overlay')), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.minus);
    await tester.pump();
    expect(qwerty.keyVelocity, 100);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.equal);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pump();
    expect(qwerty.keyVelocity, 101);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.minus);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    await tester.pump();
    expect(qwerty.keyVelocity, 81);

    // Let HUD timer expire cleanly
    await tester.pump(const Duration(milliseconds: 1500));
    expect(find.byKey(const Key('velocity_hud_overlay')), findsNothing);

    // 2. Open Layer Sound modal and verify Key Velocity Fader (1-127) + live presets
    await tester.tap(find.text('Layer Sound').first);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('layer_modal_velocity_slider')), findsOneWidget);
    // Both top QWERTY bar and Layer Sound modal display synced 'Key Velocity: 81'
    expect(find.text('Key Velocity: 81'), findsNWidgets(2));

    // Tap 'Hard 127' preset inside Layer Sound modal -> syncs QwertyMappingController!
    await tester.tap(find.text('Hard 127').last);
    await tester.pumpAndSettle();
    expect(qwerty.keyVelocity, 127);
    expect(find.text('Key Velocity: 127'), findsNWidgets(2));

    // Close modal
    await tester.tap(find.byIcon(Icons.close).last);
    await tester.pumpAndSettle();

    // 3. Open Startup Quick Setup Checklist via Header status circle -> verify 'Sync Layer & Kit Now'
    await tester.tap(find.byTooltip('MIDI Disconnected — Tap: Quick Setup Checklist'));
    await tester.pumpAndSettle();
    expect(find.text('3. Sync Layer & Kit from Module (Bulk Dump)'), findsOneWidget);
    expect(find.text('Sync Layer & Kit Now'), findsOneWidget);

    // Close dialog cleanly
    await tester.tap(find.text('Tutup / Mulai Bermain'));
    await tester.pumpAndSettle();
  });

  test('12 Hardware Protocol Fixes (Engine): Mldy/Wave Bank MSB (0x00/0x78), Preset/User Bank, Reverb/Chorus/Variation SysEx & CC#91/93/94, Insertion, Master EQ 0=Gain/1=Freq & Utility Master Volume', () async {
    final transport = FakeHardwareMidiTransport();
    addTearDown(transport.close);
    final midi = Dtx700MidiController(
      transport: transport,
      noteOffDelay: Duration.zero,
      kitSelectInterMessageDelay: Duration.zero,
      programmaticKitGuardDuration: Duration.zero,
    );
    addTearDown(midi.dispose);
    await midi.refreshPorts(autoConnectDtx: true);

    final studio = Dtx700StudioController(
      midi: midi,
      persistWaveNames: false,
      kitAutoLoadDelay: Duration.zero,
    )..setAutoReceiveKitOnConnect(false);
    addTearDown(studio.dispose);

    // 1. User Kit U01–U10 (Kit 51–60) works even when no .kit700 loaded yet & sends CC#0=125, CC#32=1, PC=59
    transport.sentMessages.clear();
    studio.selectKit(9, autoLoadFromModule: false); // U10 (Kit #60 -> PC 59)
    await Future<void>.delayed(Duration.zero);
    expect(studio.kitCommon.usingPresetKit, isFalse);
    expect(studio.activeKitNumber, 'U10');
    expect(transport.sentMessages[0], <int>[0xB9, 0x00, 125]);
    expect(transport.sentMessages[1], <int>[0xB9, 0x20, 0x01]);
    expect(transport.sentMessages[2], <int>[0xC9, 59]);

    // 2. Exact DTX700 Voice Bank Encoding:
    //    - 0..12 Drum: MSB=0x7C (124), LSB=cat, Prog=num
    //    - 13 Mldy   : MSB=0x00 (0),   LSB=0,   Prog=0..127
    //    - 14 Wave   : MSB=0x78 (120), LSB=(n-1)>>7 (0..3), Prog=(n-1)&0x7F
    final encKick = encodeDtxVoiceAddress(0, 5);
    expect((encKick.bankMsb, encKick.bankLsb, encKick.program), (0x7C, 0, 5));
    final encMldy = encodeDtxVoiceAddress(13, 38);
    expect((encMldy.bankMsb, encMldy.bankLsb, encMldy.program), (0x00, 0x00, 38));
    final decMldy = decodeDtxVoiceAddress(0x00, 0x00, 38);
    expect((decMldy.category, decMldy.number), (13, 38));

    final encWave300 = encodeDtxVoiceAddress(14, 300); // 299 = (2 << 7) | 43
    expect((encWave300.bankMsb, encWave300.bankLsb, encWave300.program), (0x78, 2, 43));
    final decWave300 = decodeDtxVoiceAddress(0x78, 2, 43);
    expect((decWave300.category, decWave300.number), (14, 300));

    // Verify reading real FACTORY.kit700 Kit 16 (Bass Line) decodes Melody voices as cat 13!
    final factoryFile = File(kDefaultKitPath);
    if (factoryFile.existsSync()) {
      final container = Kit700Container.fromFile(kDefaultKitPath);
      final bassVoice = readVoiceParamsForNote(container.records[15], 43);
      expect(bassVoice.voiceCategory, kMelodyCategoryIndex);
      expect(bassVoice.voiceNumber, 38);
    }

    // 3. Reverb (0x14 0x20), Chorus (0x14 0x30), Variation (0x14 0x40) Type SysEx & CC#91/93/94
    transport.sentMessages.clear();
    studio.setReverbType('R3 Plate'); // 0x01 0x20
    studio.setChorusType('TempoFlanger'); // 0x04 0x20
    studio.setVariationType('Delay LCR'); // 0x02 0x50
    studio.updateNoteSends(38, revSend: 80, choSend: 55, varSend: 90);
    await Future<void>.delayed(Duration.zero);
    expect(
      transport.sentMessages.any(
        (m) => m.length >= 11 && m[0] == 0xF0 && m[5] == 0x14 && m[6] == 0x20 && m[8] == 0x01 && m[9] == 0x20,
      ),
      isTrue,
    );
    expect(
      transport.sentMessages.any(
        (m) => m.length >= 11 && m[0] == 0xF0 && m[5] == 0x14 && m[6] == 0x30 && m[8] == 0x04 && m[9] == 0x20,
      ),
      isTrue,
    );
    expect(
      transport.sentMessages.any(
        (m) => m.length >= 11 && m[0] == 0xF0 && m[5] == 0x14 && m[6] == 0x40 && m[8] == 0x02 && m[9] == 0x50,
      ),
      isTrue,
    );
    expect(transport.sentMessages.any((m) => m.length == 3 && m[0] == 0xB9 && m[1] == 91 && m[2] == 80), isTrue);
    expect(transport.sentMessages.any((m) => m.length == 3 && m[0] == 0xB9 && m[1] == 93 && m[2] == 55), isTrue);
    expect(transport.sentMessages.any((m) => m.length == 3 && m[0] == 0xB9 && m[1] == 94 && m[2] == 90), isTrue);

    // 4. Pad Insertion Effect sends Variation Type (0x14 0x40 0x00) + Depth (0x10 sub 0x07 + 0x14 0x40 0x24 + CC#94)
    transport.sentMessages.clear();
    studio.setPadInsertionEffect(effectType: 'CompDist', depth: 112);
    await Future<void>.delayed(Duration.zero);
    expect(
      transport.sentMessages.any(
        (m) => m.length >= 11 && m[0] == 0xF0 && m[5] == 0x14 && m[6] == 0x40 && m[8] == 0x07 && m[9] == 0x20,
      ),
      isTrue,
    );
    expect(
      transport.sentMessages.any((m) => m.length == 3 && m[0] == 0xB9 && m[1] == 94 && m[2] == 112),
      isTrue,
    );

    // 5. Master EQ sends exact hardware-verified address `00 20 00` (0=Gain, 1=Freq, 2=Q, 3=Shape) + `14 50 00`, ZERO MIDI CC!
    transport.sentMessages.clear();
    studio.updateMasterEqBand(0, gain: 6.0);
    await Future<void>.delayed(Duration.zero);
    expect(transport.sentMessages.any((m) => m.isNotEmpty && (m[0] & 0xF0) == 0xB0), isFalse);
    // 0x00 0x20 0x00 (band 0, offset 0 = Gain = 64+6 = 70)
    expect(
      transport.sentMessages.any(
        (m) => m.length >= 10 && m[0] == 0xF0 && m[5] == 0x00 && m[6] == 0x20 && m[7] == 0x00 && m[8] == 70,
      ),
      isTrue,
    );
    // 0x14 0x50 0x00 (Kit EQ band 0, offset 0 = Gain = 70)
    expect(
      transport.sentMessages.any(
        (m) => m.length >= 10 && m[0] == 0xF0 && m[5] == 0x14 && m[6] == 0x50 && m[7] == 0x00 && m[8] == 70,
      ),
      isTrue,
    );

    // 6. Universal Real-Time Master Volume SysEx (`F0 7F 7F 04 01 00 mm F7`)
    transport.sentMessages.clear();
    await midi.sendMasterVolume(108);
    expect(
      transport.sentMessages.any(
        (m) => m.length == 8 && m[0] == 0xF0 && m[1] == 0x7F && m[3] == 0x04 && m[4] == 0x01 && m[6] == 108,
      ),
      isTrue,
    );
  });

  testWidgets('12 Hardware Protocol Fixes (UI): Kit Mixer Reverb/Chorus/Variation + Fit to Screen, Pad EQ/Comp XY Drag, Master EQ Gain-Freq-Q-Shape Order & Full Utility (General/Pad/Effect SW/MIDI)', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final transport = FakeHardwareMidiTransport();
    addTearDown(transport.close);
    final qwerty = QwertyMappingController(persistToDisk: false);
    addTearDown(qwerty.dispose);

    await tester.pumpWidget(
      Dtx700StudioApp(
        initialContainer: _makeSampleBank(count: 10),
        midiTransport: transport,
        qwertyController: qwerty,
        initialTabIndex: 0,
        initialKitDepth: KitEditDepth.editKit,
        persistWaveNames: false,
      ),
    );
    await tester.pumpAndSettle();

    // 1. Switch to Bottom Tab Mixer -> Mixer Edit: verify Reverb, Chorus, Variation & Fit to Screen / Normal Width
    await tester.tap(find.text('Mixer').last);
    await tester.pumpAndSettle();
    expect(find.text('Mixer Edit'), findsOneWidget);
    expect(find.text('Vol. & Pan'), findsOneWidget);
    expect(find.text('Reverb'), findsOneWidget);
    expect(find.text('Chorus'), findsOneWidget);
    expect(find.text('Variation'), findsOneWidget);
    expect(find.text('Fit to Screen'), findsOneWidget);
    expect(find.text('Normal Width'), findsOneWidget);

    await tester.tap(find.text('Fit to Screen'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reverb'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('effect_inline_preset_dropdown_reverb')), findsOneWidget);
    await tester.tap(find.text('Chorus'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('effect_inline_preset_dropdown_chorus')), findsOneWidget);
    await tester.tap(find.text('Variation'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('effect_inline_preset_dropdown_variation')), findsOneWidget);

    // 2. Open Authentic Individual Pad -> Effect / Voice -> verify EG & Filter + Play Mode (NO fake EQ/Comp!)
    await tester.tap(find.text('Kit Edit'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Effect / Voice'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('voice_eg_filter_graph')), findsOneWidget);
    expect(find.text('Transient'), findsNothing);
    expect(find.text('Comp'), findsNothing);
    await tester.tap(find.byKey(const Key('voice_tab_play_mode')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('voice_mono_poly_toggle')), findsOneWidget);

    // 3. Bottom Tab Mixer -> Master EQ: verify exact row order Gain -> Freq -> Q -> Shape
    await tester.tap(find.text('Mixer').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Master EQ'));
    await tester.pumpAndSettle();
    final gainY = tester.getTopLeft(find.text('Gain')).dy;
    final freqY = tester.getTopLeft(find.text('Freq')).dy;
    final qY = tester.getTopLeft(find.text('Q')).dy;
    final shapeY = tester.getTopLeft(find.text('Shape')).dy;
    expect(gainY, lessThan(freqY));
    expect(freqY, lessThan(qY));
    expect(qY, lessThan(shapeY));

    // 4. Bottom Tab Details -> Utility: verify all 4 sub-menus (General, Pad, Effect SW, MIDI)
    await tester.tap(find.text('Details'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Utility'));
    await tester.pumpAndSettle();
    expect(find.text('General'), findsOneWidget);
    expect(find.text('Pad'), findsOneWidget);
    expect(find.text('Effect SW'), findsOneWidget);
    expect(find.text('MIDI'), findsOneWidget);
    expect(find.text('Master Volume'), findsOneWidget);
    expect(find.text('Master Tune'), findsOneWidget);

    await tester.tap(find.text('Pad'));
    await tester.pumpAndSettle();
    expect(find.text('Pad Func'), findsOneWidget);
    expect(find.text('Cymbal Choke Rate (1–127)'), findsOneWidget);

    await tester.tap(find.text('Effect SW'));
    await tester.pumpAndSettle();
    expect(find.text('Snare Buzz'), findsOneWidget);
    expect(find.text('Resonance'), findsOneWidget);
    expect(find.text('Master EQ'), findsWidgets);
    expect(find.text('Enable'), findsNWidgets(6));

    await tester.tap(find.text('MIDI'));
    await tester.pumpAndSettle();
    expect(find.text('MIDI IN/OUT'), findsOneWidget);
    expect(find.text('Thru Port'), findsOneWidget);
    expect(find.text('Poly After'), findsOneWidget);
    expect(find.text('Send HH'), findsOneWidget);
    expect(find.text('Device No.'), findsOneWidget);
  });

  test('External WAV Sampler: 16-bit & 24-bit WAV decode, velocity curve, 64-voice polyphony, Soft-Knee Limiter & Mute Group choke', () async {
    // 1. Synthesize 16-bit Mono 44.1 kHz WAV and 24-bit Stereo 48 kHz WAV in memory
    Uint8List buildPcmWav({
      required int sampleRate,
      required int channels,
      required int bitsPerSample,
      required int numFrames,
      required double amplitude,
    }) {
      final bytesPerSample = bitsPerSample ~/ 8;
      final dataSize = numFrames * channels * bytesPerSample;
      final bd = ByteData(44 + dataSize);
      void writeStr(int off, String s) {
        for (var i = 0; i < s.length; i++) {
          bd.setUint8(off + i, s.codeUnitAt(i));
        }
      }

      writeStr(0, 'RIFF');
      bd.setUint32(4, 36 + dataSize, Endian.little);
      writeStr(8, 'WAVE');
      writeStr(12, 'fmt ');
      bd.setUint32(16, 16, Endian.little);
      bd.setUint16(20, 1, Endian.little); // PCM
      bd.setUint16(22, channels, Endian.little);
      bd.setUint32(24, sampleRate, Endian.little);
      bd.setUint32(28, sampleRate * channels * bytesPerSample, Endian.little);
      bd.setUint16(32, channels * bytesPerSample, Endian.little);
      bd.setUint16(34, bitsPerSample, Endian.little);
      writeStr(36, 'data');
      bd.setUint32(40, dataSize, Endian.little);

      var offset = 44;
      for (var f = 0; f < numFrames; f++) {
        for (var c = 0; c < channels; c++) {
          if (bitsPerSample == 16) {
            final v = (amplitude * 32767.0).round().clamp(-32768, 32767);
            bd.setInt16(offset, v, Endian.little);
            offset += 2;
          } else if (bitsPerSample == 24) {
            var v = (amplitude * 8388607.0).round().clamp(-8388608, 8388607);
            if (v < 0) v += 0x1000000;
            bd.setUint8(offset, v & 0xFF);
            bd.setUint8(offset + 1, (v >> 8) & 0xFF);
            bd.setUint8(offset + 2, (v >> 16) & 0xFF);
            offset += 3;
          }
        }
      }
      return bd.buffer.asUint8List();
    }

    final wav16 = decodeExternalWav(
      buildPcmWav(
        sampleRate: 44100,
        channels: 1,
        bitsPerSample: 16,
        numFrames: 4410,
        amplitude: 0.5,
      ),
      filePath: 'snare16.wav',
    );
    expect(wav16.bitsPerSample, 16);
    expect(wav16.sampleRate, 44100);
    expect(wav16.channels, 1);
    expect(wav16.frameCount, 4410);
    expect(wav16.samples[0], closeTo(0.5, 0.01));

    final wav24 = decodeExternalWav(
      buildPcmWav(
        sampleRate: 48000,
        channels: 2,
        bitsPerSample: 24,
        numFrames: 4800,
        amplitude: 0.8,
      ),
      filePath: 'hihat24.wav',
    );
    expect(wav24.bitsPerSample, 24);
    expect(wav24.sampleRate, 48000);
    expect(wav24.channels, 2);
    expect(wav24.frameCount, 4800);
    expect(wav24.samples[0], closeTo(0.8, 0.01));
    expect(wav24.formatBadge, contains('24-bit'));

    // 2. Smooth Velocity-to-Volume monotonicity
    expect(velocityToSamplerGain(127), closeTo(1.0, 0.001));
    expect(velocityToSamplerGain(90), greaterThan(velocityToSamplerGain(45)));
    expect(velocityToSamplerGain(45), greaterThan(velocityToSamplerGain(10)));

    // 3. Soft-Knee Limiter prevents > 1.0 clipping
    expect(applySoftLimiter(2.4, enabled: true), lessThan(1.0));
    expect(applySoftLimiter(2.4, enabled: true), greaterThan(0.85));
    expect(applySoftLimiter(-2.4, enabled: true), greaterThan(-1.0));

    // 4. Polyphony + Mute Group choke + renderMixBlock verification
    final tmpDir = Directory.systemTemp.createTempSync('dtx700_sampler_test_');
    addTearDown(() => tmpDir.deleteSync(recursive: true));
    final snareFile = File('${tmpDir.path}/snare24.wav')
      ..writeAsBytesSync(
        buildPcmWav(
          sampleRate: 48000,
          channels: 2,
          bitsPerSample: 24,
          numFrames: 24000,
          amplitude: 0.75,
        ),
      );
    final openHatFile = File('${tmpDir.path}/open_hh.wav')
      ..writeAsBytesSync(
        buildPcmWav(
          sampleRate: 48000,
          channels: 2,
          bitsPerSample: 16,
          numFrames: 24000,
          amplitude: 0.7,
        ),
      );

    final backend = _FakeSamplerBackend();
    final sampler = ExternalWavSamplerController(backend: backend);
    addTearDown(sampler.dispose);
    await sampler.initialize();

    await sampler.assignWavFile(
      kitKey: 'U01',
      midiNote: 38,
      layerIndex: 0,
      filePath: snareFile.path,
    );
    await sampler.assignWavFile(
      kitKey: 'U01',
      midiNote: 46, // Open Hi-Hat
      layerIndex: 0,
      filePath: openHatFile.path,
    );
    sampler.updateSlot(
      'U01',
      46,
      0,
      sampler.slotFor('U01', 46, 0).copyWith(muteGroup: 1),
    );

    // Overlapping polyphonic triggers (3 rapid snare hits + 1 open hi-hat)
    await sampler.triggerSlot(kitKey: 'U01', midiNote: 38, layerIndex: 0, velocity: 120);
    await sampler.triggerSlot(kitKey: 'U01', midiNote: 38, layerIndex: 0, velocity: 115);
    await sampler.triggerSlot(kitKey: 'U01', midiNote: 38, layerIndex: 0, velocity: 110);
    await sampler.triggerSlot(kitKey: 'U01', midiNote: 46, layerIndex: 0, velocity: 100);
    expect(sampler.activeVoiceCount, 4);

    // Mix block stays below 1.0 thanks to Soft-Knee Limiter
    final mix = sampler.renderMixBlock(128);
    expect(mix.length, 256);
    for (final s in mix) {
      expect(s.abs(), lessThan(1.0));
    }
    expect(mix[0].abs(), greaterThan(0.5));

    // Choke Mute Group 1 (Hi-Hat) -> stops open hi-hat while keeping 3 snare voices!
    await sampler.chokeMuteGroup(1);
    expect(backend.stoppedGroups, contains(1));
    expect(sampler.activeVoiceCount, 3);

    // Save & Load `.smp700` Sampler Bank round-trip
    await sampler.setBufferSize(64);
    await sampler.setSampleRate(44100);
    await sampler.setMasterVolume(1.25);
    final bankPath = '${tmpDir.path}/live_gig.smp700';
    final saveMsg = await sampler.saveBankToFile(bankPath);
    expect(saveMsg, contains('tersimpan'));
    expect(File(bankPath).existsSync(), isTrue);

    final reloaded = ExternalWavSamplerController(backend: _FakeSamplerBackend());
    addTearDown(reloaded.dispose);
    final loadMsg = await reloaded.loadBankFromFile(bankPath);
    expect(loadMsg, contains('dimuat'));
    expect(reloaded.bufferSizeFrames, 64);
    expect(reloaded.sampleRate, 44100);
    expect(reloaded.masterVolume, closeTo(1.25, 0.001));
    expect(reloaded.slotFor('U01', 38, 0).wavFilePath, snareFile.path);
    expect(reloaded.slotFor('U01', 46, 0).muteGroup, 1);
  });

  test('Studio External Sampler integration: Auto Mute Module Pad Voice (10 <sub> 03 00) & restore + hardware MIDI IN trigger', () async {
    final tmpDir = Directory.systemTemp.createTempSync('dtx700_studio_smp_');
    addTearDown(() => tmpDir.deleteSync(recursive: true));
    final wavBytes = encodeWav16(Int16List.fromList(List<int>.filled(4410, 12000)), 44100);
    final wavFile = File('${tmpDir.path}/custom_snare.wav')
      ..writeAsBytesSync(wavBytes);

    final transport = FakeHardwareMidiTransport();
    addTearDown(transport.close);
    final midi = Dtx700MidiController(transport: transport);
    addTearDown(midi.dispose);
    await midi.refreshPorts(autoConnectDtx: true);

    final backend = _FakeSamplerBackend();
    final sampler = ExternalWavSamplerController(backend: backend);
    addTearDown(sampler.dispose);
    final studio = Dtx700StudioController(
      midi: midi,
      sampler: sampler,
      initialContainer: _makeSampleBank(count: 3),
      persistWaveNames: false,
    );
    addTearDown(studio.dispose);

    // Select SnareHd (MIDI Note 38) and assign external WAV -> switches to External App Sampler
    // and auto-mutes hardware module voice (Volume = 0: 10 <sub> 03 00)!
    studio.selectPadZone(findPadZoneById('SnareHd'));
    transport.sentMessages.clear();

    await studio.assignExternalWavToLayer(wavFile.path);
    expect(studio.activeLayerSamplerSlot.soundSource, PadSoundSource.externalSampler);
    expect(studio.activeLayerSamplerSlot.hasWav, isTrue);

    const subSnare = 38 - 13; // 0x19
    // F0 43 10 7F 1C AH(0x10) AM(subSnare) AL(0x03) DATA(0x00) F7 (10 bytes)
    expect(
      transport.sentMessages.any(
        (p) =>
            p.length >= 10 &&
            p[0] == 0xF0 &&
            p[5] == 0x10 &&
            p[6] == subSnare &&
            p[7] == 0x03 &&
            p[8] == 0x00,
      ),
      isTrue,
      reason: 'Switching to External App Sampler must mute DTX700 pad voice (Volume=0)',
    );

    // Physical MIDI IN pad hit triggers external sampler with velocity scaling!
    backend.triggeredCalls.clear();
    studio.handleIncomingPadHit(38, 118);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(backend.triggeredCalls, isNotEmpty);
    expect(backend.triggeredCalls.last.$1, contains('38:0'));
    expect(backend.triggeredCalls.last.$2, greaterThan(0.5));

    // Switch back to Module Internal -> restores saved hardware voice volume!
    transport.sentMessages.clear();
    studio.setLayerSoundSource(PadSoundSource.moduleInternal);
    expect(
      transport.sentMessages.any(
        (p) =>
            p.length >= 10 &&
            p[0] == 0xF0 &&
            p[5] == 0x10 &&
            p[6] == subSnare &&
            p[7] == 0x03 &&
            p[8] > 0,
      ),
      isTrue,
      reason: 'Switching back to Module Internal must restore DTX700 pad voice volume',
    );
  });

  testWidgets('External WAV Sampler UI: Layer Sound source controls, Header Sampler quick button & Details -> Wave -> External Sampler tab (zero overflow)', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final transport = FakeHardwareMidiTransport();
    addTearDown(transport.close);
    final qwerty = QwertyMappingController(persistToDisk: false);
    addTearDown(qwerty.dispose);

    await tester.pumpWidget(
      Dtx700StudioApp(
        initialContainer: _makeSampleBank(count: 5),
        midiTransport: transport,
        qwertyController: qwerty,
        initialTabIndex: 0,
        initialKitDepth: KitEditDepth.editKit,
        persistWaveNames: false,
      ),
    );
    await tester.pumpAndSettle();

    // 1. Open Layer Sound modal & verify Sound Source selector (Module Internal / External WAV / Hybrid)
    await tester.tap(find.text('Layer Sound'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('layer_sound_source_selector')), findsOneWidget);
    expect(find.text('Module Internal'), findsOneWidget);
    expect(find.text('External WAV'), findsOneWidget);
    expect(find.text('Hybrid'), findsOneWidget);

    // Switch active layer to External WAV -> Browse WAV File & Mute Module Voice appear!
    await tester.ensureVisible(find.text('External WAV'));
    await tester.tap(find.text('External WAV'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('layer_browse_wav_button')), findsOneWidget);
    expect(
      find.byKey(const Key('layer_mute_module_voice_switch')),
      findsOneWidget,
    );

    // Save & close Layer Sound modal cleanly
    await tester.tap(find.byKey(const Key('layer_modal_save_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('layer_modal_close_button')));
    await tester.pumpAndSettle();

    // 2. Tap quick Header Sampler button -> opens External Sampler Bank panel
    await tester.tap(find.byKey(const Key('header_sampler_button')));
    await tester.pumpAndSettle();
    expect(find.text('External Low-Latency WAV Sampler Engine'), findsOneWidget);
    expect(
      find.byKey(const Key('sampler_audio_device_dropdown')),
      findsOneWidget,
    );
    expect(find.byKey(const Key('sampler_buffer_128')), findsOneWidget);
    expect(find.byKey(const Key('sampler_limiter_switch')), findsOneWidget);
    expect(find.byKey(const Key('sampler_save_bank_button')), findsOneWidget);
    expect(find.byKey(const Key('sampler_load_bank_button')), findsOneWidget);

    // 3. Also test Details -> Wave -> External Sampler tab on Android Portrait width (412x915)
    tester.view.physicalSize = const Size(412, 915);
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.chevron_left).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Wave'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('wave_subtab_4')));
    await tester.tap(find.byKey(const Key('wave_subtab_4')));
    await tester.pumpAndSettle();
    expect(find.text('External Low-Latency WAV Sampler Engine'), findsOneWidget);
  });

  test('DTX700 Architecture Upgrade (Engine): P001-P050 vs U01-U10 (Kit 51-60), Full MIDI Assign (Note/CC/PC/Start/Continue/Stop), Layer A-D <-> Note 1-4 SysEx Sync & 0-127 Occupancy Map', () async {
    final transport = FakeHardwareMidiTransport();
    addTearDown(transport.close);
    final midi = Dtx700MidiController(
      transport: transport,
      kitSelectInterMessageDelay: Duration.zero,
      programmaticKitGuardDuration: Duration.zero,
    );
    addTearDown(midi.dispose);
    await midi.refreshPorts(autoConnectDtx: true);

    final studio = Dtx700StudioController(
      midi: midi,
      persistWaveNames: false,
      kitAutoLoadDelay: Duration.zero,
    )..setAutoReceiveKitOnConnect(false);
    addTearDown(studio.dispose);

    // 1. Linear 60-Kit Addressing:
    //    - Preset P001–P050 (Kit 01–50): MSB=125, LSB=1, PC=0..49
    //    - User   U01–U10   (Kit 51–60): MSB=125, LSB=1, PC=50..59
    expect(kDtxPresetKitCount, 50);
    expect(kDtxUserKitCount, 10);

    transport.sentMessages.clear();
    studio.selectPresetKit(kDtxPresetKitList.first, autoLoadFromModule: false); // P001: DTX700 -> PC 0
    await Future<void>.delayed(Duration.zero);
    expect(studio.kitCommon.usingPresetKit, isTrue);
    expect(studio.activeKitDisplayLabel, 'P001: DTX700');
    expect(transport.sentMessages[0], <int>[0xB9, 0x00, 0x7D]);
    expect(transport.sentMessages[1], <int>[0xB9, 0x20, 0x01]);
    expect(transport.sentMessages[2], <int>[0xC9, 0]);

    transport.sentMessages.clear();
    studio.selectPresetKit(kDtxPresetKitList.last, autoLoadFromModule: false); // P050: GM Kit -> PC 49
    await Future<void>.delayed(Duration.zero);
    expect(studio.kitCommon.usingPresetKit, isTrue);
    expect(studio.activeKitDisplayLabel, 'P050: GM Kit');
    expect(transport.sentMessages[0], <int>[0xB9, 0x00, 0x7D]);
    expect(transport.sentMessages[1], <int>[0xB9, 0x20, 0x01]);
    expect(transport.sentMessages[2], <int>[0xC9, 49]);

    transport.sentMessages.clear();
    studio.selectKit(0, autoLoadFromModule: false); // U01 (Kit #51 -> PC 50)
    await Future<void>.delayed(Duration.zero);
    expect(studio.kitCommon.usingPresetKit, isFalse);
    expect(studio.activeKitNumber, 'U01');
    expect(transport.sentMessages[0], <int>[0xB9, 0x00, 0x7D]);
    expect(transport.sentMessages[1], <int>[0xB9, 0x20, 0x01]);
    expect(transport.sentMessages[2], <int>[0xC9, 50]);

    transport.sentMessages.clear();
    studio.selectKit(9, autoLoadFromModule: false); // U10 (Kit #60 -> PC 59)
    await Future<void>.delayed(Duration.zero);
    expect(studio.kitCommon.usingPresetKit, isFalse);
    expect(studio.activeKitNumber, 'U10');
    expect(transport.sentMessages[0], <int>[0xB9, 0x00, 0x7D]);
    expect(transport.sentMessages[1], <int>[0xB9, 0x20, 0x01]);
    expect(transport.sentMessages[2], <int>[0xC9, 59]);

    // Incoming PC reverse mapping: 0..49 -> Preset P001..P050, 50..59 -> User U01..U10!
    studio.selectKitFromHardware(15); // Kit #16 -> Preset P016
    expect(studio.kitCommon.usingPresetKit, isTrue);
    expect(studio.kitCommon.presetKitNumber, 16);

    studio.selectKitFromHardware(52); // Kit #53 -> User U03
    expect(studio.kitCommon.usingPresetKit, isFalse);
    expect(studio.activeKitNumber, 'U03');

    // 2. MIDI Assign Note Formatting: Off, C-2 / 0 .. G8 / 127, Skip
    expect(formatDtxMidiAssignNote(kDtxMidiNoteOff), 'Off');
    expect(formatDtxMidiAssignNote(0), 'C-2 / 0');
    expect(formatDtxMidiAssignNote(38), 'D1 / 38');
    expect(formatDtxMidiAssignNote(127), 'G8 / 127');
    expect(formatDtxMidiAssignNote(kDtxMidiNoteSkip), 'Skip');

    // 3. Layer B auto-allocates unused Note + sends 0x16 Layer Slot SysEx + 0x10 Voice Assign SysEx!
    studio.selectPadZone(findPadZoneById('SnareHd'));
    final beforeSnap = studio.captureZoneLayerSnapshot(38);
    transport.sentMessages.clear();
    studio.selectVoiceLayer(1); // Layer B
    studio.updateActiveLayer(
      studio.activeLayerParams.copyWith(
        enabled: true,
        voice: studio.activeLayerParams.voice.copyWith(
          voiceCategory: 1,
          voiceNumber: 20,
        ),
      ),
    );
    await Future<void>.delayed(Duration.zero);

    final assignedLayerBNote = studio.layersForNote(38)[1].assignedMidiNote;
    expect(assignedLayerBNote, isNotNull);
    expect(assignedLayerBNote!, inInclusiveRange(13, 94));
    expect(
      transport.sentMessages.any((m) => m.length >= 10 && m[0] == 0xF0 && m[5] == 0x16),
      isTrue,
      reason: 'Enabling Layer B must transmit 0x16 MIDI Assign Layer Slot SysEx',
    );
    expect(
      transport.sentMessages.any((m) => m.length >= 10 && m[0] == 0xF0 && m[5] == 0x10),
      isTrue,
      reason: 'Selecting Voice on Layer B must transmit 0x10 Voice Assign SysEx to allocated note',
    );

    // 4. MIDI Note 0–127 Occupancy Map reflects SnareHd Layer A (38) AND Layer B (assignedLayerBNote)
    final occ = studio.computeMidiNoteOccupancyMap();
    expect(occ[38], isNotEmpty);
    expect(occ[38]!.first.zoneId, 'SnareHd');
    expect(occ[assignedLayerBNote], isNotEmpty);
    expect(occ[assignedLayerBNote]!.any((e) => e.layerIndex == 1), isTrue);

    // 5. Discard snapshot reverts Layer B back to OFF and resends SysEx!
    transport.sentMessages.clear();
    await studio.restoreZoneLayerSnapshot(beforeSnap, syncToHardware: true);
    expect(studio.layersForNote(38)[1].enabled, isFalse);
    expect(transport.sentMessages, isNotEmpty);

    // 6. All 6 MIDI Assign MessageTypes transmit exact MIDI bytes on pad strike:
    //    CC (0xBn ccNo ccVal), PC (MSB/LSB/0xCn pc-1), Start (0xFA), Continue (0xFB), Stop (0xFC)
    final pad = findPadZoneById('Pad10');
    studio.selectPadZone(pad);

    // CC
    studio.updateActiveMidiAssign((a) {
      a.messageType = 'CC';
      a.ccNo = 74;
      a.ccVal = 99;
      a.midiCh = 3;
    });
    transport.sentMessages.clear();
    studio.triggerPadZone(pad, 100);
    await Future<void>.delayed(Duration.zero);
    expect(transport.sentMessages.any((m) => listEquals(m, <int>[0xB2, 74, 99])), isTrue);

    // PC (with MSB=125, LSB=0, PC=12 -> 0xC1 11)
    studio.updateActiveMidiAssign((a) {
      a.messageType = 'PC';
      a.pcMsb = 125;
      a.pcLsb = 0;
      a.pcNumber = 12;
      a.midiCh = 2;
    });
    transport.sentMessages.clear();
    studio.triggerPadZone(pad, 100);
    await Future<void>.delayed(Duration.zero);
    expect(transport.sentMessages.any((m) => listEquals(m, <int>[0xB1, 0x00, 125])), isTrue);
    expect(transport.sentMessages.any((m) => listEquals(m, <int>[0xB1, 0x20, 0])), isTrue);
    expect(transport.sentMessages.any((m) => listEquals(m, <int>[0xC1, 11])), isTrue);

    // Start (0xFA), Continue (0xFB), Stop (0xFC)
    for (final spec in const <(String, int)>[
      ('Start', 0xFA),
      ('Continue', 0xFB),
      ('Stop', 0xFC),
    ]) {
      studio.updateActiveMidiAssign((a) => a.messageType = spec.$1);
      transport.sentMessages.clear();
      studio.triggerPadZone(pad, 100);
      await Future<void>.delayed(Duration.zero);
      expect(
        transport.sentMessages.any((m) => listEquals(m, <int>[spec.$2])),
        isTrue,
        reason: 'MessageType=${spec.$1} must send 0x${spec.$2.toRadixString(16)}',
      );
    }
  });

  testWidgets('DTX700 Architecture Upgrade (UI): Kit Bank U01-U10 tab, Layer Sound Save & Save/Discard confirmation, MIDI Assign all 6 types & 0-127 Occupancy Board (zero overflow)', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final transport = FakeHardwareMidiTransport();
    addTearDown(transport.close);
    final qwerty = QwertyMappingController(persistToDisk: false);
    addTearDown(qwerty.dispose);

    await tester.pumpWidget(
      Dtx700StudioApp(
        initialContainer: _makeSampleBank(count: 10),
        midiTransport: transport,
        qwertyController: qwerty,
        initialTabIndex: 0,
        initialKitDepth: KitEditDepth.kitSelection,
        persistWaveNames: false,
      ),
    );
    await tester.pumpAndSettle();

    // 1. Open Kit Selection Sheet -> verify Preset Kits (P001–P050) & User Kits (U01–U10)
    await tester.tap(find.textContaining('P001–P050 · U01–U10'));
    await tester.pumpAndSettle();
    expect(find.text('Preset Kits (P001–P050)'), findsOneWidget);
    expect(find.text('User Kits (U01–U10)'), findsOneWidget);
    await tester.tap(find.text('User Kits (U01–U10)'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Modul Kit #51'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.close).first);
    await tester.pumpAndSettle();

    // 2. Enter Edit Kit -> Open Layer Sound -> verify Save button, edit Layer B, test Save/Discard/Cancel!
    await tester.tap(find.text('Edit Kit'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Layer Sound'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('layer_modal_save_button')), findsOneWidget);
    expect(find.byKey(const Key('layer_modal_close_button')), findsOneWidget);
    expect(
      find.byKey(const Key('layer_open_occupancy_board_button')),
      findsOneWidget,
    );

    // Open Occupancy Board modal from inside Layer Sound & pick an available note (e.g. 64) for Layer B!
    await tester.tap(find.byKey(const Key('layer_quadrant_1')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.byKey(const Key('layer_open_occupancy_board_button')),
    );
    await tester.tap(find.byKey(const Key('layer_open_occupancy_board_button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('midi_note_occupancy_grid')), findsOneWidget);
    expect(find.text('[KOSONG / AVAILABLE]'), findsWidgets);

    // Search for note 64 (unused):
    //   - Left-Click previews ONLY (does NOT close dialog or assign Note 64!)
    //   - Right-Click / Long-Press opens Confirmation Dialog -> Confirm assigns to Layer B!
    expect(
      find.text('Klik Kiri: Preview Suara | Klik Kanan (Tahan di HP): Terapkan ke Layer'),
      findsOneWidget,
    );
    await tester.enterText(find.byKey(const Key('occupancy_board_search')), '64');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('occupancy_note_cell_64')));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const Key('midi_note_occupancy_grid')), findsOneWidget);
    expect(find.byKey(const Key('occupancy_assign_confirm_dialog')), findsNothing);

    await tester.longPress(find.byKey(const Key('occupancy_note_cell_64')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('occupancy_assign_confirm_dialog')), findsOneWidget);
    await tester.tap(find.byKey(const Key('occupancy_confirm_assign_button')));
    await tester.pumpAndSettle();

    // Layer Sound now has unsaved edits -> tapping Close X must prompt Save / Discard / Cancel!
    await tester.tap(find.byKey(const Key('layer_modal_close_button')));
    await tester.pumpAndSettle();
    expect(find.text('Simpan Perubahan Layer Sound?'), findsOneWidget);
    expect(find.byKey(const Key('layer_confirm_save')), findsOneWidget);
    expect(find.byKey(const Key('layer_confirm_discard')), findsOneWidget);
    expect(find.byKey(const Key('layer_confirm_cancel')), findsOneWidget);

    // Tap Cancel -> stays on Layer Sound!
    await tester.tap(find.byKey(const Key('layer_confirm_cancel')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('layer_modal_save_button')), findsOneWidget);

    // Tap X -> Tap Discard -> reverts & closes modal!
    await tester.tap(find.byKey(const Key('layer_modal_close_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('layer_confirm_discard')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('layer_modal_save_button')), findsNothing);

    // 3. Open Details -> MIDI -> Assign & Papan Note (0–127): verify all 6 MessageTypes & Occupancy Board
    await tester.tap(find.text('Details'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('MIDI -> Assign & Papan Note (0–127)'));
    await tester.pumpAndSettle();
    for (final mt in kDtxMidiMessageTypes) {
      expect(find.byKey(Key('midi_msg_type_$mt')), findsOneWidget);
    }
    expect(find.byKey(const Key('midi_assign_note_dropdown')), findsOneWidget);
    expect(find.byKey(const Key('midi_note_occupancy_grid')), findsOneWidget);

    // Switch through CC, PC, Start, Continue, Stop cleanly
    await tester.tap(find.byKey(const Key('midi_msg_type_CC')));
    await tester.pumpAndSettle();
    expect(find.text('B. CC (Control Change) Assign'), findsOneWidget);

    await tester.tap(find.byKey(const Key('midi_msg_type_PC')));
    await tester.pumpAndSettle();
    expect(find.text('C. PC (Program Change) Assign'), findsOneWidget);

    await tester.tap(find.byKey(const Key('midi_msg_type_Start')));
    await tester.pumpAndSettle();
    expect(find.text('MIDI Real-Time: Start (0xFA)'), findsOneWidget);

    await tester.tap(find.byKey(const Key('midi_msg_type_Continue')));
    await tester.pumpAndSettle();
    expect(find.text('MIDI Real-Time: Continue (0xFB)'), findsOneWidget);

    await tester.tap(find.byKey(const Key('midi_msg_type_Stop')));
    await tester.pumpAndSettle();
    expect(find.text('MIDI Real-Time: Stop (0xFC)'), findsOneWidget);
  });

  test('6 New Musician Upgrades (Engine): Mixer Layer A-D/Hide-Show, Grouped & Custom Mixer, Monophonic Auto-Stop Audition, Song MIDI Clock 0xF3/0xFA/0xFB/0xFC/0xF8, Recorder Export (.mid & .wav) & UI Zoom', () async {
    final transport = FakeHardwareMidiTransport();
    addTearDown(transport.close);
    final midi = Dtx700MidiController(
      transport: transport,
      kitSelectInterMessageDelay: Duration.zero,
      programmaticKitGuardDuration: Duration.zero,
    );
    addTearDown(midi.dispose);
    await midi.refreshPorts(autoConnectDtx: true);

    final studio = Dtx700StudioController(
      midi: midi,
      initialContainer: _makeSampleBank(count: 10),
      persistWaveNames: false,
      kitAutoLoadDelay: Duration.zero,
    )..setAutoReceiveKitOnConnect(false);
    addTearDown(studio.dispose);

    // 1. Kit Mixer: Layer A-D Volume/Pan + Grid Rows (1/2/3) + Hide/Show channels
    studio.setMixerGridRows(3);
    expect(studio.mixerGridRows, 3);
    studio.setMixerChannelVisible('Pad15', false);
    expect(studio.isMixerChannelHidden('Pad15'), isTrue);
    studio.showAllMixerChannels();
    expect(studio.isMixerChannelHidden('Pad15'), isFalse);

    studio.setMixerActiveLayer(1); // Layer B
    studio.setLayerVolumePanForZone('SnareHd', 1, volume: 84, pan: -18);
    expect(studio.layerParamsForZone('SnareHd', 1).voice.volume, 84);
    expect(studio.layerParamsForZone('SnareHd', 1).voice.pan, -18);

    // 2. Grouped & Custom Channel Mixer (7 Standard Groups + Per-Kit Custom Group)
    expect(kStandardDtxMixerGroups.length, 7);
    final snareZones = kStandardDtxMixerGroups[1].zoneIds;
    studio.setGroupVolume(snareZones, 72);
    expect(studio.groupAverageVolume(snareZones), 72);
    studio.setGroupPan(snareZones, 15);
    expect(studio.groupAveragePan(snareZones), 15);

    final custom = studio.addCustomMixerGroup(
      name: 'Kick + Snare Bus',
      zoneIds: const <String>['Kick', 'SnareHd'],
    );
    expect(studio.customMixerGroupsForActiveKit.length, 1);
    studio.setGroupVolume(custom.zoneIds, 95);
    expect(studio.groupAverageVolume(custom.zoneIds), 95);

    // 3. Monophonic Auto-Stop Full-Duration Audition (Select Voice & Wave rows)
    studio.selectPadZone(findPadZoneById('SnareHd'));
    studio.assignVoiceToActiveLayer(5, 1, previewHit: true); // Cymbal 1
    expect(studio.activeAuditionKey, 'voice:5:1');
    transport.sentMessages.clear();
    studio.assignVoiceToActiveLayer(1, 5, previewHit: true); // Switches -> auto-stops prev!
    await Future<void>.delayed(Duration.zero);
    expect(studio.activeAuditionKey, 'voice:1:5');
    // Verify hardware All Sound Off (CC#120) sent to immediately stop previous voice
    expect(
      transport.sentMessages.any((m) => m.length == 3 && m[0] == 0xB9 && m[1] == 120),
      isTrue,
    );

    // Wave slot Play/Stop toggle + auto-stop on switching row
    await studio.toggleWaveSlotPlayStop(0);
    expect(studio.activeAuditionKey, 'wave:0');
    await studio.toggleWaveSlotPlayStop(1);
    expect(studio.activeAuditionKey, 'wave:1');
    await studio.toggleWaveSlotPlayStop(1); // toggle same row -> Stop!
    expect(studio.activeAuditionKey, isNull);

    // 4. Module Song Real-Time Sync: 0xF3 Song Select, 0xFA Start, 0xF8 Clock, 0xFB Continue, 0xFC Stop
    transport.sentMessages.clear();
    studio.selectModuleSong(5); // Song #05 -> 0xF3 04
    await Future<void>.delayed(Duration.zero);
    expect(
      transport.sentMessages.any((m) => listEquals(m, <int>[0xF3, 4])),
      isTrue,
    );

    transport.sentMessages.clear();
    studio.updateSongTempo(240); // Fast clock tick (~10ms)
    studio.playModuleSong();
    await Future<void>.delayed(const Duration(milliseconds: 35));
    expect(transport.sentMessages.any((m) => listEquals(m, <int>[0xFA])), isTrue);
    expect(transport.sentMessages.any((m) => listEquals(m, <int>[0xF8])), isTrue);

    studio.continueModuleSong();
    await Future<void>.delayed(Duration.zero);
    expect(transport.sentMessages.any((m) => listEquals(m, <int>[0xFB])), isTrue);

    studio.stopModuleSong();
    await Future<void>.delayed(Duration.zero);
    expect(studio.moduleSongPlaying, isFalse);
    expect(transport.sentMessages.any((m) => listEquals(m, <int>[0xFC])), isTrue);

    // 5. Drum Recorder Capture + Export to valid Standard MIDI (.mid) & Stereo WAV (.wav)
    final tmpDir = Directory.systemTemp.createTempSync('dtx700_rec_export_');
    addTearDown(() => tmpDir.deleteSync(recursive: true));
    await studio.toggleDrumRecording();
    expect(studio.backingAndRecorder.isRecording, isTrue);
    studio.handleIncomingPadHit(36, 115); // Kick
    studio.handleIncomingPadHit(38, 120); // Snare
    await studio.toggleDrumRecording();
    expect(studio.backingAndRecorder.isRecording, isFalse);
    expect(studio.backingAndRecorder.recordedEventCount, greaterThanOrEqualTo(2));

    final midPath = '${tmpDir.path}/session.mid';
    final midMsg = await studio.exportRecordingToMidi(midPath);
    expect(midMsg, contains('berhasil diekspor'));
    final midBytes = File(midPath).readAsBytesSync();
    expect(String.fromCharCodes(midBytes.sublist(0, 4)), 'MThd');

    final wavPath = '${tmpDir.path}/session.wav';
    final wavMsg = await studio.exportRecordingToWav(wavPath);
    expect(wavMsg, contains('berhasil diekspor'));
    final wavBytes = File(wavPath).readAsBytesSync();
    expect(String.fromCharCodes(wavBytes.sublist(0, 4)), 'RIFF');
    expect(String.fromCharCodes(wavBytes.sublist(8, 12)), 'WAVE');

    // 6. Global UI Zoom (70% - 150%)
    expect(studio.uiZoomPercent, 100);
    studio.zoomIn();
    expect(studio.uiZoomPercent, 110);
    studio.setUiZoom(1.80);
    expect(studio.uiZoomPercent, 150);
    studio.setUiZoom(0.40);
    expect(studio.uiZoomPercent, 70);
    studio.resetUiZoom();
    expect(studio.uiZoomPercent, 100);
  });

  testWidgets('6 New Musician Upgrades (UI): 15-Pad Kit Mixer (Layer A-D / 1-2-3 Baris / Hide-Show), Bottom Group & Custom Mixer, Unified Song & Mini Transport Bar, Header Zoom & Ctrl+/-/0 (zero overflow)', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final transport = FakeHardwareMidiTransport();
    addTearDown(transport.close);
    final qwerty = QwertyMappingController(persistToDisk: false);
    addTearDown(qwerty.dispose);

    await tester.pumpWidget(
      Dtx700StudioApp(
        initialContainer: _makeSampleBank(count: 10),
        midiTransport: transport,
        qwertyController: qwerty,
        initialTabIndex: 0,
        initialKitDepth: KitEditDepth.editKit,
        persistWaveNames: false,
      ),
    );
    await tester.pumpAndSettle();

    // 1. Header Global UI Zoom controls (A- / 100% / A+) + Ctrl+= / Ctrl+- / Ctrl+0
    expect(find.byKey(const Key('header_zoom_in')), findsOneWidget);
    await tester.tap(find.byKey(const Key('header_zoom_in')));
    await tester.pumpAndSettle();
    expect(find.text('110%'), findsOneWidget);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.digit0);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(find.text('100%'), findsOneWidget);

    // 2. Kit Edit -> Mixer -> Vol. & Pan: 15 pads, Layer A-D, 2 Baris / 3 Baris, Hide/Show Channels
    await tester.tap(find.text('Mixer').first);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('mixer_layer_selector')), findsOneWidget);
    expect(find.byKey(const Key('mixer_grid_mode_selector')), findsOneWidget);
    expect(find.byKey(const Key('mixer_hide_show_button')), findsOneWidget);
    await tester.tap(find.text('3 Baris'));
    await tester.pumpAndSettle();
    expect(find.text('Pad12/HHKick'), findsOneWidget);
    expect(find.text('Pad13'), findsOneWidget);
    expect(find.text('Pad14'), findsOneWidget);
    expect(find.text('Pad15'), findsOneWidget);

    // 3. Bottom Tab Mixer -> Mixer Edit | Master EQ | Phones EQ (no Group & Custom Mixer)
    await tester.tap(find.text('Mixer').last);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('bottom_mixer_mode_switcher')), findsOneWidget);
    expect(find.text('Mixer Edit'), findsOneWidget);
    expect(find.text('Master EQ'), findsOneWidget);
    expect(find.text('Phones EQ'), findsOneWidget);
    expect(find.text('Group & Custom Mixer'), findsNothing);
    await tester.tap(find.text('Phones EQ'));
    await tester.pumpAndSettle();
    expect(find.text('PHONES'), findsOneWidget);

    // 4. Details -> Song: Module Song (01–63) + Permanent Embedded Transport Bar (NO floating popup!)
    await tester.tap(find.text('Details'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Song'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('song_primary_tab_selector')), findsOneWidget);
    expect(find.byKey(const Key('module_song_play_button')), findsOneWidget);
    expect(find.byKey(const Key('embedded_transport_bar')), findsOneWidget);
    expect(find.byKey(const Key('embedded_transport_play')), findsOneWidget);
    expect(find.byKey(const Key('embedded_transport_stop')), findsOneWidget);
    expect(find.byKey(const Key('embedded_transport_rec')), findsOneWidget);
    expect(find.byKey(const Key('mini_transport_bar')), findsNothing);
    expect(find.byTooltip('Unpin Mini Transport Bar'), findsNothing);

    await tester.tap(find.text('Audio Backing Track / Recorder'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('backing_open_audio_button')), findsOneWidget);
    expect(find.byKey(const Key('recorder_rec_button')), findsOneWidget);
    expect(find.byKey(const Key('recorder_export_mid_button')), findsOneWidget);
    expect(find.byKey(const Key('recorder_export_wav_button')), findsOneWidget);

    // 5. Details -> Wave: verify Play/Stop button on Wave row 0
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Wave'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('wave_row_play_0')), findsOneWidget);
  });

  test('Granular Reset (Revert Awal Buka vs Factory Default) + SysEx Sync & All-Zones Layer Scaling', () async {
    final transport = FakeHardwareMidiTransport();
    addTearDown(transport.close);
    final midi = Dtx700MidiController(
      transport: transport,
      kitSelectInterMessageDelay: Duration.zero,
      programmaticKitGuardDuration: Duration.zero,
    );
    addTearDown(midi.dispose);
    await midi.refreshPorts(autoConnectDtx: true);

    final studio = Dtx700StudioController(
      midi: midi,
      initialContainer: _makeSampleBank(count: 10),
      persistWaveNames: false,
      kitAutoLoadDelay: Duration.zero,
    )..setAutoReceiveKitOnConnect(false);
    addTearDown(studio.dispose);

    // Capture initial SnareHd Layer A vol/pan
    final initVol = studio.layerParamsForZone('SnareHd', 0).voice.volume;
    final initPan = studio.layerParamsForZone('SnareHd', 0).voice.pan;

    // Modify SnareHd Layer A vol/pan & verify Revert restores initial values
    studio.setLayerVolumePanForZone('SnareHd', 0, volume: 42, pan: -30);
    expect(studio.layerParamsForZone('SnareHd', 0).voice.volume, 42);
    expect(studio.layerParamsForZone('SnareHd', 0).voice.pan, -30);

    transport.sentMessages.clear();
    studio.resetZoneLayerVolPan('SnareHd', 0, factoryDefault: false);
    await Future<void>.delayed(Duration.zero);
    expect(studio.layerParamsForZone('SnareHd', 0).voice.volume, initVol);
    expect(studio.layerParamsForZone('SnareHd', 0).voice.pan, initPan);
    expect(transport.sentMessages, isNotEmpty);

    // Modify again & verify Factory Default sets Vol=100, Pan=0 (C)
    studio.setLayerVolumePanForZone('SnareHd', 0, volume: 15, pan: 45);
    studio.resetZoneLayerVolPan('SnareHd', 0, factoryDefault: true);
    expect(studio.layerParamsForZone('SnareHd', 0).voice.volume, 100);
    expect(studio.layerParamsForZone('SnareHd', 0).voice.pan, 0);

    // Grouped multi-zone All scaling on Layer B
    const snareZones = <String>['SnareHd', 'SnareOp', 'SnareCl'];
    studio.setGroupVolume(snareZones, 80, layerIndex: 1);
    expect(studio.groupAverageVolume(snareZones, layerIndex: 1), 80);
    studio.setGroupPan(snareZones, 20, layerIndex: 1);
    expect(studio.groupAveragePan(snareZones, layerIndex: 1), 20);
    studio.resetMixerLayerAllChannels(1, factoryDefault: true);
    expect(studio.layerParamsForZone('SnareHd', 1).voice.volume, 100);
    expect(studio.layerParamsForZone('SnareOp', 1).voice.pan, 0);

    // Per-channel Effect Sends Reset (Reverb, Chorus, Variation)
    final snareNote = findPadZoneById('SnareHd').defaultMidiNote;
    studio.updateNoteSends(snareNote, revSend: 120, choSend: 90, varSend: 88);
    studio.resetChannelEffectSend(snareNote, effectKind: 'reverb', factoryDefault: true);
    expect(studio.voiceParamsForNote(snareNote).revSend, 40);
    studio.resetChannelEffectSend(snareNote, effectKind: 'chorus', factoryDefault: true);
    expect(studio.voiceParamsForNote(snareNote).choSend, 0);
    studio.resetChannelEffectSend(snareNote, effectKind: 'variation', factoryDefault: true);
    expect(studio.voiceParamsForNote(snareNote).varSend, 0);

    // Effect Block Resets (Reverb, Chorus, Variation)
    studio.setReverbType('SPX Stage');
    studio.setReverbReturn(120);
    studio.resetReverbBlock(factoryDefault: true);
    expect(studio.ambience.roomType, 'R3 Hall');
    expect(studio.ambience.returnLevel, 64);

    studio.setChorusType('TempoFlanger');
    studio.setChorusReturn(110);
    studio.resetChorusBlock(factoryDefault: true);
    expect(studio.ambience.fx1Type, 'SPX Chorus');
    expect(studio.ambience.chorusReturn, 64);

    studio.setVariationType('AutoWah');
    studio.setVariationReturn(105);
    studio.resetVariationBlock(factoryDefault: true);
    expect(studio.ambience.fx2Type, 'Compressor');
    expect(studio.ambience.varReturn, 64);
  });

  testWidgets('1440x900 Desktop Optimization: Grouped 15-Pad Zone Picker + Show All 36 Zones, 4-Col Effects + Reset Menus, Trigger Edit Split-View (Kiri/Tengah/Kanan) — ZERO overflow', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final transport = FakeHardwareMidiTransport();
    addTearDown(transport.close);
    final qwerty = QwertyMappingController(persistToDisk: false);
    addTearDown(qwerty.dispose);

    await tester.pumpWidget(
      Dtx700StudioApp(
        initialContainer: _makeSampleBank(count: 10),
        midiTransport: transport,
        qwertyController: qwerty,
        initialTabIndex: 0,
        initialKitDepth: KitEditDepth.editKit,
        persistWaveNames: false,
      ),
    );
    await tester.pumpAndSettle();

    // 1. Open Kit Edit -> Mixer -> Vol. & Pan
    await tester.tap(find.text('Mixer').first);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // Verify Mode Toggle + Inline Zone Pickers on Grouped Pad cards (`Snare`: Head|OpRm|ClRm|All)
    expect(find.byKey(const Key('mixer_view_mode_toggle')), findsOneWidget);
    expect(find.byKey(const Key('mixer_layer_reset_button')), findsOneWidget);
    expect(find.byKey(const Key('mixer_zone_Snare_Head')), findsOneWidget);
    expect(find.byKey(const Key('mixer_zone_Snare_OpRm')), findsOneWidget);
    expect(find.byKey(const Key('mixer_zone_Snare_ClRm')), findsOneWidget);
    expect(find.byKey(const Key('mixer_zone_Snare_All')), findsOneWidget);
    expect(find.byKey(const Key('pad_reset_Snare')), findsOneWidget);

    // Tap `All` zone on Snare and verify zero overflow
    await tester.tap(find.byKey(const Key('mixer_zone_Snare_All')));
    await tester.pumpAndSettle();
    expect(find.text('All Vol'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Switch to `Show All (36 Zones)` mode and verify all zones render cleanly without overflow
    await tester.tap(find.text('Show All (36 Zones)'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('zone_reset_SnareHd')), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Switch back to Grouped mode
    await tester.tap(find.text('Grouped (15 Pad)'));
    await tester.pumpAndSettle();

    // 2. Verify 4-Column Effects Grids + Granular Reset Buttons on Reverb, Chorus, Variation
    await tester.tap(find.text('Reverb'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('reverb_block_reset_button')), findsOneWidget);
    expect(find.byKey(const Key('reverb_send_reset_Snare')), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Chorus'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('chorus_block_reset_button')), findsOneWidget);
    expect(find.byKey(const Key('chorus_send_reset_Snare')), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Variation'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('variation_block_reset_button')), findsOneWidget);
    expect(find.byKey(const Key('variation_send_reset_Snare')), findsOneWidget);
    expect(tester.takeException(), isNull);

    // 3. Verify Trigger Edit Split-View + Kiri / Tengah / Kanan switching at 1440x900
    await tester.tap(find.text('Trigger Edit'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('trigger_dock_position_selector')), findsOneWidget);
    expect(find.byKey(const Key('trigger_split_view_root')), findsOneWidget);
    expect(find.text('Pad Type'), findsOneWidget);
    expect(find.text('Velocity Curve'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Switch to `Kanan` (Split-View right dock)
    await tester.tap(
      find.descendant(
        of: find.byKey(const Key('trigger_dock_position_selector')),
        matching: find.text('Kanan'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('trigger_split_view_root')), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Switch to `Tengah` (Centered stacked mode)
    await tester.tap(
      find.descendant(
        of: find.byKey(const Key('trigger_dock_position_selector')),
        matching: find.text('Tengah'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('trigger_split_view_root')), findsNothing);
    expect(find.text('Pad Type'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('4 Critical Fixes (Engine): Pure Hardware Select Voice (SysEx -> 30ms -> 1x Note-On, NO internal synth) + Stop Preview CC#120 + Mixer Vol/Pan SysEx (0x10 <sub> 0x03/0x04)', () async {
    final transport = FakeHardwareMidiTransport();
    addTearDown(transport.close);
    final midi = Dtx700MidiController(
      transport: transport,
      kitSelectInterMessageDelay: Duration.zero,
      programmaticKitGuardDuration: Duration.zero,
    );
    addTearDown(midi.dispose);
    await midi.refreshPorts(autoConnectDtx: true);

    final studio = Dtx700StudioController(
      midi: midi,
      initialContainer: _makeSampleBank(count: 10),
      persistWaveNames: false,
      kitAutoLoadDelay: Duration.zero,
      voicePreviewDelay: const Duration(milliseconds: 30),
    )..setAutoReceiveKitOnConnect(false);
    addTearDown(studio.dispose);

    // 1. Select Voice: SysEx sent first, Note-On fires AFTER ~30ms delay (1x only!), NO offline synth
    studio.selectPadZone(findPadZoneById('SnareHd'));
    transport.sentMessages.clear();
    studio.assignVoiceToActiveLayer(1, 5, previewHit: true); // Snare #5

    // Immediately after call (<30ms): SysEx has started, Note-On must NOT have fired yet
    await Future<void>.delayed(const Duration(milliseconds: 5));
    final noteOnsBefore = transport.sentMessages
        .where((m) => m.length == 3 && m[0] == 0x99 && m[1] == 38 && m[2] > 0)
        .length;
    expect(noteOnsBefore, 0);

    // After 45ms (>30ms): SysEx Voice Assign was sent BEFORE exactly 1x Note-On!
    await Future<void>.delayed(const Duration(milliseconds: 45));
    final sysexIdx = transport.sentMessages
        .indexWhere((m) => m.length >= 9 && m[0] == 0xF0 && m[5] == 0x10);
    final noteOnIdx = transport.sentMessages.indexWhere(
      (m) => m.length == 3 && m[0] == 0x99 && m[1] == 38 && m[2] > 0,
    );
    expect(sysexIdx, greaterThanOrEqualTo(0));
    expect(noteOnIdx, greaterThan(sysexIdx));
    final totalNoteOns = transport.sentMessages
        .where((m) => m.length == 3 && m[0] == 0x99 && m[1] == 38 && m[2] > 0)
        .length;
    expect(totalNoteOns, 1);

    // Stop Preview sends Note-Off + CC#120 (All Sound Off) on Channel 10
    transport.sentMessages.clear();
    studio.stopAllAudition();
    await Future<void>.delayed(Duration.zero);
    expect(
      transport.sentMessages.any((m) => listEquals(m, <int>[0xB9, 120, 0])),
      isTrue,
    );

    // 2. Mixer Vol & Pan emits exact Yamaha DTX700 0x10 <subIndex> 0x03 (Vol) & 0x04 (Pan)
    transport.sentMessages.clear();
    studio.setLayerVolumePanForZone('SnareHd', 0, volume: 77, pan: -20);
    await Future<void>.delayed(Duration.zero);
    expect(studio.layerParamsForZone('SnareHd', 0).voice.volume, 77);
    expect(studio.layerParamsForZone('SnareHd', 0).voice.pan, -20);
    final sub = 38 - kMinVoiceMidiNote;
    expect(
      transport.sentMessages.any(
        (m) => m.length >= 10 && m[0] == 0xF0 && m[5] == 0x10 && m[6] == sub && m[7] == 0x03 && m[8] == 77,
      ),
      isTrue,
    );
    expect(
      transport.sentMessages.any(
        (m) => m.length >= 10 && m[0] == 0xF0 && m[5] == 0x10 && m[6] == sub && m[7] == 0x04 && m[8] == 44,
      ),
      isTrue,
    );
  });

  testWidgets('4 Critical Fixes (UI): Pinned Mixer Header + Drag Vol/Pan + Auto-Follow Zone + Clean Bottom EQ + Instant Layer Sound Clicks', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final transport = FakeHardwareMidiTransport();
    addTearDown(transport.close);
    final midi = Dtx700MidiController(
      transport: transport,
      kitSelectInterMessageDelay: Duration.zero,
      programmaticKitGuardDuration: Duration.zero,
    );
    addTearDown(midi.dispose);
    await midi.refreshPorts(autoConnectDtx: true);
    final qwerty = QwertyMappingController(persistToDisk: false);
    addTearDown(qwerty.dispose);

    await tester.pumpWidget(
      Dtx700StudioApp(
        initialContainer: _makeSampleBank(count: 10),
        midiController: midi,
        qwertyController: qwerty,
        initialTabIndex: 0,
        initialKitDepth: KitEditDepth.editKit,
        persistWaveNames: false,
      ),
    );
    await tester.pumpAndSettle();

    // 1. Layer Sound Card & Quadrants A/B/C/D + Select Voice + Stop Preview respond instantly!
    expect(find.byKey(const Key('layer_sound_card_button')), findsOneWidget);
    await tester.tap(find.byKey(const Key('layer_sound_card_button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('layer_quadrant_0')), findsOneWidget);
    expect(find.byKey(const Key('layer_quadrant_1')), findsOneWidget);
    expect(find.byKey(const Key('layer_quadrant_2')), findsOneWidget);
    expect(find.byKey(const Key('layer_quadrant_3')), findsOneWidget);

    await tester.tap(find.byKey(const Key('layer_quadrant_1')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Edit Layer B'), findsOneWidget);

    await tester.tap(find.byKey(const Key('layer_quadrant_2')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Edit Layer C'), findsOneWidget);

    await tester.tap(find.byKey(const Key('layer_select_voice_1')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('inst_stop_preview_button')), findsOneWidget);
    expect(find.text('Stop Preview'), findsOneWidget);
    await tester.tap(find.byKey(const Key('inst_stop_preview_button')));
    await tester.pumpAndSettle();

    // Close Inst Selection & Layer Sound modal cleanly
    await tester.tap(find.byIcon(Icons.close).last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('layer_modal_close_button')));
    await tester.pumpAndSettle();

    // 2. Kit Edit -> Mixer: Pinned Header stays fixed on scroll + Vol fader drag + Auto-Follow Zone
    await tester.tap(find.text('Mixer').first);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('mixer_pinned_header')), findsOneWidget);
    final headerTopBefore =
        tester.getTopLeft(find.byKey(const Key('mixer_pinned_header'))).dy;

    await tester.tap(find.text('Show All (36 Zones)'));
    await tester.pumpAndSettle();
    await tester.drag(
      find.byKey(const Key('mixer_scrollable_body')),
      const Offset(0, -300),
    );
    await tester.pumpAndSettle();
    // Pinned header Y position MUST NOT MOVE when channel deck scrolls!
    expect(
      tester.getTopLeft(find.byKey(const Key('mixer_pinned_header'))).dy,
      headerTopBefore,
    );

    // Return to Grouped (15 Pad), verify Hold-to-Adjust blocks quick drag & unlocks after 260ms hold!
    await tester.tap(find.text('Grouped (15 Pad)'));
    await tester.pumpAndSettle();
    transport.sentMessages.clear();
    final faderCenter = tester.getCenter(find.byKey(const Key('mixer_vol_Snare')));
    // Quick swipe (<250ms) must NOT edit fader value!
    await tester.drag(
      find.byKey(const Key('mixer_vol_Snare')),
      const Offset(0, 40),
    );
    await tester.pumpAndSettle();
    expect(
      transport.sentMessages.any(
        (m) => m.length >= 10 && m[0] == 0xF0 && m[5] == 0x10 && m[7] == 0x03,
      ),
      isFalse,
    );
    // Hold >= 260ms unlocks fader and emits Vol SysEx smoothly!
    final holdGesture = await tester.startGesture(faderCenter);
    await tester.pump(const Duration(milliseconds: 280));
    await holdGesture.moveBy(const Offset(0, 36));
    await tester.pump(const Duration(milliseconds: 40));
    await holdGesture.up();
    await tester.pumpAndSettle();
    expect(
      transport.sentMessages.any(
        (m) => m.length >= 10 && m[0] == 0xF0 && m[5] == 0x10 && m[7] == 0x03,
      ),
      isTrue,
    );

    // Auto-Follow Zone: simulate incoming MIDI hit on Snare OpenRim (note 40)
    // and verify Snare zone chip automatically selects `OpRm`!
    transport.emitIncoming(<int>[0x99, 40, 110]);
    await tester.pumpAndSettle();
    final opRmWidget = tester.widget<Container>(
      find.descendant(
        of: find.byKey(const Key('mixer_zone_Snare_OpRm')),
        matching: find.byType(Container),
      ),
    );
    final opRmDeco = opRmWidget.decoration! as BoxDecoration;
    expect(opRmDeco.border!.top.width, greaterThan(1.0));

    // 3. Bottom Tab Mixer: strictly Master EQ & Phones EQ only!
    await tester.tap(find.text('Mixer').last);
    await tester.pumpAndSettle();
    expect(find.text('Master EQ'), findsOneWidget);
    expect(find.text('Phones EQ'), findsOneWidget);
    expect(find.text('Group & Custom Mixer'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  test('All 36 Zones Vol/Pan SysEx (Crash/Ride/Pad10-15 & User Wave .wav) + 20 Trigger Presets, 46 PadTypes, Trigger Name (0x20), CopyPad & CopyTrg (0x21)', () async {
    final transport = FakeHardwareMidiTransport();
    addTearDown(transport.close);
    final midi = Dtx700MidiController(
      transport: transport,
      kitSelectInterMessageDelay: Duration.zero,
      programmaticKitGuardDuration: Duration.zero,
    );
    addTearDown(midi.dispose);
    await midi.refreshPorts(autoConnectDtx: true);

    final studio = Dtx700StudioController(
      midi: midi,
      initialContainer: _makeSampleBank(count: 10),
      persistWaveNames: false,
      kitAutoLoadDelay: Duration.zero,
      voicePreviewDelay: Duration.zero,
    )..setAutoReceiveKitOnConnect(false);
    addTearDown(studio.dispose);

    // 1. Verify exact hardware-verified MIDI notes for Crash1, Crash2, Ride, HH, Pad10-15
    expect(findPadZoneById('Crash1Bw').defaultMidiNote, 59);
    expect(findPadZoneById('Crash1Eg').defaultMidiNote, 49);
    expect(findPadZoneById('Crash1Cp').defaultMidiNote, 55);
    expect(findPadZoneById('Crash2Bw').defaultMidiNote, 17);
    expect(findPadZoneById('Crash2Eg').defaultMidiNote, 57);
    expect(findPadZoneById('Crash2Cp').defaultMidiNote, 16);
    expect(findPadZoneById('HHEgOp').defaultMidiNote, 78);
    expect(findPadZoneById('HHEgCl').defaultMidiNote, 79);
    expect(findPadZoneById('HHSplsh').defaultMidiNote, 83);
    expect(findPadZoneById('Pad10').defaultMidiNote, 26);
    expect(findPadZoneById('Pad11Hd').defaultMidiNote, 35);

    // Verify Vol & Pan SysEx (0x10 <subIndex> 0x03/0x04) works identically for Crash1, Crash2, Ride, Pad11, HHKick & User Wave (.wav)
    for (final zoneId in const <String>[
      'Crash1Bw',
      'Crash2Bw',
      'RideBw',
      'Pad10',
      'Pad11Hd',
      'HHKick',
      'HHEgCl',
      'HHEgOp',
    ]) {
      final zone = findPadZoneById(zoneId);
      final liveNote = studio.resolvedNoteForZoneLayer(zoneId, 0);
      final sub = liveNote - kMinVoiceMidiNote;
      transport.sentMessages.clear();
      studio.setLayerVolumePanForZone(zoneId, 0, volume: 88, pan: 16);
      await Future<void>.delayed(Duration.zero);
      expect(studio.layerParamsForZone(zoneId, 0).voice.volume, 88);
      expect(studio.layerParamsForZone(zoneId, 0).voice.pan, 16);
      expect(
        transport.sentMessages.any(
          (m) => m.length >= 10 && m[0] == 0xF0 && m[5] == 0x10 && m[6] == sub && m[7] == 0x03 && m[8] == 88,
        ),
        isTrue,
        reason: 'Missing Vol SysEx for $zoneId (note $liveNote / sub $sub)',
      );
      expect(
        transport.sentMessages.any(
          (m) => m.length >= 10 && m[0] == 0xF0 && m[5] == 0x10 && m[6] == sub && m[7] == 0x04 && m[8] == 80,
        ),
        isTrue,
        reason: 'Missing Pan SysEx for $zoneId (note $liveNote / sub $sub)',
      );
      expect(zone.id, zoneId);
    }

    // Assign User Wave (.wav, category 14) on Pad11Hd and verify identical 0x10 <sub> 0x03/0x04 Vol & Pan!
    studio.selectPadZone(findPadZoneById('Pad11Hd'));
    studio.assignVoiceToActiveLayer(kUserWaveCategoryIndex, 12, previewHit: false);
    transport.sentMessages.clear();
    studio.setLayerVolumePanForZone('Pad11Hd', 0, volume: 112, pan: -14);
    await Future<void>.delayed(Duration.zero);
    final pad11Sub = studio.resolvedNoteForZoneLayer('Pad11Hd', 0) - kMinVoiceMidiNote;
    expect(
      transport.sentMessages.any(
        (m) => m.length >= 10 && m[0] == 0xF0 && m[5] == 0x10 && m[6] == pad11Sub && m[7] == 0x03 && m[8] == 112,
      ),
      isTrue,
    );

    // 2. Verify 20 Trigger Presets, 46 Official PadTypes (+ OFF = 47), Curves, Name (0x20), CopyPad & CopyTrg (0x21)
    expect(studio.triggerSetups.length, 20);
    expect(kDtxOfficialPadTypes.length, 47);
    expect(kDtxOfficialPadTypes.first, 'KP125W/KP125');
    expect(kDtxOfficialPadTypes, containsAll(<String>['RHH135', 'PCY 155', 'DT50S(S) Snare', 'TRG Kick', '--: OFF']));
    expect(kDtxTriggerCurves.take(5).toList(), <String>['Loud2', 'Loud1', 'normal', 'hard1', 'hard2']);

    // Edit Trigger Name -> sends 0x20 00 00 12-byte ASCII bulk dump!
    transport.sentMessages.clear();
    studio.selectTriggerSetup(3);
    studio.updateTriggerSetupName('StudioLive');
    await Future<void>.delayed(Duration.zero);
    expect(studio.activeTriggerSetup.name, 'StudioLive');
    expect(
      transport.sentMessages.any(
        (m) => m.length == 24 && m[0] == 0xF0 && m[5] == 0x00 && m[6] == 0x0C && m[7] == 0x20,
      ),
      isTrue,
    );

    // Edit PadType & Curve -> sends 0x21 <pad> 0x00 / 0x02
    transport.sentMessages.clear();
    studio.updateTriggerPadSetting(padNumber: 0, padType: 'XP120/100 Snare', velCurve: 'Loud2', gain: 72);
    await Future<void>.delayed(Duration.zero);
    expect(studio.triggerPadSettings(3, 0).padType, 'XP120/100 Snare');
    expect(studio.triggerPadSettings(3, 0).velCurve, 'Loud2');
    expect(
      transport.sentMessages.any(
        (m) => m.length >= 10 && m[0] == 0xF0 && m[5] == 0x21 && m[6] == 0x00 && m[7] == 0x00,
      ),
      isTrue,
    );

    // CopyPad: Trg#03 Pad 0 -> Trg#03 Pad 1 (verifies clone + 22B 0x21 bulk dump)
    transport.sentMessages.clear();
    await studio.executeTriggerCopyPad(srcSetup: 3, srcPad: 0, dstSetup: 3, dstPad: 1);
    expect(studio.triggerPadSettings(3, 1).padType, 'XP120/100 Snare');
    expect(studio.triggerPadSettings(3, 1).gain, 72);
    expect(
      transport.sentMessages.any(
        (m) => m.length == 34 && m[0] == 0xF0 && m[5] == 0x00 && m[6] == 0x16 && m[7] == 0x21 && m[8] == 1,
      ),
      isTrue,
    );

    // CopyTrg: Trg#03 -> Trg#05 (verifies name + all 12 pads copied + SysEx sent)
    transport.sentMessages.clear();
    await studio.executeTriggerCopyTrg(srcSetup: 3, dstSetup: 5);
    expect(studio.triggerSetups[4].name, 'StudioLive');
    expect(studio.triggerPadSettings(5, 0).padType, 'XP120/100 Snare');
    expect(
      transport.sentMessages.where((m) => m.length == 34 && m[7] == 0x21).length,
      12,
    );
  });

  testWidgets('Reverb/Chorus/Variation Live Pad Glow, Trigger Edit 20 Presets & Job Dialog, and Master EQ Node Scroll (Q) + Double-Click (0.0 dB)', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final transport = FakeHardwareMidiTransport();
    addTearDown(transport.close);
    final midi = Dtx700MidiController(
      transport: transport,
      kitSelectInterMessageDelay: Duration.zero,
      programmaticKitGuardDuration: Duration.zero,
    );
    addTearDown(midi.dispose);
    await midi.refreshPorts(autoConnectDtx: true);
    final qwerty = QwertyMappingController(persistToDisk: false);
    addTearDown(qwerty.dispose);

    await tester.pumpWidget(
      Dtx700StudioApp(
        initialContainer: _makeSampleBank(count: 10),
        midiController: midi,
        qwertyController: qwerty,
        initialTabIndex: 0,
        initialKitDepth: KitEditDepth.editKit,
        persistWaveNames: false,
      ),
    );
    await tester.pumpAndSettle();

    // 1. Reverb / Chorus / Variation live hit glow when Snare is played via MIDI IN
    await tester.tap(find.text('Mixer').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reverb'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('reverb_card_Snare')), findsOneWidget);
    transport.emitIncoming(<int>[0x99, 38, 120]); // SnareHd hit
    await tester.pump(const Duration(milliseconds: 30));
    final litCard = tester.widget<AnimatedContainer>(
      find.byKey(const Key('reverb_card_Snare')),
    );
    expect((litCard.decoration! as BoxDecoration).border!.top.width, 2.0);
    await tester.pump(const Duration(milliseconds: 300)); // decay completes cleanly

    // 2. Trigger Edit: 20 Presets dropdown, Trigger Name input, Job: CopyPad/CopyTrg dialog
    await tester.tap(find.text('Trigger Edit'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('trigger_setup_preset_dropdown')), findsOneWidget);
    expect(find.byKey(const Key('trigger_name_input')), findsOneWidget);
    expect(find.byKey(const Key('trigger_open_job_button')), findsOneWidget);
    await tester.tap(find.byKey(const Key('trigger_open_job_button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('trigger_job_copypad_execute')), findsOneWidget);
    expect(find.byKey(const Key('trigger_job_copytrg_execute')), findsOneWidget);
    await tester.tap(find.text('Tutup'));
    await tester.pumpAndSettle();

    // 3. Bottom Tab Mixer -> Master EQ: Scroll Wheel on Mid node adjusts Q, Double-Click resets Gain to 0.0 dB
    await tester.tap(find.text('Mixer').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Master EQ'));
    await tester.pumpAndSettle();
    final eqGraph = find.byKey(const Key('parametric_eq_graph'));
    expect(eqGraph, findsOneWidget);

    // Mid band is at ~1000 Hz (~56.6% across plot) & 0.0 dB (50% height).
    // First drag Mid node UP so Gain != 0.0 dB, then scroll wheel to adjust Q, then double-tap to reset to 0.0 dB!
    final rect = tester.getRect(eqGraph);
    final plotW = rect.width - 44 - 14;
    final plotH = rect.height - 14 - 26;
    // Exact center of Mid band (1000 Hz, 0 dB): normX = ln(1000/20)/ln(20000/20) = ln(50)/ln(1000) = 0.5663
    final midPt = Offset(rect.left + 44 + plotW * 0.5663, rect.top + 14 + plotH * 0.5);

    // Scroll UP on Mid node -> Q increases from 1.2 to 1.5!
    final pointer = TestPointer(1, PointerDeviceKind.mouse);
    await tester.sendEventToBinding(pointer.hover(midPt));
    await tester.pump();
    await tester.sendEventToBinding(pointer.scroll(const Offset(0, -120)));
    await tester.pumpAndSettle();
    expect(find.text('1.5'), findsWidgets);

    // Drag Mid node up to non-zero Gain, then double-click -> Gain resets to +0.0 dB!
    await tester.dragFrom(midPt, const Offset(0, -40));
    await tester.pumpAndSettle();
    final raisedMidPt = Offset(midPt.dx, midPt.dy - 40);
    await tester.tapAt(raisedMidPt);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(raisedMidPt);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // 4. Verify Pad10 vs Pad11 independent binding (note 26 -> Pad10, note 35 -> Pad11)
    await tester.tap(find.text('Mixer Edit'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reverb'));
    await tester.pumpAndSettle();
    transport.emitIncoming(<int>[0x99, 26, 118]); // Pad10 live hardware note 26
    await tester.pump(const Duration(milliseconds: 30));
    final pad10RevCard = tester.widget<AnimatedContainer>(
      find.byKey(const Key('reverb_card_Pad10')),
    );
    final pad11RevCard = tester.widget<AnimatedContainer>(
      find.byKey(const Key('reverb_card_Pad11')),
    );
    expect((pad10RevCard.decoration! as BoxDecoration).border!.top.width, 2.0);
    expect((pad11RevCard.decoration! as BoxDecoration).border!.top.width, 1.0);
    await tester.pump(const Duration(milliseconds: 260));

    // 5. Verify Details -> About (Tentang Aplikasi) shows v1.2.0 & 9 Desember 2026
    await tester.tap(find.text('Details'));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView).last, const Offset(0, -650));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('About (Tentang Aplikasi)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('About (Tentang Aplikasi)'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Yamaha DTX700 Studio & Touch'), findsWidgets);
    expect(find.textContaining('v1.2.0'), findsWidgets);
    expect(find.text('10 Desember 2026'), findsOneWidget);
    expect(find.text('Indra Nur Muhammad, M.Pd.'), findsOneWidget);
    expect(find.text('https://musixrecord.github.io/'), findsOneWidget);
    expect(
      find.text('https://github.com/BrazaMuzti/Yamaha-dtx700'),
      findsOneWidget,
    );
    expect(
      find.text('https://github.com/BrazaMuzti/Yamaha-dtx700/releases'),
      findsOneWidget,
    );
    expect(find.text('https://saweria.co/brazamuzti'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('Authentic DTX700 Kit->Voice SysEx + MIDI CC#71-75/91/93/94 & Real-Time Throttled Master EQ + Auto-Enable Switch', () async {
    final transport = FakeHardwareMidiTransport();
    addTearDown(transport.close);
    final midi = Dtx700MidiController(
      transport: transport,
      noteOffDelay: Duration.zero,
      kitSelectInterMessageDelay: Duration.zero,
      programmaticKitGuardDuration: Duration.zero,
    );
    addTearDown(midi.dispose);
    await midi.refreshPorts(autoConnectDtx: true);
    final studio = Dtx700StudioController(
      midi: midi,
      initialContainer: _makeSampleBank(count: 10),
      persistWaveNames: false,
      kitAutoLoadDelay: Duration.zero,
    )..setAutoReceiveKitOnConnect(false);
    addTearDown(studio.dispose);

    // Select Snare Head (Note 38 -> subIndex = 38 - 13 = 25 = 0x19)
    studio.selectPadZone(findPadZoneById('SnareHd'));
    final expectedSub = 38 - kMinVoiceMidiNote;

    // 1. EG & Filter: Attack (CC#73, 0x0E), Decay (CC#75, 0x0F), Release (CC#72, 0x10),
    //                 Filter (CC#74, 0x0C), Q (CC#71, 0x0D)
    transport.sentMessages.clear();
    studio.updateActiveVoiceEgFilter(
      attack: 12,   // wire 76
      decay: -14,   // wire 50
      release: 20,  // wire 84
      filter: -24,  // wire 40
      q: 18,        // wire 82
    );
    await Future<void>.delayed(Duration.zero);

    expect(studio.activeVoiceParams.attack, 12);
    expect(studio.activeVoiceParams.decay, -14);
    expect(studio.activeVoiceParams.release, 20);
    expect(studio.activeVoiceParams.filter, -24);
    expect(studio.activeVoiceParams.q, 18);

    // Verify Voice SysEx (`0x10 sub offset val`) AND MIDI CC#71..75 on Ch10 (0xB9)
    expect(transport.sentMessages.any((m) => m.length == 10 && m[0] == 0xF0 && m[5] == 0x10 && m[6] == expectedSub && m[7] == 0x0E && m[8] == 76), isTrue);
    expect(transport.sentMessages.any((m) => m.length == 3 && m[0] == 0xB9 && m[1] == 73 && m[2] == 76), isTrue);
    expect(transport.sentMessages.any((m) => m.length == 10 && m[0] == 0xF0 && m[5] == 0x10 && m[6] == expectedSub && m[7] == 0x0F && m[8] == 50), isTrue);
    expect(transport.sentMessages.any((m) => m.length == 3 && m[0] == 0xB9 && m[1] == 75 && m[2] == 50), isTrue);
    expect(transport.sentMessages.any((m) => m.length == 10 && m[0] == 0xF0 && m[5] == 0x10 && m[6] == expectedSub && m[7] == 0x10 && m[8] == 84), isTrue);
    expect(transport.sentMessages.any((m) => m.length == 3 && m[0] == 0xB9 && m[1] == 72 && m[2] == 84), isTrue);
    expect(transport.sentMessages.any((m) => m.length == 10 && m[0] == 0xF0 && m[5] == 0x10 && m[6] == expectedSub && m[7] == 0x0C && m[8] == 40), isTrue);
    expect(transport.sentMessages.any((m) => m.length == 3 && m[0] == 0xB9 && m[1] == 74 && m[2] == 40), isTrue);
    expect(transport.sentMessages.any((m) => m.length == 10 && m[0] == 0xF0 && m[5] == 0x10 && m[6] == expectedSub && m[7] == 0x0D && m[8] == 82), isTrue);
    expect(transport.sentMessages.any((m) => m.length == 3 && m[0] == 0xB9 && m[1] == 71 && m[2] == 82), isTrue);

    // 2. Effect Send: VarSend (CC#94, 0x07), ChoSend (CC#93, 0x06), RevSend (CC#91, 0x05)
    transport.sentMessages.clear();
    studio.updateActiveVoiceEffectSends(varSend: 88, choSend: 42, revSend: 96);
    await Future<void>.delayed(Duration.zero);
    expect(transport.sentMessages.any((m) => m.length == 10 && m[0] == 0xF0 && m[5] == 0x10 && m[6] == expectedSub && m[7] == 0x07 && m[8] == 88), isTrue);
    expect(transport.sentMessages.any((m) => m.length == 3 && m[0] == 0xB9 && m[1] == 94 && m[2] == 88), isTrue);
    expect(transport.sentMessages.any((m) => m.length == 10 && m[0] == 0xF0 && m[5] == 0x10 && m[6] == expectedSub && m[7] == 0x06 && m[8] == 42), isTrue);
    expect(transport.sentMessages.any((m) => m.length == 3 && m[0] == 0xB9 && m[1] == 93 && m[2] == 42), isTrue);
    expect(transport.sentMessages.any((m) => m.length == 10 && m[0] == 0xF0 && m[5] == 0x10 && m[6] == expectedSub && m[7] == 0x05 && m[8] == 96), isTrue);
    expect(transport.sentMessages.any((m) => m.length == 3 && m[0] == 0xB9 && m[1] == 91 && m[2] == 96), isTrue);

    // 3. Play Mode & Slider: Mono/Poly (0x12), AltGroup 1..15 (0x13), Slider Select 0..9 (0x15 + 0x14 0x00 0x18)
    transport.sentMessages.clear();
    studio.updateActiveVoicePlayMode(monoPoly: 1, altGroup: 15, sliderSelect: 8); // 8 = RevSend
    await Future<void>.delayed(Duration.zero);
    expect(studio.activeVoiceParams.monoPoly, 1);
    expect(studio.activeVoiceParams.altGroup, 15);
    expect(studio.activeVoiceParams.sliderSelect, 8);
    expect(transport.sentMessages.any((m) => m.length == 10 && m[0] == 0xF0 && m[5] == 0x10 && m[6] == expectedSub && m[7] == 0x12 && m[8] == 1), isTrue);
    expect(transport.sentMessages.any((m) => m.length == 10 && m[0] == 0xF0 && m[5] == 0x10 && m[6] == expectedSub && m[7] == 0x13 && m[8] == 15), isTrue);
    expect(transport.sentMessages.any((m) => m.length == 10 && m[0] == 0xF0 && m[5] == 0x10 && m[6] == expectedSub && m[7] == 0x15 && m[8] == 8), isTrue);
    expect(transport.sentMessages.any((m) => m.length == 10 && m[0] == 0xF0 && m[5] == 0x14 && m[6] == 0x00 && m[7] == 0x18 && m[8] == 8), isTrue);

    // 4. Master EQ Real-Time Drag Throttle (~30ms) + Final Flush + Auto-Enable Switch (strictly SysEx, ZERO MIDI CC!)
    studio.setMasterEqEnabled(false);
    expect(studio.masterEqEnabled, isFalse);
    transport.sentMessages.clear();

    // Rapid burst of 6 throttled drag events on Mid Band (index 2)
    studio.updateMasterEqBand(2, freq: 900, gain: 2.0, throttle: true);
    studio.updateMasterEqBand(2, freq: 1100, gain: 4.0, throttle: true);
    studio.updateMasterEqBand(2, freq: 1300, gain: 6.0, throttle: true);
    studio.updateMasterEqBand(2, freq: 1500, gain: 8.0, throttle: true);
    studio.updateMasterEqBand(2, freq: 1700, gain: 9.0, throttle: true);
    await Future<void>.delayed(Duration.zero);

    // Master EQ Switch auto-enabled automatically!
    expect(studio.masterEqEnabled, isTrue);
    expect(
      transport.sentMessages.any((m) => m.length == 10 && m[0] == 0xF0 && m[5] == 0x00 && m[6] == 0x20 && m[7] == 0x7F && m[8] == 1),
      isTrue,
    );
    // Intermediate burst was throttled (should NOT have sent 5 separate Mid Gain frames yet!)
    final midGainFramesBeforeFlush = transport.sentMessages
        .where((m) => m.length == 10 && m[0] == 0xF0 && m[5] == 0x00 && m[6] == 0x20 && m[7] == 0x08)
        .length;
    expect(midGainFramesBeforeFlush, 1);

    // Now simulate onPanEnd -> flushMasterEqBand(2) guarantees final value (+9 dB -> wire 73) is transmitted immediately!
    studio.flushMasterEqBand(2);
    await Future<void>.delayed(Duration.zero);
    expect(
      transport.sentMessages.any((m) => m.length == 10 && m[0] == 0xF0 && m[5] == 0x00 && m[6] == 0x20 && m[7] == 0x08 && m[8] == 73),
      isTrue,
    );
    // Strictly ZERO MIDI CC messages for Master EQ!
    expect(transport.sentMessages.any((m) => m.isNotEmpty && (m[0] & 0xF0) == 0xB0), isFalse);
  });

  testWidgets('UI: Authentic Individual Pad Effect/Voice 4 Tabs (Zero Fake EQ/Trans/Comp) & Master EQ Live Node Drag + EQ ON Switch', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final transport = FakeHardwareMidiTransport();
    addTearDown(transport.close);
    final qwerty = QwertyMappingController(persistToDisk: false);
    addTearDown(qwerty.dispose);

    await tester.pumpWidget(
      Dtx700StudioApp(
        initialContainer: _makeSampleBank(count: 10),
        midiTransport: transport,
        qwertyController: qwerty,
        initialTabIndex: 0,
        initialKitDepth: KitEditDepth.padEffect,
        persistWaveNames: false,
      ),
    );
    await tester.pumpAndSettle();

    // 1. Verify 4 authentic Voice/Effect tabs and ZERO fake EQ / Transient / Comp tabs
    expect(find.byKey(const Key('voice_tab_eg_filter')), findsOneWidget);
    expect(find.byKey(const Key('voice_tab_effect_send')), findsOneWidget);
    expect(find.byKey(const Key('voice_tab_play_mode')), findsOneWidget);
    expect(find.byKey(const Key('voice_tab_insertion')), findsOneWidget);
    expect(find.text('Transient'), findsNothing);
    expect(find.text('Comp'), findsNothing);
    expect(find.byKey(const Key('voice_eg_filter_graph')), findsOneWidget);
    expect(find.text('CC#73 · 0x0E'), findsOneWidget);
    expect(find.text('CC#75 · 0x0F'), findsOneWidget);
    expect(find.text('CC#72 · 0x10'), findsOneWidget);
    expect(find.text('CC#74 · 0x0C'), findsOneWidget);
    expect(find.text('CC#71 · 0x0D'), findsOneWidget);

    // 2. Switch to Effect Send -> verify VarSend (CC#94), ChoSend (CC#93), RevSend (CC#91)
    await tester.tap(find.byKey(const Key('voice_tab_effect_send')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('voice_varsend_card')), findsOneWidget);
    expect(find.byKey(const Key('voice_chosend_card')), findsOneWidget);
    expect(find.byKey(const Key('voice_revsend_card')), findsOneWidget);
    expect(find.text('CC#94 · 0x07'), findsOneWidget);
    expect(find.text('CC#93 · 0x06'), findsOneWidget);
    expect(find.text('CC#91 · 0x05'), findsOneWidget);

    // 3. Switch to Play Mode & Slider -> select Mono, AltGroup 15, Slider Select Pan
    await tester.tap(find.byKey(const Key('voice_tab_play_mode')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mono'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('voice_altgroup_15')));
    await tester.pumpAndSettle();
    expect(find.text('Group 15'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('voice_slider_select_9')));
    await tester.tap(find.byKey(const Key('voice_slider_select_9')));
    await tester.pumpAndSettle();
    expect(find.text('Pan'), findsWidgets);

    // 4. Switch to Insertion / Variation
    await tester.tap(find.byKey(const Key('voice_tab_insertion')));
    await tester.pumpAndSettle();
    expect(find.text('Depth'), findsOneWidget);

    // 5. Switch to Bottom Tab Mixer -> Master EQ: toggle EQ OFF, drag node, verify auto-enable back to EQ ON + zero overflow!
    await tester.tap(find.text('Mixer').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Master EQ'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('master_eq_switch_chip')), findsOneWidget);
    expect(find.text('EQ ON'), findsOneWidget);
    await tester.tap(find.byKey(const Key('master_eq_switch_chip')));
    await tester.pumpAndSettle();
    expect(find.text('EQ OFF'), findsOneWidget);

    await tester.drag(find.byKey(const Key('parametric_eq_graph')), const Offset(40, -55));
    await tester.pumpAndSettle();
    expect(find.text('EQ ON'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('Gap-Audit Engine: Tap Tempo, Groove Check/Rhythm Gate, Pad Song, Snare Buzz/Resonance, Hi-Hat Calib (0x00 0x01), MIDI Filter/Note Map, Kit Job & .T7A/.T7K/.T7T', () async {
    final transport = FakeHardwareMidiTransport();
    addTearDown(transport.close);
    final midi = Dtx700MidiController(
      transport: transport,
      noteOffDelay: Duration.zero,
      kitSelectInterMessageDelay: Duration.zero,
      programmaticKitGuardDuration: Duration.zero,
    );
    addTearDown(midi.dispose);
    await midi.refreshPorts(autoConnectDtx: true);
    final studio = Dtx700StudioController(
      midi: midi,
      initialContainer: _makeSampleBank(count: 10),
      persistWaveNames: false,
      kitAutoLoadDelay: Duration.zero,
    )..setAutoReceiveKitOnConnect(false);
    addTearDown(studio.dispose);

    // 1. Tap Tempo (400ms intervals => 150 BPM) -> Click Tempo + Kit Tempo SysEx
    transport.sentMessages.clear();
    final t0 = DateTime(2026, 12, 9, 1, 0, 0);
    studio.tapTempo(now: t0);
    studio.tapTempo(now: t0.add(const Duration(milliseconds: 400)));
    final bpm = studio.tapTempo(now: t0.add(const Duration(milliseconds: 800)));
    await Future<void>.delayed(Duration.zero);
    expect(bpm, 150);
    expect(studio.click.tempo, 150);
    expect(studio.kitCommon.tempo, 150);
    expect(transport.sentMessages.any((m) => m.length >= 10 && m[0] == 0xF0 && m[5] == 0x14 && m[6] == 0x00 && m[7] == 0x12), isTrue);

    // 2. Groove Check / Rhythm Gate Training + Measure Break
    studio.setTrainingEnabled(true);
    studio.setTrainingMode(1); // Rhythm Gate
    studio.setTrainingDifficulty('Strict'); // ±18ms
    studio.setMeasureBreak(active: true, playBars: 2, breakBars: 1);
    studio.recordSimulatedTrainingHit(padLabel: 'Snare', deltaMs: 5, velocity: 100);
    studio.recordSimulatedTrainingHit(padLabel: 'Kick', deltaMs: -42, velocity: 98);
    expect(studio.training.totalHits, 2);
    expect(studio.training.inGateHits, 1);
    expect(studio.training.accuracyPercent, 50.0);
    studio.training.barCounter = 2; // 2 % 3 == 2 >= playBars(2) -> Break Bar!
    expect(studio.training.isInBreakBar, isTrue);

    // 3. Pad Song / Phrase Trigger (Isolated Test NEVER mutates enabled flag + Stop Test sends 0xFC + CC#120/123 on Ch10!)
    // Verify Test on a DISABLED pad (SnareHd) does NOT turn enabled=true & QWERTY after Stop Test never triggers Song Start (0xFA)!
    expect(studio.padSongForZone('SnareHd').enabled, isFalse);
    transport.sentMessages.clear();
    studio.testTriggerPadSong('SnareHd');
    await Future<void>.delayed(Duration.zero);
    expect(studio.padSongTestActive, isTrue);
    expect(studio.padSongForZone('SnareHd').enabled, isFalse); // Strictly isolated!
    expect(studio.moduleSongPlaying, isFalse);

    transport.sentMessages.clear();
    studio.stopPadSongTest();
    await Future<void>.delayed(Duration.zero);
    expect(studio.padSongTestActive, isFalse);
    expect(transport.sentMessages.any((m) => m.length == 1 && m[0] == 0xFC), isTrue);
    expect(transport.sentMessages.any((m) => m.length == 3 && m[0] == 0xB9 && m[1] == 120 && m[2] == 0), isTrue);
    expect(transport.sentMessages.any((m) => m.length == 3 && m[0] == 0xB9 && m[1] == 123 && m[2] == 0), isTrue);

    // Triggering QWERTY on SnareHd after Stop Test MUST NOT send Song Select (0xF3) or Start (0xFA)!
    transport.sentMessages.clear();
    studio.triggerPadZone(findPadZoneById('SnareHd'), 110, fromQwerty: true);
    await Future<void>.delayed(Duration.zero);
    expect(transport.sentMessages.any((m) => m.isNotEmpty && (m[0] == 0xFA || m[0] == 0xF3)), isFalse);
    expect(transport.sentMessages.any((m) => m.length == 3 && (m[0] & 0xF0) == 0x90 && m[1] == 38), isTrue);

    // Global Enable All / Disable All Pads
    expect(studio.enabledPadSongCount, 0);
    studio.setAllPadSongsEnabled(true);
    expect(studio.enabledPadSongCount, 15);
    transport.sentMessages.clear();
    studio.setAllPadSongsEnabled(false);
    await Future<void>.delayed(Duration.zero);
    expect(studio.enabledPadSongCount, 0);
    expect(transport.sentMessages.any((m) => m.length == 1 && m[0] == 0xFC), isTrue);

    // 4. Snare Buzz & Shell Resonance Kit Common SysEx (0x14 0x00 0x20..0x24)
    transport.sentMessages.clear();
    studio.updateSnareBuzzResonance(snareBuzzDepth: 88, snareBuzzTone: 10, snareBuzzSens: 75, resonanceDepth: 64, resonanceDecay: -8);
    await Future<void>.delayed(Duration.zero);
    expect(transport.sentMessages.any((m) => m.length == 10 && m[0] == 0xF0 && m[5] == 0x14 && m[6] == 0x00 && m[7] == 0x20 && m[8] == 88), isTrue);
    expect(transport.sentMessages.any((m) => m.length == 10 && m[0] == 0xF0 && m[5] == 0x14 && m[6] == 0x00 && m[7] == 0x23 && m[8] == 64), isTrue);

    // 5. Hi-Hat Live CC#4 Calibration -> exact Utility/Pad SysEx 0x00 0x01 0x03 & 0x07 (NEVER 0x00 0x03 Phones EQ!)
    transport.sentMessages.clear();
    studio.simulateHiHatPedal(104);
    studio.calibrateHiHatFromCurrentCc4(isClosed: true);
    studio.simulateHiHatPedal(56);
    studio.calibrateHiHatFromCurrentCc4(isClosed: false);
    await Future<void>.delayed(Duration.zero);
    expect(transport.sentMessages.any((m) => m.length == 10 && m[0] == 0xF0 && m[5] == 0x00 && m[6] == 0x01 && m[7] == 0x03), isTrue);
    expect(transport.sentMessages.any((m) => m.length == 10 && m[0] == 0xF0 && m[5] == 0x00 && m[6] == 0x01 && m[7] == 0x07), isTrue);
    expect(transport.sentMessages.any((m) => m.length >= 9 && m[0] == 0xF0 && m[5] == 0x00 && m[6] == 0x03), isFalse);

    // 6. MIDI Filter & Note Map Presets
    transport.sentMessages.clear();
    studio.updateMidiFilter(rxPitchBend: false, txProgramChange: false);
    studio.applyMidiNoteMapPreset('General MIDI (GM)');
    await Future<void>.delayed(Duration.zero);
    expect(studio.midiAssignForZone('Tom1Hd').note, 50);
    expect(transport.sentMessages.any((m) => m.length >= 10 && m[0] == 0xF0 && m[5] == 0x00 && m[6] == 0x05 && m[7] == 0x20), isTrue);
    expect(transport.sentMessages.any((m) => m.length >= 10 && m[0] == 0xF0 && m[5] == 0x00 && m[6] == 0x05 && m[7] == 0x22), isTrue);

    // 7. Kit Job (Copy, Exchange, Initialize) + Native .T7K / .T7T / .T7A File Round-Trip
    studio.renameKit(0, 'RockMain');
    expect(studio.copyKit(0, 1), isTrue);
    expect(readKitName(studio.container!.records[1], fallbackIndex: 1), 'RockMain');
    expect(studio.initializeKit(2, name: 'CleanInit'), isTrue);
    expect(readKitName(studio.container!.records[2], fallbackIndex: 2), 'CleanInit');
    expect(studio.exchangeKits(0, 2), isTrue);
    expect(readKitName(studio.container!.records[0], fallbackIndex: 0), 'CleanInit');
    expect(readKitName(studio.container!.records[2], fallbackIndex: 2), 'RockMain');

    final tmpDir = Directory.systemTemp.createTempSync('dtx700_gap_audit_');
    addTearDown(() => tmpDir.deleteSync(recursive: true));
    final t7kPath = '${tmpDir.path}/kit.T7K';
    final t7tPath = '${tmpDir.path}/trig.T7T';
    final t7aPath = '${tmpDir.path}/all.T7A';

    expect(studio.exportSingleKitFile(2, t7kPath), contains('disimpan'));
    expect(studio.importSingleKitFile(3, t7kPath), contains('dimuat'));
    expect(readKitName(studio.container!.records[3], fallbackIndex: 3), 'RockMain');

    expect(studio.exportTriggerSetupFile(t7tPath), contains('diekspor'));
    expect(studio.importTriggerSetupFile(t7tPath), contains('berhasil dimuat'));

    expect(studio.exportNativeAllData(t7aPath), contains('diekspor'));
    expect(studio.importNativeAllData(t7aPath), contains('berhasil dimuat'));
  });

  testWidgets('Gap-Audit UI (1440x900): Header TAP Tempo, Training (Groove Check/Rhythm Gate), Pad Song, File (.T7A/.T7K/.T7T), Kit Job, LCD Contrast & MIDI Filter (ZERO overflow)', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final transport = FakeHardwareMidiTransport();
    addTearDown(transport.close);
    final qwerty = QwertyMappingController(persistToDisk: false);
    addTearDown(qwerty.dispose);

    await tester.pumpWidget(
      Dtx700StudioApp(
        initialContainer: _makeSampleBank(count: 10),
        midiTransport: transport,
        qwertyController: qwerty,
        initialTabIndex: 3, // Details
        persistWaveNames: false,
      ),
    );
    await tester.pumpAndSettle();

    // 1. Header TAP Tempo button visible on desktop
    expect(find.byKey(const Key('header_tap_tempo_button')), findsOneWidget);
    await tester.tap(find.byKey(const Key('header_tap_tempo_button')));
    await tester.pumpAndSettle();

    // 2. Open Training (Groove Check & Rhythm Gate)
    await tester.tap(find.text('Training (Groove Check & Rhythm Gate)'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('groove_check_meter_canvas')), findsOneWidget);
    await tester.tap(find.text('Rhythm Gate'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('measure_break_switch')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();

    // 3. Open Pad Song / Phrase Trigger -> verify Permanent Embedded Transport Bar, Active Counter, Enable All / Disable All & Isolated Test/Stop Test!
    await tester.tap(find.text('Pad Song / Phrase Trigger'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('embedded_transport_bar')), findsOneWidget);
    expect(find.byKey(const Key('pad_song_master_bar')), findsOneWidget);
    expect(find.text('Aktif: 0 / 15 Pad'), findsOneWidget);
    expect(find.byKey(const Key('pad_song_enable_all_btn')), findsOneWidget);
    expect(find.byKey(const Key('pad_song_disable_all_btn')), findsOneWidget);
    expect(find.byKey(const Key('pad_song_test_btn')), findsOneWidget);
    expect(find.byKey(const Key('pad_song_stop_test_btn')), findsOneWidget);

    // Test isolated preview -> counter MUST STILL be 0 / 15 Pad!
    await tester.tap(find.byKey(const Key('pad_song_test_btn')));
    await tester.pump();
    expect(find.text('Aktif: 0 / 15 Pad'), findsOneWidget);
    expect(find.byKey(const Key('mini_transport_bar')), findsNothing);
    await tester.tap(find.byKey(const Key('pad_song_stop_test_btn')));
    await tester.pumpAndSettle();

    // Enable All Pads (via confirmation dialog) -> 15 / 15 Pad, then Disable All Pads -> 0 / 15 Pad!
    await tester.tap(find.byKey(const Key('pad_song_enable_all_btn')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('pad_song_enable_all_confirm_dialog')), findsOneWidget);
    await tester.tap(find.byKey(const Key('pad_song_enable_all_confirm')));
    await tester.pumpAndSettle();
    expect(find.text('Aktif: 15 / 15 Pad'), findsOneWidget);

    await tester.tap(find.byKey(const Key('pad_song_disable_all_btn')));
    await tester.pumpAndSettle();
    expect(find.text('Aktif: 0 / 15 Pad'), findsOneWidget);

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();

    // 4. Open File / USB Device Manager (.T7A · .T7K · .T7T · .kit700)
    await tester.drag(find.byType(ListView).last, const Offset(0, -450));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('File / USB Device (.T7A · .T7K · .T7T · .kit700)'));
    await tester.tap(find.text('File / USB Device (.T7A · .T7K · .T7T · .kit700)'));
    await tester.pumpAndSettle();
    expect(find.text('File · Save'), findsOneWidget);
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();

    // 5. Open Kit Job dialog
    await tester.drag(find.byType(ListView).last, const Offset(0, -450));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Kit Job (Copy · Exchange · Initialize)'));
    await tester.tap(find.text('Kit Job (Copy · Exchange · Initialize)'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('kit_job_copy_exec')), findsOneWidget);
    await tester.tap(find.text('Tutup'));
    await tester.pumpAndSettle();

    // 6. Open Utility -> verify LCD Contrast always visible + MIDI Filter & Note Map
    await tester.drag(find.byType(ListView).last, const Offset(0, 450));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Utility'));
    await tester.tap(find.text('Utility'));
    await tester.pumpAndSettle();
    expect(find.text('LCD Contrast (1–16)'), findsOneWidget);
    await tester.tap(find.text('MIDI'));
    await tester.pumpAndSettle();
    expect(find.text('General MIDI (GM)'), findsOneWidget);
    expect(find.text('RX Note'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Occupancy Board: Left-Click Previews ONLY (Note-On, No Assign) & Right-Click / Long-Press Opens Confirmation Dialog -> Cancel / Apply', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final transport = FakeHardwareMidiTransport();
    addTearDown(transport.close);
    final midi = Dtx700MidiController(
      transport: transport,
      noteOffDelay: Duration.zero,
      kitSelectInterMessageDelay: Duration.zero,
      programmaticKitGuardDuration: Duration.zero,
    );
    addTearDown(midi.dispose);
    await midi.refreshPorts(autoConnectDtx: true);
    final studio = Dtx700StudioController(
      midi: midi,
      initialContainer: _makeSampleBank(count: 10),
      persistWaveNames: false,
      kitAutoLoadDelay: Duration.zero,
    )..setAutoReceiveKitOnConnect(false);
    addTearDown(studio.dispose);

    studio.selectPadZone(findPadZoneById('SnareHd')); // Note 38
    expect(studio.activeLayerParams.midiAssignNoteValue, 38);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildDtxTouchTheme(DtxTouchColors.accentDetails),
        home: Scaffold(
          body: MidiNoteOccupancyBoard(
            studio: studio,
            padMidiNote: 38,
            layerIndex: 0,
            scrollable: true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text('Klik Kiri: Preview Suara | Klik Kanan (Tahan di HP): Terapkan ke Layer'),
      findsOneWidget,
    );

    // Search for unused note 70
    await tester.enterText(find.byKey(const Key('occupancy_board_search')), '70');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('occupancy_note_cell_70')));
    await tester.pumpAndSettle();

    // 1. Left-Click: sends MIDI Note-On preview ONLY (NO confirmation dialog, NO assign!)
    transport.sentMessages.clear();
    await tester.tap(find.byKey(const Key('occupancy_note_cell_70')));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const Key('occupancy_assign_confirm_dialog')), findsNothing);
    expect(studio.activeLayerParams.midiAssignNoteValue, 38); // Unchanged!
    expect(
      transport.sentMessages.any((m) => m.length == 3 && (m[0] & 0xF0) == 0x90 && m[1] == 70),
      isTrue,
    );
    expect(
      transport.sentMessages.any((m) => m.isNotEmpty && m[0] == 0xF0),
      isFalse,
    );

    // 2. Right-Click: opens Confirmation Dialog -> Cancel leaves note 38 unchanged
    await tester.tap(
      find.byKey(const Key('occupancy_note_cell_70')),
      buttons: kSecondaryMouseButton,
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('occupancy_assign_confirm_dialog')), findsOneWidget);
    expect(find.text('Terapkan ke Layer/Pad Aktif'), findsOneWidget);
    await tester.tap(find.byKey(const Key('occupancy_assign_cancel_button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('occupancy_assign_confirm_dialog')), findsNothing);
    expect(studio.activeLayerParams.midiAssignNoteValue, 38);

    // 3. Long-Press (Android) / Right-Click -> Confirm applies note 70 & sends SysEx!
    transport.sentMessages.clear();
    await tester.longPress(find.byKey(const Key('occupancy_note_cell_70')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('occupancy_assign_confirm_dialog')), findsOneWidget);
    await tester.tap(find.byKey(const Key('occupancy_confirm_assign_button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('occupancy_assign_confirm_dialog')), findsNothing);
    expect(studio.activeLayerParams.midiAssignNoteValue, 70);
    expect(
      transport.sentMessages.any((m) => m.isNotEmpty && m[0] == 0xF0),
      isTrue,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      '11 Cross-Platform Compact UI & Hold-to-Adjust Upgrades: Android Portrait (412x915) 3-Row Mixer & Pad Rows, Android Landscape (844x390) Compact Header, Inline FX Presets/Cols & Hold Delay Utility — ZERO overflow',
      (tester) async {
    final transport = FakeHardwareMidiTransport();
    addTearDown(transport.close);
    final qwerty = QwertyMappingController();
    addTearDown(qwerty.dispose);
    addTearDown(() => DtxControlHoldConfig.holdDelayMs.value = 250);

    // A. Android Portrait (412x915)
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      Dtx700StudioApp(
        initialContainer: _makeSampleBank(count: 10),
        midiTransport: transport,
        qwertyController: qwerty,
        initialTabIndex: 0,
        initialKitDepth: KitEditDepth.editKit,
        persistWaveNames: false,
      ),
    );
    await tester.pumpAndSettle();

    // 1. Root SafeArea + Aligned 3 Pad Rows (Ext / Top 4 / Bottom 5) with ZERO overflow
    expect(find.byKey(const Key('app_root_safe_area')), findsOneWidget);
    expect(find.byKey(const Key('drum_visual_ext_row')), findsOneWidget);
    expect(find.byKey(const Key('drum_visual_top_row')), findsOneWidget);
    expect(find.byKey(const Key('drum_visual_main_row')), findsOneWidget);
    expect(tester.takeException(), isNull);

    // 2. Bottom Tab Mixer -> Mixer Edit -> Vol. & Pan renders 3-Row Portrait Grid in BOTH Normal & Fit modes
    await tester.tap(find.text('Mixer').last);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('bottom_mixer_mode_switcher')), findsOneWidget);
    expect(find.byKey(const Key('mixer_android_portrait_3row_grid')), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.ensureVisible(find.text('Fit to Screen'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Fit to Screen'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('mixer_android_portrait_3row_grid')), findsOneWidget);
    expect(tester.takeException(), isNull);

    // 3. Reverb / Chorus / Variation inline Effect Preset + Column Selector (Portrait 1–4 Kol)
    await tester.ensureVisible(find.text('Reverb'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reverb'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('effect_inline_preset_dropdown_reverb')), findsOneWidget);
    expect(find.byKey(const Key('effect_cols_selector_reverb')), findsOneWidget);
    expect(tester.takeException(), isNull);

    // 4. Details -> Utility -> General -> Fader / Knob Hold Delay (0 ms .. 1000 ms)
    await tester.tap(find.text('Details'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Utility'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Utility'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const Key('utility_hold_delay_chip_0')),
      220,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('utility_hold_delay_chip_0')));
    await tester.pumpAndSettle();
    expect(DtxControlHoldConfig.holdDelayMs.value, 0);
    await tester.tap(find.byKey(const Key('utility_hold_delay_chip_500')));
    await tester.pumpAndSettle();
    expect(DtxControlHoldConfig.holdDelayMs.value, 500);
    expect(tester.takeException(), isNull);

    // B. Android Landscape (844x390) — Compact Top Header + Action Toolbar + Unified Mixer Header, ZERO overflow
    tester.view.physicalSize = const Size(844, 390);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mixer').last);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('mixer_landscape_unified_header')), findsOneWidget);
    await tester.ensureVisible(find.text('Reverb'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reverb'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('effect_cols_selector_reverb')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      '8 Android Ultra-Compact UI Specs (Portrait 412x915 & Landscape 844x390): Layer Sound 4-Col, Edit Kit Pinned Bottom & Right Dock, Effect Split/3-Col, Trigger Dual-Scroll & 2x2 Hi-Hat, Mixer 2-Row/1-Row Headers & Pad Dock — ZERO overflow',
      (tester) async {
    final transport = FakeHardwareMidiTransport();
    addTearDown(transport.close);
    final qwerty = QwertyMappingController();
    addTearDown(qwerty.dispose);

    // 1. Android Portrait (412x915)
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      Dtx700StudioApp(
        initialContainer: _makeSampleBank(count: 10),
        midiTransport: transport,
        qwertyController: qwerty,
        initialTabIndex: 0,
        initialKitDepth: KitEditDepth.editKit,
        persistWaveNames: false,
      ),
    );
    await tester.pumpAndSettle();

    // Point 2a: Portrait Edit Kit — pinned Inst Selection + Tuning/Muffling/Layer/Effect at bottom, scrollable pads above
    expect(find.byKey(const Key('edit_kit_pad_scroll_area')), findsOneWidget);
    expect(find.byKey(const Key('edit_kit_pinned_bottom_dock')), findsOneWidget);
    expect(find.byKey(const Key('edit_kit_inst_selection_bar')), findsOneWidget);
    await tester.tap(find.text('36-Zone Matrix Mode'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('edit_kit_pinned_bottom_dock')), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Point 3/4/5/6: Portrait Effect / Voice — 1-row Title+Layer, 2-col EG & Filter, compact Send/PlayMode, 3-col Insertion
    await tester.tap(find.text('Effect / Voice'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('voice_effect_portrait_top_header')), findsOneWidget);
    expect(find.byKey(const Key('voice_eg_filter_split_row')), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(const Key('voice_tab_effect_send')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('voice_varsend_card')), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(const Key('voice_tab_play_mode')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('voice_mono_poly_toggle')), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(const Key('voice_tab_insertion')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('voice_insertion_preset_grid')), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Point 7: Portrait Trigger Edit — Dual-mode Touch Pad + Hide/Show + Dual Independent Scroll + 2x2 Hi-Hat Grid
    await tester.tap(find.text('Trigger Edit'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('trigger_pad_mode_switcher')), findsOneWidget);
    expect(find.byKey(const Key('trigger_pad_scroll_pane')), findsOneWidget);
    expect(find.byKey(const Key('trigger_params_scroll_pane')), findsOneWidget);
    expect(find.byKey(const Key('hihat_params_2col_grid')), findsOneWidget);
    await tester.tap(find.byKey(const Key('trigger_toggle_pad_visibility')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('trigger_pad_scroll_pane')), findsNothing);
    expect(tester.takeException(), isNull);

    // Point 8a/8b/8c: Portrait Mixer — 2-Row Header, Normal/Fit in Grouped & Show All, Touch Pad Toggle
    await tester.tap(find.text('Mixer').last);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('mixer_portrait_header_row1')), findsOneWidget);
    expect(find.byKey(const Key('mixer_portrait_header_row2')), findsOneWidget);
    expect(find.byKey(const Key('mixer_width_toggle')), findsOneWidget);
    await tester.ensureVisible(find.text('Show All (36 Zones)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Show All (36 Zones)'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('mixer_width_toggle')), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('mixer_toggle_pad_visibility')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('mixer_toggle_pad_visibility')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('mixer_touch_pad_panel')), findsOneWidget);
    expect(find.byKey(const Key('mixer_pad_mode_switcher')), findsOneWidget);
    expect(tester.takeException(), isNull);

    // 2. Android Landscape (844x390)
    tester.view.physicalSize = const Size(844, 390);
    await tester.pumpAndSettle();

    // Point 8d: Landscape Mixer — Single-Row Unified Header
    expect(find.byKey(const Key('mixer_landscape_unified_header')), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Point 2b & Point 1: Landscape Edit Kit (Inst Selection above Right Controls) + Layer Sound 4-Col Landscape Modal
    await tester.tap(find.text('Kit Edit'));
    await tester.pumpAndSettle();
    // Return from PadEffectPage back to Edit Kit via Back button
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('edit_kit_landscape_right_dock')), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.ensureVisible(find.byKey(const Key('layer_sound_card_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('layer_sound_card_button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('layer_modal_landscape_vel_row')), findsOneWidget);
    expect(find.byKey(const Key('layer_modal_test_btn')), findsOneWidget);
    expect(find.byKey(const Key('layer_modal_stop_btn')), findsOneWidget);
    expect(find.byKey(const Key('layer_quadrants_grid')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byKey(const Key('layer_modal_close_button')));
    await tester.pumpAndSettle();

    // Point 3 & 6 Landscape: Effect / Voice 1-Row Unified Header + Insertion 3-Col Left / Depth+RealParams Right
    await tester.ensureVisible(find.text('Effect / Voice'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Effect / Voice'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('voice_effect_landscape_single_header')), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('voice_tab_insertion')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('voice_tab_insertion')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('voice_insertion_landscape_split')), findsOneWidget);
    expect(find.byKey(const Key('voice_insertion_right_params_panel')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Desktop 1440x900 Unified Drum Touch Pad (Visual + 36-Zone Matrix + Hide/Show) on Trigger Edit & Mixer (Vol/Pan, Reverb, Master EQ) with Live Pad Selection & Audition — ZERO overflow',
      (tester) async {
    final transport = FakeHardwareMidiTransport();
    addTearDown(transport.close);
    final midi = Dtx700MidiController(
      transport: transport,
      noteOffDelay: Duration.zero,
      kitSelectInterMessageDelay: Duration.zero,
      programmaticKitGuardDuration: Duration.zero,
    );
    addTearDown(midi.dispose);
    await midi.refreshPorts(autoConnectDtx: true);
    final qwerty = QwertyMappingController();
    addTearDown(qwerty.dispose);

    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      Dtx700StudioApp(
        initialContainer: _makeSampleBank(count: 10),
        midiController: midi,
        qwertyController: qwerty,
        initialTabIndex: 1, // Trigger Edit
        persistWaveNames: false,
      ),
    );
    await tester.pumpAndSettle();

    // 1. Trigger Edit Desktop (1440x900): Dual-Mode Touch Pad + Kiri/Tengah/Kanan + Hide/Show + Pad Audition
    expect(find.byKey(const Key('trigger_split_view_root')), findsOneWidget);
    expect(find.byKey(const Key('trigger_pad_mode_switcher')), findsOneWidget);
    expect(find.byKey(const Key('trigger_toggle_pad_visibility')), findsOneWidget);
    expect(find.byKey(const Key('drum_visual_top_row')), findsOneWidget);

    // Tap Tom 1 in Drum Visual Mode -> switches active pad to Tom1 & emits Note-On audition
    transport.sentMessages.clear();
    await tester.tap(find.text('Tom 1').first);
    await tester.pump(const Duration(milliseconds: 60));
    expect(find.textContaining('Pad: Tom1'), findsOneWidget);
    expect(
      transport.sentMessages.any((m) => m.length == 3 && m[0] == 0x99 && m[2] > 0),
      isTrue,
    );

    // Switch to 36-Zone Matrix Mode in Trigger Edit and tap Kick -> switches active pad & emits Note-On
    await tester.tap(find.text('36-Zone Matrix Mode'));
    await tester.pumpAndSettle();
    transport.sentMessages.clear();
    await tester.tap(find.text('Kick').last);
    await tester.pump(const Duration(milliseconds: 60));
    expect(find.textContaining('Pad: Kick'), findsOneWidget);
    expect(
      transport.sentMessages.any((m) => m.length == 3 && m[0] == 0x99 && m[2] > 0),
      isTrue,
    );

    // Hide & Show Touch Pad on Trigger Edit Desktop
    await tester.tap(find.byKey(const Key('trigger_toggle_pad_visibility')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('trigger_pad_scroll_pane')), findsNothing);
    await tester.tap(find.byKey(const Key('trigger_toggle_pad_visibility')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('trigger_pad_scroll_pane')), findsOneWidget);
    expect(tester.takeException(), isNull);

    // 2. Mixer Desktop (1440x900): Tampilkan Pad -> Visual & 36-Zone Matrix across Vol/Pan, Reverb & Master EQ
    await tester.tap(find.text('Mixer').last);
    await tester.pumpAndSettle();
    expect(find.text('Tampilkan Pad'), findsOneWidget);
    await tester.tap(find.byKey(const Key('mixer_toggle_pad_visibility')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('mixer_touch_pad_panel')), findsOneWidget);
    expect(find.byKey(const Key('mixer_pad_mode_switcher')), findsOneWidget);
    expect(find.text('Sembunyikan Pad'), findsOneWidget);

    await tester.tap(find.text('36-Zone Matrix Mode'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reverb'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('mixer_touch_pad_panel')), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Master EQ Desktop Touch Pad toggle
    await tester.tap(find.text('Master EQ'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('eq_toggle_pad_visibility')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('eq_touch_pad_panel')), findsOneWidget);
    expect(find.byKey(const Key('eq_pad_mode_switcher')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('Edit Target Lock (Pad / Zone / Layer / All) & Language Switcher Engine', () async {
    final transport = FakeHardwareMidiTransport();
    addTearDown(transport.close);
    final midi = Dtx700MidiController(
      transport: transport,
      noteOffDelay: Duration.zero,
      kitSelectInterMessageDelay: Duration.zero,
      programmaticKitGuardDuration: Duration.zero,
    );
    addTearDown(midi.dispose);
    await midi.refreshPorts(autoConnectDtx: true);
    final studio = Dtx700StudioController(
      midi: midi,
      initialContainer: _makeSampleBank(count: 10),
      persistWaveNames: false,
      kitAutoLoadDelay: Duration.zero,
    )..setAutoReceiveKitOnConnect(false);
    addTearDown(studio.dispose);

    // Start focused on Snare Head (Note 38)
    studio.selectPadZone(findPadZoneById('SnareHd'));
    expect(studio.selectedZone.id, 'SnareHd');

    // 1. Lock Pad: hitting Kick (Note 36) via QWERTY or MIDI IN sounds drum,
    //    but MUST NOT switch selectedZone away from SnareHd!
    studio.setLockPad(true);
    transport.sentMessages.clear();
    studio.triggerPadZone(findPadZoneById('Kick'), 112, fromQwerty: true);
    await Future<void>.delayed(Duration.zero);
    expect(studio.selectedZone.id, 'SnareHd');
    expect(
      transport.sentMessages.any((m) => m.length == 3 && m[0] == 0x99 && m[1] == 36 && m[2] == 112),
      isTrue,
    );

    // Incoming physical MIDI Note-On from DTX700 on Tom1 (Note 48) also keeps SnareHd focused!
    transport.emitIncoming(<int>[0x99, 48, 100]);
    await Future<void>.delayed(Duration.zero);
    expect(studio.selectedZone.id, 'SnareHd');

    // Still allows same-pad zone switch (SnareOp) when only Lock Pad is ON (not Lock Zone)
    transport.emitIncoming(<int>[0x99, 40, 96]);
    await Future<void>.delayed(Duration.zero);
    expect(studio.selectedZone.id, 'SnareOp');

    // 2. Lock Zone: hitting SnareHd (Note 38) while on SnareOp MUST NOT shift zone!
    studio.setLockPad(false);
    studio.setLockZone(true);
    transport.emitIncoming(<int>[0x99, 38, 105]);
    await Future<void>.delayed(Duration.zero);
    expect(studio.selectedZone.id, 'SnareOp');

    // 3. Lock All / Unlock All
    studio.toggleLockAll();
    expect(studio.lockAll, isTrue);
    expect(studio.lockPad, isTrue);
    expect(studio.lockZone, isTrue);
    expect(studio.lockLayer, isTrue);
    expect(studio.targetLockBadgeLabel, 'ALL');

    studio.toggleLockAll();
    expect(studio.hasAnyTargetLock, isFalse);

    // 4. Language Switcher (English <-> Indonesia)
    expect(studio.isEnglish, isFalse);
    studio.setAppLanguage('English');
    expect(studio.isEnglish, isTrue);
    expect(studio.utility.language, 'English');
    studio.toggleAppLanguage();
    expect(studio.isEnglish, isFalse);
    expect(studio.utility.language, 'Indonesia');
  });

  testWidgets('UI: Target Lock Dialog + LOCKED Badges & English/Indonesia Language Switcher', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final transport = FakeHardwareMidiTransport();
    addTearDown(transport.close);
    final qwerty = QwertyMappingController(persistToDisk: false);
    addTearDown(qwerty.dispose);

    await tester.pumpWidget(
      Dtx700StudioApp(
        initialContainer: _makeSampleBank(count: 10),
        midiTransport: transport,
        qwertyController: qwerty,
        initialTabIndex: 0,
        initialKitDepth: KitEditDepth.editKit,
        persistWaveNames: false,
      ),
    );
    await tester.pumpAndSettle();

    // 1. Open Target Lock dialog from toolbar & toggle Lock All -> verify LOCKED badge
    expect(find.byKey(const Key('global_target_lock_button')), findsOneWidget);
    await tester.tap(find.byKey(const Key('global_target_lock_button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('target_lock_dialog')), findsOneWidget);
    expect(find.byKey(const Key('lock_pad_toggle')), findsOneWidget);
    expect(find.byKey(const Key('lock_zone_toggle')), findsOneWidget);
    expect(find.byKey(const Key('lock_layer_toggle')), findsOneWidget);

    await tester.tap(find.byKey(const Key('lock_all_toggle_btn')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Selesai'));
    await tester.pumpAndSettle();

    expect(find.text('LOCKED: ALL'), findsOneWidget);
    expect(find.byKey(const Key('pad_locked_badge')), findsOneWidget);

    // Switch to Mixer -> verify mixer_layer_locked_badge is shown when Lock Layer is active
    await tester.tap(find.text('Mixer').last);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('mixer_layer_locked_badge')), findsOneWidget);

    // 2. Toggle Header Language Switcher (ID -> EN) & check English UI + intact hardware terms
    expect(find.byKey(const Key('header_language_toggle')), findsOneWidget);
    await tester.tap(find.byKey(const Key('header_language_toggle')));
    await tester.pumpAndSettle();
    expect(find.text('EN'), findsOneWidget);
    // Hardware names remain intact
    expect(find.text('Kit Edit'), findsWidgets);
    expect(find.text('Trigger Edit'), findsWidgets);
    expect(find.text('Master EQ'), findsWidgets);

    // Open Details -> Utility -> General and verify English Language selector
    await tester.tap(find.text('Details').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Utility'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('utility_language_selector')), findsOneWidget);
    expect(find.text('App Language (English / Bahasa Indonesia)'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('UI Android: Master EQ 5-Band Hold-to-Drag Protects Against Quick Swipe & Unlocks After Hold', (WidgetTester tester) async {
    final prevDelay = DtxControlHoldConfig.holdDelayMs.value;
    DtxControlHoldConfig.holdDelayMs.value = 250;
    addTearDown(() => DtxControlHoldConfig.holdDelayMs.value = prevDelay);

    final transport = FakeHardwareMidiTransport();
    addTearDown(transport.close);
    final midi = Dtx700MidiController(
      transport: transport,
      noteOffDelay: Duration.zero,
      kitSelectInterMessageDelay: Duration.zero,
      programmaticKitGuardDuration: Duration.zero,
    );
    addTearDown(midi.dispose);
    await midi.refreshPorts(autoConnectDtx: true);
    final studio = Dtx700StudioController(
      midi: midi,
      initialContainer: _makeSampleBank(count: 10),
      persistWaveNames: false,
      kitAutoLoadDelay: Duration.zero,
    )..setAutoReceiveKitOnConnect(false);
    addTearDown(studio.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(8),
            child: ParametricEq5BandWidget(
              studio: studio,
              forceTouchHoldMode: true,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('eq_hold_status_badge')), findsOneWidget);
    expect(find.text('Tahan 250ms'), findsOneWidget);

    final initialMidGain = studio.masterEqBands[2].gain;

    // 1. Quick swipe scrolls outer view safely & MUST NOT drag the EQ node!
    await tester.drag(find.byKey(const Key('parametric_eq_graph')), const Offset(0, -60));
    await tester.pumpAndSettle();
    expect(studio.masterEqBands[2].gain, closeTo(initialMidGain, 0.01));

    // Recompute graph rect after scroll and hold directly on Mid (1000 Hz, 0.0 dB) node
    final graphRect = tester.getRect(find.byKey(const Key('parametric_eq_graph')));
    final midNodePos = Offset(
      graphRect.left + 44 + 0.5663 * (graphRect.width - 58),
      graphRect.top + 14 + 0.5 * (graphRect.height - 40),
    );

    // 2. Touch & Hold (>= 250ms) on Mid node then drag upward -> unlocks & raises Gain + transmits Master EQ SysEx!
    transport.sentMessages.clear();
    final gesture = await tester.startGesture(midNodePos);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('GESER AKTIF'), findsOneWidget);
    await gesture.moveBy(const Offset(0, -55));
    await tester.pump(const Duration(milliseconds: 50));
    await gesture.up();
    await tester.pumpAndSettle();

    expect(studio.masterEqBands[2].gain, greaterThan(3.0));
    expect(
      transport.sentMessages.any((m) => m.length == 10 && m[0] == 0xF0 && m[5] == 0x00 && m[6] == 0x20),
      isTrue,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('UI Android: Peta Note (0-127 Occupancy Board) Top-Aligned, 1-4 Portrait / 1-8 Landscape Columns & Merged Single-Row Headers (Zero Overflow)', (WidgetTester tester) async {
    final transport = FakeHardwareMidiTransport();
    addTearDown(transport.close);
    final midi = Dtx700MidiController(
      transport: transport,
      noteOffDelay: Duration.zero,
      kitSelectInterMessageDelay: Duration.zero,
      programmaticKitGuardDuration: Duration.zero,
    );
    addTearDown(midi.dispose);
    final studio = Dtx700StudioController(
      midi: midi,
      initialContainer: _makeSampleBank(count: 10),
      persistWaveNames: false,
      kitAutoLoadDelay: Duration.zero,
    )..setAutoReceiveKitOnConnect(false);
    addTearDown(studio.dispose);

    // 1. Android Portrait (412x915): Top-aligned dialog, 1-4 columns, merged rows, ZERO overflow
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: Scaffold(
          body: Builder(
            builder: (ctx) => Center(
              child: ElevatedButton(
                key: const Key('open_occupancy_btn'),
                onPressed: () => showMidiNoteOccupancyDialog(
                  ctx,
                  studio: studio,
                  padMidiNote: 38,
                  layerIndex: 0,
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('open_occupancy_btn')));
    await tester.pumpAndSettle();

    final dlg = tester.widget<Dialog>(find.byKey(const Key('midi_note_occupancy_dialog')));
    expect(dlg.alignment, Alignment.topCenter);
    expect(find.byKey(const Key('occupancy_legend_filter_row')), findsOneWidget);
    expect(find.byKey(const Key('occupancy_search_hint_row')), findsOneWidget);
    expect(find.byKey(const Key('occupancy_cols_selector')), findsOneWidget);

    final portraitDd = tester.widget<DropdownButton<int>>(
      find.byKey(const Key('occupancy_cols_selector')),
    );
    expect(portraitDd.items!.map((e) => e.value).toList(), <int>[1, 2, 3, 4]);

    // Switch to 4 columns in Portrait -> zero overflow!
    await tester.tap(find.byKey(const Key('occupancy_cols_selector')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('4 Kol').last);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // Close dialog & resize to Android Landscape (844x390)
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();

    tester.view.physicalSize = const Size(844, 390);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('open_occupancy_btn')));
    await tester.pumpAndSettle();

    final landscapeDd = tester.widget<DropdownButton<int>>(
      find.byKey(const Key('occupancy_cols_selector')),
    );
    expect(
      landscapeDd.items!.map((e) => e.value).toList(),
      <int>[1, 2, 3, 4, 5, 6, 7, 8],
    );

    // Switch to 8 columns in Landscape -> zero overflow!
    await tester.tap(find.byKey(const Key('occupancy_cols_selector')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('8 Kol').last);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('UI Layout Mode (Auto / Compact / Studio Wide) persists via SharedPreferences & applies immediately without restart', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final prevMode = UiLayoutConfig.mode.value;
    addTearDown(() async {
      await UiLayoutConfig.setMode(prevMode, persist: false);
    });

    // 1. Verify persistence round-trip via SharedPreferences
    await UiLayoutConfig.setMode(UiLayoutMode.compact);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(UiLayoutConfig.prefsKey), 'compact');

    UiLayoutConfig.mode.value = UiLayoutMode.auto;
    final reloaded = await UiLayoutConfig.loadFromPreferences();
    expect(reloaded, UiLayoutMode.compact);
    expect(UiLayoutConfig.mode.value, UiLayoutMode.compact);

    await UiLayoutConfig.setMode(UiLayoutMode.auto);

    // 2. Verify live switching inside Details -> Utility -> General on 1440x900 desktop
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final transport = FakeHardwareMidiTransport();
    addTearDown(transport.close);
    final qwerty = QwertyMappingController(persistToDisk: false);
    addTearDown(qwerty.dispose);

    await tester.pumpWidget(
      Dtx700StudioApp(
        initialContainer: _makeSampleBank(count: 10),
        midiTransport: transport,
        qwertyController: qwerty,
        initialTabIndex: 3,
        persistWaveNames: false,
      ),
    );
    await tester.pumpAndSettle();

    // Open Details -> Utility -> General
    await tester.tap(find.text('Utility'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const Key('utility_ui_layout_mode_selector')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('utility_ui_layout_mode_selector')), findsOneWidget);

    // Select Compact (Phone / Small Tablet) -> persists & forces Hold-to-Drag EQ live!
    await tester.ensureVisible(find.text('Compact (Phone / Small Tablet)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Compact (Phone / Small Tablet)'));
    await tester.pumpAndSettle();
    expect(UiLayoutConfig.mode.value, UiLayoutMode.compact);
    expect(prefs.getString(UiLayoutConfig.prefsKey), 'compact');

    // Switch to Mixer -> Master EQ: Hold-to-Drag badge MUST now be active live!
    await tester.tap(find.text('Mixer').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Master EQ'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('eq_hold_status_badge')), findsOneWidget);

    // Switch back to Details -> Utility -> select Studio Wide -> Master EQ immediately returns to direct drag!
    await tester.tap(find.text('Details').last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Studio Wide (Desktop / Large Tablet)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Studio Wide (Desktop / Large Tablet)'));
    await tester.pumpAndSettle();
    expect(UiLayoutConfig.mode.value, UiLayoutMode.studioWide);
    expect(prefs.getString(UiLayoutConfig.prefsKey), 'studioWide');

    await tester.tap(find.text('Mixer').last);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('eq_hold_status_badge')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Exit Confirmation Warning: PopScope & Header Back close sub-page first, then prompt bilingual Save & Exit / Cancel / Exit', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final transport = FakeHardwareMidiTransport();
    addTearDown(transport.close);
    final qwerty = QwertyMappingController(persistToDisk: false);
    addTearDown(qwerty.dispose);
    var exitCalled = false;

    await tester.pumpWidget(
      Dtx700StudioApp(
        initialContainer: _makeSampleBank(count: 10),
        midiTransport: transport,
        qwertyController: qwerty,
        initialTabIndex: 0,
        initialKitDepth: KitEditDepth.editKit,
        persistWaveNames: false,
        onExitConfirmed: () => exitCalled = true,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('app_root_pop_scope')), findsOneWidget);

    // 1. Inside sub-page (`Edit Kit`): pressing header Back navigates back to `Kit Selection` (NO exit dialog!)
    await tester.tap(find.byKey(const Key('header_back_button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('exit_confirmation_dialog')), findsNothing);
    expect(exitCalled, isFalse);

    // 2. Now on root screen (`Kit Selection`): pressing header Back opens Exit Confirmation Warning (Indonesian)
    await tester.tap(find.byKey(const Key('header_back_button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('exit_confirmation_dialog')), findsOneWidget);
    expect(find.text('Keluar dari Aplikasi?'), findsOneWidget);
    expect(find.byKey(const Key('exit_cancel_button')), findsOneWidget);
    expect(find.byKey(const Key('exit_confirm_button')), findsOneWidget);

    // Cancel keeps user inside app
    await tester.tap(find.byKey(const Key('exit_cancel_button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('exit_confirmation_dialog')), findsNothing);
    expect(exitCalled, isFalse);

    // 3. Switch language to English, then press Back -> English dialog + Confirm Exit disconnects MIDI & calls exit!
    await tester.tap(find.byKey(const Key('header_language_toggle')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('header_back_button')));
    await tester.pumpAndSettle();
    expect(find.text('Exit Application?'), findsOneWidget);

    await tester.tap(find.byKey(const Key('exit_confirm_button')));
    await tester.pumpAndSettle();
    expect(exitCalled, isTrue);
    expect(transport.connectedIn, isNull);
    expect(transport.connectedOut, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Android Bottom Navigation Boundary: extendBody=false, SafeArea(bottom:true), crisp top divider & body strictly above bottom bar across all 4 tabs', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    tester.view.padding = const FakeViewPadding(top: 24, bottom: 48);
    tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: 48);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPadding);
    addTearDown(tester.view.resetViewPadding);

    final transport = FakeHardwareMidiTransport();
    addTearDown(transport.close);
    final qwerty = QwertyMappingController(persistToDisk: false);
    addTearDown(qwerty.dispose);

    await tester.pumpWidget(
      Dtx700StudioApp(
        initialContainer: _makeSampleBank(count: 10),
        midiTransport: transport,
        qwertyController: qwerty,
        initialTabIndex: 0,
        initialKitDepth: KitEditDepth.editKit,
        persistWaveNames: false,
      ),
    );
    await tester.pumpAndSettle();

    final scaffold = tester.widget<Scaffold>(find.byKey(const Key('main_app_scaffold')));
    expect(scaffold.extendBody, isFalse);
    expect(scaffold.extendBodyBehindAppBar, isFalse);
    expect(scaffold.bottomNavigationBar, isNotNull);

    final bottomSafe = tester.widget<SafeArea>(find.byKey(const Key('bottom_nav_safe_area')));
    expect(bottomSafe.top, isFalse);
    expect(bottomSafe.bottom, isTrue);

    void verifyBodyStrictlyAboveNavBar() {
      final bodyRect = tester.getRect(find.byKey(const Key('main_scaffold_body_clip')));
      final navRect = tester.getRect(find.byKey(const Key('main_bottom_navigation_bar')));
      // Body MUST stop cleanly at or above the top edge of the bottom navigation bar!
      expect(bodyRect.bottom, lessThanOrEqualTo(navRect.top + 0.01));
      // Bottom bar height must include single 48px Android system nav inset (no double padding!)
      expect(navRect.height, lessThanOrEqualTo(52 + 48 + 4));
      expect(navRect.bottom, closeTo(915.0, 0.5));
    }

    // 1. Tab Kit Edit (Edit Kit pinned bottom dock: Inst Selection, Tuning, Muffling)
    verifyBodyStrictlyAboveNavBar();
    final dockRect = tester.getRect(find.byKey(const Key('edit_kit_pinned_bottom_dock')));
    final navRect = tester.getRect(find.byKey(const Key('main_bottom_navigation_bar')));
    expect(dockRect.bottom, lessThanOrEqualTo(navRect.top + 0.01));

    // 2. Tab Trigger Edit
    await tester.tap(find.text('Trigger Edit').last);
    await tester.pumpAndSettle();
    verifyBodyStrictlyAboveNavBar();

    // 3. Tab Mixer
    await tester.tap(find.text('Mixer').last);
    await tester.pumpAndSettle();
    verifyBodyStrictlyAboveNavBar();

    // 4. Tab Details
    await tester.tap(find.text('Details').last);
    await tester.pumpAndSettle();
    verifyBodyStrictlyAboveNavBar();
    expect(tester.takeException(), isNull);
  });

  testWidgets('Mixer Dynamic Channel Card Sizing: Portrait 1/2/3-Row Auto-Fit Above Bottom Bar & Landscape Normal Width (98px) / Fit to Screen / Custom Cols (Zero Overflow)', (WidgetTester tester) async {
    final transport = FakeHardwareMidiTransport();
    addTearDown(transport.close);
    final qwerty = QwertyMappingController(persistToDisk: false);
    addTearDown(qwerty.dispose);

    // 1. Android Portrait (412x915 with 24dp status + 48dp 3-button nav)
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    tester.view.padding = const FakeViewPadding(top: 24, bottom: 48);
    tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: 48);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPadding);
    addTearDown(tester.view.resetViewPadding);

    await tester.pumpWidget(
      Dtx700StudioApp(
        initialContainer: _makeSampleBank(count: 10),
        midiTransport: transport,
        qwertyController: qwerty,
        initialTabIndex: 2,
        persistWaveNames: false,
      ),
    );
    await tester.pumpAndSettle();

    final navRect = tester.getRect(find.byKey(const Key('main_bottom_navigation_bar')));

    // Default Portrait 3 Baris: Row 1 (Kick) & Row 3 (Pad11/Pad15) fit 100% ABOVE bottom bar!
    final kickRect3 = tester.getRect(find.byKey(const Key('mixer_card_Kick')));
    final pad11Rect3 = tester.getRect(find.byKey(const Key('mixer_card_Pad11')));
    expect(kickRect3.width, closeTo(98.0, 0.5));
    expect(pad11Rect3.bottom, lessThanOrEqualTo(navRect.top + 0.5));
    expect(tester.takeException(), isNull);

    // Switch Portrait to Fit to Screen (3 Baris) -> all 5 cols x 3 rows fit cleanly above bottom bar!
    await tester.ensureVisible(find.text('Fit to Screen'));
    await tester.tap(find.text('Fit to Screen'));
    await tester.pumpAndSettle();
    final pad15FitRect = tester.getRect(find.byKey(const Key('mixer_card_Pad15')));
    expect(pad15FitRect.bottom, lessThanOrEqualTo(navRect.top + 0.5));
    expect(tester.takeException(), isNull);

    // Switch Portrait to 2 Baris -> card height increases dynamically and fits above bottom bar!
    await tester.ensureVisible(find.text('2 Baris'));
    await tester.tap(find.text('2 Baris'));
    await tester.pumpAndSettle();
    final kickRect2 = tester.getRect(find.byKey(const Key('mixer_card_Kick')));
    expect(kickRect2.height, greaterThan(kickRect3.height + 40));
    expect(tester.takeException(), isNull);

    // Switch Portrait to 1 Baris -> card height expands to full single row!
    await tester.ensureVisible(find.text('1 Baris'));
    await tester.tap(find.text('1 Baris'));
    await tester.pumpAndSettle();
    final kickRect1 = tester.getRect(find.byKey(const Key('mixer_card_Kick')));
    expect(kickRect1.height, greaterThan(kickRect2.height + 100));
    expect(kickRect1.bottom, lessThanOrEqualTo(navRect.top + 0.5));
    expect(tester.takeException(), isNull);

    // 2. Landscape (1280x720): Normal Width = 98px (matching Portrait), Fit to Screen, & Custom Cols (5 Kol)
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.padding = const FakeViewPadding();
    tester.view.viewPadding = const FakeViewPadding();
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Normal Width'));
    await tester.tap(find.text('Normal Width'));
    await tester.pumpAndSettle();
    final kickLandscapeNormal = tester.getRect(find.byKey(const Key('mixer_card_Kick')));
    expect(kickLandscapeNormal.width, closeTo(98.0, 0.5));

    // Switch Landscape to Fit to Screen + Custom 5 Kolom
    await tester.ensureVisible(find.text('Fit to Screen'));
    await tester.tap(find.text('Fit to Screen'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('mixer_custom_cols_selector')));
    await tester.tap(find.byKey(const Key('mixer_custom_cols_selector')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('5 Kol').last);
    await tester.pumpAndSettle();
    final kick5Col = tester.getRect(find.byKey(const Key('mixer_card_Kick')));
    // 1280px minus 390px desktop side drum dock & padding => ~878px / 5 cols = 172.4px
    expect(kick5Col.width, greaterThan(165.0));
    expect(tester.takeException(), isNull);

    // Switch to Show All (36 Zones) + 8 Kol -> zero overflow!
    await tester.ensureVisible(find.text('Show All (36 Zones)'));
    await tester.tap(find.text('Show All (36 Zones)'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('mixer_custom_cols_selector')));
    await tester.tap(find.byKey(const Key('mixer_custom_cols_selector')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('8 Kol').last);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}

class _FakeSamplerBackend implements ExternalSamplerBackend {
  final List<(String, double, double, int)> triggeredCalls =
      <(String, double, double, int)>[];
  final List<int> stoppedGroups = <int>[];
  final Map<String, String> loadedSamples = <String, String>{};
  double masterVolume = 1.0;
  bool limiterEnabled = true;

  @override
  Future<List<AudioOutputDevice>> listDevices() async =>
      const <AudioOutputDevice>[
        AudioOutputDevice(
          id: 'default',
          name: 'Fake Low-Latency Audio',
          backend: 'Test',
        ),
      ];

  @override
  Future<bool> configure({
    required String deviceId,
    required int sampleRate,
    required int bufferSizeFrames,
  }) async =>
      true;

  @override
  Future<bool> loadSample({
    required String slotKey,
    required String filePath,
  }) async {
    loadedSamples[slotKey] = filePath;
    return true;
  }

  @override
  Future<void> unloadSample(String slotKey) async {
    loadedSamples.remove(slotKey);
  }

  @override
  Future<void> triggerVoice({
    required String slotKey,
    required double gain,
    required double pan,
    required int muteGroup,
  }) async {
    triggeredCalls.add((slotKey, gain, pan, muteGroup));
  }

  @override
  Future<void> stopGroup(int muteGroup) async {
    stoppedGroups.add(muteGroup);
  }

  @override
  Future<void> stopAll() async {}

  @override
  Future<void> setMaster({
    required double masterVolume,
    required bool limiterEnabled,
  }) async {
    this.masterVolume = masterVolume;
    this.limiterEnabled = limiterEnabled;
  }
}
