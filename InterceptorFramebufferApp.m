#import <AppKit/AppKit.h>
#import "InterceptorPrivate.h"
#include <stdlib.h>
#include <stdio.h>
#include <string.h>

extern void PSWait(void);

#define WINDOW_X           0
#define WINDOW_Y           0

typedef struct _NSLegacyScreen {
    int screenNumber;
    NSRect screenBounds;
    short reservedShort[6];
    int depth;
    int reserved[3];
} NSLegacyScreen;

@interface NSApplication (LegacyScreens)
- getScreens:(const NSLegacyScreen **)list count:(int *)count;
@end

typedef enum {
    PixelLayoutUnsupported,
    PixelLayoutRGB555,
    PixelLayoutRGB666,
    PixelLayoutRGBX,
    PixelLayoutBGRX
} PixelLayout;

@interface FramebufferView : NSView
{
    NSFramebuffer *framebuffer;
    unsigned char *framebufferData;
    unsigned char *background;
    int framebufferWidth;
    int framebufferHeight;
    int framebufferBytesPerRow;
    int framebufferBytesPerPixel;
    int frameNumber;
    int lastCircleX;
    int lastCircleY;
    int circleRadius;
    PixelLayout pixelLayout;
    char loggedState;
}

- (id)initWithFrame:(NSRect)frame framebuffer:(NSFramebuffer *)fb;
- (void)timerTick:(NSTimer *)timer;
- (void)drawFrame;
- (void)generateBackground;
- (void)restoreBackgroundRectX:(int)x0 y:(int)y0 width:(int)width height:(int)height;
- (void)drawCircleAtX:(int)cx y:(int)cy;
- (void)setPixelAtX:(int)x y:(int)y red:(unsigned char)red green:(unsigned char)green blue:(unsigned char)blue;
- (PixelLayout)layoutForPixelEncoding:encoding;
- (int)bytesPerPixelForLayout:(PixelLayout)layout;
- (void)logState;

@end

@implementation FramebufferView

- (id)initWithFrame:(NSRect)frame framebuffer:(NSFramebuffer *)fb
{
    self = [super initWithFrame:frame];
    if (self) {
        framebuffer = [fb retain];
        framebufferWidth = (int)frame.size.width;
        framebufferHeight = (int)frame.size.height;
        framebufferData = (unsigned char *)[framebuffer data];
        framebufferBytesPerRow = [framebuffer bytesPerRow];
        pixelLayout = [self layoutForPixelEncoding:[framebuffer pixelEncoding]];
        framebufferBytesPerPixel = [self bytesPerPixelForLayout:pixelLayout];
        lastCircleX = -10000;
        lastCircleY = -10000;
        circleRadius = 44;
        loggedState = 0;

        [self logState];
        [self generateBackground];

        [NSTimer scheduledTimerWithTimeInterval:(1.0 / 20.0)
                                         target:self
                                       selector:@selector(timerTick:)
                                       userInfo:nil
                                        repeats:YES];
    }

    return self;
}

- (void)dealloc
{
    if (framebuffer) {
        [framebuffer release];
        framebuffer = nil;
    }
    if (background) {
        free(background);
        background = 0;
    }

    [super dealloc];
}

