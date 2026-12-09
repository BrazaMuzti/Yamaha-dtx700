// Permanent Embedded Transport Bar (Play / Stop / Rec)
// Placed cleanly at the top of `Song` and `Pad Song / Phrase Trigger` pages
// so transport controls stay always visible and never pop up as a floating
// overlay blocking the bottom of the screen.

import 'package:flutter/material.dart';

import '../models/dtx700_state.dart';
import '../theme/dtx_touch_theme.dart';

class EmbeddedTransportBar extends StatelessWidget {
  const EmbeddedTransportBar({
    super.key,
    required this.studio,
    this.accentColor = DtxTouchColors.accentDetails,
  });

  final Dtx700StudioController studio;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: studio,
      builder: (context, _) {
        final br = studio.backingAndRecorder;
        final playing = studio.moduleSongPlaying ||
            studio.padSongTestActive ||
            br.isBackingPlaying;

        return Container(
          key: const Key('embedded_transport_bar'),
          margin: const EdgeInsets.fromLTRB(12, 10, 12, 6),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: DtxTouchColors.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: br.isRecording
                  ? Colors.redAccent.withValues(alpha: 0.75)
                  : playing
                      ? DtxTouchColors.connectedGreen.withValues(alpha: 0.65)
                      : accentColor.withValues(alpha: 0.45),
              width: 1.2,
            ),
          ),
          child: Wrap(
            spacing: 10,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Icon(
                    br.isRecording
                        ? Icons.fiber_manual_record_rounded
                        : Icons.queue_music_rounded,
                    size: 17,
                    color: br.isRecording
                        ? Colors.redAccent
                        : playing
                            ? DtxTouchColors.connectedGreen
                            : accentColor,
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      br.isRecording
                          ? 'REC ● ${br.recordedEventCount} hits · Song #${studio.song.songNumber.toString().padLeft(2, '0')} ${studio.song.name}'
                          : 'Song #${studio.song.songNumber.toString().padLeft(2, '0')} ${studio.song.name} · ${studio.song.tempo} BPM',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: br.isRecording
                            ? Colors.redAccent
                            : DtxTouchColors.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  FilledButton.icon(
                    key: const Key('embedded_transport_play'),
                    style: FilledButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      backgroundColor: playing
                          ? DtxTouchColors.connectedGreen
                          : accentColor,
                      foregroundColor: const Color(0xFF0A1014),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                    ),
                    onPressed: studio.playModuleSong,
                    icon: const Icon(Icons.play_arrow_rounded, size: 17),
                    label: Text(
                      playing ? 'Playing' : 'Play',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  OutlinedButton.icon(
                    key: const Key('embedded_transport_stop'),
                    style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                    ),
                    onPressed: () {
                      studio.stopPadSongTest();
                      if (br.isBackingPlaying) {
                        studio.toggleBackingTrackPlayback();
                      }
                      if (br.isRecording) {
                        studio.toggleDrumRecording();
                      }
                    },
                    icon: const Icon(Icons.stop_rounded, size: 17),
                    label: const Text(
                      'Stop',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  FilledButton.tonalIcon(
                    key: const Key('embedded_transport_rec'),
                    style: FilledButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      backgroundColor: br.isRecording
                          ? Colors.redAccent
                          : Colors.redAccent.withValues(alpha: 0.16),
                      foregroundColor:
                          br.isRecording ? Colors.white : Colors.redAccent,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                    ),
                    onPressed: () => studio.toggleDrumRecording(),
                    icon: const Icon(
                      Icons.fiber_manual_record_rounded,
                      size: 14,
                    ),
                    label: Text(
                      br.isRecording ? 'Stop Rec' : 'Rec',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}
