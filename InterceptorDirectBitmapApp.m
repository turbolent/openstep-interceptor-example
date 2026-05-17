#import <AppKit/AppKit.h>
#import "InterceptorPrivate.h"
#include <stdlib.h>
#include <stdio.h>
#include <string.h>

extern void PSWait(void);

#define FRAMEBUFFER_WIDTH  640
#define FRAMEBUFFER_HEIGHT 480
#define WINDOW_X           100
#define WINDOW_Y           100

typedef enum {
    PixelLayoutUnsupported,
    PixelLayoutRGBX,
    PixelLayoutBGRX,
    PixelLayoutRGB555,
    PixelLayoutRGB666
} PixelLayout;

@interface DirectBitmapView : NSView
{
    NSDirectBitmap *directBitmap;
    NSRect bitmapRect;
    unsigned char *background;
    unsigned char *dirtyBuffer;
    int backgroundBytesPerRow;
    int backgroundBytesPerPixel;
    int dirtyBufferSize;
    int framebufferWidth;
    int framebufferHeight;
    int frameNumber;
    int lastCircleX;
    int lastCircleY;
    int circleRadius;
    PixelLayout pixelLayout;
    char loggedBitmapState;
    char loggedLockedBitmapState;
    char loggedDrawEntry;
}

- (id)initWithFrame:(NSRect)frame;
- (void)setDirectBitmap:(NSDirectBitmap *)bitmap;
- (void)timerTick:(NSTimer *)timer;
- (void)drawFrame;
- (NSRect)dirtyRectForOldX:(int)oldX oldY:(int)oldY newX:(int)newX newY:(int)newY;
- (void)generateBackgroundIn:(unsigned char *)base bytesPerRow:(int)bytesPerRow;
- (void)composeDirtyRect:(NSRect)dirtyRect into:(unsigned char *)dest bytesPerRow:(int)destBytesPerRow circleX:(int)cx circleY:(int)cy;
- (void)restoreBackgroundIn:(unsigned char *)base bytesPerRow:(int)bytesPerRow x:(int)x0 y:(int)y0 width:(int)width height:(int)height;
- (void)drawCircleIn:(unsigned char *)base bytesPerRow:(int)bytesPerRow atX:(int)cx y:(int)cy;
- (void)setPixelIn:(unsigned char *)base bytesPerRow:(int)bytesPerRow x:(int)x y:(int)y red:(unsigned char)red green:(unsigned char)green blue:(unsigned char)blue;
- (PixelLayout)layoutForPixelEncoding:encoding;
- (int)bytesPerPixelForLayout:(PixelLayout)layout;
- (void)logBitmapState;

@end

@implementation DirectBitmapView

- (id)initWithFrame:(NSRect)frame
{
    self = [super initWithFrame:frame];
    if (self) {
        bitmapRect = frame;
        bitmapRect.origin.x = 0;
        bitmapRect.origin.y = 0;
        framebufferWidth = FRAMEBUFFER_WIDTH;
        framebufferHeight = FRAMEBUFFER_HEIGHT;
        lastCircleX = -10000;
        lastCircleY = -10000;
        circleRadius = 44;
        pixelLayout = PixelLayoutUnsupported;
        loggedBitmapState = 0;
        loggedLockedBitmapState = 0;
        loggedDrawEntry = 0;

        [NSTimer scheduledTimerWithTimeInterval:(1.0 / 60.0)
                                         target:self
                                       selector:@selector(timerTick:)
                                       userInfo:nil
                                        repeats:YES];
    }

    return self;
}

- (void)dealloc
{
    if (directBitmap) {
        [directBitmap release];
        directBitmap = nil;
    }
    if (background) {
        free(background);
        background = 0;
    }
    if (dirtyBuffer) {
        free(dirtyBuffer);
        dirtyBuffer = 0;
    }

    [super dealloc];
}

- (BOOL)acceptsFirstResponder
{
    return YES;
}

