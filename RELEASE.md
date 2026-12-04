# Releasing the AFFHAN app on Google Play

## The order, every time

1. **The website first.** The app calls routes that live on affhan.com: the policies (`/api/mobile/legal/`), Delete account (`/api/account/delete/`), sign-up with first and last name (`/api/mobile/auth/register/`), notifications (`/api/mobile/push/`, with `FCM_SERVICE_ACCOUNT` set on Vercel). An app uploaded before the website that answers it shows "Could not open the Privacy Policy" and cannot delete an account.
2. **Raise the version** in `pubspec.yaml`: `version: 2.0.1+20001`. The build number is 10000 × major + 100 × minor + patch, and Google Play refuses any upload whose number is not higher than the last.
3. **Build the bundle**, pointed at the live site:

   ```
   flutter build appbundle --release --dart-define=API_BASE_URL=https://affhan.com/api
   ```

   It is `build/app/outputs/bundle/release/app-release.aab`. `API_BASE_URL` is fixed when the app is built: a bundle built with a test or office address stays broken for everyone who installs it.
4. **Check it before uploading:**
   - signed with the upload key: `keytool -printcert -jarfile app-release.aab` shows SHA-256 `96:CE:89:A7:A6:CF:C5:25:96:EC:C0:05:EC:3E:8A:8A:79:99:08:3A:C7:6A:99:F8:01:4A:72:1F:DF:77:3C:FA`;
   - the right address: `https://affhan.com/api` is inside `base/lib/arm64-v8a/libapp.so`, and no `192.168.` or `10.0.2.2`;
   - Firebase's settings are in: `google_app_id` is in `base/resources.pb` (the build refuses a bundle without `android/app/google-services.json`, see Notifications below).
5. **Upload to Internal testing first**, install it from Play on a phone, try sign-in (email and Google), a quote request form, the policies, Shipping, Delete account's screen and a notification (Notifications below), then promote it to Production.

## The upload key

- **Where:** `C:\Users\ROG\AFFHAN-release-keys\affhan-upload.jks`. Its password is in `android/key.properties`, with a copy as `key.properties.backup` beside the key. Neither is ever committed (`android/.gitignore`).
- **Back it up**: the key file and the password, somewhere off this computer (a password manager and an offline copy). With Play App Signing, Google keeps the key that signs the app on phones. The upload key only proves an upload is yours, so if it is lost, Play Console → Setup → App signing → "Request upload key reset" replaces it. The reset takes a few days, and no updates can be uploaded meanwhile.
- **Its fingerprints:** SHA-1 `8E:54:AA:E2:0E:9D:46:5E:74:EF:F9:D1:23:BB:A4:9F:66:9F:72:F5` and SHA-256 `96:CE:89:A7:A6:CF:C5:25:96:EC:C0:05:EC:3E:8A:8A:79:99:08:3A:C7:6A:99:F8:01:4A:72:1F:DF:77:3C:FA`. `upload_certificate.pem` beside the key is its certificate, which an upload key reset asks for.
- `flutter build appbundle` refuses to build without `key.properties`, so a debug-signed bundle can never be uploaded. `flutter build apk --release` without it signs with the debug key, which only installs over a debug-signed test build.

## Google sign-in

Google matches the app by its package (`com.affhan.app`) and the SHA-1 of the key that signed it, in the Google Cloud project **Affhan-App** (677184552842) → APIs & Services → Credentials → OAuth 2.0 Client IDs (type Android). Every key that signs an installed copy needs its SHA-1 there:

| Key | SHA-1 | Signs |
|---|---|---|
| Play's app signing key | Play Console → Setup → App signing (shown after the first upload) | every copy installed from Google Play |
| The upload key | `8E:54:AA:E2:0E:9D:46:5E:74:EF:F9:D1:23:BB:A4:9F:66:9F:72:F5` | release builds installed from this PC |
| This PC's debug key | already registered | debug and test builds |

Without the Play key's SHA-1, Google sign-in fails for everyone who installs from Play (status 10, `DEVELOPER_ERROR`), while email sign-in still works. `serverClientId` in `lib/core/session.dart` stays the **Web** client ID: it is the audience the website checks, never the Android client's ID.

## Notifications (Firebase)

- **What:** when the team checks, confirms or closes a signed-in customer's request, or writes to them about it, the website tells their phone through Firebase Cloud Messaging, which is free (the website's `lib/inquiry-news.ts`; the app's `lib/core/push.dart`). A tap opens the request.
- **The Firebase project is AFFHAN** (free Spark plan), separate from the Google Cloud project Affhan-App that Google sign-in uses, so nothing about sign-in changes. Its Android app is `com.affhan.app`, registered without a SHA-1 (notifications need none).
- **`android/app/google-services.json`** is that Android app's settings file (Firebase → Project settings → Your apps → google-services.json). `app/build.gradle.kts` reads it into the string resources Firebase starts from, without Google's Gradle plugin. It is not committed (`android/.gitignore`): keep a copy with the upload key's backup. Without it a test build runs without notifications, and `flutter build appbundle` refuses to build.
- **The website sends with the project's service account key**, set on Vercel as `FCM_SERVICE_ACCOUNT` (the JSON file pasted whole). It is a password: never in the repository, a chat or an email. Unset, the website sends nothing and nothing fails.
- **Privacy:** a phone gets a token only once someone signed in allows notifications (the manifest turns Firebase's auto-init off), and the app never includes Google Analytics. Signing out or deleting the account takes the phone off. Play's Data safety form lists "Device or other IDs" (the phone's notification address) for app functionality and marketing, optional.
- **Asking:** once when the app first opens, as the app's own sheet (`Push.introOnce`); Android's one-time question only after its Allow. Then on a request's receipt and in Settings.
- **Product suggestions** (the website's `lib/server/product-news.ts`, daily at 19:00 IST): on their own channel, "Products for you" (MainActivity), so Settings → Product suggestions turns them off alone; a tap opens the product. The channel's name, its id `products` and the website's `ANDROID_PRODUCTS_CHANNEL` must stay the same.
- **To test:** the Pixel_7 AVD has Google Play, so FCM reaches it. Sign in on a debug build against the test server (:3100) started with `FCM_SERVICE_ACCOUNT`, allow notifications, send a request, then mark it Checked in that server's console: the notification arrives about 12 s later, and tapping it opens the request.
- **iPhone, later:** an Apple Developer membership, an APNs key uploaded to Firebase, `GoogleService-Info.plist` and the Push Notifications capability. `Push.start` does nothing on iOS until then.

## Test builds

- **Against a local test server** (the website's production build on :3100 with its throwaway database): `flutter build apk --debug --dart-define=API_BASE_URL=http://10.0.2.2:3100/api` on the emulator. The debug build's network rule (`android/app/src/debug/res/xml/network_security_config.xml`) allows plain HTTP only to `10.0.2.2`, `localhost` and the office PC. A release build allows HTTPS only.
- **Never point a build at a test server on someone's own phone:** the app signs out an account the server does not know, and a real account's sign-in is lost.
- `adb install -r` keeps the phone's sign-ins only when the new build is signed with the same key as the installed one.

## What Google Play checks each year

- **Target API level:** Android 16 (API 36) for new apps and updates since 31 August 2026. Flutter's `targetSdkVersion` sets it; Android 17 (API 37) will be required from August 2027.
- **Account deletion:** in the app (Settings → Delete account) and on the web (`https://affhan.com/delete-account/`), as the Play listing's Data safety form says.
- **Data safety form:** change it whenever the app starts collecting something new, together with the website's Privacy Policy (`lib/site-legal.ts` in the website).
