//
//  gof2fix.m
//
//  Runtime fix for the Galaxy on Fire 2 Full HD (macOS) controller launch crash.
//
//  DDHidLib's +[DDHidDevice addDevice:withClass:skipZeroLocations:toDeviceList:]
//  wraps its body in @try/@finally with no @catch. When
//  IOCreatePlugInInterfaceForService fails for a device -- which it does for the
//  synthetic gamepad node macOS creates alongside any recognised controller --
//  the library raises an NSException that escapes the enumeration loop uncaught
//  and aborts the app.
//
//  This swizzles that method so an unopenable device is skipped, not fatal.
//
//  Build (x86_64 even on Apple Silicon -- the game runs under Rosetta):
//    clang -dynamiclib -arch x86_64 -fno-objc-arc -framework Foundation \
//          -o gof2fix.dylib gof2fix.m
//    codesign -f -s - gof2fix.dylib
//

#import <Foundation/Foundation.h>
#import <objc/runtime.h>

typedef void (*AddDeviceIMP)(Class, SEL, unsigned int, Class, BOOL, NSMutableArray *);
static AddDeviceIMP orig_addDevice = NULL;

static void safe_addDevice(Class self, SEL _cmd,
                           unsigned int hidDevice,
                           Class hidClass,
                           BOOL skipZeroLocations,
                           NSMutableArray *devices)
{
    @try {
        orig_addDevice(self, _cmd, hidDevice, hidClass, skipZeroLocations, devices);
    }
    @catch (NSException *e) {
        // The original's @finally has already released the io_object,
        // so there is nothing to clean up here -- just carry on.
        NSLog(@"[gof2fix] skipped unopenable HID device: %@", [e reason]);
    }
}

__attribute__((constructor))
static void gof2fix_init(void)
{
    Class cls = objc_getClass("DDHidDevice");
    if (!cls) {
        NSLog(@"[gof2fix] DDHidDevice class not found -- shim inactive");
        return;
    }

    SEL sel = sel_registerName("addDevice:withClass:skipZeroLocations:toDeviceList:");
    Method m = class_getClassMethod(cls, sel);
    if (!m) {
        NSLog(@"[gof2fix] target method not found -- shim inactive");
        return;
    }

    orig_addDevice = (AddDeviceIMP)method_getImplementation(m);
    method_setImplementation(m, (IMP)safe_addDevice);
    NSLog(@"[gof2fix] installed -- HID enumeration is now non-fatal");
}
