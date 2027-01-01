#import <CoreText/CoreText.h>
#import <sys/utsname.h>
#import "draw.h"
#import "patch.h"

// phigros.tools' colours: glass panels and their hairline, text, secondary and faint text, what went well, and the
// game state's
enum : uint32_t {
  PANEL = 0x800A050C, HAIRLINE = 0x1FFFFFFF, INK = 0xFFFFFFFF, MUTED = 0xA8FFFFFF,
  FAINT = 0x66FFFFFF, GLOW = 0xFF8FDCFF, WARN = 0xFFF2C65A, NEGATIVE = 0xFFFF9D94,
};
static NSString *const BETA = @"beta";

// Saira, the typeface of phigros.tools, a variable font: its weight is an axis named by the 4 letters "wght"
static UIFont *saira(CGFloat size, int weight) {
  NSDictionary *axes = @{ @((uint32_t)'wght') : @(weight) };
  return [UIFont fontWithDescriptor:[UIFontDescriptor fontDescriptorWithFontAttributes:@{
                   UIFontDescriptorNameAttribute : @"Saira-Thin", (id)kCTFontVariationAttribute : axes }] size:size];
}

static UILabel *text(NSString *string, CGFloat size, uint32_t colour, int weight) {
  UILabel *label = [UILabel new];
  label.text = string;
  label.font = saira(size, weight);
  label.textColor = argb(colour);
  label.numberOfLines = 0;
  return label;
}

static void glow(UILabel *label, uint32_t colour, CGFloat radius) {
  label.layer.shadowColor = argb(colour).CGColor;
  label.layer.shadowOffset = CGSizeZero;
  label.layer.shadowRadius = radius;
  label.layer.shadowOpacity = 1;
}

static UIStackView *stack(UILayoutConstraintAxis axis, NSArray<UIView *> *views) {
  UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:views];
  stack.axis = axis;
  return stack;
}

static void fill(UIView *outer, UIView *inner, UIEdgeInsets by) {
  inner.translatesAutoresizingMaskIntoConstraints = NO;
  [outer addSubview:inner];
  [NSLayoutConstraint activateConstraints:@[
    [inner.topAnchor constraintEqualToAnchor:outer.topAnchor constant:by.top],
    [inner.leadingAnchor constraintEqualToAnchor:outer.leadingAnchor constant:by.left],
    [outer.bottomAnchor constraintEqualToAnchor:inner.bottomAnchor constant:by.bottom],
    [outer.trailingAnchor constraintEqualToAnchor:inner.trailingAnchor constant:by.right],
  ]];
}

@interface Screen : UIViewController
@end

@implementation Screen {
  UILabel *_game, *_state, *_status, *_percent;
  UITextView *_log;
  NSArray<UIButton *> *_channels;
  NSArray<Slant *> *_picks;
  UIButton *_install;
  Slant *_button;
  Bar *_bar;
  UIStackView *_body, *_main, *_details, *_column;
  UIScrollView *_scroll;
  NSLayoutConstraint *_side;
  NSArray<NSLayoutConstraint *> *_beside;
  NSDate *_started;
  Release *_release; // nil while offline or before github answers: the built-in one is used
  BOOL _busy, _open;
}

- (UIStatusBarStyle)preferredStatusBarStyle {
  return UIStatusBarStyleLightContent;
}

- (BOOL)beta {
  return [NSUserDefaults.standardUserDefaults boolForKey:BETA];
}

