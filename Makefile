CC=cc
CFLAGS=-g -O -Wall
APP=FramebufferApp
SOURCES=FramebufferApp.m
INTERCEPTOR_APP=InterceptorDirectBitmapApp
INTERCEPTOR_SOURCES=InterceptorDirectBitmapApp.m
FRAMEBUFFER_INTERCEPTOR_APP=InterceptorFramebufferApp
FRAMEBUFFER_INTERCEPTOR_SOURCES=InterceptorFramebufferApp.m

all: $(APP) $(INTERCEPTOR_APP) $(FRAMEBUFFER_INTERCEPTOR_APP)

$(APP): $(SOURCES)
	$(CC) $(CFLAGS) -o $(APP) $(SOURCES) -framework AppKit

$(INTERCEPTOR_APP): $(INTERCEPTOR_SOURCES) InterceptorPrivate.h
	$(CC) $(CFLAGS) -o $(INTERCEPTOR_APP) $(INTERCEPTOR_SOURCES) -framework AppKit -F/NextLibrary/PrivateFrameworks -framework Interceptor

$(FRAMEBUFFER_INTERCEPTOR_APP): $(FRAMEBUFFER_INTERCEPTOR_SOURCES) InterceptorPrivate.h
	$(CC) $(CFLAGS) -o $(FRAMEBUFFER_INTERCEPTOR_APP) $(FRAMEBUFFER_INTERCEPTOR_SOURCES) -framework AppKit -F/NextLibrary/PrivateFrameworks -framework Interceptor

clean:
	rm -f $(APP) $(INTERCEPTOR_APP) $(FRAMEBUFFER_INTERCEPTOR_APP) *.o
