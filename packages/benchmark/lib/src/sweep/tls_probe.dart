/// What a TLS client and a server agreed on, in OpenSSL's names: the
/// protocol version, the cipher suite and the key exchange group.
///
/// The group is null when the summary names none.
typedef TlsSession = ({String version, String suite, String? group});

/// The suite every TLS target of the sweep is held to.
///
/// zrk 3.0.5 speaks TLS 1.3 through zssl, which offers [zrkSuites] in
/// that order with an X25519 share and has no option for either. A server
/// that follows the client's order takes the first, and so does one that
/// ranks AES-128-GCM first itself.
const sweepSuite = 'TLS_AES_128_GCM_SHA256';

/// The TLS 1.3 suites zrk offers, its first choice first.
const zrkSuites = [
  sweepSuite,
  'TLS_CHACHA20_POLY1305_SHA256',
  'TLS_AES_256_GCM_SHA384',
];

/// The groups zrk names in `supported_groups`, its first choice first.
/// Its key share is for the first.
const zrkGroups = ['X25519', 'P-256', 'P-384'];

/// The `openssl s_client` command that makes zrk's offer to the server at
/// [host] and [port] and prints what the server chose.
///
/// It ends after the handshake when its standard input is closed.
List<String> tlsProbeCommand(String host, int port) => [
  'openssl',
  's_client',
  '-connect',
  '$host:$port',
  '-tls1_3',
  '-ciphersuites',
  zrkSuites.join(':'),
  '-groups',
  zrkGroups.join(':'),
  '-brief',
];

/// The session in what [tlsProbeCommand] prints, or null when [output]
/// names no version or no suite, as after a failed handshake.
TlsSession? parseTlsProbe(String output) {
  final version = _version.firstMatch(output)?[1];
  final suite = _suite.firstMatch(output)?[1];
  if (version == null || suite == null) return null;
  return (version: version, suite: suite, group: _group.firstMatch(output)?[1]);
}

final _version = RegExp(r'^Protocol version: (\S+)$', multiLine: true);
final _suite = RegExp(r'^Ciphersuite: (\S+)$', multiLine: true);

/// OpenSSL 3.0 writes `Server Temp Key`, later releases `Peer Temp Key`,
/// and for a hybrid group `Negotiated TLS1.3 group`.
final _group = RegExp(
  r'^(?:(?:Server|Peer) Temp Key|Negotiated TLS1\.3 group): ([^,\n]+)',
  multiLine: true,
);
