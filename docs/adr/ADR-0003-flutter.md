# ADR-0003 · Build the mobile app with Flutter

Provisional since 2026-10-07. **Review due** after onboarding (#12).

Daily logging at the gym and phone-based beta testing favor a mobile app.
Building for phones first exposes device issues early and supports camera
use and future notifications. Flutter supplies RTL layout and a full widget
set.

A mobile React website would postpone native integration. React Native
with Expo would still need UI library choices, and TypeScript would not
be shared with the Python backend. A later desktop web client for gym
owners or trainers could use React against the same API at the cost of
a separate codebase.

Onboarding now exists. Review the [onboarding tests](../../mobile/test/onboarding_test.dart)
and Arabic and English layouts on Android before settling the choice.
