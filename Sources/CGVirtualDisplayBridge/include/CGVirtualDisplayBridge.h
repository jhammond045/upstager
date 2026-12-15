#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>

NS_ASSUME_NONNULL_BEGIN

/// Creates a virtual display that can later take any mode up to maxPixelsWide x maxPixelsHigh.
/// Returns an opaque object that owns the display: the display exists for as long as the
/// object is alive. Returns nil if the private API is missing or refuses. The classes are
/// looked up at run time, so a macOS without them fails softly instead of refusing to launch.
/// The display has no modes until UPSetVirtualDisplayMode is called.
id _Nullable UPCreateVirtualDisplay(NSString *name,
                                    unsigned int maxPixelsWide,
                                    unsigned int maxPixelsHigh,
                                    CGDirectDisplayID *outDisplayID);

/// Gives the display a single size, in points. With hiDPI the pixels are twice that.
/// The display keeps its id, so a call app already sharing it keeps sharing.
BOOL UPSetVirtualDisplayMode(id display,
                             unsigned int widthPoints,
                             unsigned int heightPoints,
                             BOOL hiDPI);

NS_ASSUME_NONNULL_END
