# Spec Delta

## Purpose

Lets any indoor cycling app that supports OpenBikeControl version 1 find and use the phone as a controller, over Bluetooth LE or the local network.

## ADDED Requirements

### Requirement: Available without setup
The remote SHALL become discoverable over both Bluetooth LE and the local network when it is opened, without an account, payment, internet connection or choice of indoor app.

#### Scenario: First start
- **WHEN** the rider opens the remote with Bluetooth and Wi-Fi on and grants the Bluetooth permission
- **THEN** OpenBikeControl apps can find it over Bluetooth and over the same local network

#### Scenario: One transport unavailable
- **WHEN** Bluetooth is off, unsupported or its permission is refused
- **THEN** the remote still works over the network and shows why Bluetooth is unavailable

### Requirement: Bluetooth controller
The remote SHALL advertise the service `d273f680-d548-419d-b9d1-fa0472345229` and offer its button state (read, notify), haptic (write) and app information (write) characteristics, plus the Device Information service, as defined by the protocol's `BLE.md`.

#### Scenario: App subscribes
- **WHEN** an app connects and subscribes to button state
- **THEN** it receives every later button change as a notification

#### Scenario: App reads the state
- **WHEN** an app reads the button state characteristic
- **THEN** it receives a button state message with the buttons currently held, or only the message type byte if none is

### Requirement: Network controller
The remote SHALL accept TCP connections and announce the port in use as an `_openbikecontrol._tcp` service, with the TXT fields `version`, `id`, `name`, `service-uuids`, `manufacturer` and `model` defined by the protocol's `MDNS.md`.

#### Scenario: Preferred port taken
- **WHEN** the preferred port is used by another program
- **THEN** the remote listens on a free port and announces that one

### Requirement: Several apps at once
The remote SHALL send button changes to every connected app, on both transports.

#### Scenario: One app leaves
- **WHEN** two apps are connected and one disconnects
- **THEN** the other keeps receiving button changes

### Requirement: App information
The remote SHALL read App Information messages, including ones that arrive in several pieces, and SHALL forget them when that app disconnects.

#### Scenario: Message in pieces
- **WHEN** an App Information message arrives split over several writes or packets
- **THEN** it is understood as if it had arrived whole

#### Scenario: No app information
- **WHEN** a connected app sends no App Information
- **THEN** it still receives button changes and is assumed to support every button

### Requirement: Untrusted input
The remote SHALL ignore malformed or unknown incoming data without crashing, and SHALL limit how much unfinished data it keeps for each app.

#### Scenario: Garbage received
- **WHEN** a client sends unknown or malformed bytes
- **THEN** the remote keeps running and continues to serve its other clients

#### Scenario: Haptic command received
- **WHEN** an app sends a haptic command
- **THEN** it is accepted and has no effect

### Requirement: Connection status
The remote SHALL show whether each transport is ready or why it is not, and which app is connected, and SHALL let the rider retry.

#### Scenario: Waiting
- **WHEN** no app is connected
- **THEN** the screen tells the rider to choose "OBC Remote" in their indoor app

#### Scenario: App connected
- **WHEN** an app connects and sends its App Information
- **THEN** its name is shown

#### Scenario: Retry after enabling Bluetooth
- **WHEN** the rider turns Bluetooth on and taps Retry
- **THEN** the remote becomes discoverable over Bluetooth without a restart
