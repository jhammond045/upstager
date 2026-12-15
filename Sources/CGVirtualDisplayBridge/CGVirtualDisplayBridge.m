#import "CGVirtualDisplayBridge.h"

// Private CoreGraphics interfaces (the same ones DeskPad and BetterDisplay use).
// Only the members Upstager calls are declared.

@interface CGVirtualDisplayMode : NSObject
- (instancetype)initWithWidth:(unsigned int)width height:(unsigned int)height refreshRate:(double)refreshRate;
@end

@interface CGVirtualDisplaySettings : NSObject
@property(retain, nonatomic) NSArray *modes;
@property(nonatomic) unsigned int hiDPI;
- (instancetype)init;
@end

@interface CGVirtualDisplayDescriptor : NSObject
@property(retain, nonatomic) NSString *name;
@property(nonatomic) unsigned int maxPixelsHigh;
@property(nonatomic) unsigned int maxPixelsWide;
@property(nonatomic) CGSize sizeInMillimeters;
@property(nonatomic) unsigned int serialNum;
@property(nonatomic) unsigned int productID;
@property(nonatomic) unsigned int vendorID;
- (instancetype)init;
- (void)setDispatchQueue:(dispatch_queue_t)queue;
@end

@interface CGVirtualDisplay : NSObject
@property(readonly, nonatomic) CGDirectDisplayID displayID;
- (instancetype)initWithDescriptor:(CGVirtualDisplayDescriptor *)descriptor;
- (BOOL)applySettings:(CGVirtualDisplaySettings *)settings;
@end

id _Nullable UPCreateVirtualDisplay(NSString *name,
                                    unsigned int maxPixelsWide,
                                    unsigned int maxPixelsHigh,
                                    CGDirectDisplayID *outDisplayID) {
    Class descriptorClass = NSClassFromString(@"CGVirtualDisplayDescriptor");
    Class displayClass = NSClassFromString(@"CGVirtualDisplay");
    if (!descriptorClass || !displayClass || !NSClassFromString(@"CGVirtualDisplaySettings")
        || !NSClassFromString(@"CGVirtualDisplayMode")) {
        return nil;
    }

    CGVirtualDisplayDescriptor *descriptor = [[descriptorClass alloc] init];
    [descriptor setDispatchQueue:dispatch_get_main_queue()];
    descriptor.name = name;
    descriptor.maxPixelsWide = maxPixelsWide;
    descriptor.maxPixelsHigh = maxPixelsHigh;
    // About a 27-inch 16:9 panel, so macOS picks sensible defaults.
    descriptor.sizeInMillimeters = CGSizeMake(597, 336);
    descriptor.vendorID = 0x5550;  // "UP"
    descriptor.productID = 0x5354; // "ST"
    descriptor.serialNum = 1;

    CGVirtualDisplay *display = [[displayClass alloc] initWithDescriptor:descriptor];
    if (!display || display.displayID == 0) {
        return nil;
    }
    if (outDisplayID) {
        *outDisplayID = display.displayID;
    }
    return display;
}

BOOL UPSetVirtualDisplayMode(id display,
                             unsigned int widthPoints,
                             unsigned int heightPoints,
                             BOOL hiDPI) {
    Class settingsClass = NSClassFromString(@"CGVirtualDisplaySettings");
    Class modeClass = NSClassFromString(@"CGVirtualDisplayMode");
    if (!settingsClass || !modeClass) {
        return NO;
    }
    CGVirtualDisplaySettings *settings = [[settingsClass alloc] init];
    settings.hiDPI = hiDPI ? 1 : 0;
    if (hiDPI) {
        settings.modes = @[
            [[modeClass alloc] initWithWidth:widthPoints * 2 height:heightPoints * 2 refreshRate:30],
            [[modeClass alloc] initWithWidth:widthPoints height:heightPoints refreshRate:30],
        ];
    } else {
        settings.modes = @[
            [[modeClass alloc] initWithWidth:widthPoints height:heightPoints refreshRate:30],
        ];
    }
    return [(CGVirtualDisplay *)display applySettings:settings];
}
