# Contributing

Bug reports, documentation corrections, accessibility feedback, and feature ideas are welcome. Please follow the [code of conduct](CODE_OF_CONDUCT.md). For a suspected vulnerability, use the [security policy](SECURITY.md) instead of a public issue.

## Report a bug

Use the bug report form. Include the app version, macOS version, Mac model, whether the lid was open or closed, brightness mode, selected effect, and steps to reproduce. For music or microphone behavior, describe the kind of sound and relevant settings. Say whether the physical logo, LIVE OUTPUT readout, or both behaved unexpectedly.

Review screenshots and logs before posting them. Remove private text, notifications, audio, device identifiers, and personal paths. Do not upload recordings or typed content.

## Suggest a change

Describe the experience you want and how you would expect the controls to behave. For light effects, mention the speed, brightness range, and transition that matter to you. Suggestions do not promise an implementation timeline.

## Source changes

The [license](LICENSE.md) allows private personal modifications but does not grant general redistribution rights. Please contact the maintainer before submitting a source-code pull request so the contribution and its reuse can be agreed in writing. GitHub's platform permissions for viewing and forking a public repository still apply.

If a source change is arranged:

1. Keep the change focused and explain the user-visible behavior.
2. Build on compatible hardware and list the checks you actually ran. The typing countdown check is in `tests/TypingCountdown.swift`.
3. Check affected modes, brightness changes, quitting, and lid transitions on hardware when applicable. A build alone cannot verify physical logo behavior.
4. Update the README or help text when controls or permissions change.
5. Exclude personal settings, logs, recordings, unrelated builds, and generated files.

Only submit material you have the right to contribute. Preserve existing copyright and third-party notices. AI-assisted changes require the same review and verification as other changes.
