import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/ticket_data.dart';
import '../utils/ticket_theme.dart';
import 'text_painter.dart';

class TicketRenderer {
  static const double _paperWidth = TicketTheme.paperWidth;
  static const double _margin = TicketTheme.margin;
  static const double _logoTargetWidth = 320;
  static const double _logoMaxHeight = 220;
  static Future<ui.Image>? _restaurantLogo;

  //static const double _left = 20;
  //static const double _right = 20;

  static const double _itemHeight = 36;

  Future<ui.Image> render(TicketData data) async {
    final logo = await _loadRestaurantLogo();
    final logoSize = _logoSize(logo);
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);

    double y = _margin;

    //==============================
    // Background
    //==============================

    final estimatedHeight = _estimateHeight(data, logoSize.height);

    canvas.drawRect(
      Rect.fromLTWH(0, 0, _paperWidth, estimatedHeight),
      Paint()..color = Colors.white,
    );

    _drawLogo(canvas, logo, logoSize, y);
    y += logoSize.height + 16;

    //=====================================
    // Restaurant Name
    //=====================================
    String title = data.restaurantName;

    switch (data.type) {
      case TicketType.kitchen:
        title = "طلب المطبخ";
        break;

      case TicketType.hookah:
        title = "طلب الاركيلة";
        break;

      case TicketType.report:
        title = "التقرير المالي";
        break;

      case TicketType.cashier:
        title = data.restaurantName;
        break;
    }

    _drawCenterText(canvas: canvas, text: title, y: y, fontSize: TicketTheme.titleSize);

    y += 40;

    if (data.type != TicketType.cashier) {
      _drawCenterText(
        canvas: canvas,
        text: data.restaurantName,
        y: y,
        fontSize: TicketTheme.normalSize,
      );

      y += 48;
    } else {
      y += 48;
    }

    if (data.tableNumber != null) {
      _drawLeftText(
        canvas: canvas,
        text: "الطاولة : ${data.tableNumber}",
        y: y,
        fontSize: TicketTheme.smallSize,
      );

      y += 28;
    }

    if (data.orderNumber != null) {
      _drawLeftText(
        canvas: canvas,
        text: "رقم الطلب : ${data.orderNumber}",
        y: y,
        fontSize: TicketTheme.smallSize,
      );

      y += 28;
    }

    //=====================================
    // Cashier
    //=====================================

    if (data.type == TicketType.cashier && data.cashier != null) {
      _drawLeftText(
        canvas: canvas,
        text: "الكاشير : ${data.cashier}",
        y: y,
        fontSize: TicketTheme.smallSize,
      );

      y += 28;
    }

    //=====================================
    // Date
    //=====================================

    if (data.date != null) {
      _drawLeftText(
        canvas: canvas,
        text: "التاريخ : ${data.date}",
        y: y,
        fontSize: TicketTheme.smallSize,
      );

      y += 28;
    }

    _drawDivider(canvas, y);

    y += 18;

    //=====================================
    // Items
    //=====================================

    for (final item in data.items) {
      if (data.type == TicketType.report) {
        _drawLeftText(
          canvas: canvas,
          text: "${item.price.toStringAsFixed(0)} IQD",
          y: y,
          fontSize: TicketTheme.normalSize,
          weight: FontWeight.w600,
        );

        _drawRightText(
          canvas: canvas,
          text: item.name,
          y: y,
          fontSize: TicketTheme.normalSize,
          weight: FontWeight.w600,
        );

        y += _itemHeight;

        continue;
      }

      String leftText;

      if (data.type == TicketType.cashier) {
        leftText = "${item.qty} × ${item.price.toStringAsFixed(0)}";
      } else {
        leftText = "${item.qty} ×";
      }

      _drawLeftText(canvas: canvas, text: leftText, y: y, fontSize: TicketTheme.normalSize);

      _drawRightText(
        canvas: canvas,
        text: item.name,
        y: y,
        fontSize: TicketTheme.normalSize,
        weight: FontWeight.w600,
      );

      y += _itemHeight;
    }

    //==============================
    // Divider
    //==============================

    _drawDivider(canvas, y);

    y += 20;

    //=====================================
    // TOTAL
    //=====================================

