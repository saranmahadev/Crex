# Releasing

Everything here works from a phone browser. A release holds the Android APKs and the Windows installer and zip.

## Once: the signing key
The key proves that an update comes from you. It is made on GitHub and never shown.

1. Make a token: GitHub, your picture, Settings, Developer settings, Personal access tokens, Fine-grained tokens. Repository access: only `Crex`. Permission: **Secrets, Read and write**. Expiry: 7 days.
2. In the repository, Settings, Secrets and variables, Actions, add:

| Secret | Value |
|---|---|
| `SIGNING_SETUP_TOKEN` | the token |
| `KEY_BACKUP_PASSWORD` | a password you make up, 12 characters or more, ideally long and random |

3. Actions, **Create signing key**, Run workflow.
4. Open the finished run and download `crex-signing-backup`. Keep the `.7z` file inside in your cloud drive, and the password in a password manager. The download disappears after 7 days.
5. Delete the token, and the secrets `SIGNING_SETUP_TOKEN` and `KEY_BACKUP_PASSWORD`.

The backup is encrypted, but anyone signed in to GitHub can download it from a public repository while it lasts, so the password matters. Delete the run's artifact once you have saved it.

## Each release
1. Set the version in `pubspec.yaml` (for example `1.0.0-rc.2+3`), `lib/account/legal.dart` and a new `CHANGELOG.md` heading, and merge to `master`.
2. Actions, **Release**, Run workflow.
3. The APKs and Windows files appear under Releases. A version with a hyphen is marked as a pre-release.

Each file is also added under a fixed name (`crex-android.apk`, `crex-android-older-phones.apk`, `crex-windows-setup.exe`, `crex-windows.zip`). The website links to `releases/latest/download/<name>`, so keep these names. GitHub does not count a pre-release as latest.

## A Windows test copy
Change the text in `.github/windows-test` on a `claude/` branch and push. The **Windows build** run has the installer and zip as `crex-windows`, kept for 7 days. It does not publish anything.

Windows says "unknown publisher" the first time, because the app has no paid certificate: choose More info, then Run anyway.

Anyone who can push to the repository can write a workflow that reads its secrets, so review changes under `.github/`.
