<p align="center">
  <img src="assets/AppIcon.png" width="128" alt="The Logo Thingy icon: a golden square-pixel light burst">
</p>

<h1 align="center">The Logo Thingy</h1>

<p align="center">A little light show for the illuminated logo on a compatible MacBook Pro.<br>
<em>A LaLune Dorée product.</em></p>

<p align="center">
  <a href="https://raw.githubusercontent.com/IILalune/The-Logo-Thingy-App/refs/heads/v1.66-unofficial/outputs/The%20Logo%20Thingy%201.66%20%28Local%29.dmg">
    ⬇ Download for macOS (.dmg)
  </a><br>
  <sub>Version 1.66 · Local test build · macOS 27 or later · Apple Silicon · compatible illuminated-logo hardware</sub>
</p>

---

The Logo Thingy gives the lid logo a steady glow, a gentle breath, a rapid pulse, or a glow that follows your typing. Music, microphone activity, and notification banners can add their own reactions. The app controls the logo as **one light source**; it cannot address separate parts of the logo.

This is a hardware-specific project. The current download is a locally signed test build, not a notarized public release. Check [Compatibility](#compatibility) before installing.

Current release version is unofficial and will not have Apple developer ID. Please permit Apple security setting to run the App in Privacy Setting to proceed.

Known problem with typing, working on a fix. 

## Features

- **Still, Breathe, Pulse, and Typing** effects with smooth brightness transitions.
- **Auto, Manual, and Battery** brightness controls.
- **Beat and Lead music reactions** with Rap, Trap, Bass, Jazz, and High energy EDM starting profiles. Adjust gain, flash depth, rate, and drop impact. Music and Typing can work together.
- **Microphone reaction** while enabled and another app is using the default microphone.
- **Notification flashes** with a choice of two or three flashes and a test button.
- **Clamshell support** while the Mac remains awake on power or with an awake external display.
- A resizable window, optional menu bar controls, saved settings, and optional launch at login.

## Install

1. Download [The Logo Thingy 1.66 DMG](https://raw.githubusercontent.com/IILalune/The-Logo-Thingy-App/refs/heads/v1.66-unofficial/outputs/The%20Logo%20Thingy%201.66%20%28Local%29.dmg) and open it.
2. Drag **The Logo Thingy.app** to **Applications**.
3. Open the app. On first launch, choose whether to let it control the logo. **Keep Off** is the first choice.

The logo-control request is an in-app choice; macOS has no separate logo-light permission. This local build is not Developer ID signed or notarized. macOS may ask you to allow it in **System Settings → Privacy & Security → Open Anyway** after the first launch attempt. Only do this for a copy you trust.

### Optional macOS access

| Feature | Permission | Why it is needed |
| --- | --- | --- |
| Typing across apps | Input Monitoring | Counts presses when another app has focus; it does not save keys or typed text. |
| Notification flashes | Accessibility | Detects new banners by structure and identifiers, not message text. |
| Music reaction | System Audio Recording | Measures playback energy while enabled; no recordings are saved. |
| Microphone reaction | Microphone | Measures live volume while enabled and another app uses the default microphone. |

macOS may ask for access again when a locally signed build is replaced. Install and run the same copy from Applications so its privacy approvals stay associated with that copy.

## Using the light

Turn on **Logo illumination**, choose a brightness mode, then choose an effect. The app remembers your choices between launches.

| Control | What it does |
| --- | --- |
| Auto | Follows screen brightness and ambient light. In Clamshell, it holds the prior level while the screen is off. |
| Manual | Sets the peak brightness independently with the slider. |
| Battery | Uses battery charge as the peak level. |
| Still | Holds the selected level. |
| Breathe | Slowly rises and falls. |
| Pulse | Repeats a faster pulse; the UI marks speeds above 3× as rapid flashing. |
| Typing | Each press adds a timed count, then the light fades as typing slows. |

Typing starts with a **12-second** key countdown, **105 active keys** to reach peak, and a **0.30-second** fade response. All three can be adjusted. **Test key** previews a press. The status line tells you whether the app is counting across apps or only within its own window.

### Music, microphone, and notifications

**Beat** responds to lower-frequency rhythm accents; **Lead** follows upper-frequency energy and sudden changes. The music profiles are starting points, so adjust them for a track and your preferred brightness. With Still selected, music can brighten the logo and then fade back to your Still level when playback stops. The Manual slider sets the peak.

**React to microphone** follows live input when enabled. **Flash for notifications** responds to new macOS banners; use **Test flash** to preview it. Audio is measured live and no recordings are kept.

### Window and menu bar

Resize the window by dragging a corner, or choose an Interface size from 85% to 130%. **Keep in menu bar** provides compact controls when the window is closed. **Open at login** uses macOS Login Items.

## Compatibility

- Built for **macOS 27 or later**, **arm64**, and a Mac with compatible illuminated-logo hardware. It is not a general MacBook backlight controller.
- Logo control relies on macOS interfaces Apple does not document for third-party use. Behavior can vary across models and system updates. The app reports when a controller is unavailable.
- The logo is a single controllable light. Wave-like effects change overall brightness, not individual LEDs.
- Clamshell effects require the Mac to remain awake. A sleeping Mac cannot animate the logo.
- Very fast music or lid transitions may show a small brightness change.

## Privacy and leaving the app

Settings are saved locally in macOS preferences under `local.lalunedoree.lid`; there is no separate settings file. Quitting releases the app's effects and attempts to restore the Mac's native logo behavior and brightness mapping. If the logo remains at a fixed level after quitting, restart the Mac before testing further.

Input Monitoring counts presses without storing text. Audio is measured live and no recordings are kept. The app does not require an account or send usage data to a server.

## Build from source

You need a compatible Mac and Xcode Command Line Tools. The release script compiles the Swift source, generates the icon, signs a local test app, and packages a ZIP and DMG:

```sh
./scripts/release.sh --local 1.66 67 /path/to/empty/output
```

The script refuses to overwrite an existing archive. Its `--distribution` mode requires your own Developer ID certificate, team ID, and notarytool profile. A public release should be signed, notarized, and tested on the target hardware.

```text
work/       Swift app, light controller, and reactive inputs
scripts/    release packaging, app metadata, entitlements, icon generator
tests/      typing countdown check
assets/     README and app icon artwork
outputs/    version 1.66 local DMG and ZIP
```

## Troubleshooting

- **Logo stays dark:** check Logo illumination, hardware availability, the selected brightness level, and whether the Mac is awake. Try Still at a moderate Manual level.
- **Typing only counts inside the app:** grant Input Monitoring to the installed copy, then quit and reopen it if macOS requests that step.
- **Notifications appear but the logo does not flash:** grant Accessibility to the installed copy and use Test flash to separate banner detection from light output.
- **Music does not react:** turn on React to music, grant System Audio Recording, and check that playback is coming from this Mac.
- **Logo remains fixed after quitting:** restart the Mac to reload its native controller state.

For reproducible bugs, use the [bug report form](.github/ISSUE_TEMPLATE/bug_report.yml). Do not post private logs or vulnerability details in a public issue.

## Community and license

Bug reports, accessibility feedback, feature ideas, and documentation improvements are welcome. Read [Contributing](CONTRIBUTING.md), the [Code of conduct](CODE_OF_CONDUCT.md), [Accessibility](ACCESSIBILITY.md), and the [Security policy](SECURITY.md) before submitting. The project is maintained by Paul Hoang with AI-assisted development and testing on compatible hardware.

The source is **available for private personal, noncommercial use** under the [The Logo Thingy Personal Use License](LICENSE.md). It is not licensed for public redistribution or commercial use without written permission. The separate LaLune Dorée Emulator has its own license.

Donations are optional and appreciated. If you enjoy the project, [visit IILalune on GitHub](https://github.com/IILalune) for ways to support future work.
