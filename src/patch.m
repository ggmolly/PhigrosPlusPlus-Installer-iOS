#import <spawn.h>
#import <sys/wait.h>
#import "draw.h"
#import "patch.h"

NSString *const GAME = @"games.Pigeon.Phigros", *const PLUS = @"sh.molly.phigrosplusplus";
// made by package/postinst for the installer to write in, as jailbreaks show the apps of this folder
static NSString *const COPY = @"/var/jb/Applications/Phigros++.app";
static NSString *const FRAMEWORKS = @"Frameworks";
// what the copy's Info.plist calls the game's save, for tweak.m
static NSString *const SAVE = @"PHIGROSPP_GAME_SAVE";

@interface LSApplicationProxy : NSObject
+ (instancetype)applicationProxyForIdentifier:(NSString *)identifier;
@property(readonly) NSURL *bundleURL, *dataContainerURL;
@end

@interface LSApplicationWorkspace : NSObject
+ (instancetype)defaultWorkspace;
- (BOOL)openApplicationWithBundleID:(NSString *)identifier;
@end

NSString *installed(NSString *identifier) {
  LSApplicationProxy *app = [NSClassFromString(@"LSApplicationProxy") applicationProxyForIdentifier:identifier];
  return app.bundleURL.path;
}

static NSDictionary *info(NSString *app) {
  return [NSDictionary dictionaryWithContentsOfFile:[app stringByAppendingPathComponent:@"Info.plist"]];
}

NSString *versionOf(NSString *identifier) {
  NSString *app = installed(identifier);
  return app ? info(app)[@"CFBundleShortVersionString"] : nil;
}

BOOL elsewhere(void) {
  NSString *app = installed(PLUS);
  return app && ![app.stringByResolvingSymlinksInPath isEqual:COPY.stringByResolvingSymlinksInPath];
}

Release *patched(void) {
  NSString *app = installed(PLUS);
  return app ? [Release ofLibrary:[NSString pathWithComponents:@[ app, FRAMEWORKS, LIBRARY ]]] : nil;
}

BOOL hasDiscord(void) {
  NSString *app = installed(PLUS);
  return app && [NSFileManager.defaultManager fileExistsAtPath:[NSString pathWithComponents:@[ app, FRAMEWORKS, DISCORD ]]];
}

// the game's save, in the form sandboxes know it by (/private/var/...), empty when it has none
static NSString *gameSave(void) {
  LSApplicationProxy *app = [NSClassFromString(@"LSApplicationProxy") applicationProxyForIdentifier:GAME];
  char data[PATH_MAX];
  if (!app.dataContainerURL || !realpath(app.dataContainerURL.fileSystemRepresentation, data)) return @"";
  return [NSString stringWithFormat:@"%s/Library/Preferences/%@.plist", data, GAME];
}

BOOL readsSave(void) {
  return [info(installed(PLUS))[SAVE] isEqual:gameSave()];
}

void launch(NSString *identifier) {
  [[NSClassFromString(@"LSApplicationWorkspace") defaultWorkspace] openApplicationWithBundleID:identifier];
}

static NSError *failure(NSString *why) {
  return [NSError errorWithDomain:@"phigros++" code:1 userInfo:@{NSLocalizedDescriptionKey : why}];
}

// the command ends with the file it works on. what it writes to stderr is the only word of why it failed
static BOOL run(NSArray<NSString *> *command, NSError **error) {
  char *arguments[8] = {0};
  for (NSUInteger i = 0; i < command.count; i++) arguments[i] = (char *)command[i].fileSystemRepresentation;
  NSString *name = command[0].lastPathComponent, *file = command.lastObject.lastPathComponent;
  NSPipe *said = [NSPipe pipe];
  posix_spawn_file_actions_t actions;
  posix_spawn_file_actions_init(&actions);
  posix_spawn_file_actions_adddup2(&actions, said.fileHandleForWriting.fileDescriptor, STDERR_FILENO);
  pid_t pid;
  int status, refused = posix_spawn(&pid, arguments[0], &actions, NULL, arguments, NULL);
  posix_spawn_file_actions_destroy(&actions);
  [said.fileHandleForWriting closeFile];
  if (refused) {
    *error = failure([NSString stringWithFormat:@"iOS didn't run %@: %s", name, strerror(refused)]);
    return NO;
  }
  NSString *why = [[NSString alloc] initWithData:[said.fileHandleForReading readDataToEndOfFile] encoding:NSUTF8StringEncoding];
  waitpid(pid, &status, 0);
  if (!status) return YES;
  BOOL killed = WIFSIGNALED(status);
  why = [NSString stringWithFormat:@"%@ %@ (%d) on %@\n%@", name, killed ? @"was killed" : @"failed",
                                   killed ? WTERMSIG(status) : WEXITSTATUS(status), file, why];
  *error = failure([why stringByTrimmingCharactersInSet:NSCharacterSet.newlineCharacterSet]);
  return NO;
}

