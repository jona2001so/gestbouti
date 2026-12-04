import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../data/database_service.dart';
import '../services/sync_service.dart';
import '../services/backend_service.dart';
import '../utils/thermal_ticket_utils.dart';

class SettingsProvider extends ChangeNotifier {
  static const String defaultTicketComment = 'Merci pour votre confiance';

  final DatabaseService _db;
  final SyncService _sync;
  String _companyName = 'Gest-Boutique';
  bool _isDarkMode = false;
  bool _loaded = false;
  String? _logoBase64;
  String _ticketComment = defaultTicketComment;
  TicketWidth _ticketWidth = TicketWidth.mm80;
  InvoiceType _invoiceType = InvoiceType.factureA4;
  String? _printerMacAddress;
  String? _printerName;
  bool _autoPrint = false;
  String _serverUrl = BackendService.defaultBaseUrl;

  SettingsProvider(this._db, this._sync);

  String get companyName => _companyName;
  bool get isDarkMode => _isDarkMode;
  bool get loaded => _loaded;
  String? get logoBase64 => _logoBase64;
  String get ticketComment => _ticketComment;
  TicketWidth get ticketWidth => _ticketWidth;
  InvoiceType get invoiceType => _invoiceType;
  String? get printerMacAddress => _printerMacAddress;
  String? get printerName => _printerName;
  bool get autoPrint => _autoPrint;
  String get serverUrl => _serverUrl;

  Future<void> load() async {
    final name = await _db.getSetting('companyName');
    if (name != null && name.isNotEmpty) {
      _companyName = name;
    }
    final server = await _db.getSetting('serverUrl');
    if (server != null &&
        server.isNotEmpty &&
        (server.startsWith('http://') || server.startsWith('https://')) &&
        !server.contains('localhost') &&
        !server.contains('127.0.0.1') &&
        !server.contains('162.35.175.160')) {
      _serverUrl = server;
      BackendService.setBaseUrl(server);
    }
    final dark = await _db.getSetting('isDarkMode');
    if (dark != null) {
      _isDarkMode = dark == 'true';
    }
    final logo = await _db.getSetting('logoBase64');
    if (logo != null && logo.isNotEmpty) {
      _logoBase64 = logo;
    }
    final comment = await _db.getSetting('ticketComment');
    if (comment != null && comment.trim().isNotEmpty) {
      _ticketComment = comment.trim();
    } else {
      _ticketComment = defaultTicketComment;
    }
    final ticketW = await _db.getSetting('ticketWidth');
    if (ticketW != null) {
      _ticketWidth = ticketW == '58' ? TicketWidth.mm58 : TicketWidth.mm80;
    }
    final printerAddr = await _db.getSetting('printerMacAddress');
    if (printerAddr != null && printerAddr.isNotEmpty) {
      _printerMacAddress = printerAddr;
    }
    final printerNm = await _db.getSetting('printerName');
    if (printerNm != null && printerNm.isNotEmpty) {
      _printerName = printerNm;
    }
    final autoP = await _db.getSetting('autoPrint');
    if (autoP != null) {
      _autoPrint = autoP == 'true';
    }
    final invoiceT = await _db.getSetting('invoiceType');
    if (invoiceT != null) {
      _invoiceType = InvoiceType.values.firstWhere(
        (e) => e.index.toString() == invoiceT,
        orElse: () => InvoiceType.factureA4,
      );
      if (ticketW == null) {
        if (_invoiceType == InvoiceType.ticket58) {
          _ticketWidth = TicketWidth.mm58;
        } else if (_invoiceType == InvoiceType.ticket80) {
          _ticketWidth = TicketWidth.mm80;
        }
      }
    }
    _loaded = true;
    notifyListeners();
  }

  Future<void> setCompanyName(String name) async {
    _companyName = name;
    notifyListeners();
    try {
      await _db.setSetting('companyName', name);
      _sync.syncSettings({
        'companyName': name,
        'isDarkMode': _isDarkMode,
        if (_logoBase64 != null) 'logoBase64': _logoBase64!,
      });
    } catch (_) {}
  }

  Future<void> toggleDarkMode() async {
    _isDarkMode = !_isDarkMode;
    notifyListeners();
    try {
      await _db.setSetting('isDarkMode', _isDarkMode.toString());
      _sync.syncSettings({
        'companyName': _companyName,
        'isDarkMode': _isDarkMode,
        if (_logoBase64 != null) 'logoBase64': _logoBase64!,
      });
    } catch (_) {
      debugPrint('Erreur sauvegarde thème');
    }
  }

  Future<void> pickLogo() async {
    try {
      final picker = ImagePicker();
      final file = await picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 512,
        maxHeight: 512,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      _logoBase64 = base64Encode(bytes);
      notifyListeners();
      await _db.setSetting('logoBase64', _logoBase64!);
      _sync.syncSettings({
        'companyName': _companyName,
        'isDarkMode': _isDarkMode,
        'logoBase64': _logoBase64!,
      });
    } catch (_) {
      debugPrint('Erreur lors de la sélection du logo');
    }
  }

