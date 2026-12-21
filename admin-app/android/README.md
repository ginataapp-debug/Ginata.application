# Ginata Admin for Android

Package `ke.co.ginata.admin` runs alongside the host application. Version 1.0.2 targets Android 16 and requires Android 8 or later. The launcher reuses the host app's images and background at build time. [Sign-in guide](../live/README.md).

This APK displays the production console in an isolated WebView. It requires internet and a current Android System WebView. It blocks cleartext, file access, embedded Google sign-in, screenshots, backups and WebView debugging. The Google return intent accepts a short-lived code with a matching random state. The PKCE verifier never enters the system browser. The app cannot grant roles. CSV downloads require a system file picker. Protect saved reports separately.

## Release

Use PowerShell 7, Java 17, Android SDK platform 36 and build tools 35.0.0. Set JAVA_HOME and ANDROID_HOME to the D-drive tools. Run `build.ps1` with the existing PKCS12 path as `-KeyStore` and the protected Windows password file as `-PasswordFile`. Use the original Windows user and release certificate. Do not commit the signing files or publish this APK as the host download.

Check signature and package, install over the previous Admin app, then test the sign-in screen. Check that the original tree is displayed. Use a linked test identity, verify the dashboard and sign out. Test the Google return in the external browser and the reset form with an authorized test inbox. Confirm that users without admin rights cannot open the dashboard. Check the system CSV picker, back navigation and idle logout.

Run the isolated browser and API tests described in the sign-in guide. They simulate both web and Android code exchange with a controlled Google identity. They cannot prove an actual Google account was selected on a device.

### Appearance

Use the layers icon at sign-in or in the Admin header. Highlands is the default. Sage Glass, Boutique Stays and Eclipse Noir are local to this device. Version 1.0.2 stores only the selected preset in private preferences. Browser storage remains disabled in Android. A full page load is required to pick up changed web assets.
