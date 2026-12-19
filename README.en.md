# Smartuse for iPhone

[한국어](README.md) · English · [Smartuse for Android](https://github.com/SongJunX/smartuse-android)

Smartuse locates text on a screenshot, highlights controls on a web page and asks before tapping or typing. Start with the built-in practice page. It works offline on iOS 17 and later, without an account or API key.

<p align="center">
  <img src="docs/home-en.png" width="32%" alt="Smartuse home with a microphone and command field">
  <img src="docs/find-en.png" width="32%" alt="Gangneung highlighted on the practice page">
  <img src="docs/scan-en.png" width="32%" alt="Battery located in a sample screenshot">
</p>

## Pick a language

Open the gear on the home screen. Under [Language · 언어](docs/language-en.png), choose **System / 자동**, **한국어** or **English**. The choice survives relaunch. The interface, spoken guidance, practice page and speech recognizer follow this choice. System permission prompts and the Shortcuts catalog use your iPhone’s language preferences.

You can type commands in Korean or English. Use the label shown on the page. For voice commands, choose the language you want to speak. The microphone listens for one utterance using on-device speech recognition in English (US) or Korean. Type your instruction if that language is unavailable on the device.

## Try it in a minute

1. Open **Web workspace**. Choose **Find Gangneung** to highlight the matching button.
2. Choose **Tap Gangneung**. Review the [proposed action](docs/confirm-en.png), then tap **Run once** to open the [walking route](docs/trip-en.png). Use **Tap List** to return to the start.
3. Choose **Type Jeju** to preview the text before it goes into the search field.
4. Close the workspace. Open **Find in a screenshot → Try a sample screenshot**. Check where “Battery” is highlighted. You can also select your own screenshot for on-device text recognition.

The Korean practice page uses **강릉 찾아줘**, **강릉 눌러줘**, **목록 눌러줘** and **제주 입력해 줘**. A real website receives normal browsing traffic and can act on input as you type. Handle sensitive accounts, payments and messages yourself.

## Other features

- Ask for **Find Seoul Forest in Maps** or **Run shortcut Morning Routine**. Review the handoff to the other app. A shortcut can perform actions of its own.
- On supported devices running iOS 26 or later, Apple Intelligence can propose a step in the web workspace. Local commands work independently.
- You can configure your own [AI server](server/README.md). Review the command and visible labels before sharing them with the server and OpenAI. Keep the API key on the server.
- The experimental [screen guide](docs/BRIDGE.ko.md) requires a device build with `SMARTUSE_BRIDGE=YES` and iOS 27 or later. You choose when to share your screen. A compatible ESP32 and AssistiveTouch are required to move an external pointer. A click requires separate confirmation. Test with harmless screens and verify the pointer yourself.

## Build and verify

Open `Smartuse.xcodeproj` in Xcode, choose the **Smartuse** scheme and run on an iPhone simulator. For a physical device, choose your team and set a unique `SMARTUSE_BUNDLE` value. The checked-in bundle ID is an example. Xcode 27.2 was used for development. No third-party Swift packages are required.

```sh
Scripts/test.sh
node --test server/server.test.mjs
```

See the [test notes](docs/TESTING.md), [privacy and safety notes](SECURITY.md) and [comparison of eight public projects](docs/RESEARCH.ko.md) in Korean.
