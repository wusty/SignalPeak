# SignalPeak

**Find the best spot for Wi-Fi on your desk.** SignalPeak is a small macOS menu bar app that shows the quality of your current Wi-Fi connection on a scale from 0 to 100. Higher is better.

Does your MacBook get better reception beside your monitor than underneath it? Set a starting score, move your Mac, and watch the difference in the menu bar. **82 +10** means your score is now 82, up 10 points from where you started.

## Build and open the app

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

Choose **Use current score as start** to compare more spots against your new favorite. Choose **End comparison** to return to the usual menu bar display.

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

The score is an estimate for comparing positions. It combines SNR (35%), signal (25%), router ping (15%), packet loss (15%) and Tx rate (10%). It averages about three seconds of readings to smooth out brief fluctuations. **Peak** shows the highest five-second average. SignalPeak doesn't measure internet download speed.

## Customize SignalPeak

Open the gear menu at the top of the panel.

- **Refresh interval** controls how often SignalPeak asks macOS for readings. Start with **1 s** for everyday use or try **250 ms** while moving your Mac. macOS may return the same reading several times.
- **Menu bar appearance** lets you show the icon alone, add the score, or add signal strength.
- **Launch at login** starts SignalPeak when you sign in. Move the app to Applications and open it there before turning this on. If macOS asks for approval, allow SignalPeak in System Settings under Login Items.
- **About SignalPeak** shows the version. Use **Quit SignalPeak** or press **⌘Q** while the app is active to quit.

Hover over a measurement to learn what it means. The solid line shows signal, the dotted line shows noise, and the dashed line shows SNR.

## Privacy and troubleshooting

SignalPeak reads Wi-Fi measurements locally and sends a small ping to your Wi-Fi router about once a second when available. It keeps recent readings in memory and saves your display and refresh preferences locally. It sends no measurements to an external service.

- **Seeing a dash?** That reading is unavailable and is left out of the score. Some routers ignore pings.
- **Comparison disappeared?** A disconnect or a detected change of channel, access point or router resets the comparison. Set a new starting score once the connection settles.
- **Build failed?** Check that Xcode is in Applications and that Terminal is in the folder containing `build.sh`. If you see “permission denied” for the script, run `bash build.sh && open build/SignalPeak.app`.
