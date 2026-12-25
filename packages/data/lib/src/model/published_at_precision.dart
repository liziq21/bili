/// How precisely a source knows when a piece of content was published.
///
/// A missing publication time is expressed by a null `DateTime`, not by a
/// member here. The distinction matters for subscription feeds: only an
/// [exact] time can prove that an entry was published after the user
/// subscribed, so sources must declare what their field actually carries
/// instead of presenting an estimate as a timestamp.
enum PublishedAtPrecision() {
  /// The platform reported an absolute instant (epoch seconds, an ISO date).
  exact,

  /// The platform only showed a relative text such as `3 天前` or
  /// `2 weeks ago`. The parsed instant is an estimate around "now" and must
  /// never decide whether an entry is newer than a subscription.
  relative,
}
