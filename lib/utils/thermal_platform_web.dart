import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';

@JS('__gestboutiBt')
external _GestboutiBt? get _bt;

@JS()
@staticInterop
class _GestboutiBt {}

extension _GestboutiBtExt on _GestboutiBt {
  external JSPromise<JSBoolean> isAvailable();
  external JSPromise<JSBoolean> requestPermission();
  external JSPromise<JSString> scanDevices();
  external JSPromise<JSBoolean> connect(JSString address);
  external JSPromise<JSBoolean> disconnect();
  external JSPromise<JSBoolean> isConnected();
  external JSPromise<JSBoolean> writeBytes(JSUint8Array bytes);
}

class ThermalBtDevice {
  final String name;
  final String address;
  const ThermalBtDevice({required this.name, required this.address});
}

Future<bool> thermalBtIsEnabled() async {
  try {
    final bt = _bt;
    if (bt == null) return false;
    return (await bt.isAvailable().toDart).toDart;
  } catch (_) {
    return false;
  }
}

Future<bool> thermalBtRequestPermission() async {
  try {
    final bt = _bt;
    if (bt == null) return false;
    return (await bt.requestPermission().toDart).toDart;
  } catch (_) {
    return false;
  }
}

Future<List<ThermalBtDevice>> thermalBtGetPairedDevices() async {
  try {
    final bt = _bt;
    if (bt == null) return [];
    final jsonStr = (await bt.scanDevices().toDart).toDart;
    final list = jsonDecode(jsonStr) as List;
    return list
        .map(
          (e) => ThermalBtDevice(
            name: (e['name'] ?? 'Imprimante Bluetooth').toString(),
            address: (e['address'] ?? 'web-bt-printer').toString(),
          ),
        )
        .toList();
  } catch (_) {
    return [];
  }
}

Future<bool> thermalBtConnect(String mac) async {
  try {
    final bt = _bt;
    if (bt == null) return false;
    return (await bt.connect(mac.toJS).toDart).toDart;
  } catch (_) {
    return false;
  }
}

Future<bool> thermalBtDisconnect() async {
  try {
    final bt = _bt;
    if (bt == null) return false;
    return (await bt.disconnect().toDart).toDart;
  } catch (_) {
    return false;
  }
}

Future<bool> thermalBtGetConnectionStatus() async {
  try {
    final bt = _bt;
    if (bt == null) return false;
    return (await bt.isConnected().toDart).toDart;
  } catch (_) {
    return false;
  }
}

Future<bool> thermalBtWriteBytes(List<int> bytes) async {
  try {
    final bt = _bt;
    if (bt == null) return false;
    final data = Uint8List.fromList(bytes).toJS;
    return (await bt.writeBytes(data).toDart).toDart;
  } catch (_) {
    return false;
  }
}
