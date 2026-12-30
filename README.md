# Phone Deck

Turn an Android phone into a panel of buttons for your Mac: open apps, control sound and music, press shortcuts, arrange windows and run several steps with one tap. It works over your own Wi-Fi, with no account and no cloud.

Needs macOS 15 or later and Android 11 or later. Phone Deck is an independent project and isn't connected to any maker of button hardware.

## Install

1. **Mac:** unzip `PhoneDeck-mac.zip`, move Phone Deck to Applications and open it. It isn't notarised by Apple, so macOS blocks the first try: go to System Settings > Privacy & Security and choose Open Anyway.
2. **Phone:** open `PhoneDeck-android.apk` on the phone and allow the install.
3. **Pair:** click the grid icon in the Mac's menu bar, choose **Pair a phone**, and tap **Pair** on the phone. If both show the same code, confirm it on the Mac.

macOS asks for two permissions: *local network*, so the phone can find the Mac, and *Accessibility*, so buttons can press keys. After updating the Mac app you may have to switch Accessibility off and on again.

## Use

- **Edit buttons** in the menu opens the editor. Buttons can only be changed on the Mac.
- On the phone, swipe between tabs. The deck locks with the phone's fingerprint or PIN; a phone without either opens straight away.
- If you use Claude Code, an **AI** tab shows which chats need you, which are working and which have finished. Tap one to open it on the Mac. It covers Claude Code chats only.
- **Start at login** and **Unpair phones** are in the same menu.

## Privacy and security

- Nothing is sent to the internet. There are no analytics.
- The phone and Mac talk over TLS. When they pair, the phone remembers that Mac's certificate and accepts no other.
- A paired phone can press the buttons you made. It can't change them or read your files.
- For the AI tab, the Mac app reads the status files and log that Claude keeps on your Mac. Chat titles, their status and a short note on what each one needs go to your paired phone and nowhere else.
- Button settings are stored unencrypted in `~/Library/Application Support/PhoneDeck`, so don't put passwords in text buttons.

## Build

`tools/fetch.sh` downloads a JDK and parts of the Android SDK (which has its own licence). Then `release.sh` makes both apps. `build.sh` alone builds the Mac app for yourself. If adb is installed, a phone in USB debugging mode is also paired and updated by cable.

| | |
|---|---|
| `main.swift`, `Secure.swift`, `Pairing.swift`, `Chats.swift` | Mac app |
| `editor.html`, `icons.js` | Button editor |
| `tools/font.py` | Draws the pixel font inside `icons.js` |
| `android/` | Phone app |

## Licence

MIT, see [LICENSE](LICENSE).
