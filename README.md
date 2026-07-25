# Galaxy on Fire 2 Full HD: macOS Controller Crash Fix

Fixes a crash that prevents **Galaxy on Fire 2 Full HD** from launching when a controller is connected. The app bounces in the Dock once or twice, then closes.

Works on **macOS Big Sur (11) and later**, on both Intel and Apple Silicon.

The fix is applied at runtime using library injection. The original app bundle is not modified, so its code signature and App Store receipt remain intact. 

## Install

Requires Xcode Command Line Tools:

```bash
xcode-select --install
```

Then:

```bash
git clone https://github.com/Eight8100/gof2-controller-fix.git
cd gof2-controller-fix
./install.sh
```

This builds the fix in `~/.gof2fix/` and creates:

**Galaxy on Fire 2 (Controller Fix).app**

Launch the game using this app from now on. The original app will still crash when a controller is connected. 

## Why it crashes

The game uses the old **DDHidLib** library to detect controllers through macOS's low-level IOKit HID system.

Since macOS Big Sur, recognised controllers also create a synthetic HID device called `GamePad-1`. DDHidLib tries to open this device using a private Apple plugin that third-party apps cannot load. The operation fails with `kIOReturnNoResources`. 

DDHidLib handles the failure with `@try` and `@finally`, but has no `@catch`. The resulting exception escapes the device enumeration loop and crashes the game before it reaches the actual controller. 

## The fix

The shim swizzles the affected method and adds `@try/@catch`. If a HID device cannot be opened, it is skipped instead of crashing the game:

```objc
@try {
    orig_addDevice(self, _cmd, hidDevice, hidClass, skipZeroLocations, devices);
}
@catch (NSException *e) {
    NSLog(@"[gof2fix] skipped unopenable HID device: %@", [e reason]);
}
```

The fix is injected at launch using `DYLD_INSERT_LIBRARIES`, leaving the original app untouched. 

## Notes

- The shim is built as **x86_64** because the game itself is x86_64. On Apple Silicon, it runs under Rosetta 2, so the injected library must also be x86_64.
- Apple Silicon requires ad-hoc signing with `codesign -f -s -`.
- Future macOS updates could break `DYLD_INSERT_LIBRARIES` support for this app.
- Controller button mapping is a separate game issue and can be changed in the game's settings. 

## Credits

Diagnosis and fix by **@Eight8100**.

DDHidLib is © 2007 Dave Dribin and is MIT licensed. The shim does not redistribute DDHidLib code.

This is an unofficial fix for an unmaintained game. 

## Licence

MIT. See `LICENSE`.
