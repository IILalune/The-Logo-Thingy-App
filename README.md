# The Logo Thingy

A small macOS app for the illuminated lid logo on a compatible MacBook Pro. It is a LaLune Dorée product.

## Download and support

- [Download The Logo Thingy 1.66 local test DMG](outputs/The%20Logo%20Thingy%201.66%20%28Local%29.dmg).
- The source is available to read and privately modify under the [personal-use license](LICENSE.md). Public sharing and commercial use need written permission.
- Donations are optional and appreciated. If the app brightens your day, please visit [IILalune on GitHub](https://github.com/IILalune) for current ways to support the work. Every bit helps keep development going (and dinner on the table).

## Install and start

Open the DMG and drag **The Logo Thingy.app** to **Applications**. On first launch, the app asks whether it may control the logo. **Keep Off** is the first choice and leaves the Mac's current logo behavior alone. This is an in-app choice; macOS does not provide a separate logo-light permission.

The app saves your effect, brightness mode and Manual level, Typing controls, Clamshell choice, music controls, and on/off switches locally in macOS preferences under `local.lalunedoree.lid`. You do not need to manage a separate settings file. Quitting releases the app's effects and attempts to restore the native logo state and brightness mapping. Reopening the app loads your saved choices. macOS manages privacy approvals separately, so a newly signed local copy may need permission again.

## Light controls

| Control | What it does |
| --- | --- |
| Logo illumination | Turns the app's logo output on or off. The first launch starts with app control off. |
| Auto | Uses the Mac's screen and ambient-light response. |
| Manual | Sets the light level independently with the brightness slider. |
| Battery | Uses the current battery charge as the peak level. |
| Still | Holds a steady light at the chosen level. |
| Breathe | Slowly fades in and out. |
| Pulse | Repeats a faster pulse; speeds above 3× are marked as rapid flashing. |
| Typing | Counts active key presses and fades after typing slows or stops. |
| Clamshell | Allows an enabled effect to continue with the lid closed when an external display is awake or the Mac is powered and can remain awake. |

The logo is one light source. Effects change its overall brightness; they cannot address separate regions of the logo.

## Typing

Typing starts at a **12-second key countdown**, **105 keys to peak**, and **0.30-second fade response**. These values can be adjusted in the window. **Test key** lets you preview a press.

For keys in other apps, enable **Input Monitoring** when macOS asks. The status line says whether the app is counting across apps or only inside its own window. The app counts presses without recording characters or saving typed text. If you replace a locally signed build and macOS asks to quit and reopen it, do that before testing background typing. Typing remains its own effect when music is quiet; music can add light while both are enabled.

## Reactive light

- **Music:** React to music measures Mac playback only while enabled. **Beat** follows kick and snare accents; **Lead** follows upper-frequency energy and sudden drops. Rap, Trap, Bass, Jazz, and High energy EDM are starting presets. Gain, Flash depth, Flash rate, and Drop impact can be adjusted. Quiet passages receive a gentle lift; strong hits retain room to brighten. With Still selected, the logo follows music and returns to the selected Still level after playback stops. The Manual slider sets its peak.
- **Microphone:** React to microphone follows live input only while the switch is on and another app is using the default microphone. Capture closes when that use stops.
- **Notifications:** Flash for notifications watches new macOS banners with Accessibility approval. Choose two or three flashes and use **Test flash** to preview the response.

Audio is measured live. The app does not save recordings. Notification detection checks banner structure and identifiers, not message text.

## Window and menu bar

The window can be resized and has Interface size choices from 85% to 130%. **Keep in menu bar** adds compact controls; closing the window can leave the app running there. **Open at login** uses macOS Login Items. These choices are optional.

## Compatibility and release

The hardware controls use macOS interfaces that Apple does not document for third-party logo control. Compatibility depends on the Mac model and macOS version; the app reports when the controller is unavailable. The current build targets macOS 27 or later and an arm64 Mac with the illuminated logo hardware.

The local DMG is for testing. A public build needs a stable Developer ID signature and notarization, followed by checks of Manual → Auto → Quit, Typing across apps, and a fresh-install permission flow on the target hardware. The release script is `scripts/release.sh`; it produces the app ZIP and drag-to-Applications DMG.