- (void)viewDidLoad {
  [super viewDidLoad];
  _started = NSDate.date;
  fill(self.view, [Fog new], UIEdgeInsetsZero);

  // the wordmark glows like the game's logo, the ++ in Phigros++' pink
  UILabel *name = text(@"Phigros", 46, INK, 500), *plus = text(@"++", 24, 0xFFFFE3F2, 700);
  glow(name, 0xFF5CC4FF, 9);
  glow(plus, 0xFFFF4FA8, 7);
  UIStackView *brand = stack(UILayoutConstraintAxisHorizontal, @[ name, plus, [UIView new] ]);
  brand.alignment = UIStackViewAlignmentTop;
  brand.spacing = 3;
  NSString *ours = NSBundle.mainBundle.infoDictionary[@"CFBundleShortVersionString"];
  UILabel *subtitle = text([@"Installer " stringByAppendingString:ours], 15, MUTED, 400);

  _game = text(@"", 22, INK, 400);
  _state = text(@"", 15, MUTED, 400);
  Slant *card = [[Slant alloc] initWithColour:PANEL outline:HAIRLINE];
  fill(card, stack(UILayoutConstraintAxisVertical, @[ _game, _state ]), UIEdgeInsetsMake(16, 34, 18, 34));

  // the channel, as the game's Updates channel: Stable follows the latest release, Beta the highest of the newest
  NSMutableArray *channels = [NSMutableArray array], *picks = [NSMutableArray array];
  for (NSString *title in @[ @"Stable", @"Beta" ]) {
    UIButton *channel = [UIButton buttonWithType:UIButtonTypeCustom];
    [channel setTitle:title forState:UIControlStateNormal];
    channel.titleLabel.font = saira(15, 500);
    channel.tag = channels.count;
    [channel addTarget:self action:@selector(choose:) forControlEvents:UIControlEventTouchUpInside];
    Slant *pick = [[Slant alloc] initWithColour:PANEL outline:HAIRLINE];
    pick.userInteractionEnabled = NO;
    [channel insertSubview:pick atIndex:0];
    pick.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [channel.heightAnchor constraintEqualToConstant:44].active = YES;
    [channels addObject:channel];
    [picks addObject:pick];
  }
  _channels = channels;
  _picks = picks;
  UIStackView *picker = stack(UILayoutConstraintAxisHorizontal, channels);
  picker.distribution = UIStackViewDistributionFillEqually;

  _install = [UIButton buttonWithType:UIButtonTypeSystem];
  _install.titleLabel.font = saira(18, 500);
  _install.tintColor = UIColor.blackColor;
  [_install addTarget:self action:@selector(tapped) forControlEvents:UIControlEventTouchUpInside];
  _button = [[Slant alloc] initWithColour:INK outline:0];
  fill(_button, _install, UIEdgeInsetsZero);
  [_button.heightAnchor constraintEqualToConstant:58].active = YES;

  // what's happening, with how far the install is at its end, over the bar
  _status = text(@"", 15, INK, 400);
  _percent = text(@"", 30, INK, 300);
  [_percent setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
  [_percent setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
  UIStackView *progress = stack(UILayoutConstraintAxisHorizontal, @[ _status, _percent ]);
  progress.alignment = UIStackViewAlignmentLastBaseline;
  _bar = [Bar new];
  _bar.alpha = 0;
  [_bar.heightAnchor constraintEqualToConstant:8].active = YES;

  _main = stack(UILayoutConstraintAxisVertical, @[ brand, subtitle, card, picker, _button, progress, _bar ]);
  [_main setCustomSpacing:2 afterView:brand];
  [_main setCustomSpacing:26 afterView:subtitle];
  [_main setCustomSpacing:12 afterView:card];
  [_main setCustomSpacing:18 afterView:picker];
  [_main setCustomSpacing:18 afterView:_button];
  [_main setCustomSpacing:8 afterView:progress];

  _log = [UITextView new];
  _log.editable = NO;
  _log.font = [UIFont monospacedSystemFontOfSize:11 weight:UIFontWeightRegular];
  _log.textColor = argb(MUTED);
  _log.backgroundColor = argb(PANEL);
  _log.layer.borderColor = argb(HAIRLINE).CGColor;
  _log.layer.borderWidth = 1 / UIScreen.mainScreen.scale;
  _log.textContainerInset = UIEdgeInsetsMake(12, 10, 12, 10);
  [_log.heightAnchor constraintGreaterThanOrEqualToConstant:140].active = YES;
  _details = stack(UILayoutConstraintAxisVertical, @[ text(@"Details", 13, MUTED, 500), _log ]);
  _details.spacing = 8;

  UILabel *notice = text(@"Phigros++ is an unofficial mod, not affiliated with or endorsed by Pigeon Games.", 13, FAINT, 400);
  _body = stack(UILayoutConstraintAxisVertical, @[ _main, _details ]);
  _column = stack(UILayoutConstraintAxisVertical, @[ _body, notice, [self links] ]);
  [_column setCustomSpacing:16 afterView:_body];
  [_column setCustomSpacing:6 afterView:notice];

  // pulling the screen down checks for a release again
  _scroll = [UIScrollView new];
  _scroll.alwaysBounceVertical = YES;
  _scroll.refreshControl = [UIRefreshControl new];
  _scroll.refreshControl.tintColor = argb(MUTED);
  [_scroll.refreshControl addTarget:self action:@selector(pulled) forControlEvents:UIControlEventValueChanged];
  fill(self.view, _scroll, UIEdgeInsetsZero);
  _column.translatesAutoresizingMaskIntoConstraints = NO;
  [_scroll addSubview:_column];
  UILayoutGuide *safe = self.view.safeAreaLayoutGuide, *inside = _scroll.contentLayoutGuide;
  _side = [_column.widthAnchor constraintEqualToConstant:0];
  _beside = @[
    [_main.widthAnchor constraintEqualToAnchor:_details.widthAnchor],
    [_details.heightAnchor constraintEqualToAnchor:_body.heightAnchor],
  ];
  [NSLayoutConstraint activateConstraints:@[
    [_column.topAnchor constraintEqualToAnchor:inside.topAnchor constant:24],
    [_column.bottomAnchor constraintEqualToAnchor:inside.bottomAnchor constant:-20],
    [_column.centerXAnchor constraintEqualToAnchor:_scroll.frameLayoutGuide.centerXAnchor],
    [_column.heightAnchor constraintGreaterThanOrEqualToAnchor:safe.heightAnchor constant:-44],
    [inside.widthAnchor constraintEqualToAnchor:_scroll.frameLayoutGuide.widthAnchor],
    _side,
  ]];

  // everything comes up in turn. the button keeps its own alpha, which says whether it can be tapped
  NSArray<UIView *> *entering = @[ brand, subtitle, card, picker, _button, progress, _details, notice, _column.arrangedSubviews[2] ];
  for (NSUInteger i = 0; i < entering.count; i++) {
    UIView *view = entering[i];
    view.transform = CGAffineTransformMakeTranslation(0, 22);
    if (view != _button) view.alpha = 0;
    UICubicTimingParameters *ease = [[UICubicTimingParameters alloc] initWithControlPoint1:CGPointMake(0.16, 1) controlPoint2:CGPointMake(0.3, 1)];
    UIViewPropertyAnimator *rise = [[UIViewPropertyAnimator alloc] initWithDuration:0.7 timingParameters:ease];
    [rise addAnimations:^{
      view.transform = CGAffineTransformIdentity;
      if (view != self->_button) view.alpha = 1;
    }];
    [rise startAnimationAfterDelay:0.08 + i * 0.07];
  }

  [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(refresh) name:UIApplicationWillEnterForegroundNotification object:nil];
  [self environment];
  [self refresh];
  [self check:NO];
}

- (UIView *)links {
  NSArray *links = @[
    @[ @"phigros.tools", @"https://phigros.tools" ],
    @[ @"Phigros++ on GitHub", @"https://github.com/ggmolly/PhigrosPlusPlus" ],
    @[ @"phigros.tools on GitHub", @"https://github.com/ggmolly/phigros-tools" ],
  ];
  NSDictionary *plain = @{ NSFontAttributeName : saira(15, 400), NSForegroundColorAttributeName : argb(MUTED) };
  NSMutableAttributedString *line = [NSMutableAttributedString new];
  for (NSArray<NSString *> *link in links) {
    if (line.length) [line appendAttributedString:[[NSAttributedString alloc] initWithString:@"  ·  " attributes:plain]];
    NSMutableDictionary *linked = [plain mutableCopy];
    linked[NSLinkAttributeName] = [NSURL URLWithString:link[1]];
    [line appendAttributedString:[[NSAttributedString alloc] initWithString:link[0] attributes:linked]];
  }
  UITextView *view = [UITextView new];
  view.attributedText = line;
  view.linkTextAttributes = @{ NSForegroundColorAttributeName : argb(INK), NSUnderlineStyleAttributeName : @(NSUnderlineStyleSingle) };
  view.editable = view.scrollEnabled = NO;
  view.backgroundColor = UIColor.clearColor;
  view.textContainerInset = UIEdgeInsetsZero;
  view.textContainer.lineFragmentPadding = 0;
  return view;
}

// a wide screen (a tablet held sideways) puts the details beside the installer, a narrow one under it. either way the
// content stays readable: centred, and no wider than it needs
- (void)viewDidLayoutSubviews {
  [super viewDidLayoutSubviews];
  CGSize size = self.view.bounds.size;
  BOOL wide = size.width >= 840 && size.width > size.height;
  _side.constant = MIN(size.width - 48, wide ? 1080 : 640);
  _body.axis = wide ? UILayoutConstraintAxisHorizontal : UILayoutConstraintAxisVertical;
  _body.alignment = wide ? UIStackViewAlignmentCenter : UIStackViewAlignmentFill;
  _body.spacing = wide ? 44 : 24;
  for (NSLayoutConstraint *constraint in _beside) constraint.active = wide;
}

- (void)log:(NSString *)line {
  NSString *stamped = [NSString stringWithFormat:@"%7.1fs %@\n", -_started.timeIntervalSinceNow, line];
  dispatch_async(dispatch_get_main_queue(), ^{
    self->_log.text = [self->_log.text stringByAppendingString:stamped];
    [self->_log scrollRangeToVisible:NSMakeRange(self->_log.text.length - 1, 1)];
  });
}

// what a bug report needs, shown on screen so a screenshot carries it
- (void)environment {
  struct utsname device;
  uname(&device);
  [self log:[NSString stringWithFormat:@"installer %@, %s, iOS %@", NSBundle.mainBundle.infoDictionary[@"CFBundleShortVersionString"],
                                       device.machine, UIDevice.currentDevice.systemVersion]];
  [self log:[NSString stringWithFormat:@"phigros %@, phigros++ %@%@", versionOf(GAME) ?: @"not installed",
                                       versionOf(PLUS) ?: @"not installed", elsewhere() ? @" from an IPA" : @""]];
  NSNumber *space;
  [[NSURL fileURLWithPath:NSBundle.mainBundle.bundlePath] getResourceValue:&space forKey:NSURLVolumeAvailableCapacityKey error:nil];
  [self log:[NSString stringWithFormat:@"free %.1f GB", space.doubleValue / 1e9]];
}

- (void)choose:(UIButton *)channel {
  if (_busy || channel.tag == self.beta) return;
  [NSUserDefaults.standardUserDefaults setBool:channel.tag forKey:BETA];
  _release = nil;
  [self refresh];
  [self check:NO];
}

- (void)pulled {
  [self check:YES];
}

// asks github for the channel's latest release, at launch, when the channel changes and when the screen is pulled down
// (pulled says so on screen). an answer for the channel left is dropped
- (void)check:(BOOL)pulled {
  BOOL beta = self.beta;
  dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
    NSError *error;
    Release *release = [Release latest:beta error:&error];
    [self log:release ? [NSString stringWithFormat:@"%@ release %@ for phigros %@", beta ? @"Beta" : @"Stable", release.version,
                                                   [release.games componentsJoinedByString:@" "]]
                      : [@"no release, using the built-in patch: " stringByAppendingString:error.localizedDescription]];
    dispatch_async(dispatch_get_main_queue(), ^{
      [self->_scroll.refreshControl endRefreshing];
      if (beta != self.beta || self->_busy) return;
      self->_release = release;
      if (pulled) [self say:release ? [@"Latest Phigros++: " stringByAppendingString:release.version]
                                    : @"Couldn't reach GitHub, the built-in patch is used" in:INK];
      [self refresh];
    });
  });
}

