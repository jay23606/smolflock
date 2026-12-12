# Making a release

1. Set the version in `pubspec.yaml`, `app/pubspec.yaml`, `CHANGELOG.md` and the download
   links in `website/index.html`. A test fails if the website offers another version.
2. Push a branch named `release/<version>`. GitHub builds the installers, installs
   and starts the Windows one, and keeps both for you to download from the run.
3. Try them on a real Mac and a real Windows PC.
4. Merge, then push a tag such as `v0.1.0`. GitHub builds again and makes a **draft**
   release with the files and their checksums. Nobody sees it until you publish it.
5. Build the Android app on the computer that has the release key, with
   `app/packaging/android/build_apk.sh`, and add it to the draft. Raise the number after
   the `+` in the version of `app/pubspec.yaml` each time, or phones refuse the update.
6. After you have published the release, run `deploy/website.sh`, so that the website
   offers it.

## Signing

Without a certificate, Mac and Windows warn people before the first start.

- **Mac:** needs a "Developer ID Application" certificate from the paid Apple
  Developer Program. `app/packaging/macos/build_dmg.sh` signs and notarizes when
  `SIGN_IDENTITY` and `NOTARY_PROFILE` are set.
- **Windows:** needs a code signing certificate or a signing service. The installer
  script does not sign yet.

- **Android:** every release must be signed with the same key. The script stops if the
  key is another one. GitHub does not have the key.

Never put a key, a certificate or its password into this repository.
