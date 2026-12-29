#import <Foundation/Foundation.h>
#import <dlfcn.h>
#import <fcntl.h>
#import <os/log.h>

#define FRAMEWORKS "@executable_path/Frameworks/"

// mod/mods/welcome.lua offers to copy the save PHIGROSPP_GAME_SAVE names. it asks for it by making Library/bring-save,
// which goes once the copy is done: unity reads its preferences from there each time, so the game goes on with them
static void bringSave(void) {
  NSString *save = NSBundle.mainBundle.infoDictionary[@"PHIGROSPP_GAME_SAVE"]; // written by patch.m
  if (![NSFileManager.defaultManager isReadableFileAtPath:save]) return;
  setenv("PHIGROSPP_GAME_SAVE", save.fileSystemRepresentation, 1);
  NSString *library = [NSHomeDirectory() stringByAppendingPathComponent:@"Library"];
  NSString *asked = [library stringByAppendingPathComponent:@"bring-save"];
  static dispatch_source_t watch;
  watch = dispatch_source_create(DISPATCH_SOURCE_TYPE_VNODE, open(library.fileSystemRepresentation, O_EVTONLY),
                                 DISPATCH_VNODE_WRITE, dispatch_get_main_queue());
  dispatch_source_set_event_handler(watch, ^{
    if (![NSFileManager.defaultManager fileExistsAtPath:asked]) return;
    // gone when Phigros was removed since, and nothing would then replace the save there is
    NSDictionary *preferences = [NSDictionary dictionaryWithContentsOfFile:save];
    if (preferences) [NSUserDefaults.standardUserDefaults setPersistentDomain:preferences forName:NSBundle.mainBundle.bundleIdentifier];
    [NSFileManager.defaultManager removeItemAtPath:asked error:nil];
  });
  dispatch_resume(watch);
}

// tweaks load before the game's main() loads UnityFramework, where phigros++ looks for il2cpp as it starts
__attribute__((constructor)) static void boot(void) {
  @autoreleasepool {
    bringSave();
  }
  if (!dlopen(FRAMEWORKS "UnityFramework.framework/UnityFramework", RTLD_NOW | RTLD_GLOBAL) ||
      !dlopen(FRAMEWORKS "libphigrospp.dylib", RTLD_NOW))
    os_log_error(OS_LOG_DEFAULT, "phigros++: %{public}s", dlerror());
}
