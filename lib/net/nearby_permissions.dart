import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:permission_handler/permission_handler.dart';

/// What Nearby needs before it will do anything, and why.
///
/// Android's rules here changed twice and the result is genuinely confusing:
///
///  * **Below Android 12**, scanning for nearby devices counts as *location*
///    access, because Bluetooth beacons can be used to work out where you are.
///    So a party game has to ask for location, which looks alarming and needs
///    explaining.
///  * **Android 12 and up** introduced `BLUETOOTH_SCAN` / `CONNECT` /
///    `ADVERTISE` and let apps declare `neverForLocation`, so the location
///    prompt goes away.
///  * **Android 13 and up** adds `NEARBY_WIFI_DEVICES` for the Wi-Fi Direct
///    half.
///
/// Asking for all of them on every version produces prompts the user cannot
/// grant — a permission that doesn't exist on their OS returns permanently
/// denied, and the app then looks broken. So the set is chosen per version.
class NearbyPermissions {
  const NearbyPermissions();

  /// The permissions this device actually needs.
  Future<List<Permission>> required() async {
    if (!Platform.isAndroid) return const [];

    final sdk = await _sdkInt();

    return [
      if (sdk >= 31) ...[
        Permission.bluetoothScan,
        Permission.bluetoothConnect,
        Permission.bluetoothAdvertise,
      ] else ...[
        Permission.bluetooth,
        // Pre-12, discovery genuinely will not work without this.
        Permission.locationWhenInUse,
      ],
      if (sdk >= 33) Permission.nearbyWifiDevices,
    ];
  }

  /// Whether everything needed is already granted.
  Future<bool> allGranted() async {
    for (final permission in await required()) {
      if (!await permission.isGranted) return false;
    }
    return true;
  }

  /// Ask for whatever is missing.
  ///
  /// Returns the ones still not granted afterwards, so the UI can say
  /// specifically what is blocking rather than a generic failure.
  Future<List<Permission>> request() async {
    final needed = await required();
    if (needed.isEmpty) return const [];

    final results = await needed.request();

    return [
      for (final entry in results.entries)
        if (!entry.value.isGranted) entry.key,
    ];
  }

  /// True when the user ticked "don't ask again" and only Settings can fix it.
  Future<bool> anyPermanentlyDenied() async {
    for (final permission in await required()) {
      if (await permission.isPermanentlyDenied) return true;
    }
    return false;
  }

  Future<int> _sdkInt() async {
    final info = await DeviceInfoPlugin().androidInfo;
    return info.version.sdkInt;
  }

  /// A short, honest label for a permission — for the explainer screen.
  static String label(Permission permission) => switch (permission) {
    Permission.bluetoothScan => 'Find nearby devices',
    Permission.bluetoothConnect => 'Connect to nearby devices',
    Permission.bluetoothAdvertise => 'Be visible to nearby devices',
    Permission.nearbyWifiDevices => 'Use Wi-Fi Direct',
    Permission.locationWhenInUse => 'Location',
    Permission.bluetooth => 'Bluetooth',
    _ => 'Permission',
  };

  /// Why we're asking. Written to be read by somebody who is reasonably
  /// suspicious of an app wanting their location.
  static String reason(Permission permission) => switch (permission) {
    Permission.bluetoothScan => 'To see the phone that is hosting the game.',
    Permission.bluetoothConnect =>
      'To send cards and moves to the other phones.',
    Permission.bluetoothAdvertise => 'So other players can find your room.',
    Permission.nearbyWifiDevices =>
      'Wi-Fi Direct carries the bigger messages faster than Bluetooth.',
    Permission.locationWhenInUse =>
      'Android counts Bluetooth scanning as location access on your version '
          'of Android. This app never reads, stores or sends your location.',
    Permission.bluetooth => 'To talk to the other phones.',
    _ => '',
  };
}
