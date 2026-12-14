<img src="Resources/AirPodsPause.svg" width="88" height="88" alt="Single AirPod beside pause bars">

# AirPods Pause

Keep listening on your phone when a browser, video, or background task starts playing audio on your Mac. AirPods Pause lives in the menu bar and leaves your automatic switching preference alone.

## Use it

Click the single AirPod with pause bars in the menu bar. The bars fill in with a dark or light background when a pause is active. If you have several paired headsets, pick one under **Choose headphones**. The app remembers that pair on this Mac.

| Action | What happens |
| --- | --- |
| **Pause until I resume** | Keeps the selected headphones off this Mac until you resume or quit. |
| **15 minutes**, **30 minutes**, **1 hour**, **2 hours** | Starts a countdown in the menu bar. Choosing a new duration replaces the current pause. |
| **Connect to Mac now** | Ends the pause and requests a Bluetooth connection to the selected pair. This can move audio away from your phone. |
| **Resume switching** | Ends the pause without pulling audio away from your phone immediately. |
| **Reconnect when timer ends** | Opts in for the current timer. Only attempts a reconnect if the app disconnected that pair. |
| **Connect to Mac** | Requests a connection after the pause has already ended. |
| **Option-click** the icon | Starts a 30-minute pause or resumes switching. |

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

macOS can remember a manual disconnect even after the pause ends. Use **Connect to Mac now** or **Connect to Mac** to reconnect. The app waits for a recent disconnect to settle and checks that the Bluetooth link stays up. If audio still plays through the speakers, select the headphones under **Control Center → Sound**.

Timer expiry does not request a connection by default. To opt in, start a timer, reopen the menu and enable **Reconnect when timer ends**. Changing the timer resets the choice. The app skips a reconnect if the timer expired at least 30 seconds ago, for example while your Mac was asleep. Quitting never requests a connection.

The app keeps the selected Bluetooth address in local preferences. It has no analytics, network requests, or microphone access. It never unpairs devices or turns Bluetooth off. If a saved pair disappears, choose another pair explicitly.

## Recover on next playback

A pause can outlast a listening session. On macOS 14.2 and later, **Recover on next playback** is on by default. If this app issued a disconnect, it saves the pair’s address across relaunches. After the pause, the app checks for new playback from the frontmost app on the Mac’s built-in audio output. It will not force a connection just because time passed.

For a few seconds at playback start, the app checks local Smart Routing messages for that pair using two filtered queries to `/usr/bin/log show`. It looks for an in-ear, idle headset and a recent decision by macOS to skip it because of a manual disconnect. When these conditions match, the app tries one connection. The app does not save the messages or app names. Recovery stops on connection, device change, or when you uncheck the option.

This is best effort. The logs are undocumented and can be delayed, missing, redacted or changed by macOS. Playback in background apps, including phone audio that starts just after a reading, may not be detected. You can always choose **Connect to Mac** yourself. Enable **Open at login** if you want recovery to run after a reboot.

## Development

Run `swift test` to test pause modes, expiry, device selection, and reconnect handling without disconnecting any hardware. Run `./Scripts/build.sh` to create and verify the app bundle.

Tested with AirPods Pro on Apple silicon. Other Bluetooth headphones that macOS identifies as headphones, headsets, or hands-free devices may also appear.

[MIT license](LICENSE) · Independent project, unaffiliated with Apple.
