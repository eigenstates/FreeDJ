#import "AudioUnitHelper.h"

// Stub — FreeDJGetAudioUnit is no longer needed since NSSound.playbackDeviceIdentifier
// is used for cue output device selection instead.
AudioUnit FreeDJGetAudioUnit(AVAudioNode *node) {
    (void)node;
    return NULL;
}
