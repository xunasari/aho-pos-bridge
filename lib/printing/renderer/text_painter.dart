//import 'dart:ui' as ui;

import 'package:flutter/material.dart';

class TicketTextPainter {
  TicketTextPainter._();

  static TextPainter create({
    required String text,
    required double fontSize,
    FontWeight weight = FontWeight.normal,
    Color color = Colors.black,
    TextAlign align = TextAlign.right,
    TextDirection direction = TextDirection.rtl,
    int? maxLines,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(fontSize: fontSize, fontWeight: weight, color: color, height: 1.2),
      ),
      textAlign: align,
      textDirection: direction,
      maxLines: maxLines,
    );

    painter.layout();

    return painter;
  }

  static void drawRight({
    required Canvas canvas,
    required double paperWidth,
    required double y,
    required String text,
    required double fontSize,
    FontWeight weight = FontWeight.normal,
    Color color = Colors.black,
    double margin = 20,
  }) {
    final painter = create(
      text: text,
      fontSize: fontSize,
      weight: weight,
      color: color,
      align: TextAlign.right,
      direction: TextDirection.rtl,
    );

    painter.paint(canvas, Offset(paperWidth - painter.width - margin, y));
  }

  static void drawLeft({
    required Canvas canvas,
    required double y,
    required String text,
    required double fontSize,
    FontWeight weight = FontWeight.normal,
    Color color = Colors.black,
    double margin = 20,
  }) {
    final painter = create(
      text: text,
      fontSize: fontSize,
      weight: weight,
      color: color,
      align: TextAlign.left,
      direction: TextDirection.ltr,
    );

    painter.paint(canvas, Offset(margin, y));
  }

  static void drawCenter({
    required Canvas canvas,
    required double paperWidth,
    required double y,
    required String text,
    required double fontSize,
    FontWeight weight = FontWeight.bold,
    Color color = Colors.black,
  }) {
    final painter = create(
      text: text,
      fontSize: fontSize,
      weight: weight,
      color: color,
      align: TextAlign.center,
    );

    painter.layout(maxWidth: paperWidth);

    painter.paint(canvas, Offset((paperWidth - painter.width) / 2, y));
  }

  static void drawAt({
    required Canvas canvas,
    required double x,
    required double y,
    required String text,
    required double fontSize,
    TextDirection direction = TextDirection.ltr,
    TextAlign align = TextAlign.left,
    FontWeight weight = FontWeight.normal,
    Color color = Colors.black,
  }) {
    final painter = create(
      text: text,
      fontSize: fontSize,
      weight: weight,
      color: color,
      align: align,
      direction: direction,
    );

    painter.paint(canvas, Offset(x, y));
  }

  static double measureHeight({required String text, required double fontSize}) {
    final painter = create(text: text, fontSize: fontSize);

    return painter.height;
  }
}
