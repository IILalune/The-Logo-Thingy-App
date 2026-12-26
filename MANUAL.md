# The Logo Thingy — Manual

Version v.03 · Apple Silicon · macOS 27 or later

## Installation

1. Quit any earlier copy if it is running.
2. Drag **The Logo Thingy** to **Applications**.
3. Open the copy in Applications and choose whether to allow logo control.

### If macOS blocks the app

This build is ad hoc signed and not notarized by Apple. macOS may say it cannot check the app and offer **Move to Trash**. Choose **Done** if you want to stop and check the source.

Only if you trust the source and have verified the download, open **System Settings → Privacy & Security** after the blocked launch and choose **Open Anyway**, if offered. Follow the system prompts. You do not need to disable Gatekeeper globally.

If macOS says the app is damaged, modified, or will damage your computer, do not override the warning. Stop and obtain a fresh copy from a trusted source or contact the maintainer. See [Apple’s guidance on opening apps safely](https://support.apple.com/en-us/102445).

## Controls

- **Light:** Turn on Logo illumination, choose Auto, Manual, or Battery brightness, and select Still, Breathe, Pulse, or Typing. The logo is controlled as one light.
- **Typing:** Each press adds to the glow for the selected countdown. Adjust Keys to peak and Fade response to change how the light builds and fades. Cross-app typing requires Input Monitoring.
- **Music:** Turn on Music and choose Lead for vocals and melody, or Beat for drums and bass. Adjust Sensitivity and Dynamics to shape the response. Music listens while enabled. Choose when to pause after silence, from 5 minutes to 1 day, or Never. When paused, select Resume to listen again.
- **Clamshell:** Effects can run with the lid closed when macOS keeps the Mac awake with an external display. This setting does not prevent lid sleep. A brief flash on lid closure has been reported.
- **Keep awake while lid is open:** Optionally prevent idle sleep while the lid is open. Closing the lid follows macOS sleep settings.
- **Appearance and menu bar:** Choose System, Light, or Dark and adjust the interface size. Keep in menu bar lets the app continue when its window is closed; choose Quit to stop it.

## Privacy and permissions

Logo control does not require the following optional permissions. Decline or revoke them in **System Settings → Privacy & Security**.

| Feature | macOS permission | Use |
| --- | --- | --- |
| Cross-app Typing | Input Monitoring | Counts presses and timing while active; typed text is not saved. Without access, counts only within the app. |
| Music | System Audio Recording | Measures Mac playback live while enabled; recordings are not saved. |
| Microphone | Microphone | Measures live input volume when enabled and another app uses the default microphone; recordings are not saved. |
| Notification flashes | Accessibility | Inspects visible banner structure and identifiers, not message text. This permission grants broader control than the feature uses. |

Turning a feature off stops its monitoring. Settings are stored locally. Open at login is optional.

## Troubleshooting

- **Logo stays dark:** Check Logo illumination, brightness, and compatible hardware. Try Still with a moderate Manual brightness.
- **Typing only works inside the app:** Allow The Logo Thingy under Input Monitoring, then reopen it if macOS asks.
- **Music does not react:** Turn Music on, allow System Audio Recording, and play audio from the Mac.
- **Logo remains fixed after quitting:** Restart the Mac to reload its native controller state.

Do not delete preferences while recovery is pending. On quit, the app attempts to re-enable the logo and return brightness control to macOS.
