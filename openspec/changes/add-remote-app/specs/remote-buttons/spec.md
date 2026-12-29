# Spec Delta

## Purpose

Gives the rider large on-screen buttons for the actions of OpenBikeControl version 1 and reports each press and release to the connected apps.

## ADDED Requirements

### Requirement: Button screen
The remote SHALL offer the on/off buttons of OpenBikeControl version 1 on a single portrait screen without scrolling, with Shift Down and Shift Up larger than the rest. Ids that only carry a value (`0x03`-`0x05`, `0x1B`, `0x1C`) SHALL NOT be shown.

#### Scenario: No app connected
- **WHEN** no app is connected
- **THEN** all on/off buttons are visible, each with a readable label

### Requirement: Only supported buttons
While apps are connected, the remote SHALL show only the buttons that at least one of them supports. An empty list, or no App Information, SHALL count as supporting every button.

#### Scenario: App lists its buttons
- **WHEN** the only connected app lists `0x01`, `0x02` and `0x33`
- **THEN** only Shift Up, Shift Down and Pause are shown

#### Scenario: App disconnects
- **WHEN** that app disconnects
- **THEN** all on/off buttons are shown again

### Requirement: Press and release
The remote SHALL send `[0x01, id, 0x01]` when a button is pressed and `[0x01, id, 0x00]` when it is released, once each and in order.

#### Scenario: Button held
- **WHEN** the rider holds Steer Left for two seconds
- **THEN** apps receive the press at once and the release when the finger lifts

#### Scenario: Fast taps
- **WHEN** the rider taps Shift Up three times quickly
- **THEN** apps receive three presses, each followed by its release

### Requirement: No stuck buttons
The remote SHALL send the release of a held button when the button disappears from the screen or the remote leaves the foreground.

#### Scenario: Leaving the app
- **WHEN** the rider switches to another phone app while holding a button
- **THEN** connected apps receive that button's release

### Requirement: Screen stays on
The remote SHALL keep the phone's screen on while it is in the foreground.

#### Scenario: Long ride
- **WHEN** the rider does not touch the phone for longer than its screen timeout
- **THEN** the buttons are still visible and usable
