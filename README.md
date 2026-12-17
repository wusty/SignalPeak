<img align="right" src="docs/icon.png" width="96" alt="">

# SignalPeak

**Where on your desk does your Mac get the best Wi-Fi?** SignalPeak is a small macOS menu bar app that helps you compare spots on your desk. Set a starting score, move your Mac, and watch what changes. **82 +10** means your Wi-Fi quality is now 82 out of 100, up 10 points.

By default, SignalPeak checks more often while you’re comparing positions and slows down in the background to save battery. In Low Power Mode, it checks just once every 10 seconds in the background. Your readings stay on your Mac.

Built with Swift and native macOS frameworks. No accounts, analytics, or third-party dependencies.

<img src="docs/light.png" width="47%" alt="SignalPeak in light mode showing a quality score of 79"> <img src="docs/dark.png" width="47%" alt="SignalPeak in dark mode showing the same readings">

*Light and dark previews with sample readings.*

## Get SignalPeak

Requires **macOS 14 Sonoma or later** and Wi-Fi.

**Apple silicon** — Download the app ZIP from [the beta release](https://github.com/wusty/SignalPeak/releases/tag/v0.9.0), unzip it, and drag SignalPeak into Applications. Open it and look for five bars near the clock. The beta is ad-hoc signed and hasn't been notarized by Apple. If macOS blocks it, build locally using the steps below.

### Build from source

You'll need a Mac with Wi-Fi and the full Xcode app installed in Applications. Open Xcode once to finish setup. SignalPeak has no third-party dependencies.

1. On GitHub, choose **Code → Download ZIP** and double-click the downloaded ZIP to unpack it.
2. Open Terminal. Type `cd` followed by a space, drag the unpacked folder into Terminal, then press Return.
3. Paste this command and press Return.

   ```sh
   ./build.sh && open build/SignalPeak.app
   ```

Look for **five ascending bars** near the clock. SignalPeak runs in the menu bar and has no Dock icon.

To open it again later, double-click **SignalPeak** in the **build** folder. You can also drag the app into Applications.

## Compare two positions

1. Leave your Mac in its usual spot for about 10 seconds.
2. Click the bars, expand **Compare positions**, and choose **Set starting score**.
3. Move your Mac to a second spot. Keep the lid angle the same and wait at least 5 seconds.
4. Check the change next to the score. **+8** means better, **−8** means worse, and **+0** means unchanged.
5. Move back and repeat. Look for an improvement that lasts across several readings.

Choose **Use current score as start** to compare more spots against your new favorite. Choose **End comparison** to return to the usual menu bar display. Comparisons end automatically 10 minutes after you set or replace the starting score.

## Read the graph

Click the bars to see the last minute of readings. The newest values are on the right. Follow each line over time. Signal and noise use a different scale from SNR, so crossing lines have no special meaning.

| Reading | What it tells you | Better |
| --- | --- | --- |
| Signal | How strongly your Mac hears the Wi-Fi access point | Closer to zero, e.g. −50 beats −70 dBm |
| Noise | Background radio noise | More negative, e.g. −95 beats −80 dBm |
| SNR | How far the signal rises above the noise | Higher |
| Tx rate | The wireless link rate from your Mac to the access point | Higher |
| Router ping | How long a round trip to your local router takes | Lower |
| Packet loss | The share of recent router checks that got no reply | Lower |

The score is an estimate for comparing positions. It combines SNR (35%), signal (25%), router ping (15%), packet loss (15%) and Tx rate (10%). It averages readings from the last three seconds to smooth out brief fluctuations. **Peak** shows the highest five-second average. Sparse background readings don’t count toward Peak. Keep the panel open for at least five seconds to measure it. SignalPeak doesn't measure internet download speed.

## Customize SignalPeak

Open the gear menu at the top of the panel.

- **Refresh interval** controls how often SignalPeak asks macOS for readings. **Adaptive** is the default for new installs. It checks every 5 seconds in the background (10 seconds in Low Power Mode), every 500 ms with the panel open, and every 100 ms while comparing positions. Manual settings stay fixed while connected, even after a comparison ends. All modes check every 10 seconds when disconnected and pause during system sleep. macOS may return the same reading several times.
- **Menu bar appearance** lets you show the icon alone, add the score, or add signal strength.
- **Launch at login** starts SignalPeak when you sign in. Move the app to Applications and open it there before turning this on. If macOS asks for approval, allow SignalPeak in System Settings under Login Items.
- **About SignalPeak** shows the version. Use **Quit SignalPeak** or press **⌘Q** while the app is active to quit.

Hover over a measurement to learn what it means. The solid line shows signal, the dotted line shows noise, and the dashed line shows SNR.

## Privacy and troubleshooting

SignalPeak reads Wi-Fi measurements locally and sends a small ping to your Wi-Fi router about once a second while actively measuring and about every 5 seconds in the background (10 seconds in Adaptive mode with Low Power Mode on). It keeps recent readings in memory and saves your display and refresh preferences locally. It sends no measurements to an external service.

- **Seeing a dash?** That reading is unavailable and is left out of the score. Some routers ignore pings. Once the router has answered, SignalPeak counts timeouts as packet loss over the last 10 checks. If all 10 time out, latency is unavailable and both router metrics contribute zero points until replies resume.
- **Comparison disappeared?** Sleep, a disconnect or a detected change of channel, access point or router resets the comparison. Set a new starting score once the connection settles.
- **Build failed?** Check that Xcode is in Applications and that Terminal is in the folder containing `build.sh`. If you see “permission denied” for the script, run `bash build.sh && open build/SignalPeak.app`.

## Development checks

Run `./test.sh` for offline tests of the score, comparison, refresh settings and router probe. Add `--loopback` to also try a native ping to this Mac. A reply confirms the local socket works. It does not test your Wi-Fi router.

After building, run `build/SignalPeak.app/Contents/MacOS/SignalPeak --benchmark` in Terminal to sample signal strength 200 times over about 10 seconds. Move the Mac during the test. The result counts changes in reported signal strength. It cannot tell how often the hardware takes a new measurement when the signal stays the same.


## License

[MIT](LICENSE). See the [changelog](CHANGELOG.md) for beta limitations and release notes.
