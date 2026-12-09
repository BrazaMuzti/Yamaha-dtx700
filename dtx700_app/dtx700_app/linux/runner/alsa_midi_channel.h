#ifndef RUNNER_ALSA_MIDI_CHANNEL_H_
#define RUNNER_ALSA_MIDI_CHANNEL_H_

#include <flutter_linux/flutter_linux.h>

// Registers the native Linux MIDI MethodChannel (`dtx700_studio/midi`) and
// EventChannel (`dtx700_studio/midi_rx`) backed by BOTH:
//   1. ALSA Sequencer (`DTX700 Studio` client with persistent IN/OUT ports
//      visible immediately in qpwgraph / PipeWire / aconnect), and
//   2. ALSA RawMIDI (`hw:X,Y,Z`, matching `amidi -l`).
//
// Returns an opaque handle that must be released with
// `alsa_midi_channel_dispose` before application shutdown.
void* alsa_midi_channel_register(FlBinaryMessenger* messenger);

// Stops ALSA Sequencer & RawMIDI reader threads, closes hardware/sequencer
// handles, and frees resources associated with the handle.
void alsa_midi_channel_dispose(void* handle);

#endif  // RUNNER_ALSA_MIDI_CHANNEL_H_