- (void)setDirectBitmap:(NSDirectBitmap *)bitmap
{
    if (directBitmap == bitmap) {
        return;
    }

    if (directBitmap) {
        [directBitmap release];
    }

    directBitmap = [bitmap retain];

    if (directBitmap) {
        [directBitmap setDirectMapped:YES];
        [directBitmap setBuffered:NO];
        [directBitmap updateState];
        if (![directBitmap isDirectMapped]) {
            printf("NSDirectBitmap direct mapping disabled by Interceptor; using buffered mode.\n");
            [directBitmap setBuffered:YES];
            [directBitmap updateState];
        }
        [directBitmap updateForRect:bitmapRect inWindow:[self window]];
        pixelLayout = [self layoutForPixelEncoding:[directBitmap pixelEncoding]];
        backgroundBytesPerPixel = [self bytesPerPixelForLayout:pixelLayout];
        printf("NSDirectBitmap resolved pixelLayout: %d\n", pixelLayout);
        fflush(stdout);
        [self logBitmapState];
        [self drawFrame];
    }
}

- (PixelLayout)layoutForPixelEncoding:encoding
{
    const char *s;

    if (!encoding) {
        return PixelLayoutUnsupported;
    }

    s = [encoding cString];
    if (!s) {
        return PixelLayoutUnsupported;
    }

    if (!strcmp(s, "RRRRRRRRGGGGGGGGBBBBBBBBAAAAAAAA")
        || !strcmp(s, "RRRRRRRRGGGGGGGGBBBBBBBB--------")) {
        return PixelLayoutRGBX;
    }

    if (!strcmp(s, "--------RRRRRRRRGGGGGGGGBBBBBBBB")) {
        return PixelLayoutBGRX;
    }

    if (!strcmp(s, "RRRRRGGGGGBBBBB")) {
        return PixelLayoutRGB555;
    }

    if (!strcmp(s, "RRRRRRGGGGGGBBBBBB")) {
        return PixelLayoutRGB666;
    }

    return PixelLayoutUnsupported;
}

- (int)bytesPerPixelForLayout:(PixelLayout)layout
{
    if (layout == PixelLayoutRGB555 || layout == PixelLayoutRGB666) {
        return 2;
    }
    if (layout == PixelLayoutRGBX || layout == PixelLayoutBGRX) {
        return 4;
    }

    return 0;
}

- (void)logBitmapState
{
    id encoding;
    const char *encodingString;

    if (!directBitmap || loggedBitmapState) {
        return;
    }

    encoding = [directBitmap pixelEncoding];
    encodingString = encoding ? [encoding cString] : "(nil)";

    printf("NSDirectBitmap pixelEncoding: %s\n", encodingString);
    printf("NSDirectBitmap bytesPerRow: %d\n", [directBitmap bytesPerRow]);
    printf("NSDirectBitmap bytesPerPlane: %d\n", [directBitmap bytesPerPlane]);
    printf("NSDirectBitmap data: 0x%x\n", (unsigned int)[directBitmap data]);
    printf("NSDirectBitmap _dataBuffer: 0x%x\n", (unsigned int)[directBitmap _dataBuffer]);
    printf("NSDirectBitmap isDirectMapped: %d\n", [directBitmap isDirectMapped]);
    printf("NSDirectBitmap isBuffered: %d\n", [directBitmap isBuffered]);
    fflush(stdout);

    loggedBitmapState = 1;
}

- (void)timerTick:(NSTimer *)timer
{
    (void)timer;

    frameNumber++;
    [self drawFrame];
}

