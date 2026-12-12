#import <AVFoundation/AVFoundation.h>
#import <AudioToolbox/AudioToolbox.h>

/// Returns the underlying AudioUnit from any AVAudioNode.
/// AVAudioNode.audioUnit is NS_SWIFT_UNAVAILABLE so this Objective-C helper
/// bridges that gap without any unsafe runtime tricks.
NS_ASSUME_NONNULL_BEGIN

AudioUnit FreeDJGetAudioUnit(AVAudioNode *node);

typedef struct FreeDJPeakAccumulator FreeDJPeakAccumulator;
FreeDJPeakAccumulator *FreeDJPeakAccumulatorCreate(void);
void FreeDJPeakAccumulatorDestroy(FreeDJPeakAccumulator *accumulator);
void FreeDJPeakAccumulatorStore(FreeDJPeakAccumulator *accumulator, float peak);
float FreeDJPeakAccumulatorTake(FreeDJPeakAccumulator *accumulator);

NS_ASSUME_NONNULL_END