- (void)say:(NSString *)line in:(uint32_t)colour {
  _status.text = line;
  _status.textColor = argb(colour);
}

- (void)enable:(BOOL)on {
  _install.enabled = on;
  _button.alpha = on ? 1 : 0.35;
}

// the button installs, updates (a new patch, or the game was updated) or opens an up to date Phigros++
- (void)refresh {
  for (UIButton *channel in _channels) {
    BOOL picked = channel.tag == self.beta;
    _picks[channel.tag].hidden = !picked;
    [channel setTitleColor:argb(picked ? INK : MUTED) forState:UIControlStateNormal];
  }
  NSString *version = versionOf(GAME);
  if (!version) {
    _game.text = @"Phigros isn't installed";
    _state.text = @"Get it from the App Store first, then come back here.";
    _state.textColor = argb(WARN);
    [_install setTitle:@"Install Phigros++  →" forState:UIControlStateNormal];
    return [self enable:NO];
  }
  Release *release = _release ?: Release.builtIn, *ours = patched();
  BOOL supported = [release.games containsObject:version], other = elsewhere();
  _game.text = [@"Phigros " stringByAppendingString:version];
  _state.text = !supported ? (newer(release.games.lastObject, version) ? @"Update Phigros from the App Store first"
                                                                       : @"Not supported by this Phigros++ yet")
                : other    ? @"Your Phigros++ was installed from an IPA. Delete it to install this one. Its data goes with it: "
                             @"to keep your save, turn on \"Sync to phigros.tools\" in it first and write down the 16 words."
                : _release ? [@"Supported by Phigros++ " stringByAppendingString:release.version]
                           : @"Supported";
  _state.textColor = argb(supported && !other ? GLOW : WARN);
  // lua updates arrive in game, so only a new game or native version calls for patching again. a newer Phigros++ (a
  // beta, with Stable picked) goes back to the channel's release, never to the built-in one because github is away
  NSString *from = versionOf(PLUS);
  BOOL ahead = !_release && ours && newer(ours.version, release.version);
  _open = other || ([version isEqual:from] && (ahead || ours.native == release.native) && readsSave() && (!_release || hasDiscord()));
  BOOL back = !_open && ours && _release && newer(ours.version, release.version);
  NSString *title = _open ? @"Open Phigros++" : back ? [@"Go back to Phigros++ " stringByAppendingString:release.version]
                    : from ? @"Update Phigros++" : @"Install Phigros++";
  [_install setTitle:[title stringByAppendingString:@"  →"] forState:UIControlStateNormal];
  [self enable:!_busy && (_open || supported)];
}

