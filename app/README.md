# SmolFlock for Android

Lends a phone to your flock: it runs a small model with llama.cpp and does jobs
for your computers.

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
| `home_screen.dart`, `welcome_screen.dart` | What you see |

The service that keeps the app running in the background is in
`android/app/src/main/kotlin`.

## When the phone rests

- It is hot: the battery is at 43 °C, or Android reports severe heat. It starts
  again below 39.5 °C.
- It is not charging, unless you allow that.
- The battery is below 30% and it is not charging.

## Add a model

Add it to `phoneModels` in `lib/phone_model.dart`. The address must name an exact
revision, and the SHA-256 of the file is required. Tell us which phone you tried
it on and how fast it was.

The font, Plus Jakarta Sans, is under the
[SIL Open Font License](https://openfontlicense.org).
