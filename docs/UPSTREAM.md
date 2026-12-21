# How OpenKey_app tracks this repository

The official client is not a git fork that you merge by hand. It is a Flutter
app that depends on this package:

```yaml
dependencies:
  openkey:
    path: ../OpenKey
```

Any change you commit here is what the next `flutter run` / release build of
OpenKey_app compiles. Develop shared and free-tier behavior **in this
repository first**.

## Git remote (optional)

In a checkout of OpenKey_app you can still record this repo as `upstream`:

```bash
git remote add upstream git@github.com:OpenSelfHosting/OpenKey.git
git fetch upstream
```

Do **not** merge `upstream/main` into OpenKey_app. Shared code is consumed as
the `openkey` package, not by copying trees. Pro-only files stay only in
OpenKey_app.

## Rules

- Free features and bugfixes: land in OpenKey, then rebuild OpenKey_app.
- Shared translations, fonts, brand icons, and vault tests live here.
- Pro features: implement only under OpenKey_app (`ProOpenKeyProduct` and
  `lib/src/`).
- Never copy Pro implementations back into this public tree.