- (BOOL)acceptsFirstResponder
{
    return YES;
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

    if (!strcmp(s, "RRRRRGGGGGBBBBB")) {
        return PixelLayoutRGB555;
    }
    if (!strcmp(s, "RRRRRRGGGGGGBBBBBB")) {
        return PixelLayoutRGB666;
    }
    if (!strcmp(s, "RRRRRRRRGGGGGGGGBBBBBBBBAAAAAAAA")
        || !strcmp(s, "RRRRRRRRGGGGGGGGBBBBBBBB--------")) {
        return PixelLayoutRGBX;
    }
    if (!strcmp(s, "--------RRRRRRRRGGGGGGGGBBBBBBBB")) {
        return PixelLayoutBGRX;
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

- (void)logState
{
    id encoding;
    const char *encodingString;

    if (loggedState) {
        return;
    }

    encoding = [framebuffer pixelEncoding];
    encodingString = encoding ? [encoding cString] : "(nil)";

    printf("NSFramebuffer pixelEncoding: %s\n", encodingString);
    printf("NSFramebuffer data: 0x%x\n", (unsigned int)framebufferData);
    printf("NSFramebuffer bytesPerRow: %d\n", framebufferBytesPerRow);
    printf("NSFramebuffer pixelLayout: %d\n", pixelLayout);
    printf("NSFramebuffer bytesPerPixel: %d\n", framebufferBytesPerPixel);
    fflush(stdout);

    loggedState = 1;
}

- (void)timerTick:(NSTimer *)timer
{
    (void)timer;

    frameNumber++;
    [self drawFrame];
}

- (void)drawFrame
{
    int cx, cy;
    int dirtyX, dirtyY;
    int dirtyW, dirtyH;

    if (!framebufferData || !background || pixelLayout == PixelLayoutUnsupported) {
        return;
    }

    if (lastCircleX > -1000) {
        dirtyX = lastCircleX - circleRadius;
        dirtyY = lastCircleY - circleRadius;
        dirtyW = circleRadius * 2 + 1;
        dirtyH = circleRadius * 2 + 1;
        [self restoreBackgroundRectX:dirtyX y:dirtyY width:dirtyW height:dirtyH];
    }

    cx = (frameNumber * 9) % framebufferWidth;
    cy = framebufferHeight / 2 + ((frameNumber % 120) - 60);
    [self drawCircleAtX:cx y:cy];

    lastCircleX = cx;
    lastCircleY = cy;
}

- (void)generateBackground
{
    int x, y;
    int checker;
    unsigned char red, green, blue;

    if (!framebufferData || framebufferBytesPerRow <= 0 || framebufferBytesPerPixel <= 0) {
        return;
    }

    background = (unsigned char *)malloc(framebufferBytesPerRow * framebufferHeight);
    if (!background) {
        return;
    }

    for (y = 0; y < framebufferHeight; y++) {
        for (x = 0; x < framebufferWidth; x++) {
            checker = ((x / 32) ^ (y / 32)) & 1;
            red = (unsigned char)((x * 255) / (framebufferWidth - 1));
            green = (unsigned char)((y * 255) / (framebufferHeight - 1));
            blue = (unsigned char)(checker ? 200 : 70);
            [self setPixelAtX:x y:y red:red green:green blue:blue];
        }
    }

    memcpy(background, framebufferData, framebufferBytesPerRow * framebufferHeight);
}

- (void)restoreBackgroundRectX:(int)x0 y:(int)y0 width:(int)width height:(int)height
{
    int y;
    int x1, y1;
    int bytes;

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

    bytes = (x1 - x0) * framebufferBytesPerPixel;
    for (y = y0; y < y1; y++) {
        memcpy(framebufferData + y * framebufferBytesPerRow + x0 * framebufferBytesPerPixel,
               background + y * framebufferBytesPerRow + x0 * framebufferBytesPerPixel,
               bytes);
    }
}

- (void)drawCircleAtX:(int)cx y:(int)cy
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
                [self setPixelAtX:x y:y red:red green:green blue:blue];
            }
        }
    }
}

- (void)setPixelAtX:(int)x y:(int)y red:(unsigned char)red green:(unsigned char)green blue:(unsigned char)blue
{
    unsigned char *pixel;
    unsigned short value;

    pixel = framebufferData + y * framebufferBytesPerRow + x * framebufferBytesPerPixel;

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

static int MainScreenNumber(void)
{
    const NSLegacyScreen *screens;
    int count;
    NSDictionary *description;
    id number;

    screens = 0;
    count = 0;

    if ([NSApp respondsToSelector:@selector(getScreens:count:)]) {
        [NSApp getScreens:&screens count:&count];
        if (screens && count > 0) {
            return screens[0].screenNumber;
        }
    }

    description = [[NSScreen mainScreen] deviceDescription];
    number = [description objectForKey:@"NSScreenNumber"];
    if (number) {
        return [number intValue];
    }

    return 0;
}

int main(int argc, char **argv)
{
    NSAutoreleasePool *pool;
    int screenNumber;
    NSFramebuffer *framebuffer;
    NSRect screenBounds;
    NSWindow *win;
    FramebufferView *view;

    (void)argc;
    (void)argv;

    pool = [[NSAutoreleasePool alloc] init];

    [NSApplication sharedApplication];

    screenNumber = MainScreenNumber();
    framebuffer = [[NSFramebuffer alloc] initFromScreen:screenNumber andMapIfPossible:YES];
    screenBounds = NSMakeRect(0, 0, 640, 480);
    [framebuffer screenBounds:&screenBounds];

    win = [[NSWindow alloc]
            initWithContentRect:screenBounds
                      styleMask:NSBorderlessWindowMask
                        backing:NSBackingStoreNonretained
                          defer:NO];
    [win setTitle:@"OPENSTEP Interceptor Framebuffer"];
    [win setLevel:NSMainMenuWindowLevel + 1];

    view = [[FramebufferView alloc] initWithFrame:screenBounds framebuffer:framebuffer];
    [win setContentView:view];
    [win makeFirstResponder:view];
    [win setDelegate:view];

    [NSApp activateIgnoringOtherApps:YES];
    [win makeKeyAndOrderFront:nil];
    [win display];
    [view drawFrame];

    [NSApp run];

    [view release];
    [win release];
    [framebuffer release];
    [pool release];

    return 0;
}
