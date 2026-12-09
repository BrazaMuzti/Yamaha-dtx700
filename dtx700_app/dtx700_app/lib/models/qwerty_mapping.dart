// Custom QWERTY Keyboard-to-MIDI Pad Mapping + Real-Time Key Velocity &
// Randomize ±10 dynamics, persisted to local JSON across Linux/Windows/Android.

import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

/// Default musician-friendly QWERTY mapping to DTX-700 pad zones.
const Map<String, String> kDefaultQwertyMapping = <String, String>{
  'Z': 'SnareHd',
  'X': 'SnareOp',
  'C': 'SnareCl',
  'B': 'Kick',
  'A': 'Tom1Hd',
  'S': 'Tom2Hd',
  'D': 'Tom3Hd',
  'Q': 'HHBwCl',
  'W': 'HHBwOp',
  'E': 'HHFtCl',
  'R': 'Crash1Bw',
  'T': 'RideBw',
  'Y': 'Crash2Bw',
};

class QwertyMappingController extends ChangeNotifier {
  QwertyMappingController({bool persistToDisk = true})
      : _persistToDisk = persistToDisk,
        _keyToZone = Map<String, String>.from(kDefaultQwertyMapping) {
    if (_persistToDisk) {
      _loadFromDisk();
    }
  }

  final bool _persistToDisk;
  final math.Random _rng = math.Random();
  bool _enabled = false;
  int _keyVelocity = 100; // 1..127 (default 100)
  bool _randomizeVelocity = false; // ±10 dynamic humanization
  Map<String, String> _keyToZone;

  bool get enabled => _enabled;
  int get keyVelocity => _keyVelocity;
  bool get randomizeVelocity => _randomizeVelocity;

  Map<String, String> get keyToZone =>
      Map<String, String>.unmodifiable(_keyToZone);

  void setEnabled(bool value) {
    if (_enabled == value) return;
    _enabled = value;
    notifyListeners();
    _saveToDisk();
  }

  void toggleEnabled() => setEnabled(!_enabled);

  void setKeyVelocity(int velocity) {
    final clamped = velocity.clamp(1, 127);
    if (_keyVelocity == clamped) return;
    _keyVelocity = clamped;
    notifyListeners();
    _saveToDisk();
  }

  void setRandomizeVelocity(bool enabled) {
    if (_randomizeVelocity == enabled) return;
    _randomizeVelocity = enabled;
    notifyListeners();
    _saveToDisk();
  }

  /// Compute the actual MIDI Note-On velocity for a QWERTY keypress,
  /// optionally applying ±10 humanization jitter when [randomizeVelocity] is ON.
  int computePlayVelocity({bool softModifier = false}) {
    final base = softModifier ? (_keyVelocity * 0.55).round() : _keyVelocity;
    if (!_randomizeVelocity) return base.clamp(1, 127);
    final jitter = _rng.nextInt(21) - 10; // -10..+10
    return (base + jitter).clamp(1, 127);
  }

  String? zoneForKey(String keyLabel) {
    final normalized = _normalizeKey(keyLabel);
    if (normalized == null) return null;
    return _keyToZone[normalized];
  }

  String? keyForZone(String zoneId) {
    for (final entry in _keyToZone.entries) {
      if (entry.value == zoneId) return entry.key;
    }
    return null;
  }

  void assignKey(String zoneId, String? keyLabel) {
    _keyToZone.removeWhere((_, z) => z == zoneId);
    if (keyLabel != null) {
      final norm = _normalizeKey(keyLabel);
      if (norm != null) {
        _keyToZone[norm] = zoneId;
      }
    }
    notifyListeners();
    _saveToDisk();
  }

  void resetDefaults() {
    _keyToZone = Map<String, String>.from(kDefaultQwertyMapping);
    _keyVelocity = 100;
    _randomizeVelocity = false;
    notifyListeners();
    _saveToDisk();
  }

  String? _normalizeKey(String raw) {
    final trimmed = raw.trim().toUpperCase();
    if (trimmed.isEmpty) return null;
    if (trimmed == 'SPACE' || trimmed == ' ') return 'SPACE';
    if (trimmed.length == 1) {
      final code = trimmed.codeUnitAt(0);
      if ((code >= 65 && code <= 90) || (code >= 48 && code <= 57)) {
        return trimmed;
      }
    }
    return null;
  }

  File? _configFile() {
    if (!_persistToDisk || kIsWeb) return null;
    try {
      final home = Platform.environment['HOME'] ??
          Platform.environment['APPDATA'] ??
          Platform.environment['USERPROFILE'];
      if (home == null || home.isEmpty) {
        return File(
          '${Directory.systemTemp.path}${Platform.pathSeparator}dtx700_qwerty_map.json',
        );
      }
      final sep = Platform.pathSeparator;
      final dirPath = Platform.isWindows
          ? '$home${sep}dtx700_studio'
          : '$home$sep.config${sep}dtx700_studio';
      return File('$dirPath${sep}qwerty_mapping.json');
    } catch (_) {
      return null;
    }
  }

  void _loadFromDisk() {
    final f = _configFile();
    if (f == null) return;
    try {
      if (!f.existsSync()) return;
      final decoded = jsonDecode(f.readAsStringSync());
      if (decoded is Map<String, dynamic>) {
        final rawMap = decoded['keyToZone'];
        if (rawMap is Map) {
          final parsed = <String, String>{};
          rawMap.forEach((k, v) {
            final norm = _normalizeKey('$k');
            if (norm != null && v is String && v.isNotEmpty) {
              parsed[norm] = v;
            }
          });
          if (parsed.isNotEmpty) {
            _keyToZone = parsed;
          }
        }
        if (decoded['enabled'] is bool) {
          _enabled = decoded['enabled'] as bool;
        }
        if (decoded['keyVelocity'] is int) {
          _keyVelocity = (decoded['keyVelocity'] as int).clamp(1, 127);
        }
        if (decoded['randomizeVelocity'] is bool) {
          _randomizeVelocity = decoded['randomizeVelocity'] as bool;
        }
      }
    } catch (_) {
      // Ignore corrupt or inaccessible preferences file.
    }
  }

  void _saveToDisk() {
    final f = _configFile();
    if (f == null) return;
    try {
      f.parent.createSync(recursive: true);
      f.writeAsStringSync(
        const JsonEncoder.withIndent('  ').convert(<String, Object>{
          'enabled': _enabled,
          'keyVelocity': _keyVelocity,
          'randomizeVelocity': _randomizeVelocity,
          'keyToZone': _keyToZone,
        }),
      );
    } catch (_) {
      // Ignore read-only filesystem / test sandbox errors.
    }
  }
}
