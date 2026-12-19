# Wave 12F Android settings sub-screens

Base: 79c83013815. Added Compose navigation shell, settings control renderer, confirmation dialog and account deletion form in `apps/mobile-android/app/src/main/java/si/goat/mobile/features/settingssuite/`. Controls dispatch existing mutations and effects; deletion uses the existing validation model. The snapshot has no deletion-step status collection, so the UI cannot render step statuses from live data.

Verification: `:app:compileDevDebugKotlin` is the requested compile gate; no emulator or unit tests in this slice. The initial compile failed because the deletion form had not yet been written to the correct directory; the form was added before the subsequent run.

Fresh verification: `./gradlew --no-daemon --max-workers=4 :app:compileDevDebugKotlin` succeeded (15 actionable tasks, 1 executed). NOT RUN: unit tests and emulator, per slice instructions. Visual comparison with React Native was not performed.
