import 'package:cloud_functions/cloud_functions.dart';

/// Calls the same Firebase cloud functions the web app uses. The server checks the plan and daily limits.
Future<Map<String, dynamic>> callFn(String name, Map<String, dynamic> data) async {
  final res = await FirebaseFunctions.instance.httpsCallable(name, options: HttpsCallableOptions(timeout: const Duration(seconds: 60))).call(data);
  final d = res.data;
  if (d is Map) return Map<String, dynamic>.from(d.map((k, v) => MapEntry('$k', v)));
  return {};
}

String fnError(Object e) {
  if (e is FirebaseFunctionsException) {
    if (e.code == 'resource-exhausted') return 'You reached today\'s limit. Try again tomorrow.';
    if (e.code == 'permission-denied') return 'This is a Pro feature.';
    if (e.code == 'unauthenticated') return 'Please sign in again.';
    return e.message ?? 'Something went wrong.';
  }
  return 'Could not reach the server. Check your internet.';
}