- (void)drawFrame
{
    unsigned char *data;
    int bytesPerRow;
    char locked;
    int cx, cy;
    NSRect dirtyRect;

    if (!directBitmap || pixelLayout == PixelLayoutUnsupported) {
        if (!loggedDrawEntry) {
            printf("NSDirectBitmap drawFrame skipped: directBitmap=0x%x pixelLayout=%d\n",
                   (unsigned int)directBitmap,
                   pixelLayout);
            fflush(stdout);
            loggedDrawEntry = 1;
        }
        return;
    }

    if (!loggedDrawEntry) {
        printf("NSDirectBitmap drawFrame entered.\n");
        fflush(stdout);
        loggedDrawEntry = 1;
    }

    cx = (frameNumber * 3) % framebufferWidth;
    cy = framebufferHeight / 2 + (((frameNumber / 2) % 120) - 60);
    dirtyRect = [self dirtyRectForOldX:lastCircleX oldY:lastCircleY newX:cx newY:cy];

    locked = [directBitmap tryLockBitmap];

    data = (unsigned char *)[directBitmap data];
    if (!data) {
        data = (unsigned char *)[directBitmap _dataBuffer];
    }
    bytesPerRow = [directBitmap bytesPerRow];
    if (bytesPerRow <= 0) {
        bytesPerRow = framebufferWidth * [self bytesPerPixelForLayout:pixelLayout];
    }

    if (!loggedLockedBitmapState) {
        printf("NSDirectBitmap draw data: 0x%x\n", (unsigned int)data);
        printf("NSDirectBitmap reported bytesPerRow: %d\n", [directBitmap bytesPerRow]);
        printf("NSDirectBitmap computed bytesPerRow: %d\n", bytesPerRow);
        printf("NSDirectBitmap bytesPerPixel: %d\n", backgroundBytesPerPixel);
        fflush(stdout);
        loggedLockedBitmapState = 1;
    }

    if (data && bytesPerRow > 0) {
        if (!background) {
            backgroundBytesPerRow = bytesPerRow;
            background = (unsigned char *)malloc(backgroundBytesPerRow * framebufferHeight);
            if (background) {
                [self generateBackgroundIn:data bytesPerRow:bytesPerRow];
                memcpy(background, data, backgroundBytesPerRow * framebufferHeight);
            }
        }

        if (background) {
            int dirtyWidth;
            int dirtyHeight;
            int neededSize;
            int y;

            dirtyWidth = (int)dirtyRect.size.width;
            dirtyHeight = (int)dirtyRect.size.height;
            neededSize = dirtyWidth * dirtyHeight * backgroundBytesPerPixel;

            if (neededSize > dirtyBufferSize) {
                if (dirtyBuffer) {
                    free(dirtyBuffer);
                }
                dirtyBuffer = (unsigned char *)malloc(neededSize);
                dirtyBufferSize = dirtyBuffer ? neededSize : 0;
            }

            if (dirtyBuffer) {
                [self composeDirtyRect:dirtyRect
                                  into:dirtyBuffer
                           bytesPerRow:dirtyWidth * backgroundBytesPerPixel
                               circleX:cx
                               circleY:cy];

                for (y = 0; y < dirtyHeight; y++) {
                    memcpy(data
                           + ((int)dirtyRect.origin.y + y) * bytesPerRow
                           + (int)dirtyRect.origin.x * backgroundBytesPerPixel,
                           dirtyBuffer + y * dirtyWidth * backgroundBytesPerPixel,
                           dirtyWidth * backgroundBytesPerPixel);
                }
            }

            lastCircleX = cx;
            lastCircleY = cy;
        }
    }

    if (locked) {
        [directBitmap unlockBitmap];
    }

    [directBitmap flushIn:dirtyRect];
    PSWait();
}

