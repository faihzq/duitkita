import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';

/// Debug-only: point the app at the Firebase Local Emulator Suite instead of
/// the real project, for testing on an emulator or phone without touching
/// anyone's data.
///
///   firebase emulators:start --only auth,firestore,functions,storage
///   flutter run --dart-define=USE_EMULATORS=true
///
/// Release builds ignore the flag (kReleaseMode), so it can never ship.
const useFirebaseEmulators =
    bool.fromEnvironment('USE_EMULATORS') && !kReleaseMode;

/// The PC running the emulators, as the device sees it. 10.0.2.2 is the host
/// from inside the Android emulator; a phone on Wi-Fi needs the PC's LAN IP,
/// passed as --dart-define=EMULATOR_HOST=192.168.x.x.
const _host = String.fromEnvironment('EMULATOR_HOST', defaultValue: '10.0.2.2');

Future<void> connectFirebaseEmulators() async {
  if (!useFirebaseEmulators) return;
  debugPrint('Using the Firebase emulators on $_host');
  FirebaseFirestore.instance.useFirestoreEmulator(_host, 8080);
  await FirebaseAuth.instance.useAuthEmulator(_host, 9099);
  await FirebaseStorage.instance.useStorageEmulator(_host, 9199);
  FirebaseFunctions.instanceFor(
    region: 'asia-southeast1',
  ).useFunctionsEmulator(_host, 5001);
}