  Future<void> removeLogo() async {
    _logoBase64 = null;
    notifyListeners();
    try {
      await _db.setSetting('logoBase64', '');
      _sync.syncSettings({
        'companyName': _companyName,
        'isDarkMode': _isDarkMode,
        'logoBase64': '',
      });
    } catch (_) {}
  }

  Future<void> setTicketComment(String comment) async {
    _ticketComment =
        comment.trim().isEmpty ? defaultTicketComment : comment;
    notifyListeners();
    try {
      await _db.setSetting('ticketComment', _ticketComment);
      _sync.syncSettings({
        'companyName': _companyName,
        'isDarkMode': _isDarkMode,
        'ticketComment': _ticketComment,
        if (_logoBase64 != null) 'logoBase64': _logoBase64!,
      });
    } catch (_) {}
  }

  Future<void> setTicketWidth(TicketWidth width) async {
    _ticketWidth = width;
    if (_invoiceType == InvoiceType.ticket58 ||
        _invoiceType == InvoiceType.ticket80) {
      _invoiceType =
          width == TicketWidth.mm58 ? InvoiceType.ticket58 : InvoiceType.ticket80;
    }
    notifyListeners();
    try {
      await _db.setSetting('ticketWidth', width == TicketWidth.mm58 ? '58' : '80');
      await _db.setSetting('invoiceType', _invoiceType.index.toString());
      _sync.syncSettings({
        'companyName': _companyName,
        'isDarkMode': _isDarkMode,
        if (_logoBase64 != null) 'logoBase64': _logoBase64!,
        'ticketComment': _ticketComment,
        'ticketWidth': width == TicketWidth.mm58 ? '58' : '80',
        'printerMacAddress': _printerMacAddress ?? '',
        'printerName': _printerName ?? '',
        'autoPrint': _autoPrint.toString(),
        'invoiceType': _invoiceType.index.toString(),
      });
    } catch (_) {}
  }

  Future<void> setPrinter(String macAddress, String name) async {
    _printerMacAddress = macAddress;
    _printerName = name;
    notifyListeners();
    try {
      await _db.setSetting('printerMacAddress', macAddress);
      await _db.setSetting('printerName', name);
      _sync.syncSettings({
        'companyName': _companyName,
        'isDarkMode': _isDarkMode,
        if (_logoBase64 != null) 'logoBase64': _logoBase64!,
        'ticketWidth': _ticketWidth == TicketWidth.mm58 ? '58' : '80',
        'printerMacAddress': macAddress,
        'printerName': name,
        'autoPrint': _autoPrint.toString(),
      });
    } catch (_) {}
  }

  Future<void> setAutoPrint(bool value) async {
    _autoPrint = value;
    notifyListeners();
    try {
      await _db.setSetting('autoPrint', value.toString());
      _sync.syncSettings({
        'companyName': _companyName,
        'isDarkMode': _isDarkMode,
        if (_logoBase64 != null) 'logoBase64': _logoBase64!,
        'ticketWidth': _ticketWidth == TicketWidth.mm58 ? '58' : '80',
        'printerMacAddress': _printerMacAddress ?? '',
        'printerName': _printerName ?? '',
        'autoPrint': value.toString(),
        'invoiceType': _invoiceType.index.toString(),
      });
    } catch (_) {}
  }

  Future<void> setInvoiceType(InvoiceType type) async {
    _invoiceType = type;
    if (type == InvoiceType.ticket58) {
      _ticketWidth = TicketWidth.mm58;
    } else if (type == InvoiceType.ticket80) {
      _ticketWidth = TicketWidth.mm80;
    }
    notifyListeners();
    try {
      await _db.setSetting('invoiceType', type.index.toString());
      await _db.setSetting(
        'ticketWidth',
        _ticketWidth == TicketWidth.mm58 ? '58' : '80',
      );
      _sync.syncSettings({
        'companyName': _companyName,
        'isDarkMode': _isDarkMode,
        if (_logoBase64 != null) 'logoBase64': _logoBase64!,
        'ticketWidth': _ticketWidth == TicketWidth.mm58 ? '58' : '80',
        'printerMacAddress': _printerMacAddress ?? '',
        'printerName': _printerName ?? '',
        'autoPrint': _autoPrint.toString(),
        'invoiceType': type.index.toString(),
      });
    } catch (_) {}
  }

  Future<void> setServerUrl(String url) async {
    final trimmed = url.trim();
    if (trimmed.isEmpty ||
        trimmed.contains('localhost') ||
        trimmed.contains('127.0.0.1') ||
        trimmed.contains(':8080')) {
      _serverUrl = BackendService.defaultBaseUrl;
    } else {
      _serverUrl = trimmed;
    }
    BackendService.setBaseUrl(_serverUrl);
    await _db.setSetting('serverUrl', _serverUrl);
    notifyListeners();
  }

  void clearCache() {
    _companyName = 'Gest-Boutique';
    _isDarkMode = false;
    _logoBase64 = null;
    _ticketComment = defaultTicketComment;
    _ticketWidth = TicketWidth.mm80;
    _invoiceType = InvoiceType.factureA4;
    _printerMacAddress = null;
    _printerName = null;
    _autoPrint = false;
    _serverUrl = BackendService.defaultBaseUrl;
    _loaded = false;
    notifyListeners();
  }
}
