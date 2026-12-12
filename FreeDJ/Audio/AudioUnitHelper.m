#import "AudioUnitHelper.h"
#include <stdatomic.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

_Static_assert(ATOMIC_INT_LOCK_FREE == 2, "Meter peaks require lock-free atomics");

struct FreeDJPeakAccumulator {
    atomic_uint bits;
};

FreeDJPeakAccumulator *FreeDJPeakAccumulatorCreate(void) {
    FreeDJPeakAccumulator *accumulator = malloc(sizeof(*accumulator));
    if (!accumulator) abort();
    atomic_init(&accumulator->bits, 0);
    return accumulator;
}

void FreeDJPeakAccumulatorDestroy(FreeDJPeakAccumulator *accumulator) {
    free(accumulator);
}

void FreeDJPeakAccumulatorStore(FreeDJPeakAccumulator *accumulator, float peak) {
    if (!(peak > 0)) return;
    unsigned int bits;
    memcpy(&bits, &peak, sizeof(bits));
    unsigned int previous = atomic_load_explicit(&accumulator->bits, memory_order_relaxed);
    // Positive float bit patterns sort in amplitude order.
    while (previous < bits &&
           !atomic_compare_exchange_weak_explicit(&accumulator->bits, &previous, bits,
                                                 memory_order_relaxed, memory_order_relaxed)) {}
}

float FreeDJPeakAccumulatorTake(FreeDJPeakAccumulator *accumulator) {
    unsigned int bits = atomic_exchange_explicit(&accumulator->bits, 0, memory_order_relaxed);
    float peak;
    memcpy(&peak, &bits, sizeof(peak));
    return peak;
}

// Stub — FreeDJGetAudioUnit is no longer needed since NSSound.playbackDeviceIdentifier
// is used for cue output device selection instead.
AudioUnit FreeDJGetAudioUnit(AVAudioNode *node) {
    (void)node;
    return NULL;
}
