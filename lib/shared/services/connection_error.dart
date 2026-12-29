import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:odoo_rpc/odoo_rpc.dart';

import '../../core/services/connectivity_service.dart';

/// Whether [error] means the request did not get through, so that sending it
/// again later makes sense.
///
/// Anything Odoo itself answered is not: it would refuse the same request
/// again, and the user has to know.
bool isConnectionError(Object error) {
  if (error is OdooException) return false;
  return error is NoInternetException ||
      error is ServerUnreachableException ||
      error is TimeoutException ||
      error is IOException ||
      error is http.ClientException;
}
