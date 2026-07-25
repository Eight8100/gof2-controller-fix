# Galaxy on Fire 2 Full HD — macOS Controller Crash Fix

Fixes the bug where **Galaxy on Fire 2 Full HD** (Mac App Store) refuses to launch
if a game controller is connected. The app bounces in the Dock once or twice and
vanishes.

Affects macOS Big Sur (11) and later. Works on both Intel and Apple Silicon.

The fix is applied at runtime via library injection. **The app bundle is never
modified**, so its code signature stays intact and App Store receipt validation
is unaffected.

---

## Install

Requires Xcode command line tools (`xcode-select --install`).

```bash
git clone https://github.com/Eight8100/gof2-controller-fix.git
cd gof2-controller-fix
./install.sh
```

This builds the shim into `~/.gof2fix/` and creates
**Galaxy on Fire 2 (Controller Fix).app** in `~/Applications`.

Launch the game with that from now on. The original app still crashes with a
controller attached, because nothing about it was changed.

---

## The bug

The game predates Apple's GameController.framework (macOS 10.9), so it reads
controllers through the low-level IOKit HID API, using
[DDHidLib](https://github.com/Daij-Djan/DDHidLib) — Dave Dribin's 2007
Objective-C wrapper around IOHIDLib, bundled at `Contents/Frameworks/DDHidLib`.

At startup, `+[DDHidJoystick allJoysticks]` enumerates every joystick and
gamepad in the IO registry and calls `IOCreatePlugInInterfaceForService` on each,
requesting plugin type `kIOHIDDeviceUserClientTypeID`
(`FA12FA38-6F1A-11D4-BA0C-0005028F18D5`).

Since Big Sur, macOS creates a **synthetic HID node** alongside any recognised
game controller — this is the plumbing behind GameController.framework, which
makes Xbox, PlayStation and MFi pads all present a uniform interface. That node
appears in the registry as `GamePad-1`.

Compare what each device advertises for that plugin type:

```
"Product" = "Controller"      →  IOHIDFamily.kext/…/IOHIDLib.plugin
"Product" = "GamePad-1"       →  AppleSyntheticGameController.kext/…/AppleSyntheticGameController.plugin
```

Every ordinary HID device on the system maps that UUID to the public
`IOHIDLib.plugin`. The synthetic node maps it to a **private Apple plugin** that
a third-party sandboxed process cannot load. The call returns
`kIOReturnNoResources` — nothing is denied, there is simply nothing loadable.

DDHidLib then does this, in
`+[DDHidDevice addDevice:withClass:skipZeroLocations:toDeviceList:]`:

```objc
@try
{
    ...
    if (device == nil)
    {
        NSXRaiseError(error);
    }
    ...
}
@finally
{
    IOObjectRelease(hidDevice);
}
```

A `@try`. A `@finally`. **No `@catch`.** The exception escapes the enumeration
loop, nothing handles it, and the app aborts — before it ever reaches the real
controller, which advertises the normal plugin and would have worked fine.

That explains every symptom: it started at Big Sur because that is when the
synthetic node arrived; it happens with every controller and every transport
because macOS creates the node for all of them; and there is no sandbox or TCC
denial anywhere in the log, because nothing is being refused.

## The fix

Swizzle that one method and wrap the original call in a `@try/@catch`, so a
device that cannot be opened is skipped instead of fatal:

```objc
@try {
    orig_addDevice(self, _cmd, hidDevice, hidClass, skipZeroLocations, devices);
}
@catch (NSException *e) {
    NSLog(@"[gof2fix] skipped unopenable HID device: %@", [e reason]);
}
```

The original's `@finally` has already released the `io_object`, so there is
nothing to clean up.

Delivered with `DYLD_INSERT_LIBRARIES` at launch. Patching the bundled dylib on
disk also works technically, but breaks the bundle's signature seal and macOS
then refuses to launch the app with *"does not support the latest receipt
validation requirements"*. Injection avoids that entirely.

## Notes

- **The shim is built `-arch x86_64` deliberately.** The game is an x86_64
  binary; on Apple Silicon it runs under Rosetta 2, and an injected library must
  match the translated process rather than the host CPU. Building it arm64 will
  fail to load.
- Ad-hoc signing (`codesign -f -s -`) is required on Apple Silicon.
- This relies on macOS continuing to honour `DYLD_INSERT_LIBRARIES` for this
  binary. Apple has tightened that over the years; if a future release breaks
  the fix, check that first.
- Controller button mapping in-game is idiosyncratic, but that is the game's own
  quirk and is remappable in its settings.

## Credits

Diagnosis and fix by [@Eight8100](https://github.com/Eight8100).

[DDHidLib](https://github.com/Daij-Djan/DDHidLib) is © 2007 Dave Dribin, MIT
licensed. No DDHidLib code is redistributed here — the shim only patches its
behaviour at runtime.

Fishlabs is defunct and the game is unmaintained. This is an unofficial fix with
no connection to the original developers or publisher.

## Licence

MIT — see [LICENSE](LICENSE).