- (NSRect)dirtyRectForOldX:(int)oldX oldY:(int)oldY newX:(int)newX newY:(int)newY
{
    int x0, y0, x1, y1;

    x0 = newX - circleRadius;
    y0 = newY - circleRadius;
    x1 = newX + circleRadius + 1;
    y1 = newY + circleRadius + 1;

    if (oldX > -1000) {
        if (oldX - circleRadius < x0) {
            x0 = oldX - circleRadius;
        }
        if (oldY - circleRadius < y0) {
            y0 = oldY - circleRadius;
        }
        if (oldX + circleRadius + 1 > x1) {
            x1 = oldX + circleRadius + 1;
        }
        if (oldY + circleRadius + 1 > y1) {
            y1 = oldY + circleRadius + 1;
        }
    }

    if (x0 < 0) {
        x0 = 0;
    }
    if (y0 < 0) {
        y0 = 0;
    }
    if (x1 > framebufferWidth) {
        x1 = framebufferWidth;
    }
    if (y1 > framebufferHeight) {
        y1 = framebufferHeight;
    }

    return NSMakeRect(x0, y0, x1 - x0, y1 - y0);
}

- (void)drawPattern16Into:(unsigned char *)base bytesPerRow:(int)bytesPerRow
{
    int x, y;
    int cx, cy;
    int dx, dy;
    int radius;
    int radiusSquared;
    int distanceSquared;
    int checker;
    int pulse;
    unsigned char red, green, blue;
    unsigned short value;
    unsigned short *pixel;
    unsigned char *row;

    cx = (frameNumber * 9) % framebufferWidth;
    cy = framebufferHeight / 2 + ((frameNumber % 120) - 60);
    radius = 44;
    radiusSquared = radius * radius;
    pulse = (frameNumber * 5) & 255;

    for (y = 0; y < framebufferHeight; y++) {
        row = base + y * bytesPerRow;

        for (x = 0; x < framebufferWidth; x++) {
            checker = ((x / 32) ^ (y / 32)) & 1;
            dx = x - cx;
            dy = y - cy;
            distanceSquared = dx * dx + dy * dy;

            if (distanceSquared < radiusSquared) {
                red = 255;
                green = (unsigned char)(255 - ((distanceSquared * 160) / radiusSquared));
                blue = (unsigned char)pulse;
            } else {
                red = (unsigned char)((x * 255) / (framebufferWidth - 1));
                green = (unsigned char)((y * 255) / (framebufferHeight - 1));
                blue = (unsigned char)(checker ? 200 : 70);
            }

            if (pixelLayout == PixelLayoutRGB555) {
                value = (unsigned short)(((red >> 3) << 10)
                                        | ((green >> 3) << 5)
                                        | (blue >> 3));
            } else {
                value = (unsigned short)(((red >> 3) << 11)
                                        | ((green >> 2) << 5)
                                        | (blue >> 3));
            }
            pixel = (unsigned short *)(row + x * 2);
            *pixel = value;
        }
    }
}

- (void)drawPatternInto:(unsigned char *)base bytesPerRow:(int)bytesPerRow
{
    int x, y;
    int cx, cy;
    int dx, dy;
    int radius;
    int radiusSquared;
    int distanceSquared;
    int checker;
    int pulse;
    unsigned char red, green, blue;
    unsigned char *row;
    unsigned char *pixel;

    cx = (frameNumber * 9) % framebufferWidth;
    cy = framebufferHeight / 2 + ((frameNumber % 120) - 60);
    radius = 44;
    radiusSquared = radius * radius;
    pulse = (frameNumber * 11) & 255;

    for (y = 0; y < framebufferHeight; y++) {
        row = base + y * bytesPerRow;

        for (x = 0; x < framebufferWidth; x++) {
            pixel = row + x * 4;
            checker = ((x / 32) ^ (y / 32)) & 1;
            dx = x - cx;
            dy = y - cy;
            distanceSquared = dx * dx + dy * dy;

            if (distanceSquared < radiusSquared) {
                red = 255;
                green = (unsigned char)(255 - ((distanceSquared * 160) / radiusSquared));
                blue = (unsigned char)pulse;
            } else {
                red = (unsigned char)((x * 255) / (framebufferWidth - 1));
                green = (unsigned char)((y * 255) / (framebufferHeight - 1));
                blue = (unsigned char)(checker ? 200 : 70);
            }

            if (pixelLayout == PixelLayoutRGBX) {
                pixel[0] = red;
                pixel[1] = green;
                pixel[2] = blue;
                pixel[3] = 0;
            } else if (pixelLayout == PixelLayoutBGRX) {
                pixel[0] = blue;
                pixel[1] = green;
                pixel[2] = red;
                pixel[3] = 0;
            }
        }
    }
}

