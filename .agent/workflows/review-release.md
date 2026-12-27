# Lexivora release review

1. Confirm clean/understood Git status; never discard uncommitted changes.
2. Check app version and build number.
3. Run formatting, analyzer, and automated tests.
4. Review authentication, Firestore access rules, error states, offline behaviour, permissions, and privacy.
5. Build Android release APK.
6. Install APK and test core user journeys on an Android device.
7. For iOS, use a macOS/Xcode runner with authorized signing and provisioning.
8. Verify IPA signing and installability or the intended TestFlight/App Store distribution path.
9. Record device, OS, build number, test scenarios, and results.
10. Report known issues. Never claim the app is bug-free.
