# CueSheet Companion 1.4.0

A local desktop application with a browser-based editor. Requires Python 3.10+ and a current desktop browser. No external packages, cloud account or subscription.

1. Extract the ZIP. On Windows run Start-Windows.cmd (or py -3 companion.py). On macOS run Start-Mac.command (or python3 companion.py in Terminal). On Linux run sh Start-Linux.sh (or python3 companion.py).
2. The companion opens http://127.0.0.1:8765/ in your browser. Keep its terminal window running. Allow incoming connections on trusted/private networks only if prompted by the firewall.
3. Connect iPad and laptop to the same trusted Wi-Fi (or laptop hotspot). In CueSheet 1.4.0, open Companion, Pair / change laptop, then enter the displayed IPv4 address and key. Refresh.
4. Create shows and cues in the desktop editor and click Publish to iPad. On the iPad tap the laptop show to download. To move an existing iPad show to your laptop, tap it under iPad → laptop and confirm. Later laptop edits create a new revision.
5. Optional auto-refresh checks linked shows every eight seconds while the iPad library is open. Never during cue editing or show mode. Changes to the timeline reset cue progress. If both devices edit a show, updates are not silently merged; download explicitly to preserve the iPad version as a local copy, or cancel. Publishing uses optimistic revision checks.
6. Shows are stored offline on the iPad and on the laptop in ~/.cuesheet/library.json (with .bak backup). Export JSON from the desktop for a standalone copy. No automatic upload from the iPad, no remote control of GO, no internet sync. An offline iPad works as before.

Security: local HTTP is unencrypted for legacy iOS 9 support. The random pairing key authorizes read/write of the entire companion library; only use a private, trusted network. Do not forward port 8765 or expose it publicly. The editor and pairing-key endpoint are restricted to localhost. Close the companion when not needed. A different port may be set with --port. If the laptop IP changes, pair with the new address using the same key.

Known limits: 24 positions, 5000 cues/show, 500 shows and an 8 MB total library. Physical iPad and desktop platform testing still required. For a production show, keep a separate backup and verify the imported cues before starting.
