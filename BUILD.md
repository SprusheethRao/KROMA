# KROMA build guide

## Run checks on Windows or macOS

From the repository root with Node 20 or newer run the following commands.

    node test.cjs
    node alignment.test.cjs
    node verify.cjs

## Cloud build

The KROMA iPhone build runs on manual dispatch or when a push to main includes `[build-ios]` in the head commit message. It runs the Node checks, focus planner and native synthetic image tests, then compiles an unsigned arm64 app with Xcode. The application display name is `KROMA` (`0.9.4`, Build `18`). The Xcode project, scheme, bundle identifier and executable retain their historic `Luma` names for in-place upgrade compatibility.

Download `KROMA-iPhone-unsigned` from the successful Actions run within seven days. Unzip the artifact and compare the following hash with the summary.

    Get-FileHash .\KROMA-unsigned.ipa -Algorithm SHA256

The IPA needs signing before installation. Use the same signing identity and bundle ID as Build 17 to upgrade in place without losing local history or preferences. No signing keys or Apple account credentials belong in this repository.

## Mac and iPhone

Open `Luma.xcodeproj` with Xcode 26 or newer. Choose the `Luma` scheme, select your team under Signing & Capabilities, and use a provisioned identifier. Connect the unlocked phone, trust the Mac, enable Developer Mode if prompted and run on the device. Follow [the checklist](DEVICE.md).
