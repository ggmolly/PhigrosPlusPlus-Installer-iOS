#import <CommonCrypto/CommonDigest.h>
#import "release.h"

NSString *const LIBRARY = @"libphigrospp.dylib", *const DISCORD = @"libdiscord_partner_sdk.dylib";
static NSString *const RELEASES = @"https://github.com/ggmolly/PhigrosPlusPlus/releases/";
// github's latest release is never a pre-release, so betas are found in the newest releases, as the game does
static NSString *const NEWEST = @"https://api.github.com/repos/ggmolly/PhigrosPlusPlus/releases?per_page=10";
static const NSUInteger SIGNATURE = 64;

// the system's own ed25519 (libcorecrypto), which only swift has a public way to
extern const void *ccsha512_di(void);
extern int cced25519_verify(const void *digest, size_t size, const void *message, const void *signature, const void *key);

// '!' then '"' come before '.', so 1.3.0-beta.1 < 1.3.0 < 1.3.0.1
BOOL newer(NSString *a, NSString *b) {
  NSString * (^key)(NSString *) = ^(NSString *version) {
    return [[version stringByReplacingOccurrencesOfString:@"-" withString:@"!"] stringByAppendingString:@"\""];
  };
  return [key(a) compare:key(b) options:NSNumericSearch | NSLiteralSearch] == NSOrderedDescending;
}

static NSError *failure(NSString *why) {
  return [NSError errorWithDomain:@"phigros++" code:1 userInfo:@{NSLocalizedDescriptionKey : why}];
}

// foundation only says that the file couldn't be opened, which reads as a problem of the device
static NSData *download(NSURL *url, NSError **error) {
  NSError *why;
  NSData *data = [NSData dataWithContentsOfURL:url options:0 error:&why];
  if (!data) *error = [NSError errorWithDomain:@"phigros++" code:1 userInfo:@{
    NSLocalizedDescriptionKey : @"the download failed. Check your connection, then try again.", NSUnderlyingErrorKey : why }];
  return data;
}

static NSData *resource(NSString *name) {
  return [NSData dataWithContentsOfFile:[NSBundle.mainBundle pathForResource:name ofType:nil]];
}

// the public half of the release key, mod/phigrospp/release.pub, is written in hex
static BOOL trusted(NSData *signedPack) {
  const char *hex = [[NSString alloc] initWithData:resource(@"release.pub") encoding:NSUTF8StringEncoding].UTF8String;
  uint8_t key[32];
  for (size_t i = 0; i < sizeof key; i++) sscanf(hex + 2 * i, "%2hhx", &key[i]);
  const uint8_t *bytes = signedPack.bytes;
  return signedPack.length > SIGNATURE &&
         !cced25519_verify(ccsha512_di(), signedPack.length - SIGNATURE, bytes + SIGNATURE, bytes, key);
}

// discord's sdk binds CMCopyDictionaryOfAttachments to libswiftCoreMedia, which older ios (16) doesn't give it from: its
// lazy bind looks it up in every loaded image instead (BIND_SPECIAL_DYLIB_FLAT_LOOKUP), as mod/scripts/ipa.ts does
static NSData *discordSDK(NSURL *url, NSString *sha256, NSError **error) {
  NSMutableData *sdk = [download(url, error) mutableCopy];
  if (!sdk) return nil;
  uint8_t digest[CC_SHA256_DIGEST_LENGTH];
  CC_SHA256(sdk.bytes, (CC_LONG)sdk.length, digest);
  NSMutableString *hex = [NSMutableString string];
  for (size_t i = 0; i < sizeof digest; i++) [hex appendFormat:@"%02x", digest[i]];
  if (![hex isEqual:sha256]) {
    *error = failure(@"the Discord SDK isn't the one this Phigros++ goes with");
    return nil;
  }
  static const char bind[] = "\x18\x40_CMCopyDictionaryOfAttachments";
  NSRange found = [sdk rangeOfData:[NSData dataWithBytes:bind length:sizeof bind] options:0 range:NSMakeRange(0, sdk.length)];
  [sdk replaceBytesInRange:NSMakeRange(found.location, 1) withBytes:"\x3e"];
  return sdk;
}

@implementation Release {
  NSString *_download; // where the release's files are, nil when it's built in
}

// a bundle's first line: "phigros++ <native> <version> <platform>:<game>..."
- (instancetype)initWithLine:(NSString *)line {
  NSArray<NSString *> *words = [line componentsSeparatedByString:@" "];
  if (words.count < 4 || ![words[0] isEqual:@"phigros++"] || !words[1].intValue) return nil;
  self = [super init];
  _native = words[1].intValue;
  _version = words[2];
  NSMutableArray *games = [NSMutableArray array];
  for (NSString *game in words)
    if ([game hasPrefix:@"ios:"]) [games addObject:[game substringFromIndex:4]];
  _games = games;
  return self;
}

