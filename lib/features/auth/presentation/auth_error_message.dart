import 'package:dio/dio.dart';

/// Maps a login/signup failure to a short, user-facing message —
/// distinguishing "you typed the wrong thing" from "we couldn't reach the
/// server" so the screen can react appropriately.
String authErrorMessage(Object error) {
  if (error is! DioException) {
    return 'Something went wrong. Please try again.';
  }

  final statusCode = error.response?.statusCode;
  if (statusCode == 401) {
    return 'Incorrect username or password.';
  }
  if (statusCode == 400) {
    final detail = error.response?.data is Map
        ? (error.response?.data as Map)['detail']
        : null;
    return detail is String ? detail : 'Please check your details and try again.';
  }

  switch (error.type) {
    case DioExceptionType.connectionTimeout:
    case DioExceptionType.sendTimeout:
    case DioExceptionType.receiveTimeout:
    case DioExceptionType.connectionError:
      return 'Network error — check your connection and try again.';
    default:
      return 'Something went wrong. Please try again.';
  }
}
