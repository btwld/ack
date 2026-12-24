/// The publishable ack packages in the melos workspace, in publish order.
const publishableAckPackages = <String>[
  'ack',
  'ack_generator',
  'ack_firebase_ai',
  'ack_json_schema_builder',
  'ack_mcp_dart',
];

/// First releases for packages added after the original workspace baseline.
/// Earlier versions have no published API to compare against.
const ackPackageFirstReleases = <String, String>{'ack_mcp_dart': '1.3.0'};

/// Stable versions that reached pub.dev for only some packages, because their
/// publication stopped part-way and could not be finished. The next patch
/// version takes the place of such a version.
const incompleteAckReleases = <String>{};
