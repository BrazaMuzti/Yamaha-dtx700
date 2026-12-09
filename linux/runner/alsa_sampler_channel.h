#ifndef RUNNER_ALSA_SAMPLER_CHANNEL_H_
#define RUNNER_ALSA_SAMPLER_CHANNEL_H_

#include <flutter_linux/flutter_linux.h>

// Registers the native low-latency polyphonic ALSA/PipeWire WAV sampler
// engine on MethodChannel("dtx700_studio/sampler").
// Returns an opaque handle that must be freed via alsa_sampler_channel_dispose.
void* alsa_sampler_channel_register(FlBinaryMessenger* messenger);

void alsa_sampler_channel_dispose(void* handle);

#endif  // RUNNER_ALSA_SAMPLER_CHANNEL_H_
