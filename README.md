<img src="Resources/Icon.png" width="88" alt="">

# AirPods Pause

Keep listening on your phone when a browser, video, or background task starts playing audio on your Mac. AirPods Pause lives in the menu bar and leaves your automatic switching preference alone.

## Use it

Click the AirPods icon. If you have several paired headsets, pick one under **Choose headphones**. The app remembers that pair on this Mac.

| Action | What happens |
| --- | --- |
| **Pause until I resume** | Keeps the selected headphones off this Mac until you resume or quit. |
| **15 minutes**, **30 minutes**, **1 hour**, **2 hours** | Starts a countdown in the menu bar. Choosing a new duration replaces the current pause. |
| **Resume now** | Lets macOS manage the connection again. |
| **Option-click** the icon | Starts a 30-minute pause or ends any active pause. |

Search for **AirPods Pause** in Raycast or Spotlight to open the menu. **Open at login** is optional. Every launch starts unpaused.

## Build and install

Requires macOS 14 or later and Xcode with the macOS SDK. There are no third-party dependencies. This is a source distribution. The build script signs the app locally.

```sh
git clone https://github.com/WilliamKeating/AirPodsPause.git
cd AirPodsPause
./Scripts/build.sh
mkdir -p "$HOME/Applications"
ditto ".build/AirPods Pause.app" "$HOME/Applications/AirPods Pause.app"
open "$HOME/Applications/AirPods Pause.app"
```

Quit any running copy before updating. Allow Bluetooth access if macOS asks. If your headphones are missing, check **System Settings → Bluetooth** and **Privacy & Security → Bluetooth**, then reopen the menu.

## What a pause does

The app disconnects the selected headphones from this Mac using IOBluetooth. During a pause it listens for new connections and checks every five seconds as a fallback. A brief interruption can still happen before macOS reports a reconnection. Manual connections to this Mac are also disconnected while paused.

Resuming stops these checks. It never forces audio onto either device. You may need to select your headphones on the phone or Mac. If your Mac was playing audio, it may continue through its speakers.

The app keeps the selected Bluetooth address in local preferences. It has no analytics, network requests, or microphone access. It never unpairs devices or turns Bluetooth off. If a saved pair disappears, choose another pair explicitly.

## Development

Run `swift test` to test pause modes, expiry, device selection, and reconnect handling without disconnecting any hardware. Run `./Scripts/build.sh` to create and verify the app bundle.

Tested with AirPods Pro on Apple silicon. Other Bluetooth headphones that macOS identifies as headphones, headsets, or hands-free devices may also appear.

[MIT license](LICENSE) · Independent project, unaffiliated with Apple.
