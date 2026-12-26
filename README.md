<p align="center"><img src="assets/ReadmeNight.svg" alt="A crescent moon and stars in a cloudy night sky"></p>

<p align="center">
  <img src="assets/AppIcon.png" width="112" alt="The Logo Thingy icon">
</p>

<h1 align="center">The Logo Thingy</h1>

<p align="center"> >.< </p>

<p align="center">
  <a href="https://raw.githubusercontent.com/IILalune/The-Logo-Thingy-App/refs/heads/offical-release/outputs/The%20Logo%20Thingy%20v.03.dmg"><strong>Download for macOS</strong></a>
  &nbsp;·&nbsp; <a href="MANUAL.md">Manual</a>
  &nbsp;·&nbsp; <a href="#privacy">Privacy</a>
</p>

<p align="center"><sub>v.03 · MacBook Pro with PROLED XDR · macOS 27 or later.</sub></p>

---

> This build is ad hoc signed and is not notarized by Apple. See [installation](MANUAL.md#installation) for macOS security prompts.

**v.03 patch:** Restores the logo when quitting and adds optional keep-awake mode for an open lid. Closing the lid follows macOS sleep settings.

## Get started

1. Open the downloaded DMG and read **Manual.html**.
2. Drag **The Logo Thingy** to **Applications**.
3. Open it from Applications and choose whether to enable logo control.

macOS may say it cannot check the app for malicious software. If you trust the source and have verified the download, follow the instructions in the [manual](MANUAL.md). If macOS reports that the app is damaged, modified, or will damage your computer, stop and obtain a fresh copy from a trusted source. Do not disable Gatekeeper globally.

## Compatibility

- MacBook Pro with a PROLED XDR display and illuminated logo.
- macOS 27 or later.
- The app uses undocumented macOS hardware interfaces; compatibility can change with system updates. The logo is controlled as one light.

## Privacy

Logo control does not require access to keyboard input, audio, or Accessibility. These are optional for Typing, Music, Microphone, and notification effects. Accessibility grants broader control than notification detection uses. You can decline or revoke any permission in **System Settings → Privacy & Security**.

Typing counts presses without saving typed text. Audio is measured live without saving recordings. Settings stay on the Mac. See the [manual](MANUAL.md) for details.

## Help and development

Read the [manual](MANUAL.md) for controls, permissions, and troubleshooting. Report a bug using the [issue form](.github/ISSUE_TEMPLATE/bug_report.yml); please don’t post private logs or security details.

To build the sandboxed app from source, run `LALUNE_ARTIFACT_LABEL=v.03 ./scripts/release.sh --sandbox-release 0.03 3 /path/to/output`. The resulting app is ad hoc signed and not notarized.

## Support

If you enjoy The Logo Thingy, donations and support are always appreciated. You can [support the project on GitHub Sponsors](https://github.com/sponsors/IILalune).

## License

Available for private personal, noncommercial use under the [The Logo Thingy Personal Use License](LICENSE.md). Public redistribution and commercial use require written permission.
