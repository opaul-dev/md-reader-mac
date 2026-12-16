# MD Reader

A small, offline Markdown reader for macOS with a contents sidebar. It only reads: your files are never changed.

**[Download MD Reader for Mac](../../releases/latest)** (Apple chip, macOS 14 or later). On that page, scroll down to **Assets** and click the file ending in `.dmg`. The green **Code** button and the "Source code" files give you the code, not the app.

The first time you open it, macOS will say **"MD Reader" Not Opened**. [Here's what to do](#first-time-opening).

![MD Reader showing a document next to its contents sidebar](screenshot.png)

## Features

| What | How |
|---|---|
| Contents sidebar (h1 to h4) that follows your scroll | click a heading to jump |
| Files sidebar: other `.md` files in the same folder | ⌥⌘2 (⌥⌘1 goes back to Contents) |
| Live reload when the file changes on disk | automatic, keeps your place (⌘R forces it) |
| Links to other `.md` files open in the same window | ⌘-click for a new window, ⌘[ and ⌘] for back and forward |
| Find in document | ⌘F, then ⌘G / ⇧⌘G |
| Text size | ⌘+ / ⌘− / ⌘0 (remembered) |
| Open in your default app for `.md` files (TextEdit if that is MD Reader) | ⌘E |
| Reveal in Finder | ⇧⌘R |
| GitHub-style Markdown | tables, task lists, alerts (`> [!NOTE]`), front matter, relative images, colored code with a Copy button |
| Dark mode | follows macOS |

Not supported: editing, exporting, Mermaid diagrams and math.

## Install

You need a Mac with an Apple chip and macOS 14 or later. To check, choose **Apple menu > About This Mac**: the chip name should start with Apple, not Intel. Development and testing happened on macOS 27; older versions are untested.

1. On the [latest release](../../releases/latest) page, scroll down to **Assets** and click the file ending in `.dmg`.
2. Open it and drag **MD Reader** onto **Applications**.
3. Open **MD Reader** from your **Applications** folder. macOS will block it the first time. Follow [First time opening](#first-time-opening) below.

### First time opening

macOS shows **"MD Reader" Not Opened** because the app isn't notarized, which means Apple hasn't checked it. If you trust the app:

1. Click **Done**, not **Move to Trash** or **Move to Bin**.
2. Open **Apple menu > System Settings > Privacy & Security** and scroll down to **Security**.
3. Find the message **"MD Reader" was blocked to protect your Mac** and click **Open Anyway**. The button is there for about an hour after you try to open the app. If it's gone, open the app again.
4. macOS asks once more. Click **Open Anyway** (or **Open**), then enter the password you use to log in to your Mac if asked.

After that, it opens normally. A newer version may need the same steps. On a work or school Mac, ask your IT team first. Apple explains the risks in [Safely open apps on your Mac](https://support.apple.com/en-us/102445).

If you'd rather not skip that warning, [build the app yourself](#build-it-yourself).

### Build it yourself

You need Apple's Command Line Tools (`xcode-select --install`). The full Xcode is not required. Intel Macs are untested.

Clone this repository, then run this in its folder:

```sh
./build.sh install
```

This builds `MD Reader.app` and copies it to the `Applications` folder in your home folder, replacing an earlier copy. Use `./build.sh` without `install` to only build it into `build/`.

### Default app and uninstall

To make it your default reader, select any `.md` file in Finder, press ⌘I, choose MD Reader under **Open with**, then click **Change All…**

To uninstall, delete **MD Reader** from your Applications folder. If you built it yourself, that is `~/Applications`.

## Privacy and safety

- The app has no accounts, analytics or update checks.
- It works offline, with one exception: images, video and audio that a document links from the web are loaded, so the server hosting them can see the request.
- Scripts, inline event handlers and `javascript:` links in documents are removed, and a content security policy blocks them as a second layer.
- Web links open in your browser. Links to local files that aren't Markdown are only shown in Finder, never opened.
- The app is not sandboxed. It can read the files your user account can read, which is how relative images and links between documents work.

## Project layout

```
Sources/MDReader/         SwiftUI app: window, sidebar, web view bridge, file watcher
Resources/web/            page that renders the Markdown, with marked and highlight.js bundled
Resources/Info.plist      app details and file types
Tools/make-icon.swift     draws the app icon
Samples/                  documents to try the app with
build.sh                  builds and installs the app
```

## Contributing

Bug reports and pull requests are welcome. For a rendering bug, please include a short Markdown sample that shows it. There are no automated tests yet, so before you send a change, run `./build.sh` and check `Samples/Welcome.md` in the app.

The project builds with the Command Line Tools alone, so avoid SwiftUI's `@State`: its macro ships only with the full Xcode. View state lives in `ReaderModel` instead.

## Support this project

MD Reader is free. If it saves you time, you can [sponsor my open-source work](https://github.com/sponsors/opaul-dev). Starring it, reporting bugs and sharing it help too.

## License

[MIT](LICENSE). The bundled libraries keep their own licenses, listed in [THIRD-PARTY-LICENSES.md](THIRD-PARTY-LICENSES.md).
