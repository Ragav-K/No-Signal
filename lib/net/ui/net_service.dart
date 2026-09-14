/// Shared constants for the networked half of the app.
library;

/// Namespaces our Nearby traffic.
///
/// Must be byte-identical on every device or they will not discover each
/// other — which presents as "it just doesn't work" with no error anywhere,
/// so it lives in exactly one place.
const kNearbyServiceId = 'com.nosignal.no_signal';

/// Ceiling on a networked room.
///
/// Not a Nearby limit (P2P_STAR allows more) but a practical one: every extra
/// client is another Bluetooth link the host is fanning out to, and the
/// throughput drops noticeably past about eight. It is also more people than
/// any of these games wants.
const kMaxNetworkPlayers = 8;
