import 'package:print_bluetooth_thermal/print_bluetooth_thermal.dart';

class ThermalBtDevice {
  final String name;
  final String address;
  const ThermalBtDevice({required this.name, required this.address});
}

Future<bool> thermalBtIsEnabled() async {
  try {
    return await PrintBluetoothThermal.bluetoothEnabled;
  } catch (_) {
    return false;
  }
}

Future<bool> thermalBtRequestPermission() async {
  try {
    return await PrintBluetoothThermal.isPermissionBluetoothGranted;
  } catch (_) {
    return false;
  }
}

Future<List<ThermalBtDevice>> thermalBtGetPairedDevices() async {
  try {
    final devices = await PrintBluetoothThermal.pairedBluetooths;
    return devices.map((d) => ThermalBtDevice(name: d.name, address: d.macAdress)).toList();
  } catch (_) {
    return [];
  }
}

Future<bool> thermalBtConnect(String mac) async {
  try {
    return await PrintBluetoothThermal.connect(macPrinterAddress: mac);
  } catch (_) {
    return false;
  }
}

Future<bool> thermalBtDisconnect() async {
  try {
    return await PrintBluetoothThermal.disconnect;
  } catch (_) {
    return false;
  }
}

Future<bool> thermalBtGetConnectionStatus() async {
  try {
    return await PrintBluetoothThermal.connectionStatus;
  } catch (_) {
    return false;
  }
}

Future<bool> thermalBtWriteBytes(List<int> bytes) async {
  try {
    return await PrintBluetoothThermal.writeBytes(bytes);
  } catch (_) {
    return false;
  }
}