- (void)generateBackgroundIn:(unsigned char *)base bytesPerRow:(int)bytesPerRow
{
    int x, y;
    int checker;
    unsigned char red, green, blue;

    for (y = 0; y < framebufferHeight; y++) {
        for (x = 0; x < framebufferWidth; x++) {
            checker = ((x / 32) ^ (y / 32)) & 1;
            red = (unsigned char)((x * 255) / (framebufferWidth - 1));
            green = (unsigned char)((y * 255) / (framebufferHeight - 1));
            blue = (unsigned char)(checker ? 200 : 70);
            [self setPixelIn:base bytesPerRow:bytesPerRow x:x y:y red:red green:green blue:blue];
        }
    }
}

- (void)composeDirtyRect:(NSRect)dirtyRect into:(unsigned char *)dest bytesPerRow:(int)destBytesPerRow circleX:(int)cx circleY:(int)cy
{
    int x, y;
    int sx, sy;
    int dirtyWidth;
    int dirtyHeight;
    int dx, dy;
    int radiusSquared;
    int distanceSquared;
    int pulse;
    unsigned char red, green, blue;

    dirtyWidth = (int)dirtyRect.size.width;
    dirtyHeight = (int)dirtyRect.size.height;
    radiusSquared = circleRadius * circleRadius;
    pulse = (frameNumber * 11) & 255;

    for (y = 0; y < dirtyHeight; y++) {
        sy = (int)dirtyRect.origin.y + y;
        memcpy(dest + y * destBytesPerRow,
               background + sy * backgroundBytesPerRow + (int)dirtyRect.origin.x * backgroundBytesPerPixel,
               dirtyWidth * backgroundBytesPerPixel);
    }

    for (y = 0; y < dirtyHeight; y++) {
        sy = (int)dirtyRect.origin.y + y;
        for (x = 0; x < dirtyWidth; x++) {
            sx = (int)dirtyRect.origin.x + x;
            dx = sx - cx;
            dy = sy - cy;
            distanceSquared = dx * dx + dy * dy;

            if (distanceSquared < radiusSquared) {
                red = 255;
                green = (unsigned char)(255 - ((distanceSquared * 160) / radiusSquared));
                blue = (unsigned char)pulse;
                [self setPixelIn:dest bytesPerRow:destBytesPerRow x:x y:y red:red green:green blue:blue];
            }
        }
    }
}

- (void)restoreBackgroundIn:(unsigned char *)base bytesPerRow:(int)bytesPerRow x:(int)x0 y:(int)y0 width:(int)width height:(int)height
{
    int y;
    int x1, y1;
    int bytes;

    if (!background || backgroundBytesPerPixel <= 0) {
        return;
    }

    if (x0 < 0) {
        width += x0;
        x0 = 0;
    }
    if (y0 < 0) {
        height += y0;
        y0 = 0;
    }

    x1 = x0 + width;
    y1 = y0 + height;

    if (x1 > framebufferWidth) {
        x1 = framebufferWidth;
    }
    if (y1 > framebufferHeight) {
        y1 = framebufferHeight;
    }

    if (x1 <= x0 || y1 <= y0) {
        return;
    }

    bytes = (x1 - x0) * backgroundBytesPerPixel;
    for (y = y0; y < y1; y++) {
        memcpy(base + y * bytesPerRow + x0 * backgroundBytesPerPixel,
               background + y * backgroundBytesPerRow + x0 * backgroundBytesPerPixel,
               bytes);
    }
}

