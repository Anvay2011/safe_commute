import 'package:uuid/uuid.dart';

class SessionUtils {
  static const Uuid _uuid = Uuid();

  static String generateSessionId() => _uuid.v4();
}
