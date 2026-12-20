import 'dart:typed_data';
import 'package:flutter/widgets.dart';

Future<void> initMediaStore() async {}

bool mediaExistsSync(String? path) => false;

Future<bool> mediaExists(String? path) async => false;

Future<Uint8List?> readMediaBytes(String? path) async => null;

Future<String> writeMediaBytes(
  Uint8List bytes, {
  required String prefix,
  String ext = 'jpg',
  bool temporary = false,
}) async =>
    '';

Future<void> deleteMediaIfExists(String? path) async {}

Widget buildMediaImage(
  String path, {
  double? width,
  double? height,
  BoxFit fit = BoxFit.cover,
}) =>
    SizedBox(width: width, height: height);
