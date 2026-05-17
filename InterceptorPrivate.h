#ifndef INTERCEPTOR_PRIVATE_H
#define INTERCEPTOR_PRIVATE_H

#import <AppKit/AppKit.h>

/*
 * Minimal OPENSTEP Interceptor declarations for this example.
 *
 * These are derived from the NeXTSTEP intercep.h API shape and corrected
 * against the installed OPENSTEP Interceptor Objective-C metadata. They are
 * intentionally limited to the classes and messages used by the sample.
 */

@interface NSSimpleBitmap : NSObject
- (char *)data;
- (char *)_dataBuffer;
- (int)bytesPerRow;
- (int)bytesPerPlane;
- pixelEncoding;
@end

@interface NSFramebuffer : NSSimpleBitmap
- (id)initFromScreen:(int)screen andMapIfPossible:(char)doMap;
- (char)isMappable;
- (void)screenBounds:(NSRect *)bounds;
- (int)screenNumber;
- (void *)addressForPoint:(NSPoint)point;
- pixelEncoding;
- driver;
- (int)deviceUnit;
- (int)deviceSlot;
- (void *)conversionTable;
- (void *)inverseConversionTable;
- (char)canLockWithMode:(int)mode;
- (void)lockWithMode:(int)mode;
- (void)unlock;
@end

@interface NSDirectBitmap : NSSimpleBitmap
+ minDepthForGray:(int)gray andColor:(int)color;
- (id)initForRect:(NSRect)rect inWindow:(id)window;
- (char)isDirectMapped;
- (char)isBuffered;
- (void)setDirectMapped:(char)isDirectMapped;
- (void)setBuffered:(char)isBuffered;
- (void)updateState;
- (void)updateForRect:(NSRect)rect inWindow:(id)window;
- (void)flush;
- (void)flushIn:(NSRect)rect;
- (void)lockBitmap;
- (void)unlockBitmap;
- (char)tryLockBitmap;
- pixelEncoding;
- (char *)data;
- (char *)_dataBuffer;
- (int)bytesPerRow;
- (int)bytesPerPlane;
- (void *)conversionTable;
- (void *)inverseConversionTable;
- _framebuffer;
@end

#endif
