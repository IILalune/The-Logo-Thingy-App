# Security policy

## Supported version

Security fixes target the latest build, currently **1.66**. Earlier local builds are not routinely updated. This is a volunteer-maintained, hardware-specific project; response times and fixes cannot be guaranteed.

## Report a vulnerability

Use **Report a vulnerability** on this repository's Security tab if GitHub makes it available. If it is unavailable, open an issue titled **Private security contact requested** with no technical details or attachments so the maintainer can arrange a private channel.

In the private report, include the app version, macOS version, Mac model, what could go wrong, and steps to reproduce. Redact private paths, notification text, typed content, audio, and other personal data from logs or screenshots.

Do not post exploit details, recordings, or personal information in public issues or pull requests. Test only on systems you own or are authorized to use, and coordinate disclosure so users have time to receive a fix. There is no paid bug bounty.

## Scope

Reports about unintended access to keyboard events, microphone or system audio, notification contents, hardware control, persistence after quit, or data exposure are welcome. Ordinary effect tuning and compatibility problems belong in bug reports.

The app uses macOS permissions for optional reactive features. These reduce unintended access but are not a guarantee against bugs. The local DMG is not Developer ID signed or notarized.