// in parts, as the game has files of hundreds of MB and the bar follows them
static BOOL copy(NSString *from, NSString *to, void (^wrote)(size_t size), NSError **error) {
  NSInputStream *in = [NSInputStream inputStreamWithFileAtPath:from];
  NSOutputStream *out = [NSOutputStream outputStreamToFileAtPath:to append:NO];
  [in open];
  [out open];
  NSMutableData *buffer = [NSMutableData dataWithLength:1 << 20];
  NSInteger size;
  while ((size = [in read:buffer.mutableBytes maxLength:buffer.length]) > 0) {
    for (NSInteger done = 0, part; done < size; done += part)
      if ((part = [out write:(uint8_t *)buffer.bytes + done maxLength:size - done]) <= 0) {
        *error = out.streamError ?: failure(@"the disk is full");
        return NO;
      }
    wrote(size);
  }
  [out close];
  if (size) *error = in.streamError;
  NSNumber *mode = [NSFileManager.defaultManager attributesOfItemAtPath:from error:nil][NSFilePosixPermissions];
  return !size && [NSFileManager.defaultManager setAttributes:@{NSFilePosixPermissions : mode} ofItemAtPath:to error:error];
}

static BOOL emptyCopy(NSError **error) {
  NSFileManager *files = NSFileManager.defaultManager;
  for (NSString *name in [files contentsOfDirectoryAtPath:COPY error:error])
    if (![files removeItemAtPath:[COPY stringByAppendingPathComponent:name] error:error]) return NO;
  return YES;
}

static BOOL copyGame(NSString *game, NSString *executable, void (^progress)(double fraction), NSError **error) {
  NSFileManager *files = NSFileManager.defaultManager;
  NSArray<NSString *> *paths = [files subpathsOfDirectoryAtPath:game error:error];
  if (!paths) return NO;
  unsigned long long total = 0;
  for (NSString *path in paths) total += [files attributesOfItemAtPath:[game stringByAppendingPathComponent:path] error:nil].fileSize;
  __block unsigned long long done = 0;
  for (NSString *path in paths) {
    NSString *from = [game stringByAppendingPathComponent:path], *to = [COPY stringByAppendingPathComponent:path];
    BOOL folder, ok;
    [files fileExistsAtPath:from isDirectory:&folder];
    if (folder) ok = [files createDirectoryAtPath:to withIntermediateDirectories:YES attributes:nil error:error];
    // left for fill, an unfinished copy being no app without them
    else if ([path isEqual:@"Info.plist"] || [path isEqual:executable]) ok = YES;
    else ok = copy(from, to, ^(size_t size) { progress((double)(done += size) / total); }, error);
    if (!ok) return NO;
  }
  return YES;
}

// the home screen icon at every size ios asks for. the game's own comes from Assets.car, a compiled catalog, so
// CFBundleIconName goes and ios uses these files instead (mod/scripts/ipa.ts)
static BOOL drawIcons(NSString *game, NSMutableDictionary *info, NSError **error) {
  // the app store may leave the ipad's out on an iphone
  UIImage *icon = [UIImage imageWithContentsOfFile:[game stringByAppendingPathComponent:@"AppIcon76x76@2x~ipad.png"]]
               ?: [UIImage imageWithContentsOfFile:[game stringByAppendingPathComponent:@"AppIcon60x60@2x.png"]];
  NSDictionary<NSString *, NSNumber *> *sizes = @{
    @"AppIcon60x60@2x.png" : @120, @"AppIcon60x60@3x.png" : @180,
    @"AppIcon76x76@2x~ipad.png" : @152, @"AppIcon83.5x83.5@2x~ipad.png" : @167 };
  for (NSString *name in sizes)
    if (![badged(icon, sizes[name].doubleValue) writeToFile:[COPY stringByAppendingPathComponent:name] options:0 error:error]) return NO;
  info[@"CFBundleIcons"] = @{@"CFBundlePrimaryIcon" : @{@"CFBundleIconFiles" : @[ @"AppIcon60x60" ]}};
  info[@"CFBundleIcons~ipad"] = @{@"CFBundlePrimaryIcon" : @{@"CFBundleIconFiles" : @[ @"AppIcon60x60", @"AppIcon76x76", @"AppIcon83.5x83.5" ]}};
  return YES;
}

