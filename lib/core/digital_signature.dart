import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Cryptographic proof that a signature image was signed by a specific person at a specific time.
class SignatureProof {
  const SignatureProof({
    required this.publicKey,
    required this.signature,
    required this.signedAt,
    required this.signerName,
  });

  final String publicKey;
  final String signature;
  final String signedAt;
  final String signerName;

  Map<String, dynamic> toJson() => {
        'publicKey': publicKey,
        'signature': signature,
        'signedAt': signedAt,
        'signerName': signerName,
      };

  factory SignatureProof.fromJson(Map<String, dynamic> json) => SignatureProof(
        publicKey: json['publicKey']?.toString() ?? '',
        signature: json['signature']?.toString() ?? '',
        signedAt: json['signedAt']?.toString() ?? '',
        signerName: json['signerName']?.toString() ?? '',
      );

  /// First 8 characters of SHA-256 hex of the signature (for display).
  String get code {
    try {
      final bytes = base64Decode(signature);
      final digest = sha256.convert(bytes);
      return digest.toString().substring(0, 8).toUpperCase();
    } catch (_) {
      return '--------';
    }
  }
}

/// Handles Ed25519 signing and verification of signature images.
class DigitalSignature {
  static final FlutterSecureStorage _storage = const FlutterSecureStorage();
  static const String _keyPrefix = 'sig_key_';
  static final _algorithm = Ed25519();
  static final _sha256 = Sha256();

  /// Signs the given image bytes with the Ed25519 key for [signerId].
  /// Returns null on any error (never throws).
  static Future<SignatureProof?> sign({
    required String signerId,
    required String signerName,
    required Uint8List imageBytes,
  }) async {
    try {
      final keyPair = await _loadOrCreateKeyPair(signerId);
      if (keyPair == null) return null;

      final imageHash = (await _sha256.hash(imageBytes)).bytes;
      final signedAt = DateTime.now().toIso8601String();
      final message = utf8.encode('$imageHash|$signerId|$signedAt');

      final signature = await _algorithm.sign(message, keyPair: keyPair);
      final publicKey = await keyPair.extractPublicKey();
      return SignatureProof(
        publicKey: base64Encode((publicKey as SimplePublicKey).bytes),
        signature: base64Encode(signature.bytes),
        signedAt: signedAt,
        signerName: signerName,
      );
    } catch (_) {
      return null;
    }
  }

  /// Verifies that [proof] matches [imageBytes] for [signerId].
  /// Returns false on any error (never throws).
  static Future<bool> verify({
    required SignatureProof proof,
    required String signerId,
    required Uint8List imageBytes,
  }) async {
    try {
      final imageHash = (await _sha256.hash(imageBytes)).bytes;
      final message = utf8.encode('$imageHash|$signerId|${proof.signedAt}');
      final publicKey = SimplePublicKey(base64Decode(proof.publicKey), type: KeyPairType.ed25519);
      final signature = Signature(base64Decode(proof.signature), publicKey: publicKey);
      return await _algorithm.verify(message, signature: signature);
    } catch (_) {
      return false;
    }
  }

  /// Loads or creates an Ed25519 key pair for the given signer ID.
  static Future<KeyPair?> _loadOrCreateKeyPair(String signerId) async {
    try {
      final keyName = '$_keyPrefix$signerId';
      final privateKeyB64 = await _storage.read(key: keyName);
      final publicKeyB64 = await _storage.read(key: '${keyName}_pub');

      if (privateKeyB64 != null && publicKeyB64 != null) {
        final privateKeyBytes = base64Decode(privateKeyB64);
        final publicKeyBytes = base64Decode(publicKeyB64);
        final publicKey = SimplePublicKey(publicKeyBytes, type: KeyPairType.ed25519);
        return SimpleKeyPairData(
          privateKeyBytes,
          publicKey: publicKey,
          type: KeyPairType.ed25519,
        );
      }

      final keyPair = await _algorithm.newKeyPair();
      final privateKeyBytes = await keyPair.extractPrivateKeyBytes();
      await _storage.write(key: keyName, value: base64Encode(privateKeyBytes));
      final publicKey = await keyPair.extractPublicKey();
      await _storage.write(key: '${keyName}_pub', value: base64Encode(publicKey.bytes));
      return keyPair;
    } catch (_) {
      return null;
    }
  }
}