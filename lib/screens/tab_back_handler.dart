/// Lets a tab claim the back gesture before the shell acts on it.
///
/// The tabs live in one IndexedStack inside a single route, so every PopScope
/// in the tree belongs to that same route. Flutter consults them all and fires
/// every callback — which meant the Categories tab popped one category level
/// AND the shell jumped to the Home tab, in the same gesture. Only one of them
/// can be right, so the shell asks first and stands down if the tab took it.
class TabBackHandler {
  /// Returns true if the tab consumed the back press.
  bool Function()? onBack;

  bool consume() => onBack?.call() ?? false;
}
