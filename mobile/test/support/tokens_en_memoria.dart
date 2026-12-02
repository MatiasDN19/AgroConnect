import 'package:agroconnect/services/token_storage.dart';

/// En los tests no hay Keystore: el token se guarda en una variable.
class TokensEnMemoria extends TokenStorage {
  TokensEnMemoria([this.token]);

  String? token;

  @override
  Future<String?> leer() async => token;

  @override
  Future<void> guardar(String token) async => this.token = token;

  @override
  Future<void> borrar() async => token = null;
}
