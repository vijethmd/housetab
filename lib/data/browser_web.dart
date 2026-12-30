import 'dart:js_interop';

import 'package:flutter/foundation.dart';

@JS('matchMedia')
external _MediaQuery _matchMedia(String query);

extension type _MediaQuery(JSObject _) implements JSObject {
  external bool get matches;
}

/// True in an iPhone or iPad browser tab, where HouseTab can still be added to
/// the Home Screen. False once it has been opened from there.
bool get inIphoneBrowserTab =>
    defaultTargetPlatform == TargetPlatform.iOS && !_matchMedia('(display-mode: standalone)').matches;
