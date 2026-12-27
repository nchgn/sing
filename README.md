# Sing

Synced, karaoke-style lyrics for whatever is playing on your Spotify. Sing shows them in the app, in a Live Activity on the Lock Screen, in the Dynamic Island, and on the CarPlay Dashboard, plus a small widget for the Home Screen and CarPlay widget stacks.

<p>
  <img src="docs/lyrics.png" width="260" alt="Sing showing the current lyric line with the next one dimmed below">
  <img src="docs/start.png" width="260" alt="Sing start screen with the lyrics delay control">
</p>

SwiftUI, iOS 26 or later. No third-party dependencies, no backend, no push notifications, and no paid Apple Developer account needed.

> [!WARNING]
> Set up Sing while parked. Don't read lyrics while driving.

## Status

This is a personal project. The app builds, and login and lyric lookup work on a real iPhone. CarPlay and long sessions with the iPhone locked have not been fully tested yet.

## Requirements

- An iPhone with iOS 26 or later
- A Mac with Xcode 26 or later and [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`)
- An Apple Account (a free one is enough)
- A Spotify account. Spotify requires the owner of a [Personal access](https://developer.spotify.com/documentation/web-api/concepts/access-tiers) app to have Premium.

## Setup

1. **Create a Spotify app.** In the [Spotify dashboard](https://developer.spotify.com/dashboard), create an app, select **Web API**, and add exactly this redirect URI:

   ```
   sing-login://callback
   ```

   Copy the **Client ID**. Sing uses PKCE, so it never needs the Client Secret.

2. **Add your settings.**

   ```sh
   cp Local.xcconfig.example Local.xcconfig
   ```

   Edit `Local.xcconfig`, which Git ignores:

   | Key | Value |
   |---|---|
   | `SPOTIFY_CLIENT_ID` | Your Client ID |
   | `SING_BUNDLE_ID` | A unique identifier, such as `com.yourname.sing` |
   | `DEVELOPMENT_TEAM` | Your Apple team ID. Delete this line if you prefer to pick the team in Xcode |

3. **Generate and run.**

   ```sh
   xcodegen generate
   open Sing.xcodeproj
   ```

   Connect your iPhone, turn on Developer Mode, choose the **Sing** scheme, and run it. The first time, trust your certificate in **Settings → General → VPN & Device Management**.

4. **Sing.** Log in with Spotify, play a song, and tap **Start**. If the sound arrives late, for example over Bluetooth, increase the lyrics delay.

## How it works

- **Playback:** Sing asks the Spotify Web API what is playing every 5 seconds (15 when paused) and calculates the position in between.
- **Lyrics:** they come from [LRCLIB](https://lrclib.net), which has timing per line, not per word. The highlight inside each line is an estimate.
- **Background:** Sing plays silent audio mixed with Spotify so that iOS keeps it running.
- **CarPlay:** iOS shows the small Live Activity and supports the Lyrics widget in widget stacks. Sing doesn't use the CarPlay framework or its entitlement, so it has no CarPlay app icon or full-screen view.

## CarPlay widget

Add **Lyrics** in **Settings → General → CarPlay → your car → Widgets → Add Widgets**. The same small widget is available on the Home Screen. Open Sing and tap **Start** first; it needs Sing started to sync Spotify playback. iOS controls widget refreshes, so lyric changes may arrive late. The widget is not yet tested in a car.

## Limitations

- iOS decides when to show and update Live Activities, and may still suspend the app. Silent audio uses some battery.
- A Live Activity lasts up to 8 hours. After that, tap **Start** again.
- Skips, seeks, and pauses can take a few seconds to show.
- Some songs have no synced lyrics, or lyrics from another version. Podcasts are not supported.
- With a free Apple Account, the app expires after 7 days and must be installed again from Xcode.

## Privacy

Sing has no server and no analytics. The Spotify refresh token stays in the app's private Keychain group. A separate shared Keychain item holds the current song, lyrics, and playback clock for the widget. No App Groups or push are used. LRCLIB receives the title, first artist, album, and duration of each song.

## Checks

The lyric parser, playback clock, and widget timeline have a small self-check that runs on the Mac:

```sh
swiftc Shared/Lyrics.swift Checks/main.swift -o /tmp/sing-checks && /tmp/sing-checks
```

## Credits

Based on [lyrics-carplay](https://github.com/darsy29/lyrics-carplay) and [lyrics-carplay-personal](https://github.com/davidicastanon04-design/lyrics-carplay-personal). Lyrics by [LRCLIB](https://lrclib.net).

Sing is not affiliated with or endorsed by Spotify or Apple. The code license does not cover lyrics or artwork, which belong to their owners.

## License

[MIT](LICENSE)
