#import <AppKit/AppKit.h>
#include <stdlib.h>
#include <string.h>

extern void PSWait(void);

#define FRAMEBUFFER_WIDTH  640
#define FRAMEBUFFER_HEIGHT 480
#define WINDOW_X           100
#define WINDOW_Y           100

@interface BitmapView : NSView
{
    unsigned char *framebuffer;
    unsigned char *background;
    int framebufferWidth;
    int framebufferHeight;
    int framebufferBytesPerRow;
    int framebufferSize;
    int frameNumber;
    int lastCircleX;
    int lastCircleY;
    int circleRadius;
}

- (id)initWithFrame:(NSRect)frame;
- (void)generateStaticBackground;
- (void)generateFrame;
- (void)restoreBackgroundRectX:(int)x0 y:(int)y0 width:(int)width height:(int)height;
- (void)timerTick:(NSTimer *)timer;
- (void)blitFramebuffer;
- (void)drawFramebufferInCurrentFocus;

@end

@implementation BitmapView

- (id)initWithFrame:(NSRect)frame
{
    self = [super initWithFrame:frame];
    if (self) {
        framebufferWidth = FRAMEBUFFER_WIDTH;
        framebufferHeight = FRAMEBUFFER_HEIGHT;
        framebufferBytesPerRow = framebufferWidth * 4;
        framebufferSize = framebufferBytesPerRow * framebufferHeight;
        lastCircleX = -10000;
        lastCircleY = -10000;
        circleRadius = 44;

        framebuffer = (unsigned char *)malloc(framebufferSize);
        background = (unsigned char *)malloc(framebufferSize);
        if (framebuffer && background) {
            [self generateStaticBackground];
            [self generateFrame];
        }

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
        free(framebuffer);
        framebuffer = 0;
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

- (void)generateStaticBackground
{
    int x, y;
    unsigned char *row;
    unsigned char *pixel;
    int checker;

    if (!background) {
        return;
    }

    for (y = 0; y < framebufferHeight; y++) {
        row = background + y * framebufferBytesPerRow;

        for (x = 0; x < framebufferWidth; x++) {
            pixel = row + x * 4;
            checker = ((x / 32) ^ (y / 32)) & 1;

            pixel[0] = (unsigned char)((x * 255) / (framebufferWidth - 1));
            pixel[1] = (unsigned char)((y * 255) / (framebufferHeight - 1));
            pixel[2] = (unsigned char)(checker ? 200 : 70);
            pixel[3] = 0;
        }
    }
}

- (void)generateFrame
{
    int x, y;
    int cx, cy;
    int dx, dy;
    int radius;
    int radiusSquared;
    int distanceSquared;
    int minX, maxX;
    int minY, maxY;
    int pulse;
    unsigned char *pixel;

    if (!framebuffer || !background) {
        return;
    }

    if (lastCircleX > -1000) {
        [self restoreBackgroundRectX:lastCircleX - circleRadius
                                   y:lastCircleY - circleRadius
                               width:circleRadius * 2 + 1
                              height:circleRadius * 2 + 1];
    }

    cx = (frameNumber * 9) % framebufferWidth;
    cy = framebufferHeight / 2 + ((frameNumber % 120) - 60);
    radius = circleRadius;
    radiusSquared = radius * radius;
    pulse = (frameNumber * 11) & 255;

    minX = cx - radius;
    maxX = cx + radius;
    minY = cy - radius;
    maxY = cy + radius;

    if (minX < 0) {
        minX = 0;
    }
    if (minY < 0) {
        minY = 0;
    }
    if (maxX >= framebufferWidth) {
        maxX = framebufferWidth - 1;
    }
    if (maxY >= framebufferHeight) {
        maxY = framebufferHeight - 1;
    }

    for (y = minY; y <= maxY; y++) {
        for (x = minX; x <= maxX; x++) {
            dx = x - cx;
            dy = y - cy;
            distanceSquared = dx * dx + dy * dy;

            if (distanceSquared < radiusSquared) {
                pixel = framebuffer + y * framebufferBytesPerRow + x * 4;
                pixel[0] = 255;
                pixel[1] = (unsigned char)(255 - ((distanceSquared * 160) / radiusSquared));
                pixel[2] = (unsigned char)pulse;
            }
        }
    }

    lastCircleX = cx;
    lastCircleY = cy;
}

- (void)restoreBackgroundRectX:(int)x0 y:(int)y0 width:(int)width height:(int)height
{
    int y;
    int x1, y1;
    int bytes;

    if (!framebuffer || !background) {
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

    bytes = (x1 - x0) * 4;
    for (y = y0; y < y1; y++) {
        memcpy(framebuffer + y * framebufferBytesPerRow + x0 * 4,
               background + y * framebufferBytesPerRow + x0 * 4,
               bytes);
    }
}

- (void)timerTick:(NSTimer *)timer
{
    (void)timer;

    frameNumber++;
    [self generateFrame];
    [self blitFramebuffer];
}

- (void)drawFramebufferInCurrentFocus
{
    NSRect bounds;
    unsigned char *planes[5];

    if (!framebuffer) {
        return;
    }

    bounds = [self bounds];
    planes[0] = framebuffer;
    planes[1] = 0;
    planes[2] = 0;
    planes[3] = 0;
    planes[4] = 0;

    NSDrawBitmap(bounds,
                 framebufferWidth,
                 framebufferHeight,
                 8,
                 3,
                 32,
                 framebufferBytesPerRow,
                 NO,
                 NO,
                 @"NSDeviceRGBColorSpace",
                 planes);
}

- (void)blitFramebuffer
{
    [self lockFocus];
    [self drawFramebufferInCurrentFocus];
    [self unlockFocus];
    PSWait();
}

- (void)drawRect:(NSRect)rect
{
    (void)rect;

    [self drawFramebufferInCurrentFocus];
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
    BitmapView *view;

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
    [win setTitle:@"OPENSTEP Framebuffer"];

    content.origin.x = 0;
    content.origin.y = 0;
    view = [[BitmapView alloc] initWithFrame:content];

    [win setContentView:view];
    [win makeFirstResponder:view];
    [win setDelegate:view];

    [NSApp activateIgnoringOtherApps:YES];
    [win makeKeyAndOrderFront:nil];
    [win display];
    [view blitFramebuffer];

    [NSApp run];

    [view release];
    [win release];
    [pool release];

    return 0;
}
