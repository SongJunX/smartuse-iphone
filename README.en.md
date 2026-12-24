# Smartuse for iPhone

[한국어](README.md) · English · [Smartuse for Android](https://github.com/SongJunX/smartuse-android)

Move the pointer with a finger and tap the trackpad to click. Smartuse accepts Korean and English. The in-app pointer, web workspace and screenshot tools work on iOS 17 or later.

## Start with the pointer

- Slide left on the home trackpad and tap to select **Auto demo**. The pointer opens Gangneung, returns to the list, types Jeju and opens the matching trip. Smartuse checks the final page title. Move the pointer to take over. Automatic steps run only on a bundled offline document.
- In **Web**, use the mouse icon to show the trackpad. Point at a button or link, tap, then check the action before running it.
- For a system pointer, check **AssistiveTouch** on the home screen. On iOS 26 or later this opens [Apple’s pointer settings](https://support.apple.com/guide/iphone/iph96b21954/ios). Pair a mouse or compatible board.
- The [ESP32 live pointer](docs/BRIDGE.ko.md#live-pointer) supports direct movement and clicks from the board trackpad. In another app, use the Shortcuts actions during a sharing session of up to five minutes. The physical iPhone and board combination still needs testing.
- With only your iPhone, try [Settings → Accessibility → Head Tracking](https://support.apple.com/guide/iphone/iph9c3dc17cf/ios) on iOS 26 or later. The iOS pointer follows your head and can click when you dwell. This system feature works independently of Smartuse.

<p align="center">
  <img src="docs/home-en.png" width="32%" alt="Smartuse with AssistiveTouch setup and trackpad">
  <img src="docs/find-en.png" width="32%" alt="Gangneung highlighted on the practice page">
  <img src="docs/demo-en.png" width="32%" alt="Completed pointer demo on Jeju walking route">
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

When building with the iOS 27 device SDK, the live pointer is included by default. Pass `SMARTUSE_BRIDGE=NO` on the command line to omit it.

```sh
Scripts/test.sh
node --test server/server.test.mjs
```

See the [test notes](docs/TESTING.md), [privacy and safety notes](SECURITY.md) and [comparison of eight public projects](docs/RESEARCH.ko.md) in Korean.

## About the developer

[Jun Song](https://sjtech.ai/jun-song) develops Smartuse for iPhone and publishes local AI models. He is a co-founder of [SJTech](https://sjtech.ai/), a GPU server and data center hardware supplier in Seoul. Follow [@songjun on X](https://x.com/songjun) for local AI updates.
