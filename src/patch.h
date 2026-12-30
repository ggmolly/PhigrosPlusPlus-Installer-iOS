#import "release.h"

extern NSString *const GAME, *const PLUS;

/** where an installed app is, nil when it isn't installed */
NSString *installed(NSString *identifier);
/** whether Phigros++ was installed by something else, from an IPA: ios keeps a single app of that name */
BOOL elsewhere(void);
/** the version an installed app says it is, nil when it isn't installed */
NSString *versionOf(NSString *identifier);
/** whether Phigros++ may read the save of the game installed now: ios moves it when the game is installed again */
BOOL readsSave(void);
/** whether Phigros++ has Discord's SDK, which shows what's played as the player's Discord status */
BOOL hasDiscord(void);
/** where the installed game is and how ios stores its files, for bug reports */
NSString *gameFiles(void);
/** the release Phigros++ was patched with, nil when it isn't installed */
Release *patched(void);
/**
 * copies the installed game as Phigros++, its own app next to it with the ++ on its icon and the release's libraries,
 * and shows it on the home screen. tells how far it is, from 0 to 1
 */
BOOL patch(Release *release, void (^progress)(NSString *step, double fraction), NSError **error);
/** opens an installed app */
void launch(NSString *identifier);
