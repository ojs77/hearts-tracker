# TestFlight: owner guide

The `testflight` workflow builds the app and sends it to TestFlight. Only you start it.
No upload has run yet. Apple can change screen labels after this guide.

## Before you replace the old app

The TestFlight app can install as a second app, or iPhone can refuse to install it over the
sideloaded app. It can not be relied on to keep the old data, and the app has no import.

1. In the old app, sign in.
2. Open Backup. Make sure that "Games not uploaded" is 0.
3. Select "Export games" and keep the file outside the app.
4. Delete the old app only after these steps.

## 1. Join the programme

1. Enrol in the Apple Developer Program.
2. In [App Store Connect](https://appstoreconnect.apple.com), accept the agreements that it shows.

## 2. Register the bundle ID ([Apple](https://developer.apple.com/help/account/identifiers/register-an-app-id/))

1. Open [Certificates, Identifiers & Profiles](https://developer.apple.com/account/resources). Select **Identifiers**, then **+**.
2. Select **App IDs**, **Continue**, **App**, **Continue**.
3. Description: `Hearts Tracker`. Select **Explicit** and enter `app.heartstracker.HeartsTracker`.
4. Select no capability. Select **Continue**, then **Register**.

## 3. Create the app record ([Apple](https://developer.apple.com/help/app-store-connect/create-an-app-record/add-a-new-app))

1. In App Store Connect, open **Apps**. Select **+**, then **New App**.
2. Platform: **iOS**. Name: `Hearts Tracker` (if Apple says that the name is used, add a word).
3. Select your primary language and the bundle ID from step 2. SKU: `heartstracker`.
4. Select **Full Access**, then **Create**.

The name on the home screen stays "Hearts".

## 4. Create the API key ([Apple](https://developer.apple.com/documentation/appstoreconnectapi/creating-api-keys-for-app-store-connect-api))

1. Open **Users and Access**, then **Integrations**. Select **App Store Connect API**.
2. The first time, select **Request Access**, accept the terms, and select **Submit**. Wait for approval.
3. Select **Team Keys**, then **Generate API Key** (or **+**).
4. Name: `GitHub TestFlight`. Access: **Admin**. Select **Generate**.
5. Note the **Issuer ID** and the **Key ID**.
6. Select **Download API Key**. Apple permits one download. Keep the `.p8` file private.
7. Open [your developer account](https://developer.apple.com/account) and copy the **Team ID** from **Membership details**.

Why **Admin**: the workflow uses cloud signing, so no certificate is stored in GitHub.
Apple says that [Admin and Account Holder can cloud sign for distribution by default](https://developer.apple.com/videos/play/wwdc2021/10204/).
A Developer needs an extra permission for [cloud-managed certificates](https://developer.apple.com/help/account/certificates/cloud-managed-certificates/),
and you cannot give that permission to a team key. Use a team key: Apple says that
individual keys cannot use the provisioning endpoints. An Admin key has wide rights.
If it leaks, revoke it on the same page.

## 5. Add the secrets in GitHub

In the repository: **Settings**, **Secrets and variables**, **Actions**, **New repository secret**.

| Name | Value |
|---|---|
| `ASC_KEY_ID` | The Key ID |
| `ASC_ISSUER_ID` | The Issuer ID |
| `ASC_KEY_P8` | The whole text of the `.p8` file, with the BEGIN and END lines |
| `APPLE_TEAM_ID` | The Team ID |

`GOOGLE_IOS_CLIENT_ID` and `API_BASE_URL` are there already. `BLOCKED_NAMES` is also used to hide names in error lines.

Never put the `.p8` file in the repository folder.

## 6. Make the Run button show

GitHub runs a manual workflow only if [the file is on the default branch](https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows#workflow_dispatch).
The branch `task/testflight-dispatch` is `main` plus that one file. From a clone of the repository:

```
git fetch origin
git push origin origin/task/testflight-dispatch:main
```

This adds no other code to `main`. It also adds no commit with your name, which a merge
button on the GitHub website can do.

## 7. Run the upload

1. Open **Actions**, then **testflight**, then **Run workflow**.
2. **Use workflow from**: `task/testflight`, or `task/integration` after the pull request is merged. Do not select `main`.
3. Select **Run workflow**.

The same from a terminal: `gh workflow run testflight.yml --ref task/testflight`.

The build number is the run number and the attempt, for example `3.1`. It always increases.
Do not rename `testflight.yml`: GitHub then starts the run number again.

If the run fails, the log shows only the error lines, without names. The full Xcode log
is not kept, because the logs of a public repository are public.

## 8. Add yourself as an internal tester ([Apple](https://developer.apple.com/help/app-store-connect/test-a-beta-version/add-internal-testers))

1. In App Store Connect, open the app, then the **TestFlight** tab.
2. Next to **Internal Testing**, select **+**. Name the group `Owner`.
3. Select **Enable automatic distribution**, then **Create**.
4. Next to **Testers**, select **+** (or **Invite Testers**). Select yourself, then **Add**.
5. Install **TestFlight** from the App Store on your iPhone. Accept the invitation.
6. Wait until Apple has processed the build. Then select **Install**.

A build expires after 90 days. Run the workflow again before then.

## What the repository already gives Apple

- Xcode 26 and the iOS 26 SDK, which [uploads need since 28 April 2026](https://developer.apple.com/news/upcoming-requirements/).
  The runner `macos-26-intel` has [Xcode 26 as its default](https://github.com/actions/runner-images/blob/main/images/macos/macos-26-Readme.md).
- An app icon.
- `ITSAppUsesNonExemptEncryption` = `false`, so Apple asks no [export compliance](https://developer.apple.com/documentation/security/complying-with-encryption-export-regulations)
  question. The app uses only the encryption of iOS. Change this if that changes.
- A privacy manifest, which gives the reason for the use of `UserDefaults`.

External testers or an App Store release need more (for example, a beta or app review).
This guide does not cover them.
