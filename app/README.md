# The SmolFlock app

For Android, Mac and Windows. It lends the device to your flock, by running a small
model with llama.cpp, and it gives your flock work.

```bash
flutter run
```

Debug builds have a practice model, so you can try everything else without a
download. Its answers mean nothing.

| File in `lib` | What it does |
|---|---|
| `lender.dart` | Lends the phone and takes it back |
| `phone.dart` | Battery and heat, and the rules for when to rest |
| `phone_engine.dart` | Runs the model |
| `phone_model.dart` | The models, and downloading and checking them |
| `chat.dart` | Conversations, and answers of one device or a team |
| `abilities.dart` | Who in the flock is the best at what |
| `work.dart` | Gives the flock work |
| `home_screen.dart`, `chat_screen.dart`, `devices_screen.dart`, `about_screen.dart`, `welcome_screen.dart`, `work_panel.dart` | What you see |

On Android, the service that keeps the app running in the background is in
`android/app/src/main/kotlin`.

## When the phone rests

- It is hot: the battery is at 43 °C, or Android reports severe heat. It starts
  again below 39.5 °C.
- It is not charging, unless you allow that.
- The battery is below 30% and it is not charging.

## Installers

```bash
packaging/macos/build_dmg.sh             # on a Mac
packaging/windows/build_installer.ps1    # on Windows, with Inno Setup 7
packaging/android/build_apk.sh           # with the release key
```

[docs/releasing.md](../docs/releasing.md) explains how a release is made.

## Add a model

The list comes from the `expert.yaml` files in [`experts/`](../experts).
[docs/experts.md](../docs/experts.md) explains them. Also tell us which phone you tried it
on and how fast it was.

The font, Plus Jakarta Sans, is under the
[SIL Open Font License](https://openfontlicense.org).
