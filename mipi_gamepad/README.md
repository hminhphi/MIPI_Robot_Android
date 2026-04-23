# MIPI Gamepad

MIPI Gamepad is a Flutter-based Android application for controlling compatible robots and embedded devices over Bluetooth. It is designed for ESP32, Arduino, STM32, and similar microcontroller-based projects that expose either Bluetooth Low Energy (BLE) or Bluetooth Classic control interfaces.

## Features

- BLE and Bluetooth Classic device discovery and connection
- Dual joystick and throttle-style control UI
- Real-time control commands for motion and actions
- Local calibration and preference storage
- Android release configuration ready for Play Console publishing
- Google AdMob integration for interstitial ads

## Intended Use

This project is intended for:

- DIY robotics projects
- Bluetooth-controlled cars or robots
- ESP32 and Arduino learning projects
- Developers building custom mobile controllers for embedded hardware

## Requirements

- Flutter SDK
- Android Studio / Android SDK
- An Android device with Bluetooth support
- Compatible device firmware running on ESP32, Arduino, STM32, or similar hardware

## Getting Started

1. Install Flutter dependencies:

   `flutter pub get`

2. Run the app in debug mode:

   `flutter run`

3. Build an Android App Bundle for release:

   `flutter build appbundle --release`

## Project Notes

- This repository contains the mobile application only.
- You must provide compatible firmware on the target hardware.
- Bluetooth protocol compatibility depends on your device implementation.
- The app stores some settings locally on the device.
- The app includes AdMob integration and may display ads in release builds.

## Privacy Policy

A public privacy policy for Google Play publishing is provided in:

- `PRIVACY_POLICY.md`

## License

This repository is intended for learning, experimentation, and custom embedded control projects. Add your preferred open-source license if you plan to distribute or accept external contributions.