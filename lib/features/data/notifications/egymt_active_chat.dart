/// Tracks the conversation currently visible so foreground pushes for
/// that exact conversation can be suppressed.
class EgymtActiveChat {
  EgymtActiveChat._();

  static String? _channelType;
  static String? _channelId;

  static void set({required String channelType, required String channelId}) {
    _channelType = channelType;
    _channelId = channelId;
  }

  static void clear({required String channelType, required String channelId}) {
    if (_channelType == channelType && _channelId == channelId) {
      _channelType = null;
      _channelId = null;
    }
  }

  static bool isViewing(String channelType, String channelId) =>
      _channelType == channelType && _channelId == channelId;
}
