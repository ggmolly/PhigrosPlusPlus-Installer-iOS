#import <Foundation/Foundation.h>

// whether version a ("4.1.0.1", "1.3.0-beta.2") comes after b, a beta coming before its release
BOOL newer(NSString *a, NSString *b);

extern NSString *const LIBRARY, *const DISCORD;

/** a Phigros++ release: its version, the game versions it runs on and the libraries to patch each with */
@interface Release : NSObject
@property(nonatomic, readonly) NSString *version;
@property(nonatomic, readonly) int native; // mod/phigrospp/NATIVE: a release with the same one only changes lua, updated in game
@property(nonatomic, readonly) NSArray<NSString *> *games;

/** the latest release of a channel, from github */
+ (instancetype)latest:(BOOL)beta error:(NSError **)error;
/** the release the installer was built with, for when github can't be reached */
+ (instancetype)builtIn;
/** the release a patched game's library is from, nil when it isn't one */
+ (instancetype)ofLibrary:(NSString *)path;
/**
 * what goes in a version of the game, by file name and checked against the release key: LIBRARY, and DISCORD when it's
 * downloaded, as the built-in release comes without it
 */
- (NSDictionary<NSString *, NSData *> *)librariesFor:(NSString *)game error:(NSError **)error;
@end
