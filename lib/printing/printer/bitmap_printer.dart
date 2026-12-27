import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

class BitmapPrinter {
  BitmapPrinter({required this.ip, this.port = 9100, this.timeout = const Duration(seconds: 5)});

  final String ip;
  final int port;
  final Duration timeout;

  Socket? _socket;

  bool get isConnected => _socket != null;

  Future<void> connect() async {
    if (_socket != null) {
      return;
    }

    try {
      _socket = await Socket.connect(ip, port, timeout: timeout);

      print('✅ Printer connected: $ip:$port');
    } catch (e) {
      throw Exception('Cannot connect to printer ($ip:$port)\n$e');
    }
  }

  Future<void> disconnect() async {
    try {
      await _socket?.flush();
      await _socket?.close();
    } finally {
      _socket = null;
    }
  }

  Future<void> sendBytes(Uint8List bytes) async {
    if (_socket == null) {
      throw Exception('Printer is not connected.');
    }

    _socket!.add(bytes);

    await _socket!.flush();
  }

  Future<void> feed([int lines = 4]) async {
    if (_socket == null) return;

    _socket!.add(Uint8List.fromList([0x1B, 0x64, lines]));

    await _socket!.flush();
  }

  Future<void> cut() async {
    if (_socket == null) return;

    _socket!.add(Uint8List.fromList([0x1D, 0x56, 0x00]));

    await _socket!.flush();
  }

  Future<void> printImage(ui.Image image) async {
  final byteData = await image.toByteData(
    format: ui.ImageByteFormat.rawRgba,
  );

  if (byteData == null) {
    throw Exception('Failed to convert image.');
  }

  final rgbaBytes = byteData.buffer.asUint8List();

  final bitmap = _convertToMonochrome(
    rgbaBytes,
    image.width,
    image.height,
  );

  final bytes = _buildRasterImageCommand(bitmap, image.width, image.height);

try {
      if (!isConnected) {
        await connect();
      }

      await sendBytes(bytes);

      await feed(4);

      await cut();
    } catch (e) {
      rethrow;
    }
      }


    

  Uint8List _convertToMonochrome(Uint8List rgba, int width, int height) {
  final bytesPerRow = (width + 7) ~/ 8;

  final output = Uint8List(bytesPerRow * height);

  for (int y = 0; y < height; y++) {
    for (int x = 0; x < width; x++) {
      final pixel = (y * width + x) * 4;

      final r = rgba[pixel];
      final g = rgba[pixel + 1];
      final b = rgba[pixel + 2];

      final gray = ((r * 299) + (g * 587) + (b * 114)) ~/ 1000;

      final black = gray < 180;

      if (black) {
        final index = y * bytesPerRow + (x >> 3);

        output[index] |= (0x80 >> (x & 7));
      }
    }
  }

  return output;
}

Uint8List _buildRasterImageCommand(Uint8List bitmap, int width, int height) {
  final bytesPerRow = (width + 7) ~/ 8;

  final List<int> data = [];

  // GS v 0
  data.addAll([0x1D, 0x76, 0x30, 0x00]);

  // xL
  data.add(bytesPerRow & 0xFF);

  // xH
  data.add((bytesPerRow >> 8) & 0xFF);

  // yL
  data.add(height & 0xFF);

  // yH
  data.add((height >> 8) & 0xFF);

  data.addAll(bitmap);

  return Uint8List.fromList(data);
}

Future<void> printTicket(ui.Image image) async {
  try {
    await printImage(image);
  } 
  finally
   {
    await disconnect();
  }
}
}