static BOOL fill(NSDictionary<NSString *, NSData *> *libraries, void (^progress)(NSString *step, double fraction), NSError **error) {
  NSString *game = installed(GAME), *save = gameSave();
  NSMutableDictionary *plist = [info(game) mutableCopy];
  NSString *name = plist[@"CFBundleExecutable"], *executable = [COPY stringByAppendingPathComponent:name];
  NSString *fresh = [executable stringByAppendingString:@".new"];
  if (!copyGame(game, name, ^(double fraction) { progress(@"Copying Phigros", fraction); }, error)) return NO;

  progress(@"Installing…", 1);
  [plist addEntriesFromDictionary:@{
    @"CFBundleIdentifier" : PLUS,
    @"CFBundleDisplayName" : @"Phigros++",
    SAVE : save,
    @"UIFileSharingEnabled" : @YES, // Documents/phigros++ in the Files app, to add mods and charts
    @"LSSupportsOpeningDocumentsInPlace" : @YES,
    @"CADisableMinimumFrameDurationOnPhone" : @YES, // 120 Hz on iphones that have it
    // the discord app comes back with discord-<the application of phigros.tools' bot>, and the sdk asks ios whether
    // that app is installed
    @"CFBundleURLTypes" : @[ @{@"CFBundleURLName" : @"Phigros++", @"CFBundleURLSchemes" : @[ @"phigrospp", @"discord-1581744158765220013" ]} ],
    @"LSApplicationQueriesSchemes" : [plist[@"LSApplicationQueriesSchemes"] ?: @[] arrayByAddingObject:@"discord"],
  }];
  for (NSString *file in libraries) {
    NSString *library = [NSString pathWithComponents:@[ COPY, FRAMEWORKS, file ]];
    if (!([libraries[file] writeToFile:library options:0 error:error] &&
          run(@[ @"/var/jb/usr/bin/ldid", @"-S", library ], error))) return NO;
  }
  // of the other apps' data, the copy reads the game's save only
  NSString *entitlements = [NSTemporaryDirectory() stringByAppendingPathComponent:@"copy.plist"];
  NSMutableDictionary *rights = [NSMutableDictionary dictionaryWithContentsOfFile:[NSBundle.mainBundle pathForResource:@"copy.plist" ofType:nil]];
  if (save.length) rights[@"com.apple.security.exception.files.absolute-path.read-only"] = @[ save ];
  // ios keeps an app's data by the name in its signature: with the game's, the copy would open the game's save, so it
  // only gets the executable's name once signed
  if (!(drawIcons(game, plist, error) &&
        copy([game stringByAppendingPathComponent:name], fresh, ^(__unused size_t size) {}, error) &&
        [rights writeToURL:[NSURL fileURLWithPath:entitlements] error:error] &&
        run(@[ @"/var/jb/usr/bin/ldid", [@"-I" stringByAppendingString:PLUS], [@"-S" stringByAppendingString:entitlements], fresh ], error) &&
        [NSFileManager.defaultManager moveItemAtPath:fresh toPath:executable error:error] &&
        [plist writeToURL:[NSURL fileURLWithPath:[COPY stringByAppendingPathComponent:@"Info.plist"]] error:error] &&
        run(@[ @"/var/jb/usr/bin/uicache", @"-p", COPY ], error))) return NO;
  if (installed(PLUS)) return YES; // uicache says it's fine even when ios refused the app
  *error = failure(@"iOS didn't take the app");
  return NO;
}

BOOL patch(Release *release, void (^progress)(NSString *step, double fraction), NSError **error) {
  progress([@"Downloading Phigros++ " stringByAppendingString:release.version], 0);
  NSDictionary *libraries = [release librariesFor:versionOf(GAME) error:error];
  if (!libraries || !emptyCopy(error)) return NO;
  if (fill(libraries, progress, error)) return YES;
  emptyCopy(NULL);
  return NO;
}