+ (instancetype)latest:(BOOL)beta error:(NSError **)error {
  NSString *download = [RELEASES stringByAppendingString:@"latest/download/"];
  if (beta) {
    NSData *data = [NSData dataWithContentsOfURL:[NSURL URLWithString:NEWEST] options:0 error:error];
    NSArray<NSDictionary *> *releases = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:error] : nil;
    if (!releases) return nil;
    NSString *tag = @"v0";
    for (NSDictionary *release in releases)
      if (newer([release[@"tag_name"] substringFromIndex:1], [tag substringFromIndex:1])) tag = release[@"tag_name"];
    download = [NSString stringWithFormat:@"%@download/%@/", RELEASES, tag];
  }
  NSURL *url = [NSURL URLWithString:[download stringByAppendingString:@"phigrospp.version"]];
  NSString *line = [NSString stringWithContentsOfURL:url encoding:NSUTF8StringEncoding error:error];
  if (!line) return nil;
  Release *release = [[self alloc] initWithLine:[line componentsSeparatedByString:@"\n"][0]];
  if (release) release->_download = download;
  else if (error) *error = failure(@"the release's version can't be read");
  return release;
}

+ (instancetype)builtIn {
  NSString *line = [[NSString alloc] initWithData:resource(@"phigrospp.version") encoding:NSUTF8StringEncoding];
  return [[self alloc] initWithLine:[line componentsSeparatedByString:@"\n"][0]];
}

+ (instancetype)ofLibrary:(NSString *)path {
  NSData *library = [NSData dataWithContentsOfFile:path options:NSDataReadingMappedIfSafe error:nil];
  NSData *magic = [@"phigros++ " dataUsingEncoding:NSUTF8StringEncoding];
  NSData *end = [@"\n" dataUsingEncoding:NSUTF8StringEncoding];
  Release *release;
  for (NSUInteger at = 0; library && !release;) {
    NSRange found = [library rangeOfData:magic options:0 range:NSMakeRange(at, library.length - at)];
    if (found.location == NSNotFound) break;
    at = NSMaxRange(found);
    NSRange stop = [library rangeOfData:end options:0 range:NSMakeRange(at, library.length - at)];
    if (stop.location == NSNotFound) break;
    NSData *line = [library subdataWithRange:NSMakeRange(found.location, stop.location - found.location)];
    release = [[self alloc] initWithLine:[[NSString alloc] initWithData:line encoding:NSUTF8StringEncoding]];
  }
  return release;
}

// what mod/scripts/build-ios.ts packed, behind its signature: a "phigros++ ios 2 <version>" line, then
// "<name>\n<size>\n<bytes>" per file, the libraries being named by their game's version and "discord" being the sha256
// of the sdk next to the pack
- (NSDictionary<NSString *, NSData *> *)librariesFor:(NSString *)game error:(NSError **)error {
  NSURL *url = [NSURL URLWithString:[_download stringByAppendingString:@"phigrospp.ios"]];
  NSData *pack = _download ? download(url, error) : resource(@"phigrospp.ios");
  if (!pack) return nil;
  if (!trusted(pack)) {
    *error = failure(@"the release isn't signed by the release key");
    return nil;
  }
  __block NSUInteger at = SIGNATURE;
  NSString * (^line)(void) = ^{
    const char *start = (const char *)pack.bytes + at;
    const char *end = memchr(start, '\n', pack.length - at);
    at += end - start + 1;
    return [[NSString alloc] initWithBytes:start length:end - start encoding:NSUTF8StringEncoding];
  };
  if (![line() isEqual:[@"phigros++ ios 2 " stringByAppendingString:_version]]) {
    *error = failure(@"the release is for a newer installer");
    return nil;
  }
  NSData *library, *sha256;
  while (at < pack.length) {
    NSString *name = line();
    NSUInteger size = line().integerValue;
    if ([name isEqual:game]) library = [pack subdataWithRange:NSMakeRange(at, size)];
    if ([name isEqual:@"discord"]) sha256 = [pack subdataWithRange:NSMakeRange(at, size)];
    at += size;
  }
  if (!library) {
    *error = failure([NSString stringWithFormat:@"Phigros++ %@ doesn't run on Phigros %@", _version, game]);
    return nil;
  }
  if (!_download) return @{LIBRARY : library};
  NSData *sdk = discordSDK([NSURL URLWithString:[_download stringByAppendingString:DISCORD]],
                           [[NSString alloc] initWithData:sha256 encoding:NSUTF8StringEncoding], error);
  return sdk ? @{LIBRARY : library, DISCORD : sdk} : nil;
}

@end
