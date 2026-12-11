# Sandbox experiment

This is an **experimental local test**, not a release candidate. It has a separate app name, bundle identifier, preferences container, and permission entries so it does not replace the regular app. Do not run both copies at the same time: both can control the same light and power settings.

The build enables macOS App Sandbox and temporary exceptions for Mach lookup of `com.apple.backlightd` and IOKit access to `AppleARMPWMDevice`. The latter is scoped to a device class, not individual properties. These exceptions grant additional capabilities inside the sandbox and rely on undocumented system components that may change. The helper inherits the app sandbox. This build is ad hoc signed, not notarized or independently authenticated.

The following have been checked on one Mac: the sandboxed app can read the logo mode and find the direct logo interface; a separate harness was denied access to a source file outside its container; and the inherited helper launched and exited with its hardware restoration cancelled. A locally re-signed test with the PWM exception reported a successful change to 40% brightness; the initial 1.81 package without that exception failed to change brightness. These checks do not establish that Clamshell, crash recovery, permissions, keyboard monitoring, microphone, system audio, notification detection, login items, or other models work correctly.

## Live checks — December 11, 2026

On the same Mac, the locally re-signed 1.81 test with the PWM exception responded to a synthetic 700 Hz rhythm: displayed output changed from 40% to 56% and back. This confirms a live reaction, not beat-timing accuracy or behavior across songs. In Manual mode, the test saved the original hardware mapping and applied its temporary mapping. After the app was force-killed, the inherited helper restored the original mapping within the next probe, and both app and helper exited. This is one force-quit scenario, not a test of power loss, helper failure, lid closure, or all recovery paths. The 1.82 test package contains the PWM exception but was not itself used for these live checks.

The recovery watchdog was subsequently changed to recognize a terminated helper and allow it to be replaced. An automated check killed a disposable stand-in helper and verified that it was no longer marked active and could be restarted. This is not an end-to-end hardware test of a real helper failure. A brief bright flash during lid closure has been reported and remains under investigation.

Before considering release, test the remaining features and their disable/revoke/quit paths on supported hardware, including power and display transitions and other crash-recovery scenarios. Verify that native brightness and sleep behavior are restored. Never clear the app's preferences while recovery is pending. A separate independent security review and an authenticated release process remain necessary. Optional keyboard, audio, and Accessibility permissions are still controlled by macOS; the sandbox does not replace those permissions.

To build this experiment from source:

```sh
LALUNE_SANDBOX_TEST=1 LALUNE_SKIP_DMG=1 ./scripts/release.sh --local 1.83 183 /path/to/output
```
