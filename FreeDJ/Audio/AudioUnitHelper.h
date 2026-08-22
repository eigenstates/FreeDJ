#import <AVFoundation/AVFoundation.h>
#import <AudioToolbox/AudioToolbox.h>

/// Returns the underlying AudioUnit from any AVAudioNode.
/// AVAudioNode.audioUnit is NS_SWIFT_UNAVAILABLE so this Objective-C helper
/// bridges that gap without any unsafe runtime tricks.
NS_ASSUME_NONNULL_BEGIN

AudioUnit FreeDJGetAudioUnit(AVAudioNode *node);

NS_ASSUME_NONNULL_END
