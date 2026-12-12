# Contributing

Thank you for helping. Small contributions are welcome, and so are questions.

## Add a skill (no programming needed)

1. Copy `skills/classify` to `skills/your-skill`.
2. Edit `skill.yaml`. [docs/skills.md](docs/skills.md) explains every field.
3. Try it on a real small model and paste an example of the result into your
   pull request. Include one that went wrong, if you saw any.

## Change the code

```bash
dart pub get
dart format bin lib test
dart analyze
dart test
```

All of these must be clean. Please:

- add a test that fails without your change;
- keep one topic per pull request;
- open an issue first for anything that changes the protocol or encryption.

For the Android app, do the same in `app/` with `flutter analyze` and
`flutter test`. [app/README.md](app/README.md) explains its parts.

## Connect a new model runtime

Implement `Engine` in `lib/src/engine.dart`. It has a name and one method.

## Report numbers

Claims about speed or quality need the device names, the model and its
quantization, the command you ran and the full report. Results where the flock
loses are just as useful.

## Be kind

Treat people with respect. Maintainers remove comments that do not.
