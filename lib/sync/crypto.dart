/// Criptografia das mensagens de sincronização: ChaCha20-Poly1305 com chave
/// derivada do segredo combinado no pareamento. Outros aparelhos na mesma
/// rede não conseguem ler nem forjar dados.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

final _algo = Chacha20.poly1305Aead();

String newSecret() {
  final r = Random.secure();
  final bytes = List<int>.generate(32, (_) => r.nextInt(256));
  return base64Url.encode(bytes).replaceAll('=', '');
}

Future<SecretKey> _key(String secret) async {
  final padded = secret.padRight((secret.length + 3) ~/ 4 * 4, '=');
  final raw = base64Url.decode(padded);
  final h = await Sha256().hash([...utf8.encode('tarefas-casa/v1'), ...raw]);
  return SecretKey(h.bytes);
}

/// JSON -> gzip -> cifra. Retorna nonce+cifra+mac.
Future<Uint8List> seal(String secret, Object json) async {
  final plain = gzip.encode(utf8.encode(jsonEncode(json)));
  final box = await _algo.encrypt(plain, secretKey: await _key(secret));
  return Uint8List.fromList(box.concatenation());
}

/// Inverso de [seal]. Lança exceção se o segredo não bate.
Future<Map<String, dynamic>> open(String secret, List<int> bytes) async {
  final box = SecretBox.fromConcatenation(
    bytes,
    nonceLength: _algo.nonceLength,
    macLength: _algo.macAlgorithm.macLength,
  );
  final plain = await _algo.decrypt(box, secretKey: await _key(secret));
  return Map<String, dynamic>.from(
      jsonDecode(utf8.decode(gzip.decode(plain))) as Map);
}