- (void)drawCircleIn:(unsigned char *)base bytesPerRow:(int)bytesPerRow atX:(int)cx y:(int)cy
{
    int x, y;
    int dx, dy;
    int radiusSquared;
    int distanceSquared;
    int pulse;
    int x0, y0, x1, y1;
    unsigned char red, green, blue;

    radiusSquared = circleRadius * circleRadius;
    pulse = (frameNumber * 11) & 255;

    x0 = cx - circleRadius;
    y0 = cy - circleRadius;
    x1 = cx + circleRadius;
    y1 = cy + circleRadius;

    if (x0 < 0) {
        x0 = 0;
    }
    if (y0 < 0) {
        y0 = 0;
    }
    if (x1 >= framebufferWidth) {
        x1 = framebufferWidth - 1;
    }
    if (y1 >= framebufferHeight) {
        y1 = framebufferHeight - 1;
    }

    for (y = y0; y <= y1; y++) {
        for (x = x0; x <= x1; x++) {
            dx = x - cx;
            dy = y - cy;
            distanceSquared = dx * dx + dy * dy;

            if (distanceSquared < radiusSquared) {
                red = 255;
                green = (unsigned char)(255 - ((distanceSquared * 160) / radiusSquared));
                blue = (unsigned char)pulse;
                [self setPixelIn:base bytesPerRow:bytesPerRow x:x y:y red:red green:green blue:blue];
            }
        }
    }
}

- (void)setPixelIn:(unsigned char *)base bytesPerRow:(int)bytesPerRow x:(int)x y:(int)y red:(unsigned char)red green:(unsigned char)green blue:(unsigned char)blue
{
    unsigned char *pixel;
    unsigned short value;

    pixel = base + y * bytesPerRow + x * backgroundBytesPerPixel;

    if (pixelLayout == PixelLayoutRGB555) {
        value = (unsigned short)(((red >> 3) << 10)
                                | ((green >> 3) << 5)
                                | (blue >> 3));
        *((unsigned short *)pixel) = value;
    } else if (pixelLayout == PixelLayoutRGB666) {
        value = (unsigned short)(((red >> 3) << 11)
                                | ((green >> 2) << 5)
                                | (blue >> 3));
        *((unsigned short *)pixel) = value;
    } else if (pixelLayout == PixelLayoutRGBX) {
        pixel[0] = red;
        pixel[1] = green;
        pixel[2] = blue;
        pixel[3] = 0;
    } else if (pixelLayout == PixelLayoutBGRX) {
        pixel[0] = blue;
        pixel[1] = green;
        pixel[2] = red;
        pixel[3] = 0;
    }
}

- (void)windowWillClose:(NSNotification *)notification
{
    (void)notification;

    [NSApp terminate:self];
}

@end

int main(int argc, char **argv)
{
    NSAutoreleasePool *pool;
    NSRect content;
    NSWindow *win;
    DirectBitmapView *view;
    NSDirectBitmap *bitmap;

    (void)argc;
    (void)argv;

    pool = [[NSAutoreleasePool alloc] init];

    [NSApplication sharedApplication];

    content = NSMakeRect(WINDOW_X, WINDOW_Y, FRAMEBUFFER_WIDTH, FRAMEBUFFER_HEIGHT);
    win = [[NSWindow alloc]
            initWithContentRect:content
                      styleMask:NSTitledWindowMask
                        backing:NSBackingStoreRetained
                          defer:NO];
    [win setTitle:@"OPENSTEP Interceptor DirectBitmap"];

    content.origin.x = 0;
    content.origin.y = 0;
    view = [[DirectBitmapView alloc] initWithFrame:content];

    [win setContentView:view];
    [win makeFirstResponder:view];
    [win setDelegate:view];

    [NSApp activateIgnoringOtherApps:YES];
    [win makeKeyAndOrderFront:nil];
    [win display];

    bitmap = [[NSDirectBitmap alloc] initForRect:content inWindow:win];
    [view setDirectBitmap:bitmap];
    [bitmap release];

    [NSApp run];

    [view release];
    [win release];
    [pool release];

    return 0;
}
