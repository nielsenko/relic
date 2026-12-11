import 'package:benchmark/src/sweep/tls_probe.dart';
import 'package:test/test.dart';

void main() {
  test(
    'Given the summary OpenSSL 3.6 prints for a session on X25519, '
    'when the probe output is parsed, '
    'then the version, the suite and the group are those of the summary.',
    () {
      final session = parseTlsProbe('''
Connecting to 127.0.0.1
depth=0 CN=localhost
verify error:num=20:unable to get local issuer certificate
CONNECTION ESTABLISHED
Protocol version: TLSv1.3
Ciphersuite: TLS_AES_128_GCM_SHA256
Peer certificate: CN=localhost
Hash used: SHA256
Signature type: ecdsa_secp256r1_sha256
Verification error: unable to verify the first certificate
Peer Temp Key: X25519, 253 bits
DONE''');

      expect(session, (
        version: 'TLSv1.3',
        suite: 'TLS_AES_128_GCM_SHA256',
        group: 'X25519',
      ));
    },
  );

  test('Given the summary OpenSSL 3.0 prints, with a Server Temp Key line, '
      'when the probe output is parsed, '
      'then the group is the one of that line.', () {
    final session = parseTlsProbe(_openssl30);

    expect(session, (
      version: 'TLSv1.3',
      suite: 'TLS_AES_128_GCM_SHA256',
      group: 'X25519',
    ));
  });

  test('Given a summary that names a hybrid group, '
      'when the probe output is parsed, '
      'then the group is the hybrid one.', () {
    final session = parseTlsProbe('''
CONNECTION ESTABLISHED
Protocol version: TLSv1.3
Ciphersuite: TLS_AES_256_GCM_SHA384
Peer certificate: CN=localhost
Negotiated TLS1.3 group: X25519MLKEM768
DONE''');

    expect(session?.group, 'X25519MLKEM768');
  });

  test('Given the output of a handshake the server refused, '
      'when the probe output is parsed, '
      'then there is no session.', () {
    final session = parseTlsProbe(_refused);

    expect(session, isNull);
  });

  test(
    'Given a host and a port, '
    'when the probe command is built, '
    "then it offers zrk's suites and groups in zrk's order over TLS 1.3.",
    () {
      final command = tlsProbeCommand('10.77.0.1', 8490);

      expect(command, [
        'openssl',
        's_client',
        '-connect',
        '10.77.0.1:8490',
        '-tls1_3',
        '-ciphersuites',
        'TLS_AES_128_GCM_SHA256:TLS_CHACHA20_POLY1305_SHA256:'
            'TLS_AES_256_GCM_SHA384',
        '-groups',
        'X25519:P-256:P-384',
        '-brief',
      ]);
    },
  );
}

const _openssl30 = '''
depth=0 CN = localhost
verify error:num=20:unable to get local issuer certificate
depth=0 CN = localhost
verify error:num=21:unable to verify the first certificate
CONNECTION ESTABLISHED
Protocol version: TLSv1.3
Ciphersuite: TLS_AES_128_GCM_SHA256
Peer certificate: CN = localhost
Hash used: SHA256
Signature type: ECDSA
Verification error: unable to verify the first certificate
Server Temp Key: X25519, 253 bits
DONE''';

const _refused =
    '4067F13DB27F0000:error:0A000410:SSL routines:ssl3_read_bytes:'
    'sslv3 alert handshake failure:../ssl/record/rec_layer_s3.c:1599:'
    'SSL alert number 40';
