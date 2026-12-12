# Making a release

1. Set the version in `pubspec.yaml`, `app/pubspec.yaml` and `CHANGELOG.md`.
2. Push a branch named `release/<version>`. GitHub builds the installers, installs
   and starts the Windows one, and keeps both for you to download from the run.
3. Try them on a real Mac and a real Windows PC.
4. Merge, then push a tag such as `v0.1.0`. GitHub builds again and makes a **draft**
   release with the files and their checksums. Nobody sees it until you publish it.

## Signing

Without a certificate, Mac and Windows warn people before the first start.

- **Mac:** needs a "Developer ID Application" certificate from the paid Apple
  Developer Program. `app/packaging/macos/build_dmg.sh` signs and notarizes when
  `SIGN_IDENTITY` and `NOTARY_PROFILE` are set.
- **Windows:** needs a code signing certificate or a signing service. The installer
  script does not sign yet.

Never put a certificate or its password into this repository.