- (void)tapped {
  if (_open) return launch(PLUS);
  _busy = YES;
  [self enable:NO];
  UIApplication.sharedApplication.idleTimerDisabled = YES;
  _bar.fraction = 0;
  _bar.alpha = 1;
  Release *release = _release ?: Release.builtIn;
  [self log:[NSString stringWithFormat:@"patching with Phigros++ %@", release.version]];
  dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
    [self log:gameFiles()];
    NSError *error;
    __block int shown = -1;
    __block NSString *current;
    BOOL ok = patch(release, ^(NSString *step, double fraction) {
      int percent = fraction * 100;
      if (percent == shown && [step isEqual:current]) return;
      if (![step isEqual:current]) [self log:step];
      shown = percent;
      current = step;
      dispatch_async(dispatch_get_main_queue(), ^{
        [self say:step in:INK];
        self->_bar.fraction = fraction;
        self->_bar.sweeping = fraction >= 1;
        self->_percent.text = fraction < 1 ? [NSString stringWithFormat:@"%d%%", percent] : @"";
      });
    }, &error);
    [self log:ok ? @"installed" : [@"patching failed: " stringByAppendingString:error.description]];
    dispatch_async(dispatch_get_main_queue(), ^{
      self->_busy = NO;
      self->_bar.sweeping = NO;
      self->_bar.alpha = ok;
      self->_percent.text = @"";
      [self say:ok ? @"Phigros++ is installed." : [@"Couldn't install Phigros++: " stringByAppendingString:error.localizedDescription] in:ok ? GLOW : NEGATIVE];
      UIApplication.sharedApplication.idleTimerDisabled = NO;
      [self refresh];
    });
  });
}

@end

@interface App : UIResponder <UIApplicationDelegate>
@property(nonatomic) UIWindow *window;
@end

@implementation App

- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)options {
  self.window = [[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
  self.window.rootViewController = [Screen new];
  [self.window makeKeyAndVisible];
  return YES;
}

@end

int main(int count, char **arguments) {
  @autoreleasepool {
    return UIApplicationMain(count, arguments, nil, NSStringFromClass(App.class));
  }
}
