import 'package:flutter/services.dart';

/// Opens Android's share menu. Tests use a fake one.
abstract class Sharer {
  /// Offers a PNG picture to other apps.
  Future<void> share(Uint8List png);
}

class AndroidSharer implements Sharer {
  const AndroidSharer();

  static const _channel = MethodChannel('runtrack/share');

  @override
  Future<void> share(Uint8List png) =>
      _channel.invokeMethod<void>('share', png);
}
