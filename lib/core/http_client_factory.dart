import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

http.Client createHttpClient({
  bool allowSelfSignedTls = false,
  Duration timeout = const Duration(seconds: 20),
}) {
  final ioClient = HttpClient()..connectionTimeout = timeout;
  if (allowSelfSignedTls) {
    ioClient.badCertificateCallback = (_, _, _) => true;
  }
  return IOClient(ioClient);
}
