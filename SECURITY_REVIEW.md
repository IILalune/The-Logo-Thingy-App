# Security and privacy review — 1.78 local test build

Reviewed on December 11, 2026. This is a source and packaging review, not an independent penetration test or proof that the app is safe. No app was installed or launched, no personal data was collected, and no live hardware, permission-revocation, network-traffic, or crash-recovery tests were performed during this review.

## Release decision

**Do not describe 1.78 as independently verified or release-ready yet.** The main gaps are release identity and provenance, lack of sandbox containment, and untested recovery from hardware-control failures. These are risks and validation gaps, not proof of an exploitable vulnerability or evidence that private data has leaked.

## Findings

### High — local signing does not authenticate the publisher

The local build is ad hoc signed ([release script](scripts/release.sh#L17)). Its signature passed `codesign --verify --deep --strict`, but that only establishes that its sealed contents match its own signature; it does not establish who supplied it. The extracted 1.78 app has `Signature=adhoc` and no team identifier. Gatekeeper's `spctl` assessment rejected it. Apple has not notarized it. A substituted app could also be ad hoc signed. Apple notes that ad hoc identity is tied to a particular version, which also explains why permissions may need to be granted again after replacing a local build ([Apple code-signing requirements](https://developer.apple.com/documentation/technotes/tn3127-inside-code-signing-requirements)).

**Before release:** Clearly label unsigned/local builds and use a consistent, trustworthy distribution channel. Publish a release checksum and authenticate it through a separate trusted channel or a public-key signature whose verification key users can independently verify. A checksum distributed beside a download alone does not authenticate its source. Developer ID and notarization are Apple's supported route for independently identified macOS distribution, but are not prerequisites for a private local test; do not imply that a free alternative is equivalent to Apple notarization.

### High — no App Sandbox containment

The app's only declared entitlement is audio input; it does not include the App Sandbox entitlement ([entitlements](scripts/App.entitlements)). Hardened Runtime is enabled in the local signature, but it is not App Sandbox. If the app or an accessible library were compromised, it could have the user's ordinary process privileges, subject to macOS protections and the permissions granted to it. In particular, Accessibility is a broad system permission, even though the notification scanner deliberately requests only banner structure and identifiers ([notification scanner](work/NotificationBanners.swift#L86)). Apple describes App Sandbox as a way to limit access to system resources and user data ([Apple documentation](https://developer.apple.com/documentation/security/app-sandbox)).

**Before release:** Test whether sandboxing is compatible with logo I/O, the helper, input monitoring, audio taps, and optional Accessibility. Do not claim sandbox protection unless the exact shipped build is sandboxed and those features have been tested. If compatibility requires no sandbox, disclose that decision and minimize optional permissions and privileges.

### Medium — hardware and sleep recovery require failure testing

Manual brightness stores the previous hardware mapping in user preferences before changing an undocumented CoreBrightness property, and attempts restoration on exit or after a crash ([mapping recovery](work/LogoHardware.swift#L45)). If that backup is deleted or corrupted before restoration, or the private API behaves differently, the original mapping may not be recoverable by this mechanism. Clamshell mode also uses a private sleep-control operation and power assertions ([power helper](work/LidPower.swift#L46)). The code includes recovery paths, but they have not been proven under force quit, helper failure, power loss, lid/display transitions, permission changes, or system updates.

**Before release:** Test those failure cases on supported hardware with a recovery plan. Do not clear preferences while the app or its recovery helper is active or while a recovery backup remains pending. Document how to restore normal behavior and when to restart. Consider making recovery state independent of ordinary user settings and visibly reporting a failed restoration.

### Medium — no verifiable release/source baseline in this workspace

The current workspace has no Git commits and its project files are untracked. The review therefore cannot tie the distributed binary to a committed, reviewed source revision or demonstrate a reproducible build. The release script can verify an Apple signing identity in distribution mode, but the reviewed artifact is a local build ([release script](scripts/release.sh#L77)).

**Before release:** Create and review a source snapshot under version control, identify the exact revision used to build, review release changes, and record artifact hashes. Establish an authenticated release process. Do not claim reproducibility without testing it.

### Medium — user visibility and revocation need live tests

Keyboard monitoring is enabled only in Typing mode; music, microphone, and notification reactions default off in a fresh preferences domain. Their code paths stop their respective monitors when turned off or the playback session stops ([typing](work/TypingInput.swift), [input lifecycle](work/LidLune.swift#L1202), [stop](work/LidLune.swift#L1613)). However, source inspection and the existing tests do not establish that all OS resources stop promptly after every toggle, permission revocation, window close, sleep, or crash. Saved settings can cause previously enabled features to resume on a later launch. When the menu bar keeps the app running, closing its window is not the same as quitting.

**Before release:** Test permission denial, grant, revocation, toggling off, quit, and relaunch for every feature; verify system indicators and active audio/event resources. Make the active state and background behavior easy to see. Consider an explicit in-app privacy notice before requesting broad Accessibility access.

## What the source review found

- Typing uses a listen-only key-down event tap and stores press timestamps for a bounded countdown; no key characters or key codes are intentionally retained. The OS event itself may contain a key code.
- Music and microphone callbacks process audio in memory into level measurements; no audio-recording file writer was found in the reviewed source.
- The notification scanner inspects roles, subroles, and identifiers and does not traverse inside recognized banners for their message text.
- No networking API calls, external analytics SDK, or upload path were found in the reviewed app source. This is not a packet capture or a guarantee about OS frameworks or a modified binary.
- Optional reactive settings are saved in macOS preferences. Open at login and Clamshell are separately user-controlled. The helper is launched from the app bundle and uses pipes, not a network service.

## Checks performed

- Examined the Swift source, helper, app entitlements, permission descriptions, install guidance, and release script.
- Extracted the 1.78 ZIP, verified the app and nested helper signatures with `codesign --verify --deep --strict`, and inspected their signing details and app entitlements.
- Gatekeeper assessment returned `rejected` for the local build. This is consistent with the build being ad hoc signed and not notarized; it does not by itself diagnose malware.
- ZIP integrity, plist syntax, shell-script syntax, Typing countdown checks, and Music response checks passed. The two existing tests cover calculations, not privacy, hardware, OS permissions, or adversarial security.
- 1.78 ZIP SHA-256: `c26d2dcbd0529afc050c8a67b95218ba1b5505b0e0bc2675e86bbf6c0c5082a4`.
- 1.78 DMG SHA-256: `714177247dd0bb329ef3f30e8e9b59dfcf7798a215b48c051911d8a4f023bbb9`.

Hashes identify the reviewed files; they are not proof of origin unless authenticated independently.
