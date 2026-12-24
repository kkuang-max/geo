# Geodrop

A location-guessing game you play with friends inside iMessage. Explore a real street with Apple Look Around, drop a pin on the map, and the closest guess scores the most.

- **Live Together:** everyone plays each round at the same time, against the same clock. Once someone guesses, everyone else has 10 seconds.
- **Play by Deadline:** friends play when they can, with a clock on each round. Scores stay hidden until everyone has played or the deadline passes.
- **Solo:** open the Geodrop app itself to practise.

## Put it on your iPhone

You need a Mac with Xcode, an iPhone on iOS 16 or later, and a free Apple Account.

1. Download this project (green **Code** button, then **Download ZIP**) and open `Geodrop.xcodeproj`.
2. In Xcode, open **Settings → Accounts** and sign in with your Apple Account.
3. Click the blue **Geodrop** project at the top of the file list. Open **Signing & Capabilities** and choose your name under **Team** for both targets: **Geodrop** and **GeodropMessages**.
   - If Xcode says the bundle identifier isn't available, change `com.kkuangmax.geodrop` to something of your own. The second target must use the same text followed by `.messages`.
4. Connect your iPhone and pick it at the top of the window. Turn on **Developer Mode** if asked (iPhone **Settings → Privacy & Security**).
5. Press **Run** (the play button).
6. If the iPhone says the developer isn't trusted, approve it in **Settings → General → VPN & Device Management**, then press Run again.
7. In Messages, open a chat, tap **+** and choose **Geodrop**.

With a free account the app stops opening after 7 days. Connect the phone and press Run again to renew it. Everyone who plays needs the app on their own iPhone.

### Try both sides without a second phone

Choose the **GeodropMessages** scheme and an iPhone simulator, press Run, and pick Messages. The simulator has two test chats that message each other, so you can play as both people.

## How it works

There is no server. Each message carries the whole match, and every phone merges what it receives with what it already knows.

- Live rounds stay in step because each phone works out the same timetable from the start time.
- In deadline play every finished score is its own bubble. If someone is missing from the scoreboard, tap their bubble to add them.
- Guesses travel inside the messages, so a determined friend with developer tools could peek. Fine among friends, not for prizes.

| Folder | What's in it |
|---|---|
| `Core` | Rules, scoring, timing and the message format, with tests (`swift test --package-path Core`) |
| `Shared` | Screens, street view and the maps |
| `Messages` | The iMessage extension and its chat bubbles |
| `App` | The app that carries the extension, with solo play |

Rounds start at random points inside the areas listed in `Core/Sources/GeoCore/Region.swift`. The phone that creates a match checks each point has street view first. Add areas only at the end of the list, and make sure everyone has the same version of the app.

### Hiding the place name

Apple always writes the place name along the bottom of Look Around and has no setting to turn it off. The game covers it with its own solid bars (`Shared/StreetView.swift`). If an iOS update moves the name, that's the file to change. This is fine for a private app, but App Store review might object.

Geodrop is a private project and isn't affiliated with GeoGuessr or Apple.
