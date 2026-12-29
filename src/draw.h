#import <UIKit/UIKit.h>

// 0xAARRGGBB, as the android installer writes its colours
UIColor *argb(uint32_t colour);
// the game's icon at a size in pixels with the ++ tab in its corner, like mod/scripts/icon.py, as a png
NSData *badged(UIImage *icon, CGFloat size);

/** a parallelogram behind its subviews, leaning like phigros.tools' buttons and tabs, with a hairline when it's glass */
@interface Slant : UIView
- (instancetype)initWithColour:(uint32_t)colour outline:(uint32_t)outline;
@end

/** a leaning progress bar: it glides to each new value, and a band sweeps across it while waiting on ios */
@interface Bar : UIView
@property(nonatomic) CGFloat fraction;
@property(nonatomic) BOOL sweeping;
@end

/** the backdrop of phigros.tools and of the game's menus: nine blurred colours, and a few lights drifting over them */
@interface Fog : UIView
@end