    if (data.type == TicketType.cashier) {
      if (data.discount > 0) {
        _drawLeftText(canvas: canvas, text: "المجموع", y: y, fontSize: TicketTheme.normalSize);

        _drawRightText(
          canvas: canvas,
          text: "${data.subtotal.toStringAsFixed(0)} IQD",
          y: y,
          fontSize: TicketTheme.normalSize,
        );

        y += 34;

        _drawLeftText(
          canvas: canvas,
          text: "الخصم (${data.discountPercent.toStringAsFixed(0)}%)",
          y: y,
          fontSize: TicketTheme.normalSize,
        );

        _drawRightText(
          canvas: canvas,
          text: "${data.discount.toStringAsFixed(0)} IQD",
          y: y,
          fontSize: TicketTheme.normalSize,
        );

        y += 34;
      }

      _drawLeftText(
        canvas: canvas,
        text: "الإجمالي",

        y: y,
        fontSize: TicketTheme.titleSize,
        weight: FontWeight.bold,
      );

      _drawRightText(
        canvas: canvas,
        text: "${data.total.toStringAsFixed(0)} IQD",
        y: y,
        fontSize: TicketTheme.titleSize,
        weight: FontWeight.bold,
      );

      y += 46;
    } else if (data.type == TicketType.report) {
      _drawLeftText(
        canvas: canvas,
        text: "صافي الربح",
        y: y,
        fontSize: TicketTheme.titleSize,
        weight: FontWeight.bold,
      );

      _drawRightText(
        canvas: canvas,
        text: "${data.total.toStringAsFixed(0)} IQD",
        y: y,
        fontSize: TicketTheme.titleSize,
        weight: FontWeight.bold,
      );

      y += 46;
    }
    //==============================
    // Footer
    //==============================

    _drawDivider(canvas, y);

    y += 18;

    _drawCenterText(
      canvas: canvas,
      text: "شكراً لزيارتكم",
      y: y,
      fontSize: TicketTheme.smallSize,
      weight: FontWeight.normal,
    );

    y += 30;
    final picture = recorder.endRecording();

    return picture.toImage(_paperWidth.toInt(), estimatedHeight.toInt());
  }
double _estimateHeight(TicketData data, double logoHeight) {
    double height = 220 + logoHeight + 16;

    // هر آیتم
    height += data.items.length * _itemHeight;

    // بخش پایین رسید
    if (data.type == TicketType.cashier) {
      // مجموع + مبلغ تخفیف + مبلغ نهایی
      if (data.discount > 0) {
        height += 70;
      }

      // اجمالی + خط + تشکر
      height += 80;
    } else if (data.type == TicketType.report) {
      height += 50;
    }

    // حاشیه پایین
    height += 80;

    return height < 500 ? 500 : height;
  }

  static Future<ui.Image> _loadRestaurantLogo() {
    return _restaurantLogo ??= () async {
      final data = await rootBundle.load('assets/images/restaurant_logo.PNG');
      final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
      final frame = await codec.getNextFrame();
      return frame.image;
    }();
  }

  Size _logoSize(ui.Image image) {
    final scale = [
      _logoTargetWidth / image.width,
      _logoMaxHeight / image.height,
    ].reduce((first, second) => first < second ? first : second);
    return Size(image.width * scale, image.height * scale);
  }

  void _drawLogo(Canvas canvas, ui.Image image, Size size, double y) {
    final x = (_paperWidth - size.width) / 2;
    canvas.drawRect(Rect.fromLTWH(x, y, size.width, size.height), Paint()..color = Colors.white);
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      Rect.fromLTWH(x, y, size.width, size.height),
      Paint()..filterQuality = FilterQuality.high,
    );
  }

  void _drawRightText({
    required Canvas canvas,
    required String text,
    required double y,
    required double fontSize,
    FontWeight weight = FontWeight.normal,
  }) {
    TicketTextPainter.drawRight(
      canvas: canvas,
      paperWidth: _paperWidth,
      y: y,
      text: text,
      fontSize: fontSize,
      weight: weight,
    );
  }

  void _drawLeftText({
    required Canvas canvas,
    required String text,
    required double y,
    required double fontSize,
    FontWeight weight = FontWeight.normal,
  }) {
    TicketTextPainter.drawLeft(
      canvas: canvas,
      y: y,
      text: text,
      fontSize: fontSize,
      weight: weight,
    );
  }

  void _drawCenterText({
    required Canvas canvas,
    required String text,
    required double y,
    required double fontSize,
    FontWeight weight = FontWeight.bold,
  }) {
    TicketTextPainter.drawCenter(
      canvas: canvas,
      paperWidth: _paperWidth,
      y: y,
      text: text,
      fontSize: fontSize,
      weight: weight,
    );
  }

  void _drawDivider(Canvas canvas, double y) {
    canvas.drawLine(
      Offset(20, y),
      Offset(_paperWidth - 20, y),
      Paint()
        ..color = Colors.black87
        ..strokeWidth = TicketTheme.divider,
    );
  }
}
