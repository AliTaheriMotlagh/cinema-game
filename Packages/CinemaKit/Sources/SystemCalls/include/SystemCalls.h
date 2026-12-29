#import <AVFAudio/AVFAudio.h>

NS_ASSUME_NONNULL_BEGIN

/// Starts a player. NO when the sound system could not.
///
/// The system stops an engine on a thread of its own whenever it likes: a call comes in, another app takes the speaker,
/// headphones are pulled out. Between asking whether the engine runs and starting a player there is always a moment, and a
/// player that starts in it raises an exception that Swift cannot catch and that closes the game. Here it is caught.
BOOL SystemStartPlayer(AVAudioPlayerNode *node) NS_SWIFT_NAME(startPlayer(_:));

/// Starts several players at the same moment, so that the tracks of a film stay together. NO when one of them could not.
BOOL SystemStartTogether(NSArray<AVAudioPlayerNode *> *nodes) NS_SWIFT_NAME(startTogether(_:));

/// Does something with an engine that may raise an exception, such as connecting its parts. NO when it did.
BOOL SystemTry(void (NS_NOESCAPE ^work)(void)) NS_SWIFT_NAME(withoutException(_:));

/// The memory that the system counts against the game, in megabytes. It closes the largest games first.
NSInteger SystemMemoryInUse(void) NS_SWIFT_NAME(memoryInUse());

NS_ASSUME_NONNULL_END
