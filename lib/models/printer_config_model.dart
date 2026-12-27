class PrinterConfigModel {
  const PrinterConfigModel({
    required this.id,
    required this.name,
    required this.ipAddress,
    required this.port,
    required this.isActive,
    required this.responsibilities,
  });

  final String id;
  final String name;
  final String ipAddress;
  final int port;
  final bool isActive;
  final List<String> responsibilities;

  factory PrinterConfigModel.fromJson(Map<String, dynamic> json) {
    final responsibilities = json['responsibilities'];
    if (responsibilities is! List) {
      throw const FormatException('Printer responsibilities are missing.');
    }

    return PrinterConfigModel(
      id: _string(json['id'], 'id'),
      name: _string(json['name'], 'name'),
      ipAddress: _string(json['ip_address'], 'ip_address'),
      port: _port(json['port']),
      isActive: json['is_active'] == true,
      responsibilities: responsibilities.map((value) => _string(value, 'responsibility')).toList(growable: false),
    );
  }

  static String _string(dynamic value, String field) {
    if (value is String && value.isNotEmpty) return value;
    throw FormatException('Printer $field is invalid.');
  }

  static int _port(dynamic value) {
    if (value is num && value == value.toInt()) return value.toInt();
    if (value is String) {
      final port = int.tryParse(value);
      if (port != null) return port;
    }
    throw const FormatException('Printer port is invalid.');
  }
}
